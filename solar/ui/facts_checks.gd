extends RefCounted
## The item inspector explains every selectable recipe, lot and research node with
## numbers that match play, and stays usable at 960×540 and 1280×720.
const Console = preload("res://solar/console.gd")
const Progress = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Facts = preload("res://solar/ui/item_facts.gd")

static func run(tree: SceneTree, check: Callable) -> bool:
	_coverage(check)
	_formulas(check)
	_generic(check)
	_industry(check)
	for size in [Vector2i(960, 540), Vector2i(1280, 720)]:
		await _layout(tree, check, size)
	return true

## Every selectable entry says what changes, how to use it and gives an example.
static func _coverage(check: Callable) -> void:
	var eco := Progress.new()
	eco.cargo = {"iron": 12, "stone": 30}
	var entries: Array = [["craft", "pick"]]
	for id in Catalog.RECIPES: entries.append(["craft", id])
	for id in Catalog.RESEARCH: entries.append(["research", id])
	entries.append(["market", "sell_all"])
	entries.append(["market", eco.freight_offer().id])
	for id in Catalog.ORES: entries.append(["market", "sell_" + id])
	for id in Catalog.STOCK: entries.append(["market", "buy_" + id])
	var missing := PackedStringArray()
	for pair in entries:
		var facts: Dictionary = Facts.describe(eco, pair[0], pair[1])
		if facts.is_empty() or str(facts.what) == "" or str(facts.use) == "" or str(facts.example) == "" or "{" in str(facts.example) or "{" in str(facts.use):
			missing.append("%s/%s" % pair)
	check.call(missing.is_empty(), "all %d tools, kits, stock, ores and research nodes explain use with an example (missing: %s)" % [entries.size(), ", ".join(missing)])
	var empty_numbers := PackedStringArray()
	for id in Catalog.RESEARCH:
		var facts: Dictionary = Facts.describe(eco, "research", id)
		if facts.stats.is_empty() and facts.unlocks.is_empty():
			empty_numbers.append(id)
	check.call(empty_numbers.is_empty(), "every research node shows a changed stat or what it unlocks (%s)" % ", ".join(empty_numbers))

static func _row(facts: Dictionary, key: String) -> Dictionary:
	for row in facts.stats:
		if row.key == key:
			return row
	return {}

