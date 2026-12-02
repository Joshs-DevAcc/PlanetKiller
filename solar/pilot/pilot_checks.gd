extends RefCounted
## Exercise the physical inputs that distinguish a jump, powered flight, and hovercraft travel.

static func run(tree: SceneTree, pilot, economy, check: Callable) -> void:
	var start: Dictionary = pilot.serialize()
	var prior_economy: Dictionary = economy.serialize()
	var ground_height: float = pilot.altitude()
	_key(KEY_SPACE, true)
	for frame in 42:
		await tree.physics_frame
	_key(KEY_SPACE, false)
	var used_fuel: float = pilot.fuel
	check.call(pilot.altitude() > ground_height + 1.0 and used_fuel < 98.0, "holding jump produces sustained jet lift and consumes fuel")
	for frame in 270:
		await tree.physics_frame
		if pilot.is_on_floor() and pilot.fuel > used_fuel + 1.5:
			break
	check.call(pilot.is_on_floor() and pilot.fuel > used_fuel + 1.0, "local gravity returns the pilot and ground contact recharges the pack")
	check.call(not pilot.engage_hovercraft(), "a starter pilot cannot deploy an unbuilt hovercraft")
	pilot.set_gear(economy.tool_id(), 0.0, 0.0, true)
	check.call(pilot.engage_hovercraft(), "a pilot with a hovercraft can deploy it")
	var parked: Vector3 = pilot.global_position
	var forward: Vector3 = -pilot.basis.z
	var up: Vector3 = pilot.basis.y
	var planet: int = pilot.body_id
	var lip_point: Vector3 = pilot._system.surface_point(planet,parked+forward*2.5-pilot._system.center_of(planet))
	var lip := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var ridge := BoxShape3D.new()
	ridge.size = Vector3(5.0,1.08,.40)
	collision.shape = ridge
	lip.add_child(collision)
	pilot.get_parent().add_child(lip)
	lip.global_transform = Transform3D(pilot.global_basis,lip_point+up*.52)
	_key(KEY_W, true)
	for frame in 120:
		await tree.physics_frame
	_key(KEY_W, false)
	check.call((pilot.global_position-lip.global_position).dot(forward)>1.0 and not pilot.is_on_floor(), "the skimmer climbs across a raised metre-high ledge on curved ground")
	lip.free()
	var hold: Vector3 = pilot.global_position
	_key(KEY_SPACE,true)
	for n in 45:
		await tree.physics_frame
	_key(KEY_SPACE,false)
	check.call(pilot.mode == "hovercraft" and pilot.global_position.distance_to(hold) < 2.5 and not pilot.launch_shuttle(),"hovercraft stays surface-bound even when the pilot holds the jet control")
	pilot.engage_hovercraft()
	_check_excavated_landing(pilot, check)
	pilot.restore(start)
	economy.restore(prior_economy)
	pilot.set_stats(economy)
	for frame in 3:
		await tree.physics_frame

static func _check_excavated_landing(pilot, check: Callable) -> void:
	var world = pilot._system
	var before: Dictionary = world.serialize()
	var planet := 1
	var center: Vector3 = world.center_of(planet)
	var radius: float = world.radius_of(planet)
	pilot.launch_shuttle()
	check.call(not pilot.land_at(planet) and not pilot.dispatch_to(planet), "the early shuttle cannot route or land on a locked world")
	pilot.global_position = center + Vector3.UP*(radius + 2.0)
	pilot._respect_landing_zones()
	check.call(pilot.global_position.distance_to(center) >= radius+8.9, "manual flight is kept above an unlicensed planet")
	world.inherit_landing(planet)
	pilot.global_position = center + Vector3.UP*(radius + 9.0)
	# Cut past the center but leave a far wall that a naive radial ray could hit.
	for i in range(7):
		world.mine(planet, center + Vector3.UP*(radius+1.0-i*3.6), 3.5)
	var shaft_hit: Vector3 = world.surface_point(planet,Vector3.UP) - center
	var landed: bool = pilot.land_at(planet)
	check.call(shaft_hit.y < 0.0 and landed and pilot.global_position.y > center.y + radius*0.55,
		"assisted landing diverts from a through-center shaft to an intact nearby ledge")
	pilot.launch_shuttle()
	var in_orbit: Transform3D = pilot.global_transform
	world.mine(planet, center, radius*2.2)
	check.call(not pilot.land_at(planet) and pilot.mode == "shuttle" and pilot.global_transform == in_orbit,
		"an entirely mined-out planet leaves the shuttle in flight when landing is requested")
	world.restore(before)

static func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
