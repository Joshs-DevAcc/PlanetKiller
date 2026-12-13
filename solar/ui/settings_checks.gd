extends RefCounted
## Settings file, pause overlay, and the controls that reach the pilot.
const Settings = preload("res://solar/ui/settings.gd")

static func _esc(game: Node) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_ESCAPE
	game._input(event)

static func run(tree: SceneTree, check: Callable) -> bool:
	await tree.process_frame
	var path := "user://settings-checks.cfg"
	DirAccess.remove_absolute(path)
	var fresh: Dictionary = Settings.read(path)
	var same := fresh.size() == Settings.DEFAULTS.size()
	for key: String in Settings.DEFAULTS:
		same = same and fresh.get(key) == Settings.DEFAULTS[key]
	check.call(same, "settings read from a missing file are the defaults")
	check.call(Settings.write({"fov": 200}, path) and float(Settings.read(path)["fov"]) == 100.0, "an out-of-range field of view is clamped on read")
	var wide := Settings.DEFAULTS.duplicate()
	wide["mouse_sensitivity"] = 9.0
	wide["render_scale"] = 0.1
	wide["shadows"] = 7
	wide["music"] = -1.0
	wide["quality"] = Settings.CUSTOM
	Settings.write(wide, path)
	var back: Dictionary = Settings.read(path)
	check.call(is_equal_approx(float(back["mouse_sensitivity"]), 3.0) and is_equal_approx(float(back["render_scale"]), 0.5) and int(back["shadows"]) == 2 and float(back["music"]) == 0.0, "sensitivity, render scale, shadows and music are clamped on read")
	var flipped := Settings.DEFAULTS.duplicate()
	flipped["invert_y"] = true
	Settings.write(flipped, path)
	check.call(bool(Settings.read(path)["invert_y"]), "settings round-trip through the file")
	var raw := ConfigFile.new()
	raw.set_value("settings", "fov", [1, 2])
	raw.save(path)
	check.call(is_equal_approx(float(Settings.read(path)["fov"]), 76.0), "a field of view that is not a number reads back as the default")
	DirAccess.remove_absolute(path)

	var Scene = load("res://solar/frontier.tscn")
	var Frontier = load("res://solar/frontier.gd")
	var old_saves: bool = Frontier.use_saves
	var old_path: String = Frontier.settings_path
	Frontier.use_saves = false
	Frontier.settings_path = path
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960, 540)
	tree.root.add_child(viewport)
	var game = Scene.instantiate()
	viewport.add_child(game)
	var legacy := tree.root.get_node_or_null("Game")
	if legacy != null and legacy.has_method("solar_owns_window"):
		check.call(legacy.solar_owns_window(game) and not legacy.solar_owns_window(null), "the legacy settings leave the window mode alone while Solar Frontier runs")
	var pilot = game.pilot
	game._command("play", "")
	game._command("close", "")
	for i in 3:
		await tree.physics_frame
	check.call(game.ui.screen == "play" and pilot.active, "settings checks start in field play")
	_esc(game)
	check.call(game.ui.screen == "pause" and not pilot.active and game.started, "Escape in play opens the pause overlay and frees the pilot")
	var orbit_before: float = game.world.orbit_seconds
	var clock_before: float = game.play_seconds
	game.economy.tool_energy = 15.0
	game._physics_process(1.0)
	game._process(1.0)
	check.call(game.world.orbit_seconds == orbit_before and game.play_seconds == clock_before
			and game.economy.tool_energy == 15.0 and not game.extractors.is_physics_processing(),
			"pause freezes orbital motion, tool recharge and automatic mining together")
	var labels := PackedStringArray()
	for button in game.ui.find_children("*", "Button", true, false):
		labels.append(button.text)
	check.call("Resume" in labels and "Settings" in labels and "Main menu" in labels, "the pause page offers resume, settings and the main menu")
	_esc(game)
	check.call(game.ui.screen == "play" and pilot.active, "Escape on the pause page resumes play")
	game._physics_process(0.1)
	game._process(0.1)
	check.call(game.world.orbit_seconds > orbit_before and game.economy.tool_energy > 15.0
			and game.extractors.is_physics_processing(), "resuming play restarts the orbital and production clocks")
	_esc(game)
	game._command("resume", "")
	check.call(game.ui.screen == "play" and pilot.active, "the resume command returns to play")
	_esc(game)
	game._command("settings", "")
	check.call(game.ui.screen == "settings", "pause opens the settings page")
	for tab in ["video", "audio", "controls"]:
		game._command("settings_tab", tab)
		check.call(game.ui.screen == "settings" and game.ui.settings_tab == tab, "the %s settings tab opens" % tab)
	game._command("setting", "mouse_sensitivity=2")
	check.call(is_equal_approx(pilot.look_speed, 0.00225 * 2.0), "the sensitivity setting scales the pilot's look speed")
	game._command("setting", "fov=90")
	check.call(is_equal_approx(pilot.base_fov, 90.0), "the field of view setting reaches the pilot")
	game._command("setting", "invert_y=true")
	check.call(pilot.invert_y, "the invert setting reaches the pilot")
	game._command("setting", "glow=false")
	game._command("setting", "ambient_occlusion=false")
	check.call(not game.world.environment.glow_enabled and not game.world.environment.ssao_enabled, "glow and ambient occlusion settings change the environment")
	game._command("setting", "shadows=0")
	check.call(not game.world.sun.shadow_enabled, "shadows can be turned off")
	game._command("setting", "render_scale=0.75")
	check.call(is_equal_approx(game.get_viewport().scaling_3d_scale, 0.75), "render scale reaches the viewport")
	game._command("setting", "music=0.3")
	check.call(is_equal_approx(float(Settings.read(path)["music"]), 0.3) and is_equal_approx(float(game.settings["music"]), 0.3), "a changed setting is saved to the settings file")
	game._command("close", "")
	check.call(game.ui.screen == "pause", "Back from settings returns to the pause page")
	game._command("settings", "")
	_esc(game)
	check.call(game.ui.screen == "pause", "Escape on settings returns to the pause page")
	game._command("title", "")
	check.call(game.ui.screen == "title" and not game.started and not pilot.active, "Main menu from pause reaches the title")
	game._command("settings", "")
	check.call(game.ui.screen == "settings", "the title screen opens settings")
	game._command("close", "")
	check.call(game.ui.screen == "title", "Back from settings returns to the title")
	game._command("settings", "")
	game._command("help", "")
	game._command("close", "")
	check.call(game.ui.screen == "settings" and not game.started and not pilot.active, "the handbook opened from settings returns to settings, not into play")
	game._command("help", "")
	game._command("settings", "")
	game._command("close", "")
	game._command("close", "")
	game._command("close", "")
	check.call(game.ui.screen == "title" and not game.started, "settings and handbook opened from each other unwind back to the title")
	game.queue_free()
	viewport.queue_free()
	Frontier.use_saves = old_saves
	Frontier.settings_path = old_path
	DirAccess.remove_absolute(path)
	return true
