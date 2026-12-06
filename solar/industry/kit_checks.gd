extends RefCounted
## Checks for the base-building expansion: catalog, placement, services, palette.
const Catalog = preload("res://solar/economy/catalog.gd")
const Plans = preload("res://solar/industry/blueprints.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const Facts = preload("res://solar/ui/item_facts.gd")
const KITS_PATH := "res://solar/industry/base_kits.gd"

static func run(tree: SceneTree, check: Callable) -> void:
	var Kits = load(KITS_PATH) if ResourceLoader.exists(KITS_PATH) else null
	check.call(Kits != null, "the base kit catalog exists")
	if Kits == null: return
	_catalog(Kits, check)

static func _catalog(Kits, check: Callable) -> void:
	var placeable: Array = Kits.CONSTRUCTION + Kits.UTILITY + Kits.DECOR
	check.call(placeable.size() + Kits.SUPPLIES.size() >= 24, "at least 24 new buildable or craftable items (%d)" % (placeable.size() + Kits.SUPPLIES.size()))
	var frontier_slots: Array = load("res://solar/frontier.gd").SLOTS
	var complete := true
	var missing := PackedStringArray()
	for id in placeable + Kits.SUPPLIES:
		var rec: Dictionary = Catalog.RECIPES.get(id, {})
		var ok: bool = rec.has("name") and rec.has("desc") and rec.get("cost") is Dictionary and not rec.cost.is_empty() and rec.has("group")
		for ore in rec.get("cost", {}):
			ok = ok and Catalog.ORES.has(ore)
		for gate in [rec.get("tech", "")]:
			ok = ok and (gate == "" or Catalog.RESEARCH.has(gate))
		if not ok: missing.append(id)
		complete = complete and ok
	check.call(complete, "every new item is a complete workshop recipe %s" % ", ".join(missing))
	var placed := true
	for id in placeable:
		placed = placed and id in Plans.KITS and id in frontier_slots and Fittings.dimensions(id) == Kits.SIZES[id]
	check.call(placed, "every placeable kit has a hotbar slot, a palette entry and its own footprint")
	var groups := true
	for id in Kits.CONSTRUCTION: groups = groups and Catalog.RECIPES[id].group == "Construction" and id in Plans.STRUCTURES
	for id in Kits.UTILITY: groups = groups and Catalog.RECIPES[id].group == "Utility" and id in Plans.FIXTURES
	for id in Kits.DECOR: groups = groups and Catalog.RECIPES[id].group == "Decor" and id in Plans.FIXTURES
	for id in Kits.SUPPLIES: groups = groups and Catalog.RECIPES[id].group == "Supplies" and id not in Plans.KITS
	check.call(groups, "new items sort into Construction, Utility, Decor and Supplies")
	var advised := true
	for id in placeable + Kits.SUPPLIES: advised = advised and Facts.ADVICE.has(id)
	check.call(advised, "the field guide explains every new item")
	var eco = load("res://solar/economy/progression.gd").new()
	eco.cargo = {"stone": 40, "iron": 20, "copper": 20}
	check.call(eco.perform("craft", "lamp_post").begins_with("Fabricated") and int(eco.items.get("lamp_post", 0)) >= 1, "a level-one player can fabricate a lamp post")
	check.call(eco.perform("craft", "jump_pad") == "Unavailable", "the jump pad waits for Base services research")
	var saved: Dictionary = eco.serialize()
	var again = load("res://solar/economy/progression.gd").new()
	again.restore(saved)
	check.call(int(again.items.get("lamp_post", 0)) == int(eco.items.lamp_post), "new kits survive a save and reload")
