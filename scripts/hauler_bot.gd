class_name HaulerBot
extends Node3D
## The Hauler Bot: a small drone that follows you around. When your backpack fills up
## (or you press H) it takes the load, flies home along the path you came by, sells it
## at the sell pad (kept items go to storage), and flies back to you.
## Stats per level are in Upgrades.HAULERS.

enum State { FOLLOW, TO_BASE, RETURN }

## A gap in the trail where you teleported (R, T); the bot blinks across it.
const JUMP := Vector3.INF
const CRUMB_SPACING := 1.5
const FOLLOW_DISTANCE := 2.2
const HANDOFF_DISTANCE := 7.0
const MAX_CRUMBS := 3000

var player: Player
var world: VoxelWorld
## Where it unloads (the sell pad).
var home := Vector3.ZERO

var state := State.FOLLOW
## Your path since the last time you were home: positions, with JUMP between teleports.
var trail: Array[Vector3] = []
var _index := 0
var _time := 0.0
var _rotors: Array[Node3D] = []
var _bin_fill: MeshInstance3D
var _eye_mat: StandardMaterial3D
var _label: Label3D


func _ready() -> void:
	_build_model()
	Game.upgraded.connect(func(kind: String) -> void:
		if kind == "hauler":
			sync_from_game()
			if Game.hauler_level == 1:
				Game.show_toast("Your Hauler Bot is following you. It takes full loads home (H to send it early)"))
	sync_from_game()


func sync_from_game() -> void:
	var owned := Game.hauler_level > 0
	visible = owned
	process_mode = Node.PROCESS_MODE_INHERIT if owned else Node.PROCESS_MODE_DISABLED
	if not owned:
		return
	trail.clear()
	if player:
		global_position = player.global_position + player.global_basis * Vector3(1.0, 1.2, 1.0)
	# A load left over from a save gets delivered first.
	state = State.TO_BASE if not Game.hauler_cargo.is_empty() else State.FOLLOW


func cargo_amount() -> float:
	var total := 0.0
	for id in Game.hauler_cargo:
		total += Game.hauler_cargo[id]
	return total


## Takes as much of your backpack as it can carry and heads home. Returns the amount.
func take_load() -> float:
	if state != State.FOLLOW or Game.hauler_level <= 0:
		return 0.0
	var cap: float = Upgrades.HAULERS[Game.hauler_level]["capacity"]
	var taken := 0.0
	for id in Game.backpack.keys():
		var room := cap - taken
		if room <= 0.0:
			break
		var amount := minf(float(Game.backpack[id]), room)
		Game.hauler_cargo[id] = Game.hauler_cargo.get(id, 0.0) + amount
		Game.backpack[id] -= amount
		if Game.backpack[id] <= 0.001:
			Game.backpack.erase(id)
		taken += amount
	if taken <= 0.0:
		return 0.0
	Game.backpack_changed.emit()
	state = State.TO_BASE
	_index = trail.size() - 1
	Sfx.play("buy", -6.0)
	Game.show_toast("Hauler Bot is taking %d blocks home" % floori(taken))
	return taken


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("haul") and not Game.ui_open and visible:
		if state != State.FOLLOW:
			Game.show_toast("The Hauler Bot is still on a trip")
		elif Game.backpack.is_empty():
			Game.show_toast("Nothing in your backpack to send")
		elif global_position.distance_to(player.global_position) > HANDOFF_DISTANCE:
			Game.show_toast("The Hauler Bot is too far away")
		else:
			take_load()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_time += delta
	_record_trail()
	var speed: float = Upgrades.HAULERS[Game.hauler_level]["speed"]
	match state:
		State.FOLLOW:
			var want := player.global_position + player.global_basis * Vector3(0.9, 1.3, FOLLOW_DISTANCE)
			var gap := global_position.distance_to(want)
			if gap > 25.0:
				global_position = want # you teleported: catch up
			else:
				global_position = global_position.lerp(want, minf(delta * 3.0, 1.0))
			if Game.is_backpack_full() and global_position.distance_to(player.global_position) < HANDOFF_DISTANCE:
				take_load()
			_label.text = ""
		State.TO_BASE:
			# Walk the trail backward, then fly to the pad.
			if _step_along(-1, speed * delta):
				if _fly_to(home + Vector3(0, 1.0, 0), speed * delta):
					var earned := Game.sell_load(Game.hauler_cargo)
					_label.text = "+$%d" % earned
					_index = 0
					state = State.RETURN
			else:
				_label.text = "hauling %d" % floori(cargo_amount())
		State.RETURN:
			if _index >= trail.size() - 1 or global_position.distance_to(player.global_position) < 4.0:
				state = State.FOLLOW
			else:
				_step_along(1, speed * delta * 1.2)
				_label.text = "coming back"
	_animate(delta)


