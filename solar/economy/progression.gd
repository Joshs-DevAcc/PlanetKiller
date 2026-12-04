extends RefCounted

const Catalog = preload("res://solar/economy/catalog.gd")

var credits: int = 18
var xp: int = 0
var level: int = 1
var cargo: Dictionary = {}
var items: Dictionary = {"dynamite": 1, "floor": 2, "wall": 2, "door": 1, "window": 1}
var _equipment: Dictionary = {}
var _research: Dictionary = {}
var _claimed: Dictionary = {}
var _landings: Dictionary = {}
var _samples: Dictionary = {}
var _best_cut: Dictionary = {}
var _lifetime_ores: Dictionary = {}
var _batches: int = 0
var _world_count := 5

func set_world_count(count: int) -> void:
	_world_count = maxi(1,count)

func installed(id: String) -> bool:
	return _research.has(id)

func tool_id() -> String:
	for i in range(Catalog.TOOL_ORDER.size() - 1, 0, -1):
		var id: String = Catalog.TOOL_ORDER[i]
		if _equipment.has(id):
			return id
	return "pick"

func tool_name() -> String:
	return Catalog.TOOLS[tool_id()].name

func has_vehicle(id: String) -> bool:
	return id == "shuttle" or (id == "hovercraft" and _equipment.has("hovercraft"))

func stat(id: String) -> float:
	var value := float(Catalog.BASE_STATS.get(id, 0.0))
	value += float(Catalog.TOOLS[tool_id()].bonus.get(id, 0.0))
	for upgrade in _research:
		value += float(Catalog.RESEARCH[upgrade].bonus.get(id, 0.0))
	return value

func cargo_used() -> int:
	var total := 0
	for amount in cargo.values():
		total += int(amount)
	return total

func can_mine() -> bool:
	return cargo_used() < int(stat("cargo_capacity"))

func collect(yields: Dictionary, body: int) -> Dictionary:
	var free := int(stat("cargo_capacity")) - cargo_used()
	var accepted: Dictionary = {}
	var award := 0
	# Assay the most valuable fragments first when a cut exceeds the remaining cargo space.
	var ores := Catalog.ORES.keys()
	ores.reverse()
	for id in ores:
		var amount := mini(maxi(0, int(yields.get(id, 0))), free)
		if amount <= 0:
			continue
		accepted[id] = amount
		cargo[id] = int(cargo.get(id, 0)) + amount
		if not _lifetime_ores.has(id):
			award += 6
		_lifetime_ores[id] = int(_lifetime_ores.get(id, 0)) + amount
		award += amount
		free -= amount
	if not accepted.is_empty() and body >= 0 and body < _world_count:
		_samples[str(body)] = true
	_gain_xp(award)
	return accepted

func visit(body: int) -> void:
	if body >= 0 and body < _world_count and not _landings.has(str(body)):
		_landings[str(body)] = true
		_gain_xp(8)

func record_excavation(body: int, fraction: float) -> void:
	if body >= 0 and body < _world_count:
		var key := str(body)
		_best_cut[key] = maxf(float(_best_cut.get(key, 0.0)), clampf(fraction, 0.0, 1.0))

func consume(id: String) -> bool:
	if int(items.get(id, 0)) <= 0:
		return false
	items[id] = int(items[id]) - 1
	if items[id] == 0:
		items.erase(id)
	return true

func xp_next() -> int:
	return 24 + 18 * level

func _gain_xp(amount: int) -> void:
	xp += maxi(0, amount)
	while xp >= xp_next():
		xp -= xp_next()
		level += 1

func atlas_complete() -> bool:
	return _claimed.has("atlas")

func inventory_text() -> String:
	var parts := PackedStringArray()
	for id in Catalog.ORES:
		if int(cargo.get(id, 0)) > 0:
			parts.append("%s ×%d" % [Catalog.ORES[id].name, cargo[id]])
	if parts.is_empty():
		return "Cargo hold empty"
	return "  ·  ".join(parts)

func _cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in cost:
		parts.append("%s %d/%d" % [Catalog.ORES[id].name, int(cargo.get(id, 0)), cost[id]])
	return ", ".join(parts)

func _can_pay(cost: Dictionary) -> bool:
	for id in cost:
		if int(cargo.get(id, 0)) < int(cost[id]):
			return false
	return true

func _row(id: String, title: String, detail: String, action: String, enabled: bool) -> Dictionary:
	return {"id": id, "title": title, "detail": detail, "action": action, "enabled": enabled}

func rows(tab: String) -> Array:
	var results: Array = []
	match tab:
		"craft":
			for id in Catalog.RECIPES:
				results.append(_recipe_row(id))
		"research":
			for id in Catalog.RESEARCH:
				results.append(_research_row(id))
		"market":
			results = _market_rows()
		"contracts":
			for id in Catalog.CONTRACTS:
				results.append(_contract_row(id))
	return results

