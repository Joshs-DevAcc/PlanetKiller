extends SceneTree
## Comparable art captures for the visual lab. Needs a display renderer and never
## touches player saves. Run with a fixed frame rate so swings land on the same frame:
##   godot --path . --resolution 1280x720 --fixed-fps 60 -s res://tests/visual_compare.gd -- <dir>
## The same script runs on the baseline and on every visual candidate.
const SEED := 15731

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
	game.world.regenerate(SEED)
	await settle(30)
	await shot(dest.path_join("01-title.png"))
	game._command("play","")
	await settle(10)
	await shot(dest.path_join("02-station.png"))
	game._command("close","")
	await settle(24)
	await shot(dest.path_join("03-station-deck.png"))
	game._command("home","")
	game._desk("research")
	await settle(6)
	game.ui.tree_map.fit_map()
	await shot(dest.path_join("04-research.png"))
	game._command("tab","craft")
	await settle(6)
	await shot(dest.path_join("05-workshop.png"))
	game._command("close","")
	# Terrain colliders finish on worker threads. On a slow machine the first
	# landing search can run before they exist, so retry a few times.
	for attempt in 6:
		game._command("deploy","0")
		await settle(30)
		if game.ui.screen == "play" and not game.pilot.at_station():
			break
		game._command("home","")
		await settle(60)
	# Vesper mining: two real strikes with the survey pick, captured as the third lands.
	for i in 2:
		game.strike_left = 0.0
		game._primary()
		await settle(26)
	game.strike_left = 0.0
	game._primary()
	await settle(3)
	await shot(dest.path_join("06-vesper-mining.png"), 0)
	await settle(30)
	# A powered tool in use: the plasma excavator, fully charged, mid-cut.
	var career: Dictionary = game.economy.serialize()
	career.level = 9
	career.credits = 4000
	var owned: Dictionary = career.equipment
	for id in ["alloy_pick", "auger_drill", "bore_drill", "prism_drill", "industrial_drill", "laser_drill", "plasma_drill", "resonance_drill"]:
		owned[id] = true
	career.equipment = owned
	career.selected_tool = "plasma_drill"
	career.tool_energy = 400.0
	game.economy.restore(career)
	game.pilot.set_stats(game.economy)
	await settle(20)
	game.strike_left = 0.0
	game._primary()
	await settle(3)
	await shot(dest.path_join("07-powered-tool.png"), 0)
	await settle(30)
	# Every tool tier at rest, cropped to the hand and laid out in a 3 x 3 sheet.
	var sheet := Image.create(3*520, 3*330, false, Image.FORMAT_RGBA8)
	var order := ["pick", "alloy_pick", "auger_drill", "bore_drill", "prism_drill", "industrial_drill", "laser_drill", "plasma_drill", "resonance_drill"]
	game.ui.hide()
	for i in order.size():
		game.economy.equip(order[i])
		game.pilot.set_stats(game.economy)
		await settle(24)
		for f in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		var w := frame.get_width()
		var h := frame.get_height()
		var crop := Rect2i(int(w*0.45), int(h*0.42), int(w*0.55), int(h*0.58))
		var piece := frame.get_region(crop)
		piece.resize(520, 330, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i((i%3)*520, (i/3)*330))
	game.ui.show()
	var saved := sheet.save_png(dest.path_join("08-tool-tiers.png"))
	print("Capture ", dest.path_join("08-tool-tiers.png"), " / ", error_string(saved))
	# The nine worlds from low orbit, half lit, without the interface.
	var worlds := Image.create(3*520, 3*330, false, Image.FORMAT_RGBA8)
	game.ui.hide()
	game.pilot.set_active(false)
	game.orbit.make_current()
	game.orbit.fov = 50.0
	var sun_dir := Vector3(-0.66, 0.65, 0.36).normalized()
	for i in game.world.body_count():
		var center: Vector3 = game.world.center_of(i)
		var radius: float = game.world.radius_of(i)
		var eye := (sun_dir.rotated(Vector3.UP, 1.1) + Vector3(0, 0.15, 0)).normalized()
		game.orbit.global_position = center + eye*radius*2.35
		game.orbit.look_at(center, Vector3.UP)
		await settle(4)
		for f in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var view := root.get_texture().get_image()
		view.convert(Image.FORMAT_RGBA8)
		var vw := view.get_width()
		var vh := view.get_height()
		var part := view.get_region(Rect2i(int(vw*0.18), int(vh*0.1), int(vw*0.64), int(vh*0.8)))
		part.resize(520, 330, Image.INTERPOLATE_BILINEAR)
		worlds.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i((i%3)*520, (i/3)*330))
	var kept := worlds.save_png(dest.path_join("10-worlds.png"))
	print("Capture ", dest.path_join("10-worlds.png"), " / ", error_string(kept))
	game.ui.show()
	game._title()
	# A temporary shelf of two expeditions; player saves are never opened.
	var shelf := "user://visual-lab-%d" % Time.get_ticks_usec()
	game.library.root = shelf.path_join("slots")
	game.library.legacy = shelf.path_join("none.save")
	var trip: String = game.library.create("Vesper survey", game.snapshot())
	game.library.save(trip, game.snapshot(), 5400.0)
	game.library.save(trip, game.snapshot(), 5100.0, true, "Before the north cut")
	game.library.create("Rime icefield", game.snapshot())
	game._command("library","")
	game._command("library_select", trip)
	await settle(8)
	await shot(dest.path_join("09-library.png"))
	_remove(shelf)
	quit()

func _remove(dir: String) -> void:
	if not dir.begins_with("user://visual-lab-") or ".." in dir:
		return
	var folder := DirAccess.open(dir)
	if folder:
		for child in folder.get_directories():
			_remove(dir.path_join(child))
		for file in folder.get_files():
			folder.remove(file)
	DirAccess.remove_absolute(dir)

func settle(frames: int) -> void:
	for i in frames:
		await physics_frame

func shot(path: String, wait := 4) -> void:
	for i in wait:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
	if result != OK:
		quit(1)
