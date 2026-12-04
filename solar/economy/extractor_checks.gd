extends RefCounted

const System = preload("res://solar/world/system.gd")
const Economy = preload("res://solar/economy/progression.gd")
const Bores = preload("res://solar/economy/extractor.gd")

static func run(tree: SceneTree, check: Callable) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var world := System.new()
	view.add_child(world)
	var state := Economy.new()
	var rigs := Bores.new()
	view.add_child(rigs)
	rigs.setup(world, state)
	rigs.set_active(false)
	for n in 3:
		await tree.physics_frame
	var up := Vector3.RIGHT
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, Vector3.BACK, Vector3.UP]:
		var solid_run := true
		for r in range(5, int(world.radius_of(0)) - 2):
			solid_run = solid_run and world.bodies[0].solid_at(direction * r)
		if solid_run:
			up = direction
			break
	var surface := world.surface_point(0, up)
	state.collect({"stone":8, "iron":5, "copper":4}, 0)
	state.perform("contracts","first_cut")
	state.perform("craft","extractor")
	check.call(state.items.get("extractor", 0) == 1, "a local starter deposit fabricates a bore")
	check.call(not rigs.deploy(surface+up*10,0) and state.items.get("extractor",0) == 1, "a bore rejected in empty space keeps its kit")
	var placed := rigs.deploy(surface,0)
	check.call(placed and not state.items.has("extractor"), "placing on an intact surface consumes exactly one bore kit")
	if not placed:
		view.queue_free()
		return
	var site: Dictionary = rigs._sites[0]
	var frame: Transform3D = site.rig.global_transform
	for route in [1,2]:
		site.route = route
		site.depth = 1.73 + PI * (1.5 if route == 1 else 1.2)
		var first := frame.affine_inverse() * rigs._cut_position(site,frame.basis.y)
		site.depth += PI * (3.0 if route == 1 else 2.4)
		var next := frame.affine_inverse() * rigs._cut_position(site,frame.basis.y)
		check.call(first.x > 2 and next.x < -2 and next.y < first.y,"route %d cuts opposite sides at descending elevations" % route)
		var layout := rigs.serialize()
		rigs.restore(layout)
		site = rigs._sites[0]
		check.call(rigs.serialize() == layout,"route %d resumes at its saved stroke" % route)
	site.route = 0
	site.depth = .65
	await tree.physics_frame
	state.items["extractor"] = 1
	check.call(not rigs.deploy(surface,0) and state.items.extractor == 1, "adjacent bores cannot occupy the same stand")
	var start := world.bodies[0].remaining
	var pre_xp := state.xp
	var pre_level := state.level
	rigs._physics_process(60.0)
	check.call(world.bodies[0].remaining == start and rigs.serialize()[0].hopper.is_empty(), "paused or offline machinery makes no progress")
	rigs.set_active(true)
	for n in 20:
		rigs._physics_process(4.0)
	var full: Dictionary = rigs.serialize()[0]
	var in_hopper := _sum(full.hopper)
	check.call(in_hopper == int(state.stat("bore_capacity")) and start - world.bodies[0].remaining == in_hopper, "a full hopper contains exactly the samples removed from real terrain")
	check.call(state.cargo_used() == 0 and state.xp == pre_xp and state.level == pre_level, "automatic excavation grants no personal cargo or XP until collected")
	rigs._physics_process(60.0)
	check.call(world.bodies[0].remaining == start - in_hopper, "a full hopper stops further terrain excavation")
	var saved := rigs.serialize()
	rigs.restore(saved)
	check.call(rigs.serialize() == saved, "restoring a bore preserves shaft depth, timer and actual hopper stock")
	state.collect({"stone":state.hold_capacity()-2},0)
	var rig := _live_rig(rigs)
	var partial := rigs.interact(rig)
	check.call(partial.begins_with("Collected 2") and _sum(rigs.serialize()[0].hopper) == in_hopper-2, "partial cargo collection leaves the excess in its hopper")
	check.call(rigs.interact(rig).begins_with("Cargo full") and _sum(rigs.serialize()[0].hopper) == in_hopper-2, "repeating a transfer with a full pack cannot duplicate ore")
	state.perform("market","sell_all")
	rigs.interact(rig)
	var core_reached := false
	for n in 40:
		rigs._physics_process(4.0)
		var info: Dictionary = rigs.serialize()[0]
		if not info.hopper.is_empty():
			rigs.interact(rig)
			state.perform("market","sell_all")
		if not info.stop.is_empty():
			core_reached = info.stop == "Core boundary reached"
			break
	check.call(core_reached, "a finite bore stops before drilling through the core")
	rigs.interact(rig)
	check.call(rigs.serialize().is_empty() and state.items.get("extractor",0) == 2, "emptying and retrieving a finished bore returns a reusable kit")
	var landing := world.surface_point(1, up)
	rigs.set_active(false)
	check.call(not rigs.deploy(landing,1),"an automatic bore cannot excavate a locked destination")
	world.inherit_landing(1)
	placed = rigs.deploy(landing,1)
	check.call(placed, "a recovered rig can prospect another planet")
	if placed:
		# A subsequently built structure overlapping the next cutter tip blocks extraction.
		var obstacle := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = Vector3.ONE * 0.9
		shape.shape = block
		obstacle.add_child(shape)
		view.add_child(obstacle)
		obstacle.global_position = landing - up * 0.65
		for n in 3:
			await tree.physics_frame
		var before := world.bodies[1].remaining
		rigs.set_active(true)
		rigs._physics_process(4.0)
		var blocked: Dictionary = rigs.serialize()[0]
		check.call(blocked.stop == "Bore path obstructed" and world.bodies[1].remaining == before, "a built obstruction stops the rig without modifying its target rock")
		world.mine(1,landing,4.5)
		rigs._physics_process(1.0)
		check.call(rigs.serialize()[0].stop=="Foundation excavated","removing all four outriggers stops a bore and leaves its hopper recoverable")
		rigs.retire_body(1)
		check.call(rigs.serialize().is_empty() and rigs.interact(obstacle).is_empty(), "fracturing a planet retires its rigs and other objects cannot transfer ore")
	view.queue_free()
	await tree.process_frame

static func _sum(data: Dictionary) -> int:
	var result := 0
	for count in data.values():
		result += int(count)
	return result

static func _live_rig(rigs: Node3D) -> StaticBody3D:
	for rig in rigs.get_children():
		if rig is StaticBody3D and rig.collision_layer == 1:
			return rig
	return null
