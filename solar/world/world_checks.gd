extends RefCounted
## Focused checks of the public world API and the collision meshes it edits.
## Restore the caller's expedition, even when invoked on an existing slot.

static func run(world, check: Callable) -> void:
	var original: Dictionary = world.serialize()
	world.restore({})
	check.call(world.body_count() == 9 and world.can_land(0) and not world.can_land(1) and not world.can_land(8),"an untouched nine-world system offers only Vesper for deployment")
	var tree: SceneTree = world.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	var outward := Vector3(0.65,-0.47,0.58).normalized()
	var holes := PackedVector3Array()
	for i in world.body_count():
		var center: Vector3 = world.center_of(i)
		var surface: Vector3 = world.surface_point(i,outward)
		var gravity: Vector3 = world.gravity_at(surface)
		check.call(world.nearest_body(surface)==i and gravity.normalized().dot(-outward)>0.998,"planet %d pulls toward its centre on the southern hemisphere" % i)
		var first := _ray(world,center,surface,outward)
		check.call(first.has("position") and first.collider.get_meta("solar_body",-1)==i and first.normal.dot(outward)>0.45,"planet %d has an outward-facing ground collider at its sampled surface" % i)
		var before: int = world.bodies[i].remaining
		var mined: Dictionary = world.mine(i,surface,2.4)
		var units := 0
		for q in mined.values():
			units += int(q)
		check.call(units>0 and before-world.bodies[i].remaining==units and world.mine(i,surface,2.4).is_empty(),"planet %d rewards each removed solid sample exactly once" % i)
		holes.append(surface)
	await tree.physics_frame
	await tree.physics_frame
	for i in world.body_count():
		var center: Vector3 = world.center_of(i)
		var after := _ray(world,center,holes[i],outward)
		check.call(after.has("position") and Vector3(after.position).distance_to(center)<holes[i].distance_to(center)-1.4,"planet %d ray now hits the recessed floor of the mined crater" % i)
		var terrain = world.bodies[i]
		var walls := 0
		var expected: String = ["quartz","crystal","prism","crystal","prism","nickel","amber","iridium","aether"][i]
		for c in terrain.geodes.size():
			var core: Vector3 = terrain.geodes[c]
			if not terrain.solid_at(core):
				for axis: Vector3 in [Vector3.UP,Vector3.RIGHT,Vector3.FORWARD,Vector3.DOWN,Vector3.LEFT,Vector3.BACK]:
					var sample: Vector3 = core+axis*(terrain.cavity_sizes[c]+0.5)
					if terrain.solid_at(sample) and world.scan(center+sample)==expected:
						walls += 1
						break
		check.call(walls>=3,"planet %d contains buried open geodes lined with its regional crystal" % i)
	var saved: Dictionary = world.serialize()
	var saved_surfaces := PackedVector3Array()
	for i in world.body_count():
		saved_surfaces.append(world.surface_point(i,outward))
	world.regenerate(32918)
	var fresh_surface: Vector3 = world.surface_point(0,outward)
	var galleries_open := true
	for terrain in world.bodies:
		var path: PackedVector3Array = terrain.cave_points
		if path.size() < 3:
			galleries_open = false
			continue
		for segment in range(1,path.size()):
			for step in 9:
				var at := path[segment-1].lerp(path[segment],step/8.0)
				galleries_open = galleries_open and not terrain.solid_at(at) and not terrain.solid_at(at+terrain.cave_axis*.72)
		var outside: Vector3 = terrain.surface(terrain.cave_axis)
		galleries_open = galleries_open and (outside-terrain.geodes[0]).length() > terrain.cavity_sizes[0]
	check.call(galleries_open,"every new world has two clear approaches to a roofed, crystal-lined chamber")
	var seeded_center: Vector3 = world.center_of(3)
	check.call(world.center_of(0) == Vector3.ZERO and world.radius_of(0) < 22.0 and seeded_center != world.CENTERS[3],"a new seed changes the route layout and gives the first permit a smaller excavation target")
	var fresh: Dictionary = world.serialize()
	world.mine(0,fresh_surface,2.2)
	var other: Dictionary = world.serialize()
	world.restore(saved)
	var exact := true
	for i in world.body_count():
		exact = exact and world.surface_point(i,outward).is_equal_approx(saved_surfaces[i])
	check.call(exact and world.expedition_seed == 0 and world.serialize()==saved,"switching expeditions restores all original terrain bytes and holes")
	world.restore(other)
	check.call(fresh.get("seed",0)==32918 and other!=fresh and world.expedition_seed==32918 and world.serialize()==other,"a second geological seed and its edits round-trip through the same slot")
	world.restore(fresh)
	check.call(world.surface_point(0,outward).is_equal_approx(fresh_surface) and world.progress(0)==0.0,"a fresh archived seed reproduces its original surface")
	check.call(world.center_of(3).is_equal_approx(seeded_center), "restoring the seed restores the positions of the outer worlds")
	var test_body = world.bodies[0]
	var points := PackedVector3Array([fresh_surface, fresh_surface-outward*1.5, fresh_surface-outward*3.0])
	var combined: Dictionary = world.mine_stroke(0, points, 2.1, {})
	var combined_shape: String = test_body.serialize()
	test_body.reset_volume()
	var sequential := {}
	for point in points:
		var pocket: Dictionary = world.mine(0,point,2.1)
		for ore in pocket:
			sequential[ore] = int(sequential.get(ore,0)) + int(pocket[ore])
	check.call(not combined.is_empty() and combined == sequential and combined_shape == test_body.serialize(),"overlapping industrial drill pockets preserve terrain bytes and credit each solid sample exactly once")
	test_body.reset_volume()
	var prior: int = test_body.remaining
	test_body.remaining = ceili(test_body.initial_solid * 0.5) + 1
	check.call(not world.can_land(1), "the second route stays closed one sample below half cleared")
	test_body.remaining = floori(test_body.initial_solid * 0.5)
	check.call(world.can_land(1) and not world.can_land(2), "crossing exactly half of a world opens only the following route")
	test_body.remaining = prior
	_size_checks(world, check)
	world.restore(original)


