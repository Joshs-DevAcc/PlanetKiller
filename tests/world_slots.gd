extends SceneTree
## Run this script twice, once normally and once with -- restart.
## Both processes use the same dedicated test folder under user://.
const TEST_ROOT := "user://tests/world_slots/"
const ROUND := TEST_ROOT + "round_planet/"
const EXPECT := TEST_ROOT + "test_expectations.cfg"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var loader = load("res://scripts/main.gd")
	var saves = load("res://scripts/save_game.gd")
	loader.save_root = TEST_ROOT
	loader.use_saves = true
	var restart := "restart" in OS.get_cmdline_user_args()
	if not restart:
		_make_original_fixture(saves)
	var err := change_scene_to_file("res://scenes/main.tscn")
	if err != OK:
		quit(1)
		return
	var main: Node = await _wait_for_world()
	var game := root.get_node("Game")
	if restart:
		await _after_restart(main, game, saves)
	else:
		await _first_visit(main, game, saves)
	print("World slots ", "restart" if restart else "first visit", ": ", failures, " failures")
	quit(1 if failures else 0)


func _first_visit(main: Node, game: Node, saves) -> void:
	_check(main.world.legacy_quarry and game.money == 421 and absf(game.health - 45.0) < 2.0,
			"an untagged save opens as the original quarry with its own health and money")
	main.pause_menu.open()
	var button := main.pause_menu.find_child("SwitchWorld", true, false) as Button
	_check(button.visible and button.text == "Visit round planet", "the quarry pause menu offers the visit")
	# A directory at the staged file path makes FileAccess.open fail on all platforms.
	var obstacle := TEST_ROOT + "save.json.new"
	DirAccess.make_dir_absolute(obstacle)
	button.pressed.emit()
	_check(current_scene == main and paused and saves.active_directory(TEST_ROOT) == TEST_ROOT,
			"an unsuccessful save keeps the quarry selected and open")
	DirAccess.remove_absolute(obstacle)
	game.money = 501
	var cut: Dictionary = main.world.dig(Vector3(45.0, 78.0, 40.0), 0.9)
	_check(cut.has(Blocks.STONE), "a quarry edit queues remeshing immediately before the switch")
	var previous := main.get_instance_id()
	button.pressed.emit()
	main = await _wait_for_world(previous)
	_check(not main.world.legacy_quarry and game.money == 0 and game.storage.is_empty()
			and game.tool_level == 0 and not game.ui_open and not game.driving,
			"a first visit starts an independent new game")
	_check(saves.load_state(TEST_ROOT)["game"]["money"] == 501, "the quarry was saved before leaving")
	game.money = 765
	game.health = 63.0
	game.storage[Blocks.AMETHYST] = 9
	game.goal_index = Goals.LIST.size()
	var before_cut: float = main.world.survey_remaining_m3
	var center: Vector3 = main.world.planet_center()
	for depth in range(3, 16):
		main.world.dig(center + Vector3.RIGHT * (WorldConfig.PLANET_RADIUS - depth), 1.1)
		if main.world.survey_remaining_m3 < before_cut:
			break
	_check(main.world.survey_remaining_m3 < before_cut, "the round planet has a real excavation to restore")
	main.pause_menu.open()
	main.pause_menu.save_requested.emit(false)
	var expect := ConfigFile.new()
	expect.set_value("qa", "round_seed", main.seed_value)
	# Godot 4.3 rounds large floats to six significant digits in ConfigFile.
	# Store the exact number of occupied samples as an integer.
	expect.set_value("qa", "round_samples", roundi(main.world.survey_remaining_m3 / pow(main.world.voxel_size, 3)))
	expect.set_value("qa", "round_density_hash", hash(main.world.density))
	expect.set_value("qa", "quarry_terrain", FileAccess.get_sha256(TEST_ROOT + "world.bin"))
	_check(expect.save(EXPECT) == OK and saves.load_state(ROUND)["game"]["money"] == 765,
			"saving the round planet writes its own slot")