func _recipe_row(id: String) -> Dictionary:
	var rec: Dictionary = Catalog.RECIPES[id]
	var detail := "%s · %s" % [rec.desc, _cost_text(rec.cost)]
	if _equipment.has(id):
		return _row(id, rec.name, detail, "Owned", false)
	if level < int(rec.get("level", 1)):
		return _row(id, rec.name, detail, "Level %d" % rec.level, false)
	var requirement: String = rec.get("requires", "")
	if not requirement.is_empty() and not _equipment.has(requirement):
		return _row(id, rec.name, detail, "Need %s" % Catalog.RECIPES[requirement].name, false)
	if not rec.get("equipment", false):
		detail += " · %d owned" % int(items.get(id, 0))
	return _row(id, rec.name, detail, "Fabricate", _can_pay(rec.cost))

func _research_row(id: String) -> Dictionary:
	var entry: Dictionary = Catalog.RESEARCH[id]
	var detail := "%s · %s · %d cr" % [entry.branch, entry.desc, entry.cost]
	if _research.has(id):
		return _row(id, entry.name, detail, "Installed", false)
	if entry.has("equipment") and not has_vehicle(entry.equipment):
		return _row(id, entry.name, detail + " · Fabricate or purchase the hovercraft first", "Need hovercraft", false)
	var missing := PackedStringArray()
	for dependency in entry.get("requires", []):
		if not _research.has(dependency):
			missing.append(Catalog.RESEARCH[dependency].name)
	if not missing.is_empty():
		detail += " · Requires " + " + ".join(missing)
	if level < int(entry.level):
		return _row(id, entry.name, detail, "Level %d" % entry.level, false)
	return _row(id, entry.name, detail, "Research", missing.is_empty() and credits >= int(entry.cost))

func _sale_value(id: String) -> int:
	return roundi(int(cargo.get(id, 0)) * int(Catalog.ORES[id].price) * (1.0 + stat("sale_bonus")))

func _market_rows() -> Array:
	var results: Array = []
	var total := 0
	for id in Catalog.ORES:
		total += _sale_value(id)
	results.append(_row("sell_all", "Sell entire cargo", "%d units · %d cr" % [cargo_used(), total], "Sell cargo", total > 0))
	for id in Catalog.ORES:
		var ore: Dictionary = Catalog.ORES[id]
		var value := _sale_value(id)
		var detail := "%d in cargo · %d cr base/unit · %d cr for lot" % [int(cargo.get(id, 0)), ore.price, value]
		results.append(_row("sell_" + id, ore.name, detail, "Sell lot", value > 0))
	for id in Catalog.STOCK:
		var article: Dictionary = Catalog.STOCK[id]
		var detail := "%d cr" % article.price
		var owned: bool = id == "hovercraft" and has_vehicle(id)
		if level < int(article.get("level",1)) and not owned:
			results.append(_row("buy_" + id, article.name, detail, "Level %d" % article.level, false))
			continue
		if id != "hovercraft":
			detail += " · %d on hand" % int(items.get(id, 0))
		results.append(_row("buy_" + id, article.name, detail, "Owned" if owned else "Buy", not owned and credits >= int(article.price)))
	return results

func _metric(id: String) -> int:
	match id:
		"mined":
			var total := 0
			for count in _lifetime_ores.values():
				total += int(count)
			return total
		"crafts":
			return _batches
		"ores":
			return _lifetime_ores.size()
		"visited":
			return _landings.size()
		"excavation":
			var best := 0.0
			for fraction in _best_cut.values():
				best = maxf(best, float(fraction))
			return floori(best * 10000.0)
		"atlas":
			return _landings.size() + _samples.size() + mini(1, int(_lifetime_ores.get("prism", 0)))
		_:
			return int(_lifetime_ores.get(id, 0))

# Read-only views used by the First Shift guide.
func metric(id: String) -> int:
	return _metric(id)

func claimed(id: String) -> bool:
	return _claimed.has(id)

func has_landed(body: int) -> bool:
	return _landings.has(str(body))

func research_count() -> int:
	return _research.size()

func batches() -> int:
	return _batches

func cargo_value() -> int:
	var total := 0
	for id in Catalog.ORES:
		total += _sale_value(id)
	return total

func can_fabricate(id: String) -> bool:
	return Catalog.RECIPES.has(id) and level >= int(Catalog.RECIPES[id].get("level", 1)) and _can_pay(Catalog.RECIPES[id].cost)

func _contract_row(id: String) -> Dictionary:
	var quest: Dictionary = Catalog.CONTRACTS[id]
	var target := int(quest.target)
	if quest.metric == "visited":
		target = _world_count
	elif quest.metric == "atlas":
		target = 2 * _world_count + 1
	var done := mini(_metric(quest.metric), target)
	var progress := "%d/%d" % [done, target]
	if quest.metric == "excavation":
		progress = "%.2f%% / %d%%" % [done / 100.0, roundi(int(quest.target) / 100.0)]
	var detail := "%s · %s · %d cr + %d XP" % [quest.desc, progress, quest.pay, quest.xp]
	if _claimed.has(id):
		return _row(id, quest.name, detail, "Filed", false)
	return _row(id, quest.name, detail, "Claim", done >= target)