## current → next values come from the same stats play reads after the purchase.
static func _formulas(check: Callable) -> void:
	var eco := Progress.new()
	eco.credits = 100000
	eco.level = 30
	var freight := Progress.new()
	freight.visit(0)
	freight.credits = 4000
	var offer := freight.freight_offer()
	var preview := Facts.describe(freight,"market",offer.id)
	freight.perform("market",offer.id)
	check.call(_row(preview,"cargo").get("next") == Facts.format("cargo",freight.hold_capacity()) and _row(preview,"bore_capacity").get("next") == Facts.format("bore_capacity",freight.stat("bore_capacity")), "freight previews match the installed pack and hopper")
	var radius: Dictionary = _row(Facts.describe(eco, "research", "edge"), "radius")
	eco.perform("research", "edge")
	check.call(radius.get("now") == "1.55 m" and radius.get("next") == Facts.format("radius", eco.stat("radius")), "research shows the actual cut radius before and after (%s → %s)" % [radius.get("now"), radius.get("next")])
	var cost: Dictionary = Facts.describe(eco, "research", "pannier")
	var cargo: Dictionary = _row(cost, "cargo")
	eco.perform("research", "pannier")
	check.call(cargo.get("next") == Facts.format("cargo", eco.stat("cargo_capacity")), "cargo research previews the real backpack capacity")
	for id in ["chutes", "freight_network", "sortation", "line_speed"]:
		eco.perform("research", id)
	var belt: Dictionary = _row(Facts.describe(eco, "craft", "belt"), "belt")
	check.call(belt.get("now") == "4 units/s" and Facts.metrics(eco).bores_per_belt >= 2.0, "belt facts follow Belt overdrive: one belt now carries %s" % belt.get("now"))
	check.call(Facts.bore_limit(eco) == 24, "the bore limit includes freight and sortation research")
	var sale_before := eco.stat("sale_bonus")
	var lot: Dictionary = Facts.describe(eco, "research", "assay")
	eco.perform("research", "assay")
	check.call(eco.stat("sale_bonus") > sale_before and _row(lot, "sale").get("next") == Facts.format("sale", (1.0 + eco.stat("sale_bonus")) * 100.0), "trade research previews the real sale multiplier")
	eco.cargo = {"iron": 10}
	var sale: Dictionary = Facts.describe(eco, "market", "sell_iron")
	var credits: int = eco.credits
	eco.perform("market", "sell_iron")
	check.call(_row(sale, "credits").get("next") == str(eco.credits) and eco.credits > credits, "selling a lot pays what the inspector predicted")
	var tool: Dictionary = Facts.describe(eco, "craft", "bore_drill")
	eco.perform("research", "powered_spindles")
	eco.cargo = {"iron": 35, "copper": 25, "quartz": 12, "stone": 12}
	eco.perform("craft", "alloy_pick")
	eco.perform("craft", "liner")
	eco.perform("craft", "auger_drill")
	eco.perform("craft", "bore_drill")
	check.call(_row(tool, "energy").get("next") == Facts.format("energy", eco.tool_energy_cost()) and _row(tool, "radius").get("next") == Facts.format("radius", eco.stat("radius")), "tool facts match the energy and radius of the equipped tool after fabrication")
	var water: Dictionary = Facts.describe(eco, "research", "water_jacket")
	check.call(not _row(water, "energy").is_empty() and water.notes.is_empty(), "with a powered tool equipped, energy research shows its real per-cut saving")
	var pick := Progress.new()
	var recirc: Dictionary = Facts.describe(pick, "craft", "recirc")
	check.call(not _row(recirc, "energy").is_empty() and "Powered auger" in " ".join(recirc.notes), "energy equipment is measured on a powered tool while the pick is equipped")
	var bore: Dictionary = Facts.describe(pick, "research", "indexer")
	check.call("accumulator" in str(bore.example), "bore timer research explains that sustained output is limited by the accumulator")

## A catalog entry added later still gets numbers, use and an example.
static func _generic(check: Callable) -> void:
	Catalog.RESEARCH["facts_probe"] = {"name": "Probe bins", "branch": "Automation and Logistics", "level": 1, "cost": 10, "desc": "A test node.", "bonus": {"storage_capacity": 40}}
	Catalog.RECIPES["facts_probe_kit"] = {"name": "Probe kit", "desc": "A test kit.", "cost": {"iron": 1}, "count": 1, "group": "Industry"}
	var eco := Progress.new()
	var node: Dictionary = Facts.describe(eco, "research", "facts_probe")
	var kit: Dictionary = Facts.describe(eco, "craft", "facts_probe_kit")
	Catalog.RESEARCH.erase("facts_probe")
	Catalog.RECIPES.erase("facts_probe_kit")
	check.call(_row(node, "storage").get("next") == "136 units" and "136 units" in str(node.example) and str(node.use) != "", "a new research id gets its stockpile change, use and example from its bonus keys")
	check.call(str(kit.use) != "" and not kit.costs.is_empty() and _row(kit, "stock").get("next") == "1", "a new kit id gets group advice, cost rows and its stock change")

