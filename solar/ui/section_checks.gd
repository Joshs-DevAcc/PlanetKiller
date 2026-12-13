extends RefCounted
## Exercise the player inputs in a disposable expedition, after other mining tests.

static func run(game, tree: SceneTree, check: Callable) -> void:
	game._play()
	game.survey_on = true
	game._update_instruments()
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_N
	game._input(key)
	check.call(not game.ui.section.visible, "N hides the live geological survey")
	game._input(key)
	check.call(game.ui.section.visible and game.ui.section.terrain == game.world.bodies[0], "N restores the slice of the current terrain")
	key.keycode = KEY_M
	game._input(key)
	game._command("section","")
	await tree.process_frame
	var section = game.ui.section
	var mouse := InputEventMouseButton.new()
	mouse.pressed = true
	mouse.button_index = MOUSE_BUTTON_WHEEL_UP
	mouse.position = section.global_position+section.size*.5
	var extent: float = section.extent
	game._input(mouse)
	check.call(section.extent < extent, "scrolling over the section changes its mapped scale")
	var cursor: Vector2 = section.size*.5
	for i in 24:
		cursor = section.size*.5+Vector2.from_angle(TAU*i/24.0)*section._radius()*.39
		if section.reading(cursor) != "Open space": break
	var deposit: Vector3 = section.section_point(cursor)
	var ore: String = game.world.bodies[0].mineral_at(deposit)
	check.call(section.reading(cursor).begins_with(section.Catalog.ORES[ore].name), "the assay uses the same mineral cell as the mining tool")
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.position = section.global_position+cursor
	game._input(mouse)
	check.call(game.ui.clear_site.visible and deposit.is_equal_approx(game.dig_sites.get(0,Vector3.INF)), "right-clicking the chart marks a planet-local position")
	game._command("clear_site","")
	check.call(not game.dig_sites.has(0) and not game.ui.clear_site.visible, "clearing the site leaves the chart open at the chosen zoom")
	game._input(mouse)
	game._command("close","")
	var saved: Dictionary = game.snapshot()
	var old: Dictionary = saved.duplicate()
	old.erase("dig_sites")
	game._load_state(old)
	check.call(game.dig_sites.is_empty(), "loading a pre-survey expedition clears another expedition's markers")
	game._load_state(saved)
	game._play()
	var target: Vector3 = game.world.center_of(0)+deposit
	check.call(game.ui.hud_fx.pin_target.is_equal_approx(target), "the field marker follows its saved mineral location on the moving world")
	game._open_chart()
	game._command("section","")
	var stamp: int = game.ui.section.terrain_stamp
	var prior: String = game.ui.section_progress.text
	# Simulate a bore cutting while the chart remains open.
	game.world.bodies[0].mine(deposit,2.5)
	game.refresh_left = 0.0
	game._process(0.0)
	check.call(game.ui.section.terrain_stamp > stamp and game.ui.section_progress.text != prior, "automation updates the visible section and its excavation percentage")
	check.call(not game.dig_sites.has(0) and not game.ui.clear_site.visible, "an excavated site retires while the chart is open")
	game._command("close","")
	check.call(not game.ui.hud_fx.pin_target.is_finite(), "the depleted site stays off the field HUD")
