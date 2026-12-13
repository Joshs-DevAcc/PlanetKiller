extends SceneTree
## Requires a display renderer. Pass the screenshot directory after -- .
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var dest := args[0]
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	# Fixed screenshot seed keeps art comparisons reproducible across machines.
	game.world.regenerate(15731)
	await shot(dest.path_join("solar-title.png"))
	game._command("play","")
	await shot(dest.path_join("station-home.png"))
	game._command("close","")
	for i in 24:
		await physics_frame
	await shot(dest.path_join("station-deck.png"))
	game._command("home","")
	game._open_chart()
	await shot(dest.path_join("solar-system.png"))
	game._command("close","")
	game._command("deploy","0")
	for i in 24:
		await physics_frame
	await shot(dest.path_join("solar-surface.png"))
	# Stage a later pilot, then use the normal purchase, equip, and flight paths.
	var career: Dictionary = game.economy.serialize()
	career.level = 5
	career.credits = 2800
	game.economy.restore(career)
	game.economy.perform("market","buy_hovercraft")
	game.economy.perform("research","hover_skirt")
	game.economy.perform("research","hover_splitter")
	game.pilot.set_stats(game.economy)
	game.pilot.engage_hovercraft()
	for i in 60:
		await physics_frame
	await shot(dest.path_join("surface-hovercraft.png"))
	game._desk("research")
	game.ui._choose_group("Hovercraft")
	game.ui.tree_map.show_all(true)
	game.ui.tree_map.see_skill("hover_gimbal")
	game.ui.tree_map.fit_map()
	await shot(dest.path_join("solar-research.png"))
	game._command("close","")
	game.pilot.engage_hovercraft()
	game.world.mine(0,game.world.center_of(0),game.world.radius_of(0)*0.85)
	game.world.mine(1,game.world.center_of(1),game.world.radius_of(1)*0.85)
	var fixture: Dictionary = game.snapshot()
	await field_site(game, dest.path_join("solar-outpost.png"))
	game._load_state(fixture)
	game._play()
	for i in 3:
		await physics_frame
	game.pilot.launch_shuttle()
	game._open_chart()
	game._command("select","2")
	await shot(dest.path_join("solar-survey.png"))
	game._command("transfer","2")
	while game.pilot.transfer_active():
		await physics_frame
	await shot(dest.path_join("solar-flight.png"))
	quit()

func field_site(game, path: String) -> void:
	var pilot = game.pilot
	var center: Vector3 = game.world.center_of(1)
	var atlas = game.world
	var up := Vector3.UP
	var best := INF
	for i in range(1,90):
		var y := 1.0 - 2.0 * i / 90.0
		var angle := i * 2.39996
		var dir := Vector3(cos(angle)*sqrt(1-y*y), y, sin(angle)*sqrt(1-y*y))
		if dir.dot(Vector3(-0.66,0.65,0.36)) < 0.5:
			continue
		var east := dir.cross(Vector3.UP).normalized()
		var north := dir.cross(east)
		var site: Vector3 = atlas.surface_point(1,dir)
		var uneven := 0.0
		for step in [east,-east,north,-north]:
			var sample: Vector3 = atlas.surface_point(1,site-center + step * 3.5)
			uneven += absf(sample.distance_to(center) - site.distance_to(center))
		if uneven < best:
			best = uneven
			up = dir
	var right := up.cross(Vector3.UP).normalized()
	var forward := up.cross(right)
	var pad: Vector3 = atlas.surface_point(1,up)
	var anchor: Vector3 = atlas.surface_point(1,pad-center+right*4.6)
	game.economy.collect({"stone":16,"iron":8,"copper":6},0)
	game.economy.collect({"quartz":8},0)
	game.economy.perform("craft","extractor")
	game.extractors.deploy(anchor,1)
	var deck_frame := Basis.looking_at(forward.slide(up).normalized(),up)
	var floor_piece = game.outposts.place({"kind":"floor","pose":Transform3D(deck_frame,pad),"body":1})
	game.outposts.place({"kind":"window","pose":floor_piece.global_transform.translated_local(Vector3(0,0,-1.4)),"body":1})
	game.outposts.place({"kind":"door","pose":Transform3D(deck_frame.rotated(up,PI/2),floor_piece.to_global(Vector3(-1.4,0,0))),"body":1})
	# Survey the constructed site from above both slopes so every fixture is visible.
	pilot.set_active(false)
	game.ui.hide()
	game.orbit.global_position = (anchor+pad)*0.5 - forward*6.8 + up*3.3 + right*1.6
	game.orbit.look_at((anchor+pad)*0.5 + up*0.6,up)
	game.orbit.fov = 62
	game.orbit.make_current()
	for i in 6:
		await physics_frame
	await shot(path)
	game.ui.show()

func shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
	if result != OK:
		quit(1)
