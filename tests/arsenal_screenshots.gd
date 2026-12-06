extends SceneTree
## Captures the arc pistol in hand and the grapple line. Requires a display renderer:
##   xvfb-run godot --path . --rendering-driver opengl3 --rendering-method gl_compatibility -s res://tests/arsenal_screenshots.gd -- <dir>
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var dest: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	game._command("play","")
	game._command("close","")
	game._command("deploy","0")
	for i in 30:
		await physics_frame
	var eco = game.economy
	eco.collect({"stone": 8, "iron": 4, "copper": 2}, 0)
	eco.perform("craft", "grapple")
	game.pilot.set_stats(eco)
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_2
	game._input(key)
	game._update_instruments()
	for i in 20:
		await physics_frame
	await shot(dest.path_join("pistol-drawn.png"))
	game.pistol_left = 0.0
	game._fire_pistol()
	await shot(dest.path_join("pistol-firing.png"))
	key.physical_keycode = KEY_1
	game._input(key)
	var pilot = game.pilot
	pilot._pitch = 0.6
	for i in 3:
		await physics_frame
	var up: Vector3 = (pilot.global_position - game.world.center_of(pilot.body_id)).normalized()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 1, 4)
	shape.shape = box
	wall.add_child(shape)
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = box.size
	mesh.mesh = cube
	wall.add_child(mesh)
	game.world.bodies[pilot.body_id].add_child(wall)
	var spot: Vector3 = pilot.camera.global_position - pilot.camera.global_basis.z * 14.0
	wall.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), spot + up * 0.5)
	await physics_frame
	key.physical_keycode = KEY_G
	game._input(key)
	for i in 3:
		await process_frame
	game._update_instruments()
	await shot(dest.path_join("grapple-line.png"))
	for i in 18:
		await physics_frame
	game._update_instruments()
	await shot(dest.path_join("grapple-reeling.png"))
	quit(0)

func shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
