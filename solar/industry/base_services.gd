extends Node
## Behaviour for base-building fixtures and field supplies: jump pads, sentry
## turrets, the headlamp and self-applying supplies tick here; lockers and the
## crusher are right-click services called from operations.gd. Lives under
## Outposts and reads the frontier (its grandparent) lazily, so it needs no
## wiring and stays idle in tests that build an Outposts on its own.
const Catalog = preload("res://solar/economy/catalog.gd")
const Kits = preload("res://solar/industry/base_kits.gd")

const LAUNCH_SPEED := 15.5
const PAD_COOLDOWN := 0.8
const TURRET_RANGE := 18.0
const TURRET_DAMAGE := 16.0
const TURRET_INTERVAL := 1.1
const PATCH_THRESHOLD := 0.3
const PATCH_REPAIR := 50.0

var _pad_wait := 0.0
## A pad rearms only after the pilot has stepped off every pad.
var _pad_armed := true
var _turret_wait := {}
var _lamp: SpotLight3D

# ------------------------------------------------------------ pure rules

## Crushes every full 10 basalt in the pack into 2 iron. Returns iron made.
static func crush(eco) -> int:
	var batches := int(eco.cargo.get("stone", 0)) / 10
	if batches <= 0: return 0
	eco.cargo.stone = int(eco.cargo.stone) - batches * 10
	if eco.cargo.stone == 0: eco.cargo.erase("stone")
	eco.cargo["iron"] = int(eco.cargo.get("iron", 0)) + batches * 2
	return batches * 2

static func stored(part: Node) -> int:
	var total := 0
	var stock: Dictionary = part.get_meta("locker", {})
	for ore in stock: total += int(stock[ore])
	return total

## Moves the pack into the locker (highest value first) or the locker into the pack.
static func locker_move(part: Node, eco, deposit: bool) -> String:
	if not part.has_meta("locker"): part.set_meta("locker", {})
	var stock: Dictionary = part.get_meta("locker")
	var moved := 0
	if deposit:
		var room := Kits.LOCKER_CAPACITY - stored(part)
		for ore in Catalog.ASSAY_PRIORITY:
			var count := mini(int(eco.cargo.get(ore, 0)), room)
			if count <= 0: continue
			stock[ore] = int(stock.get(ore, 0)) + count
			eco.cargo[ore] -= count
			if eco.cargo[ore] == 0: eco.cargo.erase(ore)
			room -= count
			moved += count
		return "Stored %d units · locker %d/%d" % [moved, stored(part), Kits.LOCKER_CAPACITY] if moved else "Nothing to store, or the locker is full"
	for ore in Catalog.ASSAY_PRIORITY:
		var space := maxi(0, int(eco.stat("cargo_capacity")) - eco.cargo_used())
		var count := mini(int(stock.get(ore, 0)), space)
		if count <= 0: continue
		eco.cargo[ore] = int(eco.cargo.get(ore, 0)) + count
		stock[ore] -= count
		if stock[ore] == 0: stock.erase(ore)
		moved += count
	return "Took %d units · locker %d/%d" % [moved, stored(part), Kits.LOCKER_CAPACITY] if moved else "Locker empty or backpack full"

## Uses at most one of each supply when its emergency is happening now.
## pilot needs mode, fuel and is_on_floor(). A fuel cell only burns while the
## pilot is asking for thrust. Returns the ids that were used.
static func apply_supplies(eco, suit, pilot, cutting: bool, thrusting: bool) -> PackedStringArray:
	var used := PackedStringArray()
	if suit != null and not suit.is_down() and is_finite(suit.integrity) and suit.integrity < suit.max_integrity(eco) * PATCH_THRESHOLD and eco.consume("repair_patch"):
		# Always clear the threshold so one emergency spends one patch.
		var cap: float = suit.max_integrity(eco)
		suit.integrity = minf(cap, maxf(suit.integrity + PATCH_REPAIR, cap * PATCH_THRESHOLD + 1.0))
		used.append("repair_patch")
	if pilot != null and pilot.mode == "foot":
		if thrusting and pilot.fuel <= 0.5 and not pilot.is_on_floor() and eco.consume("fuel_cell"):
			pilot.fuel = 100.0
			used.append("fuel_cell")
		if cutting and eco.tool_energy_cost() > 0.0 and eco.tool_energy < eco.tool_energy_cost() and eco.consume("power_cell"):
			eco.tool_energy = eco.stat("tool_capacity")
			used.append("power_cell")
	return used

static func headlamp_on(eco, depth: float) -> bool:
	return depth > 0.0 and eco._equipment.has("headlamp")

