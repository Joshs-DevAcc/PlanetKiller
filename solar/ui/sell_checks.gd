extends RefCounted
## One-key selling and quick research through the real game commands.

static func _key(game, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	event.physical_keycode = keycode
	game._input(event)

static func run(tree: SceneTree, check: Callable) -> bool:
	var Frontier = load("res://solar/frontier.gd")
	var old_saves: bool = Frontier.use_saves
	Frontier.use_saves = false
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960,540)
	tree.root.add_child(viewport)
	var game = load("res://solar/frontier.tscn").instantiate()
	viewport.add_child(game)
	game._command("play","")
	var eco = game.economy
	eco.collect({"stone": 6, "iron": 4}, 0)
	var expected: int = eco.credits
	for row in eco.rows("market"):
		if row.id == "sell_all":
			expected += int(str(row.detail).get_slice("· ", 1).to_int())
	game._desk("research")
	await tree.process_frame
	var header_sell = null
	for button in game.ui.find_children("*","Button",true,false):
		if button.text.begins_with("Sell cargo"):
			header_sell = button
	check.call(header_sell != null and not header_sell.disabled and header_sell.text.contains("(S)"), "the skill tree header offers Sell cargo with its S shortcut")
	_key(game, KEY_S)
	check.call(eco.cargo_used() == 0 and eco.credits == expected and game.ui.screen == "desk" and game.ui.tab == "research", "S on an open panel sells the whole backpack and keeps the page")
	var after: int = eco.credits
	_key(game, KEY_S)
	check.call(eco.credits == after, "S with an empty backpack sells nothing")
	eco.collect({"stone": 3}, 0)
	var search := LineEdit.new()
	game.ui.add_child(search)
	search.grab_focus()
	_key(game, KEY_S)
	check.call(eco.cargo_used() == 3, "typing S into a text box never sells")
	search.queue_free()
	await tree.process_frame
	game._command("close","")
	game._command("tab","market")
	_key(game, KEY_S)
	check.call(eco.cargo_used() == 0 and game.ui.tab == "market", "S also sells from the market page")
	viewport.queue_free()
	await tree.process_frame
	Frontier.use_saves = old_saves
	return true