## Moves along the trail in direction dir (-1 = toward home). Returns true at the end.
func _step_along(dir: int, distance: float) -> bool:
	while distance > 0.0:
		var next := _index + dir
		if next < 0 or next >= trail.size():
			return true
		var p := trail[next]
		if p == JUMP:
			# Blink across a teleport gap.
			var after := next + dir
			if after >= 0 and after < trail.size():
				global_position = trail[after]
				_index = after
			else:
				_index = next
			continue
		var to := p + world.up_at(p) * 1.2 - global_position
		if to.length() <= distance:
			global_position += to
			distance -= to.length()
			_index = next
		else:
			global_position += to.normalized() * distance
			distance = 0.0
	return false


## Straight flight to a point. Returns true on arrival.
func _fly_to(p: Vector3, distance: float) -> bool:
	var to := p - global_position
	if to.length() > 30.0:
		global_position = p # too far for a straight line (e.g. after a teleport): blink
		return true
	if to.length() <= distance:
		global_position = p
		return true
	global_position += to.normalized() * distance
	return false


## Remembers where you walked, so the bot can fly the same way home.
func _record_trail() -> void:
	if player == null:
		return
	var p := player.global_position
	if trail.is_empty():
		trail.append(p)
		return
	var last := trail[trail.size() - 1]
	if last == JUMP:
		trail.append(p)
	elif p.distance_to(last) > 8.0:
		trail.append(JUMP) # teleported
		trail.append(p)
	elif p.distance_to(last) > CRUMB_SPACING:
		trail.append(p)
	# Back home: start a fresh trail.
	if Vector2(p.x - home.x, p.z - home.z).length() < 6.0 and absf(p.y - home.y) < 3.0 and state == State.FOLLOW:
		trail = [p]
	if trail.size() > MAX_CRUMBS:
		var cut := trail.size() - MAX_CRUMBS
		trail = trail.slice(cut)
		_index = maxi(_index - cut, 0)


func _animate(delta: float) -> void:
	for r in _rotors:
		r.rotate_y(delta * 40.0)
	global_basis = PlanetFrame.align(global_basis, world.up_at(global_position))
	position += global_basis.y * sin(_time * 3.0) * 0.003
	var fill := clampf(cargo_amount() / maxf(float(Upgrades.HAULERS[Game.hauler_level]["capacity"]), 1.0), 0.0, 1.0)
	_bin_fill.scale = Vector3(1.0, maxf(fill, 0.02), 1.0)
	_bin_fill.position.y = -0.18 + 0.12 * fill
	_eye_mat.emission = Color(0.3, 1.0, 0.5) if state == State.FOLLOW else Color(1.0, 0.7, 0.2)


func _build_model() -> void:
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.9, 0.9, 0.88)
	shell.roughness = 0.4
	shell.metallic = 0.2
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.15, 0.15, 0.17)
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.25, 0.7)
	bm.material = shell
	body.mesh = bm
	add_child(body)
	# Cargo bin underneath, with a fill bar of ore color.
	var bin := MeshInstance3D.new()
	var binm := BoxMesh.new()
	binm.size = Vector3(0.5, 0.26, 0.5)
	binm.material = dark
	bin.mesh = binm
	bin.position = Vector3(0, -0.2, 0)
	add_child(bin)
	_bin_fill = MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.52, 0.24, 0.52)
	var fill_mat := StandardMaterial3D.new()
	fill_mat.albedo_color = Color(0.75, 0.55, 0.3)
	fm.material = fill_mat
	_bin_fill.mesh = fm
	add_child(_bin_fill)
	# Eye.
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0.1, 0.1, 0.1)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(0.3, 1.0, 0.5)
	_eye_mat.emission_energy_multiplier = 3.0
	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.08
	em.height = 0.16
	em.material = _eye_mat
	eye.mesh = em
	eye.position = Vector3(0, 0.02, -0.36)
	add_child(eye)
	# Four rotors.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.06, 0.04, 0.06)
			am.material = dark
			arm.mesh = am
			arm.position = Vector3(sx * 0.42, 0.14, sz * 0.42)
			add_child(arm)
			var rotor := Node3D.new()
			rotor.position = arm.position + Vector3(0, 0.04, 0)
			add_child(rotor)
			var blade := MeshInstance3D.new()
			var blm := BoxMesh.new()
			blm.size = Vector3(0.36, 0.01, 0.05)
			blm.material = dark
			blade.mesh = blm
			rotor.add_child(blade)
			_rotors.append(rotor)
	var light := OmniLight3D.new()
	light.light_color = Color(0.8, 0.95, 1.0)
	light.light_energy = 0.8
	light.omni_range = 5.0
	light.position = Vector3(0, -0.3, 0)
	add_child(light)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 32
	_label.pixel_size = 0.005
	_label.outline_size = 8
	_label.position = Vector3(0, 0.5, 0)
	add_child(_label)
