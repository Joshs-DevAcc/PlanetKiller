extends SceneTree
## Captures the skill tree screens. Requires a display renderer.
## xvfb-run godot --rendering-driver opengl3 --rendering-method gl_compatibility --path . -s res://tests/research_screenshots.gd -- <dir> [width] [height]
func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var dest := args[0]
	if args.size() >= 3:
		root.size = Vector2i(int(args[1]), int(args[2]))
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	game._command("play","")
	game._command("close","")
	for i in 12:
		await physics_frame
	var career: Dictionary = game.economy.serialize()
	career.level = 6
	career.credits = 1900
	game.economy.restore(career)
	for id in ["edge", "pannier", "field_notes", "handle"]:
		game.economy.perform("research", id)
	game.economy.cargo["iron"] = 12
	game.economy.cargo["basalt"] = 20
	game._desk("research")
	await shot(dest.path_join("research-tree.png"))
	if game.ui.has_method("show_ready"):
		game.ui.show_ready()
		await shot(dest.path_join("research-ready.png"))
	if game.ui.has_method("search_skills"):
		game.ui.search_skills("cargo")
		await shot(dest.path_join("research-search.png"))
	game._desk("market")
	await shot(dest.path_join("market.png"))
	quit()

func shot(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