static func _size_checks(world, check: Callable) -> void:
	const Orbits = preload("res://solar/world/orbits.gd")
	world.restore({"layout":3,"seed":32918})
	var classic: Array = world.radii.duplicate()
	check.call(world.size_scheme == 0 and world.radius_of(8) < 32.0, "a save from before varied worlds keeps its original planet sizes")
	world.regenerate(32918)
	var giants := 0
	var dwarfs := 0
	var apart := true
	for i in world.body_count():
		giants += int(i > 0 and i < 8 and world.radius_of(i) >= 33.0)
		dwarfs += int(world.radius_of(i) <= 14.5)
		if i < Orbits.CROWN:
			var inner: float = Orbits.reach(Orbits.CROWN if i == 0 else i - 1, world.radius_of(Orbits.CROWN if i == 0 else i - 1))
			var floor_gap: float = world.orbits.lane_floor[i] - (world.orbits.lane_floor[i-1] if i > 0 else 0.0)
			apart = apart and floor_gap >= inner + Orbits.reach(i, world.radius_of(i)) + 6.0
			apart = apart and world.orbits.position_at(i, 0.0).distance_to(world.orbits.position_at(i, 1.0)) < 1.0
	check.call(world.radius_of(0) == classic[0] and giants == 2 and dwarfs >= 1 and world.radius_of(8) > world.radii.slice(0, 8).max(), "a new expedition keeps Vesper's size and draws two giants, a dwarf and a larger Ilyra")
	check.call(apart, "varied worlds push their orbits apart so neighbours and Cinder's rings never touch")
	var giant: int = world.radii.find(world.radii.slice(1, 8).max())
	check.call(world.route_threshold(giant) < 0.25 and world.route_threshold(0) == 0.5, "a giant opens the next route at a smaller share than an average world")
	var saved: Dictionary = world.serialize()
	world.restore({"layout":3,"seed":32918})
	world.restore(saved)
	check.call(saved.get("sizes") == 1 and world.radii == saved_radii(saved), "varied planet sizes round-trip through a save")


static func saved_radii(saved: Dictionary) -> Array:
	var centers: Array[Vector3] = []
	centers.assign(preload("res://solar/world/system.gd").CENTERS)
	return preload("res://solar/world/system.gd")._layout_radii(int(saved.seed), int(saved.layout), centers, int(saved.get("sizes", 0)))


static func _ray(world, center: Vector3, surface: Vector3, outward: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(surface+outward*5.0,center)
	query.collision_mask = 1
	return world.get_world_3d().direct_space_state.intersect_ray(query)
