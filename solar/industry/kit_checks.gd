extends RefCounted
## Checks for the base-building expansion: catalog, placement, services, palette.
const Catalog = preload("res://solar/economy/catalog.gd")
const Plans = preload("res://solar/industry/blueprints.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const Facts = preload("res://solar/ui/item_facts.gd")
const KITS_PATH := "res://solar/industry/base_kits.gd"

static func run(tree: SceneTree, check: Callable) -> void:
	var Kits = load(KITS_PATH) if ResourceLoader.exists(KITS_PATH) else null
	check.call(Kits != null, "the base kit catalog exists")
	if Kits == null: return
	var ran := [_catalog(Kits, check), await _placement(tree, Kits, check), _services(Kits, check), await _palette(tree, Kits, check)]
	check.call(ran == [true, true, true, true], "every base-building check group ran to the end %s" % str(ran))

static func _catalog(Kits, check: Callable) -> bool:
	var placeable: Array = Kits.CONSTRUCTION + Kits.UTILITY + Kits.DECOR
	check.call(placeable.size() + Kits.SUPPLIES.size() >= 24, "at least 24 new buildable or craftable items (%d)" % (placeable.size() + Kits.SUPPLIES.size()))
	var frontier_slots: Array = load("res://solar/frontier.gd").SLOTS
	var complete := true
	var missing := PackedStringArray()
	for id in placeable + Kits.SUPPLIES:
		var rec: Dictionary = Catalog.RECIPES.get(id, {})
		var ok: bool = rec.has("name") and rec.has("desc") and rec.get("cost") is Dictionary and not rec.cost.is_empty() and rec.has("group")
		for ore in rec.get("cost", {}):
			ok = ok and Catalog.ORES.has(ore)
		for gate in [rec.get("tech", "")]:
			ok = ok and (gate == "" or Catalog.RESEARCH.has(gate))
		if not ok: missing.append(id)
		complete = complete and ok
	check.call(complete, "every new item is a complete workshop recipe %s" % ", ".join(missing))
	var placed := true
	for id in placeable:
		placed = placed and id in Plans.KITS and id in frontier_slots and Fittings.dimensions(id) == Kits.SIZES[id]
	check.call(placed, "every placeable kit has a hotbar slot, a palette entry and its own footprint")
	var groups := true
	for id in Kits.CONSTRUCTION: groups = groups and Catalog.RECIPES[id].group == "Construction" and id in Plans.STRUCTURES
	for id in Kits.UTILITY: groups = groups and Catalog.RECIPES[id].group == "Utility" and id in Plans.FIXTURES
	for id in Kits.DECOR: groups = groups and Catalog.RECIPES[id].group == "Decor" and id in Plans.FIXTURES
	for id in Kits.SUPPLIES: groups = groups and Catalog.RECIPES[id].group == "Supplies" and id not in Plans.KITS
	check.call(groups, "new items sort into Construction, Utility, Decor and Supplies")
	var advised := true
	for id in placeable + Kits.SUPPLIES: advised = advised and Facts.ADVICE.has(id)
	check.call(advised, "the field guide explains every new item")
	var eco = load("res://solar/economy/progression.gd").new()
	eco.cargo = {"stone": 40, "iron": 20, "copper": 20}
	check.call(eco.perform("craft", "lamp_post").begins_with("Fabricated") and int(eco.items.get("lamp_post", 0)) >= 1, "a level-one player can fabricate a lamp post")
	check.call(eco.perform("craft", "jump_pad") == "Unavailable", "the jump pad waits for Base services research")
	var saved: Dictionary = eco.serialize()
	var again = load("res://solar/economy/progression.gd").new()
	again.restore(saved)
	check.call(int(again.items.get("lamp_post", 0)) == int(eco.items.lamp_post), "new kits survive a save and reload")
	return true

static func _shapes(node: Node, type: String) -> int:
	var n := 0
	for child in node.find_children("*", type, true, false):
		n += 1
	return n

static func _bounds(part: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null: continue
		var local: AABB = (part.global_transform.affine_inverse() * mesh.global_transform) * mesh.mesh.get_aabb()
		box = local if first else box.merge(local)
		first = false
	return box

static func _placement(tree: SceneTree, Kits, check: Callable) -> bool:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var world = load("res://solar/world/system.gd").new()
	view.add_child(world)
	var build = load("res://solar/outposts.gd").new()
	view.add_child(build)
	build.world = world
	build.network.economy = load("res://solar/economy/progression.gd").new()
	await tree.process_frame
	var solid := true
	var shaped := PackedStringArray()
	var start := Vector3(0, 40, 0)
	var placed := {}
	var i := 0
	for kind in Kits.CONSTRUCTION + Kits.UTILITY + Kits.DECOR:
		var part = build.place({"kind": kind, "pose": Transform3D(Basis.IDENTITY, start + Vector3(i * 4.0, 0, 0)), "body": 0})
		placed[kind] = part
		i += 1
		var meshes := _shapes(part, "MeshInstance3D")
		var bounds := _bounds(part)
		var ok: bool = _shapes(part, "CollisionShape3D") > 0 and meshes > 0 and absf(bounds.size.y - Kits.SIZES[kind].y) < 0.3
		if not ok: shaped.append(kind)
		solid = solid and ok
	check.call(solid, "every new piece has a model and collision %s" % ", ".join(shaped))
	var lit := true
	for kind in ["lamp_post", "floodlight", "beacon"]:
		lit = lit and _shapes(placed[kind], "Light3D") > 0
	check.call(lit, "lamp posts, floodlights and beacons cast real light")
	check.call(_shapes(placed.ramp, "CollisionShape3D") > 0 and placed.ramp.find_children("*", "CollisionShape3D", true, false)[0].shape is ConvexPolygonShape3D, "the loading ramp is a smooth walkable slope")
	var shutter: StaticBody3D = placed.shutter
	check.call(build.operate(shutter) and shutter.get_meta("open") == true, "right-clicking a roll-up shutter raises it")
	var locker: StaticBody3D = placed.locker
	locker.set_meta("locker", {"iron": 5, "gold": 2})
	check.call(not build.reclaim_hint(locker).is_empty(), "a locker holding ore cannot be reclaimed")
	var spare = build.place({"kind": "locker", "pose": Transform3D(Basis.IDENTITY, start + Vector3(0, 0, 9)), "body": 0})
	spare.set_meta("locker", {"copper": 12})
	var loose: int = build.network.salvage_count(0)
	build._remove_piece(spare)
	check.call(build.network.salvage_count(0) == loose + 12, "a locker that collapses leaves its ore as recoverable loose freight")
	var saved: Array = build.serialize()
	build.restore(saved)
	var again: Array = build.serialize()
	var kept := false
	for record in again:
		if record.kind == "locker": kept = record.get("locker", {}) == {"iron": 5, "gold": 2}
	check.call(again.size() == saved.size() and kept, "new pieces and locker contents survive a save and reload")
	# Snapping on a real deck.
	var point: Vector3 = world.surface_point(0, Vector3.UP)
	var deck = build.place(build.layout("floor", {"position": point, "normal": Vector3.UP}, world.center_of(0), Vector3.FORWARD, 0))
	var top: Vector3 = deck.global_position
	var up: Vector3 = deck.global_basis.y
	var lamp: Dictionary = build.layout("lamp_post", {"collider": deck, "position": top + up * 0.18, "normal": up}, world.center_of(0), Vector3.FORWARD, 0)
	check.call(not lamp.is_empty() and lamp.pose.origin.distance_to(top + up * 0.18) < 0.05, "a lamp post stands on the centre of a deck")
	var edge: Vector3 = deck.global_transform * Vector3(1.3, 0.18, 0)
	var glazing: Dictionary = build.layout("glass_wall", {"collider": deck, "position": edge, "normal": up}, world.center_of(0), Vector3.FORWARD, 0)
	check.call(not glazing.is_empty() and glazing.pose.origin.distance_to(deck.global_transform * Vector3(1.4, 0, 0)) < 0.05, "a glazed wall snaps to a deck edge")
	var rail = build.place(build.layout("railing", {"collider": deck, "position": deck.global_transform * Vector3(0, 0.18, -1.3), "normal": up}, world.center_of(0), Vector3.FORWARD, 0))
	var over: Dictionary = build.layout("ceiling", {"collider": rail, "position": rail.global_position + up, "normal": up}, world.center_of(0), Vector3.FORWARD, 0)
	check.call(over.is_empty(), "nothing snaps on top of a safety railing")
	check.call(build.get_node_or_null("Services") != null, "every base runs its fixture services")
	preload("res://solar/industry/decor_checks.gd").run(build, world, check)
	view.queue_free()
	return true

class FakePilot:
	var mode := "foot"
	var fuel := 100.0
	var grounded := true
	func is_on_floor() -> bool: return grounded

static func _services(Kits, check: Callable) -> bool:
	var path := "res://solar/industry/base_services.gd"
	var Services = load(path) if ResourceLoader.exists(path) else null
	check.call(Services != null, "base services exist")
	if Services == null: return false
	var Economy = load("res://solar/economy/progression.gd")
	var eco = Economy.new()
	eco.cargo = {"stone": 47, "gold": 1}
	check.call(Services.crush(eco) == 8 and eco.cargo.get("stone", 0) == 7 and eco.cargo.get("iron", 0) == 8, "the crusher turns each 10 basalt into 2 iron and leaves the rest")
	check.call(Services.crush(eco) == 0, "the crusher needs at least 10 basalt")
	var locker := StaticBody3D.new()
	locker.set_meta("kit", "locker")
	locker.set_meta("locker", {"iron": Kits.LOCKER_CAPACITY - 5})
	eco.cargo = {"gold": 9, "stone": 2}
	Services.locker_move(locker, eco, true)
	var stored := 0
	for ore in locker.get_meta("locker"): stored += int(locker.get_meta("locker")[ore])
	check.call(stored == Kits.LOCKER_CAPACITY and eco.cargo.get("gold", 0) + eco.cargo.get("stone", 0) == 6, "a locker accepts ore only up to its 160-unit capacity, gold first")
	eco.cargo = {}
	Services.locker_move(locker, eco, false)
	check.call(eco.cargo_used() == mini(Kits.LOCKER_CAPACITY, int(eco.stat("cargo_capacity"))), "withdrawing fills the pack from the locker")
	locker.free()
	var suit = load("res://solar/fauna/suit.gd").new()
	var pilot := FakePilot.new()
	eco.items["repair_patch"] = 3
	suit.tick(0.0, eco)
	suit.hurt(75.0, eco)
	var used: PackedStringArray = Services.apply_supplies(eco, suit, pilot, false, true)
	var after := float(suit.integrity)
	var again: PackedStringArray = Services.apply_supplies(eco, suit, pilot, false, true)
	check.call("repair_patch" in used and is_equal_approx(after, 75.0) and again.is_empty() and int(eco.items.repair_patch) == 2, "one repair patch fires when the suit drops below 30%% (now %.0f)" % after)
	eco._stats.clear()
	eco.stat("suit_integrity")
	eco._stats.suit_integrity = 245.0
	eco.items["repair_patch"] = 2
	suit.integrity = 15.0
	Services.apply_supplies(eco, suit, pilot, false, true)
	var second: PackedStringArray = Services.apply_supplies(eco, suit, pilot, false, true)
	check.call(second.is_empty() and int(eco.items.repair_patch) == 1, "a single patch lifts the suit clear of the threshold even with a bigger suit")
	eco._stats.clear()
	eco.items["fuel_cell"] = 2
	pilot.fuel = 0.0
	check.call(Services.apply_supplies(eco, suit, pilot, false, true).is_empty(), "a fuel cell is not wasted while standing on the ground")
	pilot.grounded = false
	check.call(Services.apply_supplies(eco, suit, pilot, false, false).is_empty(), "walking off a ledge with an empty tank does not burn a fuel cell")
	used = Services.apply_supplies(eco, suit, pilot, false, true)
	check.call("fuel_cell" in used and pilot.fuel == 100.0 and int(eco.items.fuel_cell) == 1, "an empty jetpack in mid-air burns one fuel cell")
	eco.items["power_cell"] = 1
	eco._equipment["auger_drill"] = true
	eco.equip("auger_drill")
	eco.tool_energy = 0.0
	check.call(Services.apply_supplies(eco, suit, pilot, false, true).is_empty() and Services.apply_supplies(eco, suit, pilot, true, false) == PackedStringArray(["power_cell"]) and is_equal_approx(eco.tool_energy, eco.stat("tool_capacity")), "a power cell refills a dry powered tool only while cutting")
	check.call(not Services.headlamp_on(eco, 4.0), "no headlamp without the equipment")
	eco._equipment["headlamp"] = true
	check.call(Services.headlamp_on(eco, 4.0) and not Services.headlamp_on(eco, 0.0), "the headlamp lights underground and switches off at the surface")
	var pad := Transform3D(Basis.IDENTITY, Vector3(0, 10, 0))
	# A standing pilot's origin is its capsule centre: pad top 0.32 + 0.87 boots.
	check.call(Services.on_pad(pad, Vector3(0.4, 11.19, -0.3)) and Services.on_pad(pad, Vector3(0.0, 11.3, 0.0)) and not Services.on_pad(pad, Vector3(1.6, 11.19, 0)) and not Services.on_pad(pad, Vector3(0, 12.5, 0)), "a jump pad triggers for a pilot standing on it, with margin")
	check.call(Services.LAUNCH_SPEED > 12.0 and Services.LAUNCH_SPEED < 18.0, "a jump pad launch reaches about 12 m")
	return true

static func _palette(tree: SceneTree, Kits, check: Callable) -> bool:
	var Ops = load("res://solar/industry/operations.gd")
	var covered := true
	for group in Ops.GROUPS:
		covered = covered and not Ops.GROUPS[group].is_empty()
	for kind in Plans.KITS:
		var found := false
		for group in Ops.GROUPS: found = found or kind in Ops.GROUPS[group]
		covered = covered and found
	check.call(covered and Ops.GROUPS.keys() == ["Construction", "Utility", "Decor", "Industry"], "the build palette has Construction, Utility, Decor and Industry tabs covering every kit")
	var slots: Array = load("res://solar/frontier.gd").SLOTS
	var owned := {"floor": 2, "lamp_post": 1, "turret": 1}
	var from_floor: int = Ops.cycle_kit(slots, slots.find("floor"), owned, 1)
	var wrapped: int = Ops.cycle_kit(slots, slots.find("turret"), owned, 1)
	var back: int = Ops.cycle_kit(slots, slots.find("floor"), owned, -1)
	check.call(slots[from_floor] == "lamp_post" and slots[wrapped] == "floor" and slots[back] == "turret", "the mouse wheel steps through owned kits only, wrapping at the ends")
	check.call(Ops.cycle_kit(slots, 0, {}, 1) == 0, "the wheel leaves the tool selected when no kits are owned")
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var build = load("res://solar/outposts.gd").new()
	view.add_child(build)
	await tree.process_frame
	var lamp: Mesh = build.ghost_mesh("lamp_post")
	var belt: Mesh = build.ghost_mesh("belt")
	check.call(lamp != null and not lamp is BoxMesh and belt != null and not belt is BoxMesh and build.pieces.is_empty(), "placement previews show the real shape of the piece")
	view.queue_free()
	return true

## Runs inside a live frontier (called from tests/solar_checks.gd).
static func in_game(game, tree: SceneTree, check: Callable) -> bool:
	var eco = game.economy
	var before := int(eco.items.get("lamp_post", 0))
	eco.cargo = {"stone": 20, "copper": 20}
	game._command("build", "")
	game._command("palette_group", "Utility")
	game._command("palette_craft", "lamp_post")
	check.call(int(eco.items.get("lamp_post", 0)) == before + 1 and game.ui.screen == "industry", "Fabricate in the build palette makes a kit without leaving the palette")
	game._command("equip_build", "lamp_post")
	eco.items["crates"] = 1
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	game._input(wheel)
	var after_wheel: String = game.SLOTS[game.slot]
	game._input(wheel)
	check.call(after_wheel != "lamp_post" and int(eco.items.get(after_wheel, 0)) > 0 and game.SLOTS[game.slot] != after_wheel, "the mouse wheel switches between owned build kits (%s)" % after_wheel)
	game.slot = 0
	return true