func perform(tab: String, id: String) -> String:
	# Derive authority from the current row again because stock or balance may have changed.
	var selection: Dictionary = {}
	for row in rows(tab):
		if row.id == id:
			selection = row
			break
	if selection.is_empty() or not selection.enabled:
		return "Unavailable"
	match tab:
		"craft":
			var rec: Dictionary = Catalog.RECIPES[id]
			for ore in rec.cost:
				cargo[ore] = int(cargo[ore]) - int(rec.cost[ore])
				if cargo[ore] == 0:
					cargo.erase(ore)
			if rec.get("equipment", false):
				_equipment[id] = true
			else:
				items[id] = int(items.get(id, 0)) + int(rec.count)
			_batches += 1
			_gain_xp(6)
			return "Fabricated %s" % rec.name
		"research":
			var upgrade: Dictionary = Catalog.RESEARCH[id]
			credits -= int(upgrade.cost)
			_research[id] = true
			_gain_xp(5)
			return "Installed %s" % upgrade.name
		"market":
			if id.begins_with("sell_"):
				var earned := 0
				var ore_id := id.trim_prefix("sell_")
				for ore in Catalog.ORES:
					if ore_id == "all" or ore_id == ore:
						earned += _sale_value(ore)
						cargo.erase(ore)
				credits += earned
				return "Sold cargo for %d cr" % earned
			var purchase := id.trim_prefix("buy_")
			var article: Dictionary = Catalog.STOCK[purchase]
			credits -= int(article.price)
			if purchase == "hovercraft":
				_equipment[purchase] = true
			else:
				items[purchase] = int(items.get(purchase, 0)) + 1
			return "Purchased %s" % article.name
		"contracts":
			var quest: Dictionary = Catalog.CONTRACTS[id]
			_claimed[id] = true
			credits += int(quest.pay)
			_gain_xp(int(quest.xp))
			if id == "atlas":
				return "System atlas complete! Awarded %d cr." % quest.pay
			return "%s filed · +%d cr" % [quest.name, quest.pay]
	return "Unavailable"

func serialize() -> Dictionary:
	return {
		"credits": credits, "xp": xp, "level": level, "cargo": cargo.duplicate(),
		"items": items.duplicate(), "equipment": _equipment.duplicate(), "research": _research.duplicate(),
		"claimed": _claimed.duplicate(), "landings": _landings.duplicate(), "samples": _samples.duplicate(),
		"best_cut": _best_cut.duplicate(), "lifetime_ores": _lifetime_ores.duplicate(), "batches": _batches,
	}

func _counts(raw: Variant, allowed: Array) -> Dictionary:
	var clean: Dictionary = {}
	if raw is Dictionary:
		for key in allowed:
			var value: Variant = raw.get(key, 0)
			if (value is int or value is float) and value > 0:
				clean[key] = int(value)
	return clean

func _flags(raw: Variant, allowed: Array) -> Dictionary:
	var clean: Dictionary = {}
	if raw is Dictionary:
		for key in allowed:
			if raw.get(key, false) == true:
				clean[key] = true
	return clean

func restore(data: Dictionary) -> void:
	credits = maxi(0, int(data.get("credits", 18)))
	level = maxi(1, int(data.get("level", 1)))
	xp = maxi(0, int(data.get("xp", 0)))
	_gain_xp(0)
	cargo = _counts(data.get("cargo", {}), Catalog.ORES.keys())
	items = _counts(data.get("items", {"dynamite": 1, "floor": 2, "wall": 2, "door": 1, "window": 1}), ["dynamite", "floor", "wall", "door", "window", "extractor"])
	var equipment = data.get("equipment", {})
	_equipment = _flags(equipment, ["alloy_pick", "bore_drill", "prism_drill", "hovercraft"])
	if equipment is Dictionary and equipment.get("rover") == true:
		_equipment["hovercraft"] = true
	var research = data.get("research", {})
	_research = _flags(research, Catalog.RESEARCH.keys())
	if research is Dictionary:
		if research.get("tracks") == true or research.get("axles") == true:
			_research["hover_skirt"] = true
			_research["hover_impeller"] = true
		if research.get("axles") == true:
			_research["hover_coils"] = true
			_research["hover_vector"] = true
	_claimed = _flags(data.get("claimed", {}), Catalog.CONTRACTS.keys())
	var worlds := []
	for i in _world_count:
		worlds.append(str(i))
	_landings = _flags(data.get("landings", {}), worlds)
	_samples = _flags(data.get("samples", {}), worlds)
	_lifetime_ores = _counts(data.get("lifetime_ores", {}), Catalog.ORES.keys())
	_batches = maxi(0, int(data.get("batches", 0)))
	_best_cut.clear()
	var cuts: Variant = data.get("best_cut", {})
	if cuts is Dictionary:
		for key in worlds:
			var value: Variant = cuts.get(key, 0.0)
			if (value is float or value is int) and value > 0.0:
				_best_cut[key] = clampf(value, 0.0, 1.0)
