extends RefCounted
## Exercise the physical inputs that distinguish a jump, powered flight, and rover travel.

static func run(tree: SceneTree, pilot, economy, check: Callable) -> void:
	var start: Dictionary = pilot.serialize()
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
	pilot.restore(start)
	pilot.set_stats(economy)
	for frame in 3:
		await tree.physics_frame

static func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