## True when a pilot at this position stands on the pad's top face.
static func on_pad(pad: Transform3D, position_at: Vector3) -> bool:
	var local := pad.affine_inverse() * position_at
	return absf(local.x) < 0.95 and absf(local.z) < 0.95 and local.y > -0.1 and local.y < 1.7

# ------------------------------------------------------------ live ticking

func _game() -> Node:
	var outposts := get_parent()
	return outposts.get_parent() if outposts else null

func _physics_process(delta: float) -> void:
	var game := _game()
	if game == null or not ("pilot" in game) or not ("started" in game) or not game.started: return
	if game.ui == null or game.ui.screen != "play": return
	var pilot = game.pilot
	var eco = game.economy
	_pad_wait = maxf(0.0, _pad_wait - delta)
	if pilot.mode == "foot" and not pilot.at_station():
		_jump_pads(game, pilot)
		var cutting: bool = game.slot == 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var thrusting := Input.is_physical_key_pressed(KEY_SPACE)
		for id in apply_supplies(eco, game.suit, pilot, cutting, thrusting):
			game._notice({"repair_patch": "Suit repair patch applied · +%d integrity" % int(PATCH_REPAIR), "fuel_cell": "Jet fuel cell burned · tank full", "power_cell": "Tool power cell swapped in · cell full"}[id])
			game._sound("craft")
	_headlamp(game, pilot, eco)
	_turrets(game, delta)

func _jump_pads(game, pilot) -> void:
	var standing_on: StaticBody3D = null
	for part in get_parent().pieces:
		if part.get_meta("kit") == "jump_pad" and on_pad(part.global_transform, pilot.global_position):
			standing_on = part
			break
	if standing_on == null:
		_pad_armed = true
		return
	if _pad_wait > 0.0 or not _pad_armed or not pilot.is_on_floor(): return
	var up: Vector3 = standing_on.global_basis.y
	pilot.velocity = pilot.velocity.slide(up) + up * LAUNCH_SPEED
	_pad_wait = PAD_COOLDOWN
	_pad_armed = false
	game._sound("place")

func _headlamp(game, pilot, eco) -> void:
	var want: bool = pilot.mode == "foot" and headlamp_on(eco, game.fauna.underground_depth())
	if want and not is_instance_valid(_lamp):
		_lamp = SpotLight3D.new()
		_lamp.light_color = Color("#fff1d8")
		_lamp.light_energy = 2.2
		_lamp.spot_range = 22.0
		_lamp.spot_angle = 34.0
		_lamp.shadow_enabled = false
		pilot.camera.add_child(_lamp)
		_lamp.position = Vector3(0.12, 0.1, 0.0)
	if is_instance_valid(_lamp): _lamp.visible = want

func _turrets(game, delta: float) -> void:
	var fauna = game.fauna
	if fauna.creatures.is_empty(): return
	for part in get_parent().pieces:
		if part.get_meta("kit") != "turret" or not part.has_meta("turret_head"): continue
		var id: int = part.get_meta("site")
		_turret_wait[id] = maxf(0.0, float(_turret_wait.get(id, 0.0)) - delta)
		var head: Node3D = part.get_meta("turret_head")
		var origin: Vector3 = head.global_position
		var target: Node3D = null
		var best := TURRET_RANGE * TURRET_RANGE
		for c in fauna.creatures:
			if not is_instance_valid(c): continue
			var gap: float = c.global_position.distance_squared_to(origin)
			# Only creatures in clear line of sight; rock hides the rest.
			if gap < best and gap > 0.01 and fauna.aimed_creature(origin, c.global_position - origin, TURRET_RANGE) == c:
				best = gap
				target = c
		if target == null: continue
		var aim: Vector3 = (target.global_position - origin).normalized()
		var up_axis: Vector3 = part.global_basis.y
		if absf(aim.dot(up_axis)) < 0.98: head.look_at(target.global_position, up_axis)
		if _turret_wait[id] > 0.0: continue
		_turret_wait[id] = TURRET_INTERVAL
		var shot: Dictionary = fauna.fire(origin + aim * 0.7, aim, TURRET_DAMAGE, TURRET_RANGE)
		_tracer(origin + aim * 0.7, shot.position)

func _tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.1: return
	var beam := MeshInstance3D.new()
	var bar := BoxMesh.new()
	bar.size = Vector3(0.05, 0.05, length)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.62, 0.35, 0.9)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bar.material = glow
	beam.mesh = bar
	get_parent().add_child(beam)
	beam.global_position = (from + to) * 0.5
	beam.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var fade := beam.create_tween()
	fade.tween_property(glow, "albedo_color:a", 0.0, 0.12)
	fade.tween_callback(beam.queue_free)
