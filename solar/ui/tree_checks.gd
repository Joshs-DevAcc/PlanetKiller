extends RefCounted
## The reworked skill tree: double-click and Enter research, department tabs,
## the Ready shelf, search and buy-all, at the smallest supported window.
const Console = preload("res://solar/console.gd")
const Progress = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")

class Fixture extends RefCounted:
	func body_count() -> int: return 1
	func body_name(_i: int) -> String: return "Vesper"
	func is_fractured(_i: int) -> bool: return false
	func can_land(_i: int) -> bool: return true
	func geology(_i: int) -> String: return ""
	func unlock_hint(_i: int) -> String: return ""
	func progress(_i: int) -> float: return 0.0

static func _press(graph: Control, at: Vector2, down: bool, twice := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.pressed = down
	e.double_click = twice
	graph._gui_input(e)

static func _double(graph, id: String) -> void:
	var at: Vector2 = graph.translation + Vector2(graph.centers[id]) * graph.scale_factor
	_press(graph, at, true)
	_press(graph, at, false)
	_press(graph, at, true, true)
	_press(graph, at, false)

static func _key(control: Control, keycode: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = keycode
	control._gui_input(e)

static func _button(parent: Node, prefix: String) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		if node.is_visible_in_tree() and node.text.begins_with(prefix):
			return node
	return null

static func _card(ui, id: String) -> Control:
	for node in ui.find_children("*", "PanelContainer", true, false):
		if node.get_meta("skill", "") == id and node.is_visible_in_tree():
			return node
	return null

static func run(tree: SceneTree, check: Callable) -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 540)
	tree.root.add_child(viewport)
	var ui := Console.new()
	viewport.add_child(ui)
	var eco := Progress.new()
	eco.credits = 400
	ui.configure(eco, Fixture.new())
	ui.command.connect(func(action: String, arg: String):
		if action == "perform":
			eco.perform(ui.tab, arg)
			ui.desk(ui.tab, true)
		elif action == "buy_all_research":
			preload("res://solar/ui/skill_index.gd").buy_all(eco)
			ui.desk("research", true))
	ui.desk("research")
	await tree.process_frame
	await tree.process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(viewport.size))

	# Department tabs replace the fourteen-row rail.
	var departments := 0
	for name in ["Weapons", "Tools", "Suit", "Industry", "Vehicles", "Science"]:
		var tab := _button(ui, name)
		if tab != null and screen.encloses(tab.get_global_rect()):
			departments += 1
	if departments != 6 or ui.search_box == null:
		for name in ["Weapons", "Tools", "Suit", "Industry", "Vehicles", "Science", "Ready"]:
			var t := _button(ui, name)
			print("  debug ", name, " ", t.get_global_rect() if t else null)
	check.call(departments == 6 and _button(ui, "Ready") != null and ui.search_box != null, "the skill tree shows six department tabs, a Ready tab and a search box on screen")
	check.call(ui.tree_map.group == "Mining Tools" and _button(ui, "Mining") != null and _button(ui, "Power") != null and _button(ui, "Destruction") == null, "a department shows only its own disciplines")

	# Double-click and Enter research from the map.
	var graph = ui.tree_map
	var credits: int = eco.credits
	_double(graph, "handle")
	check.call(eco.credits == credits and not eco.installed("handle"), "double-clicking a locked skill spends nothing")
	_double(ui.tree_map, "edge")
	await tree.process_frame
	check.call(eco.installed("edge") and eco.credits == credits - int(Catalog.RESEARCH.edge.cost), "double-clicking an open skill researches it once")
	check.call(ui.chosen_skill == "edge" and ui.tree_map.centers.has("handle"), "after a double-click purchase the tree keeps the skill selected and unfolds its children")
	eco.level = 3
	ui.desk("research", true)
	ui.tree_map.select_node("bearings")
	var could: bool = ui.tree_map.rows["bearings"].enabled
	_key(ui.tree_map, KEY_ENTER)
	await tree.process_frame
	check.call(could and eco.installed("bearings"), "Enter researches the selected skill")

	# Departments switch the map.
	_button(ui, "Vehicles").pressed.emit()
	await tree.process_frame
	check.call(ui.tree_map.group == "Hovercraft" and _button(ui, "Hovercraft") != null and _button(ui, "Flight") != null, "the Vehicles department opens its first discipline")

	_button(ui, "Weapons").pressed.emit()
	await tree.process_frame
	check.call(ui.tree_map.group == "Weapons" and ui.tree_map.centers.has("extended_cell")
			and _button(ui, "Sidearm") != null and _button(ui, "Destruction") != null,
			"the combined skill tree keeps Sidearm and Destruction as separate disciplines")
	_button(ui, "Destruction").pressed.emit()
	await tree.process_frame
	check.call(ui.tree_map.centers.has("charge") and not ui.tree_map.centers.has("extended_cell"),
			"switching to Destruction shows excavation charges apart from the sidearm tree")

	# Ready shelf.
	eco.credits = 600
	ui.desk("research")
	_button(ui, "Ready").pressed.emit()
	await tree.process_frame
	await tree.process_frame
	var ready_card := _card(ui, "pannier")
	check.call(ui.research_view == "ready" and ready_card != null and screen.encloses(ready_card.get_global_rect()), "Ready lists open skills as cards on screen")
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	ready_card.gui_input.emit(e)
	check.call(ui.chosen_skill == "pannier" and not eco.installed("pannier"), "one click on a card inspects it without buying")
	var buy := InputEventMouseButton.new()
	buy.button_index = MOUSE_BUTTON_LEFT
	buy.pressed = true
	buy.double_click = true
	_card(ui, "pannier").gui_input.emit(buy)
	await tree.process_frame
	check.call(eco.installed("pannier") and ui.research_view == "ready", "double-clicking a card researches it and stays on Ready")
	ui.inspect_skill("gait")
	var picked: String = ui.chosen_skill
	var enter := InputEventKey.new()
	enter.pressed = true
	enter.keycode = KEY_ENTER
	ui._unhandled_key_input(enter)
	await tree.process_frame
	check.call(picked != "" and eco.installed(picked) and ui.research_view == "ready", "Enter researches the selected card on Ready")
	var buy_all := _button(ui, "Buy all I can afford")
	check.call(buy_all != null and not buy_all.disabled, "Ready offers Buy all I can afford")
	buy_all.pressed.emit()
	await tree.process_frame
	var left := false
	for row in eco.rows("research"):
		left = left or row.enabled
	check.call(not left and eco.credits >= 0, "Buy all researches every skill the credits cover")

	# Search.
	ui.search_skills("jetpack")
	await tree.process_frame
	await tree.process_frame
	var hits := 0
	for node in ui.find_children("*", "PanelContainer", true, false):
		if node.has_meta("skill") and node.is_visible_in_tree():
			hits += 1
	check.call(ui.research_view == "search" and hits > 0, "search shows matching skills from every department")
	ui.search_skills("zzqx")
	await tree.process_frame
	check.call(ui.research_view == "search" and _card(ui, "pannier") == null, "a search with no match shows no cards")
	ui.search_skills("")
	await tree.process_frame
	check.call(ui.research_view == "tree" and is_instance_valid(ui.tree_map), "clearing the search returns to the tree")
	ui.search_skills("cargo")
	await tree.process_frame
	var jump := _button(ui, "Show in tree")
	ui.inspect_skill("pannier")
	jump = _button(ui, "Show in tree")
	check.call(jump != null, "search results offer Show in tree")
	if jump: jump.pressed.emit()
	await tree.process_frame
	check.call(ui.research_view == "tree" and ui.tree_map.group == "Cargo and Inventory" and ui.tree_map.selected == "pannier", "Show in tree jumps to the skill in its discipline")
	var purchase := _button(ui, "Installed")
	check.call(purchase != null and screen.encloses(purchase.get_global_rect()), "the inspector's research button stays on screen at 960x540")
	viewport.queue_free()
	await tree.process_frame
	return true