func _after_restart(main: Node, game: Node, saves) -> void:
	var expect := ConfigFile.new()
	if expect.load(EXPECT) != OK:
		_check(false, "run the first visit before the restart check")
		return
	_check(saves.active_directory(TEST_ROOT) == ROUND and not main.world.legacy_quarry
			and game.money == 765 and absf(game.health - 63.0) < 2.0 and game.storage.get(Blocks.AMETHYST, 0) == 9,
			"a separate process resumes the selected round planet with its own health and inventory")
	_check(main.seed_value == expect.get_value("qa", "round_seed"), "the round seed survives restart")
	var samples := roundi(main.world.survey_remaining_m3 / pow(main.world.voxel_size, 3))
	_check(samples == expect.get_value("qa", "round_samples") and hash(main.world.density) == expect.get_value("qa", "round_density_hash"),
			"the round planet's exact dug terrain and remaining sample count survive restart")
	_check(FileAccess.get_sha256(TEST_ROOT + "world.bin") == expect.get_value("qa", "quarry_terrain"),
			"loading the round planet leaves the quarry terrain byte-for-byte intact")
	main = await _travel(main, "Return to original quarry")
	_check(main.world.legacy_quarry and game.money == 501 and absf(game.health - 45.0) < 2.0
			and game.storage.get(Blocks.LOG, 0) == 7 and not game.storage.has(Blocks.AMETHYST),
			"returning restores only the original quarry's progress")
	main = await _travel(main, "Visit round planet")
	_check(game.money == 765 and game.storage.get(Blocks.AMETHYST, 0) == 9, "another visit resumes the round slot")
	var previous := main.get_instance_id()
	main.start_over()
	main = await _wait_for_world(previous)
	_check(not main.world.legacy_quarry and game.money == 0 and game.storage.is_empty()
			and saves.active_directory(TEST_ROOT) == ROUND and saves.load_state(TEST_ROOT)["game"]["money"] == 501,
			"starting over on the round planet keeps the original quarry saved")


func _travel(main: Node, caption: String) -> Node:
	main.pause_menu.open()
	var button := main.pause_menu.find_child("SwitchWorld", true, false) as Button
	_check(button.visible and button.text == caption, "the pause action reads " + caption)
	var previous := main.get_instance_id()
	button.pressed.emit()
	return await _wait_for_world(previous)


func _wait_for_world(previous := 0) -> Node:
	for frame in 300:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != previous and current_scene.get("pause_menu") != null:
			return current_scene
	_check(false, "the requested world finished loading")
	quit(1)
	return null


func _make_original_fixture(saves) -> void:
	DirAccess.make_dir_recursive_absolute(TEST_ROOT)
	# Only the reserved test slot is cleared. Never use the game's root directory.
	for dir: String in [TEST_ROOT, ROUND]:
		if DirAccess.dir_exists_absolute(dir + "save.json.new"):
			DirAccess.remove_absolute(dir + "save.json.new")
		saves.delete(dir)
	for file in ["world_slot.cfg", "world_slot.cfg.new", "test_expectations.cfg"]:
		if FileAccess.file_exists(TEST_ROOT + file):
			DirAccess.remove_absolute(TEST_ROOT + file)
	var state := {"version": 1, "seed": 1337, "pieces": [], "game": {
		"money": 421, "health": 45, "storage": {str(Blocks.LOG): 7}, "tool_level": 1, "goal_index": Goals.LIST.size()}}
	var f := FileAccess.open(TEST_ROOT + "save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(state))
	f.close()
	var grid := Vector3i((WorldConfig.LEGACY_WORLD_SIZE / WorldConfig.VOXEL_SIZE).round())
	var density := PackedByteArray()
	density.resize(grid.x * grid.y * grid.z)
	var ids := PackedByteArray()
	ids.resize(density.size())
	var surface := roundi(WorldConfig.LEGACY_SURFACE_Y / WorldConfig.VOXEL_SIZE)
	for z in range(grid.z / 2 - 12, grid.z / 2 + 13):
		for y in range(surface - 3, surface + 1):
			for x in range(grid.x / 2 - 12, grid.x / 2 + 13):
				var index := x + grid.x * (y + grid.y * z)
				density[index] = 255
				ids[index] = Blocks.BASE_FLOOR
	var loose := Vector3i(Vector3(45.0, 78.0, 40.0) / WorldConfig.VOXEL_SIZE)
	var loose_index := loose.x + grid.x * (loose.y + grid.y * loose.z)
	density[loose_index] = 255
	ids[loose_index] = Blocks.STONE
	f = FileAccess.open(TEST_ROOT + "world.bin", FileAccess.WRITE)
	f.store_32(1)
	for data: PackedByteArray in [density, ids]:
		var packed := data.compress(FileAccess.COMPRESSION_ZSTD)
		f.store_32(data.size())
		f.store_32(packed.size())
		f.store_buffer(packed)
	f.close()


func _check(passed: bool, label: String) -> void:
	print("  ", "ok" if passed else "FAIL", "  ", label)
	if not passed:
		failures += 1
