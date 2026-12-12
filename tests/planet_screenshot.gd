extends SceneTree
## Capture the planet HUD and the same excavations in the orbit and section views.
## godot --path . -s res://tests/planet_screenshot.gd -- <output_directory>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "user://"
	DirAccess.make_dir_recursive_absolute(out)
	load("res://scripts/main.gd").use_saves = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	while main.survey_map == null:
		await process_frame
	main.spawner.enabled = false
	var world: VoxelWorld = main.world
	var game := root.get_node("Game")
	var original: bool = game.settings["compact_survey"]
	main.survey_map.set_compact_enabled(true, false)

	# A worked bench facing the orbit camera, joined to a deep, central sample bore.
	var center := world.planet_center()
	var outward := Vector3(0.53, 0.56, 0.64).normalized()
	var across := Vector3.UP.cross(outward).normalized()
	for step in 8:
		var advance := center + outward * (WorldConfig.PLANET_RADIUS + 0.8 - step * 1.1)
		world.dig(advance + across * sin(step * 0.65), 2.6 if step < 4 else 1.65)
	var trench_z := roundi(center.z / world.voxel_size)
	var trench := center + Vector3(6, 0, 0)
	for step in 13:
		var point := trench + Vector3(step * 0.34, WorldConfig.PLANET_RADIUS + 1 - step * 1.15, 0)
		world.dig(point, 2.05)
	while world.is_busy():
		await process_frame

	# Face the nearby north-pole trench from its unbroken rim.
	var player = main.player
	var footing := Vector3(center.x + 5.4, 0, center.z + 8.2)
	footing.y = world.surface_height(footing.x, footing.z)
	player.global_position = footing + world.up_at(footing) * 0.90
	var aim := trench + Vector3(0.9, WorldConfig.PLANET_RADIUS - 1.5, 0)
	player.look_at(Vector3(aim.x, player.global_position.y, aim.z), Vector3.UP)
	player.camera.rotation.x = -0.29
	await _frames(36)
	# Remove the startup toast before shooting, regardless of renderer frame rate.
	main.hud._toast_time = 0
	await _frames(3)
	if not await _save(out.path_join("planet-hud.png")):
		quit(1)
		return
	main.survey_map.open()
	main.survey_map._globe.orbit(Vector2(-16, 15))
	await _frames(12)
	if not await _save(out.path_join("planet-orbit.png")):
		quit(1)
		return
	main.survey_map.set_view_mode(main.survey_map.Mode.CUTAWAY)
	main.survey_map._slider.value = trench_z
	await _frames(12)
	if not await _save(out.path_join("planet-survey.png")):
		quit(1)
		return
	main.survey_map.close()
	main.survey_map.set_compact_enabled(original, false)
	quit()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _save(path: String) -> bool:
	await RenderingServer.frame_post_draw
	var capture := root.get_texture().get_image()
	if capture == null or capture.is_empty():
		push_error("A display renderer is required to capture the planet.")
		return false
	var error := capture.save_png(path)
	print("Survey capture ", path, " (", error, ")")
	return error == OK
