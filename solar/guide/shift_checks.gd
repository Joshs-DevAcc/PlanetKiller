extends RefCounted
## The First Shift guide: fresh saves on two seeds, actions out of order,
## selling before claiming, quitting halfway, and saves from before the guide.
const FirstShift = preload("res://solar/guide/first_shift.gd")
const Progress = preload("res://solar/economy/progression.gd")

static func run(tree: SceneTree, check: Callable) -> bool:
	_ledger(check)
	var Frontier = load("res://solar/frontier.gd")
	var old_saves: bool = Frontier.use_saves
	Frontier.use_saves = false
	await _in_order(tree, check, 15731)
	await _out_of_order(tree, check, 482211)
	Frontier.use_saves = old_saves
	return true

## Pure rules, without a scene.
static func _ledger(check: Callable) -> void:
	var eco := Progress.new()
	var shift := FirstShift.new()
	check.call(shift.current(eco) == 0 and shift.guide(eco, "station", 0.0).buttons == ["Deploy to Vesper"], "a fresh pilot is pointed at Deploy to Vesper")
	shift.observe(eco, false, "foot", 0)
	eco.collect({"stone": 5}, 0)
	var line: String = shift.guide(eco, "surface", 0.0).text
	check.call(shift.current(eco) == 1 and "5\u00a0/\u00a08\u00a0ore" in line, "the mining step counts live ore (%s)" % line)
	check.call(line.split("\n").has("5\u00a0/\u00a08\u00a0ore"), "the ore counter sits on its own unbreakable line")
	eco.collect({"stone": 4, "iron": 1}, 0)
	shift.observe(eco, false, "foot", 0)
	check.call(shift.current(eco) == 2, "eight units of ore finish the mining step")
	eco.perform("contracts", "first_cut")
	shift.observe(eco, false, "foot", 0)
	var choice: Dictionary = shift.economic_choice(eco)
	check.call(shift.current(eco) == 3 and ("%d cr" % eco.credits) in choice.text and "Workshop" in choice.buttons and "Deck panels" in choice.text, "the economic choice quotes live credits and a recipe the cargo can pay for (%s)" % choice.text)
	var broke := Progress.new()
	broke.credits = 0
	broke.cargo = {"stone": 20}
	var advice: Dictionary = shift.economic_choice(broke)
	check.call("sell your ore" in advice.text and "sell_all" in advice.rows, "with no credits the guide suggests selling ore toward the upgrade (%s)" % advice.text)
	var veteran := FirstShift.new()
	veteran.adopt_existing_save()
	check.call(veteran.hidden and veteran.status == "active", "saves from before the guide keep it out of the way")
	var copy := FirstShift.new()
	var rover := Progress.new()
	rover.credits = 5000
	rover.level = 5
	rover.perform("market", "buy_hovercraft")
	var early: String = shift.next_goal(rover, 0.2)
	var later: String = shift.next_goal(rover, 0.62)
	check.call("20.0% cleared" in early and not ("excavate 50%" in later) and "Rime is open" in later, "after half of Vesper is dug the next goal points to Rime instead of more digging (%s)" % later)
	copy.restore(shift.serialize())
	check.call(copy.serialize() == shift.serialize() and copy.current(eco) == 3, "the guide state round-trips")
	copy.restore("garbage")
	check.call(copy.serialize() == shift.serialize(), "a damaged guide entry is ignored")

static func _start(tree: SceneTree, seed_value: int) -> Array:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(1280,720)
	tree.root.add_child(viewport)
	var game = load("res://solar/frontier.tscn").instantiate()
	viewport.add_child(game)
	game.world.regenerate(seed_value)
	game._remember_routes()
	return [viewport, game]

static func _mine_eight(tree: SceneTree, game) -> void:
	var pilot = game.pilot
	for attempt in 80:
		if game.economy.metric("mined") >= 8:
			return
		if game._target().is_empty():
			pilot.camera.rotation.x = maxf(pilot.camera.rotation.x - 0.15, -1.45)
			pilot.rotate_object_local(Vector3.UP, 0.4)
		game.strike_left = 0.0
		game._primary()
		await tree.physics_frame

static func _fly_home(tree: SceneTree, game) -> bool:
	var pilot = game.pilot
	if not pilot.launch_shuttle():
		return false
	game._update_shift()
	game._open_chart()
	game._command("station", "")
	for i in 900:
		await tree.physics_frame
		if pilot.at_station():
			break
	game._update_shift()
	return pilot.at_station()

static func _find(node: Node, caption: String) -> Button:
	if node is Button and node.text == caption:
		return node
	for child in node.get_children():
		var found := _find(child, caption)
		if found: return found
	return null

