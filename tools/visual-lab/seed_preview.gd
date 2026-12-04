extends SceneTree
## Called by the comparison launcher with --path pointing at the chosen candidate.
## All game dependencies resolve inside that candidate, including its save format.
const SEED := 15731
const TITLE := "Field survey 15731"
const CHECKPOINT := "Starting loadout · orbital station"
const CATALOG = preload("res://solar/economy/catalog.gd")
const PLANS = preload("res://solar/industry/blueprints.gd")
const LIBRARY = preload("res://solar/saves/expeditions.gd")
const LIBRARY_DIR := "user://expeditions"
const STAGING_DIR := "user://visual-preview-initializing"

func _initialize() -> void:
	prepare.call_deferred()

func _path_key(path: String) -> String:
	return path.replace("\\","/").simplify_path().trim_suffix("/").to_lower()

func _isolated() -> bool:
	var profile := OS.get_environment("PLANET_KILLER_VISUAL_PROFILE")
	if OS.get_environment("PLANET_KILLER_VISUAL_LAB") != "1" or DisplayServer.get_name() != "headless" or not profile.is_absolute_path():
		return false
	var expected := _path_key(profile)
	return expected == _path_key(OS.get_environment("APPDATA")) and _path_key(OS.get_user_data_dir()).begins_with(expected + "/")

func _empty_library() -> bool:
	var base := DirAccess.open("user://")
	if not base: return false
	base.include_hidden = true
	for filename in base.get_files():
		if filename.begins_with("solar-frontier-") or filename.begins_with("solar-voyage-") or filename in ["save.json","world.bin","world_slot.cfg"]:
			return false
	if base.dir_exists("round_planet") or base.file_exists("expeditions"):
		return false
	if not base.dir_exists("expeditions"):
		return true
	var existing := DirAccess.open(LIBRARY_DIR)
	if not existing: return false
	existing.include_hidden = true
	return existing.get_files().is_empty() and existing.get_directories().is_empty()

func _loadout(game) -> Dictionary:
	game.world.regenerate(SEED)
	game.world.inherit_landing(6)
	game.pilot.dock_station()
	game.shift.show(false)
	var ledger: Dictionary = game.economy.serialize()
	ledger.level = 8
	ledger.credits = 1800
	ledger.cargo = {"stone":18,"iron":12,"copper":8,"quartz":4}
	ledger.equipment = {"hovercraft":true}
	for tool_id in CATALOG.TOOL_ORDER:
		if tool_id != "pick": ledger.equipment[tool_id] = true
	ledger.selected_tool = "pick"
	ledger.research = {"edge":true,"handle":true,"pannier":true,"baffles":true,"nozzles":true,"hover_skirt":true,"construction_frames":true}
	ledger.items = {"extractor":4,"dynamite":6}
	for kit in PLANS.KITS: ledger.items[kit] = 6
	game.economy.restore(ledger)
	game.pilot.set_stats(game.economy)
	return game.snapshot()

func _valid_sample(library, id: String, game) -> bool:
	var slots: Array = library.list_slots(false)
	var points: Array = library.points(id)
	if slots.size() != 1 or slots[0].id != id or slots[0].name != TITLE or library.most_recent() != id:
		return false
	if points.size() != 1 or points[0].get("label","") != CHECKPOINT:
		return false
	var loaded: Dictionary = library.read_state(id)
	var manual: Dictionary = library.read_state(id,points[0].id)
	if loaded.is_empty() or manual.is_empty() or loaded.data != manual.data: return false
	game._load_state(loaded.data)
	if game.world.expedition_seed != SEED or not game.world.can_land(6) or not game.pilot.at_station() or not game.shift.hidden:
		return false
	if game.economy.tool_id() != "pick" or not game.economy.has_vehicle("hovercraft") or int(game.economy.items.get("extractor",0)) < 1:
		return false
	for tool_id in CATALOG.TOOL_ORDER:
		if not game.economy.owns_tool(tool_id): return false
	return true

func prepare() -> void:
	if not _isolated() or not _empty_library():
		_fail("The visual sample requires a fresh, isolated visual-lab profile.")
		return
	# Keep incomplete fixture writes outside the real library. Creating this
	# directory also makes simultaneous first launches mutually exclusive.
	if DirAccess.make_dir_absolute(STAGING_DIR) != OK:
		_fail("Could not reserve the fresh sample directory.")
		return
	var controller = load("res://solar/frontier.gd")
	controller.use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	var data := _loadout(game)
	var library := LIBRARY.new()
	library.root = STAGING_DIR
	var id := library.create(TITLE,data)
	if id.is_empty() or not library.save(id,data,0.0,true,CHECKPOINT) or not library.select(id) or not _valid_sample(library,id,game):
		_fail("The sample expedition could not be written and verified.")
		return
	if not _empty_library():
		_fail("An expedition appeared while preparing the sample.")
		return
	if DirAccess.dir_exists_absolute(LIBRARY_DIR) and DirAccess.remove_absolute(LIBRARY_DIR) != OK:
		_fail("The sample library could not replace an empty directory.")
		return
	if DirAccess.rename_absolute(STAGING_DIR,LIBRARY_DIR) != OK:
		_fail("Could not publish the sample into the visual profile.")
		return
	library.root = LIBRARY_DIR
	if not _valid_sample(library,id,game):
		_fail("Could not reopen the sample after installation.")
		return
	print("VISUAL_SAMPLE_READY")
	quit(0)

func _fail(message: String) -> void:
	printerr(message)
	quit(2)
