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
	_catalog(Kits, check)
	await _placement(tree, Kits, check)

static func _catalog(Kits, check: Callable) -> void:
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

static func _placement(tree: SceneTree, Kits, check: Callable) -> void:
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
	check.call(build.operate(shutter) and shutter.get_meta("open") == true, "pressing E on a roll-up shutter raises it")
	var locker: StaticBody3D = placed.locker
	locker.set_meta("locker", {"iron": 5, "gold": 2})
	check.call(not build.reclaim_hint(locker).is_empty(), "a locker holding ore cannot be reclaimed")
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
	view.queue_free()