static func _in_order(tree: SceneTree, check: Callable, seed_value: int) -> void:
	var pair := _start(tree, seed_value)
	var game = pair[1]
	game._command("play", "")
	game._update_shift()
	var deploy := _find(game.ui, "Deploy to Vesper")
	var ring = deploy.get_theme_stylebox("normal") if deploy else null
	check.call(game.ui.screen == "station" and game.ui.guide.title == "Deploy to Vesper" and game.ui.guide_card.visible and ring is StyleBoxFlat and ring.border_color == game.ui.AMBER, "seed %d: the station opens with one instruction and rings Deploy to Vesper" % seed_value)
	game._command("deploy", "0")
	for i in 35:
		await tree.physics_frame
	game._update_shift()
	check.call(game.ui.guide.title == "Mine 8 ore" and game.ui.screen == "play" and game.ui.guide_card.visible, "seed %d: landing moves the guide to mining" % seed_value)
	await _mine_eight(tree, game)
	game._update_shift()
	check.call(game.economy.metric("mined") >= 8 and game.ui.guide.title == "Claim the first contract", "seed %d: real mining fills the sample (%d ore)" % [seed_value, game.economy.metric("mined")])
	# Quit halfway: write the save to disk and resume it in a fresh game.
	var Frontier = load("res://solar/frontier.gd")
	game.save_path = "user://shift-test-%d/legacy.save" % Time.get_ticks_usec()
	game.library.legacy = game.save_path
	game.library.root = game.save_path + ".slots"
	game.library.open_library()
	Frontier.use_saves = true
	game._save()
	var resumed = load("res://solar/frontier.tscn").instantiate()
	resumed.save_path = game.save_path
	pair[0].add_child(resumed)
	resumed._resume()
	resumed._update_shift()
	check.call(resumed.ui.screen == "play" and resumed.shift.current(resumed.economy) == 2 and not resumed.shift.hidden and resumed.economy.metric("mined") == game.economy.metric("mined"), "seed %d: quitting halfway resumes on the same step with the same ore" % seed_value)
	resumed.free()
	game.library.erase(game.expedition_id)
	preload("res://solar/saves/library_checks.gd").clean_fixture(game.save_path.get_base_dir())
	Frontier.use_saves = false
	# Hide and bring back through the handbook.
	game._toggle_guide()
	check.call(game.shift.hidden and not game.ui.guide_card.visible, "seed %d: H dismisses the guide" % seed_value)
	game._command("help", "")
	var again := _find(game.ui, "Show guide")
	if again: again.pressed.emit()
	check.call(again != null and not game.shift.hidden, "seed %d: the handbook brings the guide back" % seed_value)
	game._command("close", "")
	# Sell before claiming: the contract still pays and the guide says so.
	game._desk("market")
	game._command("perform", "sell_all")
	game._update_shift()
	check.call(game.ui.guide.title == "Claim the first contract" and "already sold" in game.ui.guide.text, "seed %d: selling first keeps the contract claimable" % seed_value)
	game._desk("contracts")
	var cash: int = game.economy.credits
	game._command("perform", "first_cut")
	check.call(game.economy.credits == cash + 35 and game.ui.guide.title == "Spend your first earnings", "seed %d: claiming pays 35 cr and opens the economic choice" % seed_value)
	game._desk("research")
	var skill: String = ""
	for id in FirstShift.FIRST_SKILLS:
		if game.economy.credits >= int(game.Catalog.RESEARCH[id].cost):
			skill = id
			break
	check.call(game.Catalog.RESEARCH[skill].name in game.ui.guide.text, "seed %d: the guide names an upgrade the pilot can afford" % seed_value)
	game._command("perform", skill)
	check.call(game.economy.installed(skill) and game.ui.guide.title == "Board the shuttle", "seed %d: buying the upgrade moves on to the shuttle" % seed_value)
	game._command("close", "")
	game.pilot.land_at(0)
	for i in 10:
		await tree.physics_frame
	var home := await _fly_home(tree, game)
	check.call(home and game.shift.status == "complete" and "Skimrunner" in game.ui.guide.text and "Iron 0/12" in game.ui.guide.text, "seed %d: docking finishes the shift and names the Skimrunner shortfall (%s)" % [seed_value, game.ui.guide.text])
	pair[0].queue_free()
	await tree.process_frame

static func _out_of_order(tree: SceneTree, check: Callable, seed_value: int) -> void:
	var pair := _start(tree, seed_value)
	var game = pair[1]
	game._command("play", "")
	game._command("deploy", "0")
	for i in 35:
		await tree.physics_frame
	await _mine_eight(tree, game)
	var credits: int = game.economy.credits
	var level: int = game.economy.level
	# Fly home before claiming or spending anything.
	var home := await _fly_home(tree, game)
	check.call(home and game.shift.flags.docked and game.ui.guide.title == "Claim the first contract" and game.shift.status == "active", "seed %d: flying home early is recognised; the guide waits on the contract" % seed_value)
	check.call(game.economy.credits == credits and game.economy.level == level, "seed %d: the guide itself never changes credits or XP" % seed_value)
	game._desk("contracts")
	game._command("perform", "first_cut")
	game._desk("craft")
	game._command("perform", "floor")
	check.call(game.shift.status == "complete" and game.ui.guide.title == "Shift complete", "seed %d: keeping ore for a recipe at the station completes the shift" % seed_value)
	# A save from before the guide existed keeps progress and keeps the guide hidden.
	var legacy: Dictionary = game.snapshot()
	legacy.erase("shift")
	game._load_state(legacy)
	game._update_shift()
	check.call(game.shift.hidden and not game.ui.guide_card.visible and game.economy.claimed("first_cut") and game.economy.credits == legacy.economy.credits, "seed %d: an existing save keeps its rewards and does not show the guide" % seed_value)
	pair[0].queue_free()
	await tree.process_frame
