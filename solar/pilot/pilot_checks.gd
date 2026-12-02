extends RefCounted
## Exercise the physical inputs that distinguish a jump, powered flight, and rover travel.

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
	check.call(not pilot.engage_rover(), "a starter pilot cannot deploy an unbuilt rover")
	pilot.set_gear(economy.tool_id(), 0.0, 0.0, true)
	check.call(pilot.engage_rover(), "a pilot with a rover can deploy it")
	var parked: Vector3 = pilot.global_position
	_key(KEY_W, true)
	for frame in 64:
		await tree.physics_frame
	_key(KEY_W, false)
	check.call(pilot.global_position.distance_to(parked) > 2.0 and pilot.is_on_floor(), "the rover drives over the curved surface under its own traction")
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
