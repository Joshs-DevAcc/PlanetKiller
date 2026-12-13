extends SceneTree
## Requires a display renderer. Pass the screenshot directory after --.
## Captures the screens solar_screenshots.gd does not: pause, settings, a cave
## with creatures and a damaged suit, a mid-swing pick, the workshop, the
## market and the expedition summary. Optional second argument: WxH window size.
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var dest := args[0]
	if args.size() > 1:
		var parts := args[1].split("x")
		root.size = Vector2i(parts[0].to_int(), parts[1].to_int())
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	await shot(dest.path_join("title.png"))
	game._command("settings","")
	await shot(dest.path_join("settings.png"))
	game._command("settings_tab","video")
	await shot(dest.path_join("settings-video.png"))
	game._command("close","")
	game._command("play","")
	game._command("close","")
	game._command("deploy","0")
	for i in 24:
		await physics_frame
	await shot(dest.path_join("surface.png"))
	# Mid-swing: the contact lands about 0.13 s after the strike starts.
	game.pilot.begin_swing()
	for i in 7:
		await process_frame
	await RenderingServer.frame_post_draw
	_save(dest.path_join("swing.png"))
	for i in 30:
		await physics_frame
	game._pause()
	await shot(dest.path_join("pause.png"))
	game._play()
	game._desk("craft")
	await shot(dest.path_join("workshop.png"))
	game._desk("market")
	await shot(dest.path_join("market.png"))
	game._command("close","")
	game._play()
	# A pocket cave a few metres down, with creatures ahead and a hurt suit.
	var pilot = game.pilot
	var center: Vector3 = game.world.center_of(pilot.body_id)
	var up: Vector3 = (pilot.global_position - center).normalized()
	var pocket: Vector3 = pilot.global_position - up*9.0
	game.world.mine(pilot.body_id, pocket, 5.0)
	for i in 4:
		await physics_frame
	pilot.global_position = pocket - up*3.2
	for i in 20:
		await physics_frame
	var ahead: Vector3 = -pilot.camera.global_basis.z
	var side: Vector3 = pilot.camera.global_basis.x
	game.fauna.force_depth = 6.0
	game.fauna.spawn("mite", pilot.camera.global_position + ahead*3.2 - up*1.0 + side*0.8)
	game.fauna.spawn("lurker", pilot.camera.global_position + ahead*4.0 - side*1.2)
	game.suit.integrity = game.suit.max_integrity(game.economy)*0.22
	for i in 12:
		await physics_frame
	game._update_instruments()
	await shot(dest.path_join("cave.png"))
	game.fauna.clear_all()
	game.fauna.force_depth = -1.0
	game.ui.expedition_complete({"name":"Expedition 3","play_seconds":15320.0,"worlds":9,"world_total":9,"terrain_removed":61.4,"credits_earned":284310,"research":42,"creatures":57,"level":23})
	await shot(dest.path_join("complete.png"))
	quit()

func shot(path: String) -> void:
	# Long enough for page fades and the title's slide-in to settle.
	for i in 16:
		await process_frame
	await RenderingServer.frame_post_draw
	_save(path)

func _save(path: String) -> void:
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