static func _layout(tree: SceneTree, check: Callable, size: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	tree.root.add_child(viewport)
	var ui := Console.new()
	viewport.add_child(ui)
	var eco := Progress.new()
	eco.credits = 400
	eco.level = 3
	eco.cargo = {"stone": 30, "iron": 14, "copper": 8, "quartz": 4}
	ui.configure(eco, null)
	ui.command.connect(func(action: String, arg: String):
		if action == "perform":
			eco.perform(ui.tab, arg)
			ui.desk(ui.tab, true))
	var label := "%dx%d" % [size.x, size.y]
	var screen := Rect2(Vector2.ZERO, Vector2(size))
	ui.desk("craft")
	await tree.process_frame
	await tree.process_frame
	check.call(is_instance_valid(ui.fact_box) and _contains(ui.fact_box, "EXAMPLE") and _contains(ui.fact_box, "HOW TO USE IT"), "%s: the workshop opens with an inspector beside the list" % label)
	var side: Control = ui.fact_box.get_parent().get_parent()
	check.call(screen.encloses(side.get_global_rect()) and side.size.x >= 250, "%s: the workshop inspector fits on screen (%s)" % [label, side.get_global_rect()])
	var actions := _buttons(ui, "Fabricate")
	var inside := not actions.is_empty()
	for button in actions:
		inside = inside and button.get_global_rect().end.x <= ui.list_scroll.get_global_rect().end.x + 0.5
	check.call(inside, "%s: every Fabricate button stays inside the list beside the inspector" % label)
	var target: Control = ui.row_panels.get("extractor")
	if target:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		target.gui_input.emit(click)
	check.call(ui.inspected.craft == "extractor" and _contains(ui.fact_box, "Automatic bore") and _contains(ui.fact_box, "intake"), "%s: clicking a recipe row inspects it with a freight example" % label)
	var fabricate: Button = null
	for button in _buttons(ui, "Fabricate"):
		if button.get_parent().get_parent() == ui.row_panels.get("extractor"):
			fabricate = button
	if fabricate:
		fabricate.pressed.emit()
	await tree.process_frame
	check.call(int(eco.items.get("extractor", 0)) == 1 and is_instance_valid(ui.fact_box) and ui.inspected.craft == "extractor", "%s: fabricating from a row keeps the action and the inspected item" % label)
	ui._work_filter("Industry")
	await tree.process_frame
	check.call(ui.row_panels.has(ui.inspected.craft) and ui._recipe_group(ui.inspected.craft) == "Industry", "%s: switching workshop groups inspects a row from the new group" % label)
	ui.desk("market")
	await tree.process_frame
	ui._inspect("sell_iron")
	check.call(_contains(ui.fact_box, "Iron") and _contains(ui.fact_box, "%d → %d" % [eco.credits, eco.credits + eco.amount_of("iron") * 5]), "%s: an ore lot shows credits before and after the sale" % label)
	ui._market_filter("buy")
	await tree.process_frame
	ui._inspect("buy_extractor")
	check.call(_contains(ui.fact_box, "Bores you can run") and _buttons(ui, "Buy").size() > 0, "%s: stock shows bore numbers while every Buy action remains" % label)
	ui.desk("research")
	await tree.process_frame
	await tree.process_frame
	ui.tree_map.see_skill("pannier")
	await tree.process_frame
	var purchase := _first(ui, "Research for %d cr" % Catalog.RESEARCH.pannier.cost)
	check.call(purchase != null and screen.encloses(purchase.get_global_rect()) and _contains(ui.inspector, "EXAMPLE") and _contains(ui.inspector, "150 units"), "%s: the research purchase is visible above the facts and shows the cargo change" % label)
	viewport.queue_free()
	await tree.process_frame

static func _contains(parent: Node, fragment: String) -> bool:
	if not is_instance_valid(parent):
		return false
	for node in parent.find_children("*", "Label", true, false):
		if fragment in node.text:
			return true
	return false

static func _buttons(parent: Node, caption: String) -> Array:
	var found: Array = []
	for node in parent.find_children("*", "Button", true, false):
		if node.text == caption:
			found.append(node)
	return found

static func _first(parent: Node, caption: String) -> Button:
	var found := _buttons(parent, caption)
	return found[0] if not found.is_empty() else null


## Verify the catalog against the working line and its real research purchases.
static func _industry(check: Callable) -> void:
	var eco := Progress.new()
	eco.restore({"credits":10000,"level":20,"research":{"edge":true,"indexer":true,"torque_clutch":true,"freight_network":true,"sortation":true}})
	var bundle: Dictionary = Facts.describe(eco,"craft","first_line")
	var stocked := 0
	for row in bundle.stats:
		if row.key == "stock": stocked += 1
	check.call(stocked==4 and "Press 8" in str(bundle.use) and "four belts" in str(bundle.example) and _row(bundle,"belt").now=="2 units/s","the first-line kit explains both placement controls and all four kinds of equipment")
	var intake: Dictionary = Facts.describe(eco,"craft","inlet")
	check.call("Load backpack onto belt" in str(intake.use) and "16" in str(intake.example) and "highest-value" in str(intake.example),"manual intake facts explain the real action, load limit and mineral priority")
	var depot: Dictionary = Facts.describe(eco,"craft","depot")
	check.call("directly" in str(depot.use) and "reserve" in str(depot.use),"the field guide explains direct stockpile delivery and incoming reservations")
	var drive: Dictionary = Facts.describe(eco,"research","line_speed")
	var installed: bool = eco.perform("research","line_speed")!="Unavailable"
	check.call(installed and _row(drive,"belt").next=="4 units/s" and _row(drive,"travel").next=="5.6 m/s","Belt overdrive previews both doubled dispatch capacity and doubled ore travel speed")
	var bearing: Dictionary = Facts.describe(eco,"research","belt_bearings")
	installed = eco.perform("research","belt_bearings")!="Unavailable"
	check.call(installed and _row(bearing,"travel").now=="5.6 m/s" and _row(bearing,"travel").next=="8.4 m/s"
		and _row(bearing,"belt").is_empty() and _row(Facts.describe(eco,"craft","belt"),"travel").now=="8.4 m/s","precision bearings compound with installed overdrive and preserve the line’s four-unit dispatch rate")
	var guides: Dictionary = Facts.describe(eco,"research","cavity_guides")
	installed = eco.perform("research","cavity_guides")!="Unavailable"
	check.call(installed and _row(guides,"bore_void_limit").next=="6" and eco.stat("bore_void_limit")==6 and "cave" in str(guides.example),"a bore guide previews its real empty-stroke tolerance")
	var stator: Dictionary = Facts.describe(eco,"research","stator_windings")
	installed = eco.perform("research","stator_windings")!="Unavailable"
	var charge := float(eco.stat("bore_recharge"))*float(eco.stat("bore_efficiency"))
	check.call(installed and _row(stator,"bore_charge").next==Facts.format("bore_charge",charge)
		and is_equal_approx(charge,.5) and is_equal_approx(float(Facts.metrics(eco).bore_rate),60.0/eco.stat("bore_interval")),
		"stator figures include the prerequisite torque regulator and cap sustained strokes at the motor interval")
	var independent := Progress.new()
	independent.restore({"research":{"indexer":true,"torque_clutch":true,"stator_windings":true}})
	check.call(Facts.metrics(independent).bores_per_belt==0.0,"the guide flags a high-output bore that exceeds one unupgraded conveyor’s sustained capacity")
	# Future bonus keys should remain discoverable without bespoke UI work.
	Catalog.RESEARCH["facts_mystery"] = {"name":"Mystery coil","branch":"Industrial Equipment","level":1,"cost":10,"desc":"Probe coil.","bonus":{"facts_unknown_stat":2.0}}
	var mystery := Facts.describe(eco,"research","facts_mystery")
	Catalog.RESEARCH.erase("facts_mystery")
	check.call(not _row(mystery,"stat:facts_unknown_stat").is_empty() and str(mystery.example)!="","an unknown stat still appears by name with an example")
