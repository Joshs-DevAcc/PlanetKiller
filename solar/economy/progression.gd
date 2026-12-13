extends RefCounted

const Catalog = preload("res://solar/economy/catalog.gd")

# One optional freight expansion per distinct landing, paid for once per expedition.
const FREIGHT_PRICES := [4000, 16000, 35000, 65000, 100000, 150000, 210000, 300000, 420000]
const PACK_PER_RANK := 60
const HOPPER_PER_RANK := 8
var freight_rank := 0
var credits: int = 18
## Every credit ever paid to this expedition (sales, contracts, bounties).
var lifetime_credits: int = 0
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
var vehicle_cargo: Dictionary = {}
var vehicle_access := false
var tool_energy := 75.0
var _selected_tool := ""
var _assay_remainder := {}
var _xp_remainder := 0.0
var _powered_units := 0
var _freight_units := 0
var _cut_profiles := {}
var _resonant_samples := {}
var _phase_routes := {}
var _round_trip := false
var _stats := {}
var _world_count := 5
var layout := 0

func set_layout(version: int) -> void:
	layout = version
	_stats.clear()

func set_world_count(count: int) -> void:
	_world_count = maxi(1,count)

func installed(id: String) -> bool:
	return _research.has(id)

## True once a piece of permanent equipment (a recipe with "equipment") has been fabricated.
func has_equipment(id: String) -> bool:
	return _equipment.has(id)

func owns_tool(id: String) -> bool:
	return Catalog.TOOLS.has(id) and (id == "pick" or _equipment.has(id))

func equip(id: String) -> bool:
	if not owns_tool(id):
		return false
	_selected_tool = id
	_stats.clear()
	return true

func tool_id() -> String:
	if not _selected_tool.is_empty():
		return _selected_tool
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
	if _stats.is_empty():
		_stats = Catalog.BASE_STATS.duplicate()
		_add_bonuses(Catalog.TOOLS[tool_id()].bonus)
		for upgrade in _research:
			_add_bonuses(Catalog.RESEARCH[upgrade].bonus)
		for module in _equipment:
			_add_bonuses(Catalog.RECIPES[module].get("bonus", {}))
		for contract in _claimed:
			_add_bonuses(Catalog.CONTRACTS[contract].get("bonus", {}))
		_stats.cargo_capacity = floorf(float(_stats.cargo_capacity) * (1.0 + float(_stats.get("stack_bonus", 0.0))) * (1.0 + float(_stats.get("compression", 0.0))))
		# Flat additions after compression keep the listed gains exact for every build.
		_stats.cargo_capacity += freight_rank * PACK_PER_RANK
		_stats.bore_capacity += freight_rank * HOPPER_PER_RANK
		if layout >= 3:
			for key in ["radius", "hover_radius", "blast_radius"]:
				if key != "radius" or tool_id() != "pick":
					_stats[key] = float(_stats[key]) * 1.08
	return float(_stats.get(id, 0.0))

func _add_bonuses(bonuses: Dictionary) -> void:
	for key in bonuses:
		_stats[key] = float(_stats.get(key, 0.0)) + float(bonuses[key])

func tool_energy_cost() -> float:
	return float(Catalog.TOOLS[tool_id()].get("energy", 0.0)) / maxf(1.0, stat("tool_efficiency"))

func recharge(delta: float) -> void:
	tool_energy = minf(stat("tool_capacity"), tool_energy + maxf(0.0,delta) * stat("tool_recharge"))

func assay_cut(raw: Dictionary) -> Dictionary:
	# Upgraded separation recovers additional concentrate units from a fixed volume of rock.
	var result := raw.duplicate()
	for ore in raw:
		var recovery := stat("recovery") + (stat("rare_recovery") if _rare(ore) else 0.0)
		var extra := int(raw[ore]) * recovery + float(_assay_remainder.get(ore, 0.0))
		result[ore] += floori(extra + 0.000001)
		_assay_remainder[ore] = clampf(extra - floori(extra + 0.000001), 0.0, 0.999999)
	return result

func _vehicle_accessible() -> bool:
	return vehicle_access and _equipment.has("pod")

func hold_capacity() -> int:
	return int(stat("cargo_capacity")) + (int(stat("vehicle_capacity")) if _vehicle_accessible() else 0)

func amount_of(id: String) -> int:
	return int(cargo.get(id, 0)) + (int(vehicle_cargo.get(id, 0)) if _vehicle_accessible() else 0)

func cargo_used() -> int:
	var total := 0
	for amount in cargo.values():
		total += int(amount)
	return total + (vehicle_load() if _vehicle_accessible() else 0)

func vehicle_load() -> int:
	var used := 0
	for amount in vehicle_cargo.values():
		used += int(amount)
	return used

func _remove_ore(id: String, amount: int) -> void:
	var carried := mini(amount, int(cargo.get(id, 0)))
	if carried > 0:
		cargo[id] -= carried
		if cargo[id] == 0:
			cargo.erase(id)
	if amount > carried:
		vehicle_cargo[id] -= amount - carried
		if vehicle_cargo[id] == 0:
			vehicle_cargo.erase(id)

func can_mine() -> bool:
	return cargo_used() < hold_capacity()

func collect(yields: Dictionary, body: int) -> Dictionary:
	var free := hold_capacity() - cargo_used()
	var pack_space := maxi(0, int(stat("cargo_capacity")) - cargo_used() + (vehicle_load() if _vehicle_accessible() else 0))
	var accepted: Dictionary = {}
	var award := 0
	# Assay the most valuable fragments first when a cut exceeds the remaining cargo space.
	for id in Catalog.ASSAY_PRIORITY:
		var amount := mini(maxi(0, int(yields.get(id, 0))), free)
		if amount <= 0:
			continue
		accepted[id] = amount
		var carried := mini(amount, pack_space)
		if carried > 0:
			cargo[id] = int(cargo.get(id, 0)) + carried
			pack_space -= carried
		if amount > carried:
			vehicle_cargo[id] = int(vehicle_cargo.get(id, 0)) + amount - carried
		if not _lifetime_ores.has(id):
			award += 6
		_lifetime_ores[id] = int(_lifetime_ores.get(id, 0)) + amount
		award += amount
		free -= amount
	if not accepted.is_empty() and body >= 0 and body < _world_count:
		_samples[str(body)] = true
	# Carry fractional bonus XP so small batches earn the same as one large one.
	var earned := award * (1.0 + stat("xp_bonus")) + _xp_remainder
	_gain_xp(floori(earned + 0.000001))
	_xp_remainder = clampf(earned - floori(earned + 0.000001), 0.0, 0.999999)
	return accepted

func next_landing_xp() -> int:
	return 8 + 250 * _landings.size() if _landings.size() < _world_count else 0

func visit(body: int) -> void:
	if body >= 0 and body < _world_count and not _landings.has(str(body)):
		_gain_xp(next_landing_xp())
		_landings[str(body)] = true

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
	# Keep the starter tools on their original schedule through level six.
	# Later, a full industrial load should not skip several research tiers.
	var advanced := maxi(0, level - 5)
	return 24 + 18 * level + 16 * advanced * advanced

## Experience earned outside mining, such as a creature bounty.
func gain_xp(amount: int) -> void:
	_gain_xp(amount)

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
		if amount_of(id) > 0:
			parts.append("%s ×%d" % [Catalog.ORES[id].name, amount_of(id)])
	if _vehicle_accessible():
		parts.append("Pod %d/%d" % [vehicle_load(), int(stat("vehicle_capacity"))])
	if parts.is_empty():
		return "Cargo hold empty"
	return "  ·  ".join(parts)

func _cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for id in cost:
		parts.append("%s %d/%d" % [Catalog.ORES[id].name, amount_of(id), cost[id]])
	return ", ".join(parts)

func _can_pay(cost: Dictionary) -> bool:
	for id in cost:
		if amount_of(id) < int(cost[id]):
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
	var tech: String = rec.get("tech", "")
	if not tech.is_empty() and not installed(tech):
		return _row(id, rec.name, detail + " · Research " + str(Catalog.RESEARCH[tech].name), "Research needed", false)
	var supplied := true
	for part in rec.get("parts", {}):
		var have := int(items.get(part, 0))
		var need := int(rec.parts[part])
		detail += " · %s %d/%d" % [Catalog.RECIPES[part].name, have, need]
		supplied = supplied and have >= need
	if rec.has("outputs"):
		var contents := PackedStringArray()
		for kit in rec.outputs:
			contents.append("%d × %s" % [rec.outputs[kit], Catalog.RECIPES[kit].name])
		detail += " · " + ", ".join(contents)
	elif not rec.get("equipment", false):
		detail += " · %d owned" % int(items.get(rec.get("product",id), 0))
	return _row(id, rec.name, detail, "Fabricate", supplied and _can_pay(rec.cost))

func _research_row(id: String) -> Dictionary:
	var entry: Dictionary = Catalog.RESEARCH[id]
	var detail := "%s · %s · %d cr" % [entry.branch, entry.desc, entry.cost]
	if _research.has(id):
		return _row(id, entry.name, detail, "Installed", false)
	if entry.has("equipment") and not has_vehicle(entry.equipment):
		return _row(id, entry.name, detail + " · Fabricate or purchase the hovercraft first", "Need hovercraft", false)
	var sample: String = entry.get("sample", "")
	if sample != "" and metric(sample) == 0:
		return _row(id, entry.name, detail + " · Recover " + str(Catalog.ORES[sample].name), "Sample needed", false)
	var missing := PackedStringArray()
	for dependency in entry.get("requires", []):
		if not _research.has(dependency):
			missing.append(Catalog.RESEARCH[dependency].name)
	if not missing.is_empty():
		detail += " · Requires " + " + ".join(missing)
	if level < int(entry.level):
		return _row(id, entry.name, detail, "Level %d" % entry.level, false)
	return _row(id, entry.name, detail, "Research", missing.is_empty() and credits >= int(entry.cost))

func _rare(ore: String) -> bool:
	return Catalog.ORES.has(ore) and int(Catalog.ORES[ore].price) >= Catalog.RARE_PRICE

## Sale price multiplier for one ore: the trade bonus plus the rare-ore premium.
func sale_multiplier(id: String) -> float:
	return 1.0 + stat("sale_bonus") + (stat("rare_sale") if _rare(id) else 0.0)

## Station stock price after Trade discounts. Discounts never exceed 40%.
func _discounted(price: int) -> int:
	return maxi(1, roundi(price * (1.0 - clampf(stat("stock_discount"), 0.0, 0.4))))

func stock_price(id: String) -> int:
	return _discounted(int(Catalog.STOCK[id].price))

func freight_limit() -> int:
	return mini(_world_count, FREIGHT_PRICES.size())

func freight_offer() -> Dictionary:
	var limit := freight_limit()
	if freight_rank >= limit:
		return _row("buy_freight_max", "Freight expansion · %d/%d" % [limit,limit],
			"+%d pack · +%d per bore" % [limit * PACK_PER_RANK, limit * HOPPER_PER_RANK], "Installed", false)
	var rank := freight_rank + 1
	var price := _discounted(FREIGHT_PRICES[freight_rank])
	var unlocked := _landings.size() >= rank
	var detail := "%d cr · +%d pack · +%d per bore" % [price, PACK_PER_RANK, HOPPER_PER_RANK]
	if not unlocked:
		detail += " · Land on %d/%d worlds" % [_landings.size(),rank]
	# Include the rank in the action so double-clicks cannot buy the next tier.
	var offer := _row("buy_freight_%d" % rank, "Freight expansion · %d/%d" % [rank,limit],
		detail, "Buy" if unlocked else "Locked", unlocked and credits >= price)
	offer.price = price
	return offer

## Commission pay after Trade and Base bonuses.
func contract_pay(id: String) -> int:
	return roundi(int(Catalog.CONTRACTS[id].pay) * (1.0 + maxf(0.0, stat("contract_bonus"))))

func _sale_value(id: String) -> int:
	return roundi(amount_of(id) * int(Catalog.ORES[id].price) * sale_multiplier(id))

func _market_rows() -> Array:
	var results: Array = []
	var total := cargo_value()
	results.append(_row("sell_all", "Sell entire cargo", "%d units · %d cr" % [cargo_used(), total], "Sell cargo", total > 0))
	for id in Catalog.ORES:
		var ore: Dictionary = Catalog.ORES[id]
		var value := _sale_value(id)
		var detail := "%d in cargo · %d cr base/unit · %d cr for lot" % [amount_of(id), ore.price, value]
		results.append(_row("sell_" + id, ore.name, detail, "Sell lot", value > 0))
	results.append(freight_offer())
	for id in Catalog.STOCK:
		var article: Dictionary = Catalog.STOCK[id]
		var price := stock_price(id)
		var detail := "%d cr" % price
		if price != int(article.price):
			detail += " (list %d cr)" % article.price
		var owned: bool = id == "hovercraft" and has_vehicle(id)
		if level < int(article.get("level",1)) and not owned:
			results.append(_row("buy_" + id, article.name, detail, "Level %d" % article.level, false))
			continue
		if id != "hovercraft":
			detail += " · %d on hand" % int(items.get(id, 0))
		results.append(_row("buy_" + id, article.name, detail, "Owned" if owned else "Buy", not owned and credits >= price))
	return results

func record_powered_cut(tool: String, raw: Dictionary) -> void:
	if not Catalog.TOOLS.has(tool) or not Catalog.TOOLS[tool].has("energy") or raw.is_empty():
		return
	_cut_profiles[tool] = true
	for ore in raw:
		_powered_units += maxi(0, int(raw[ore]))
		if tool == "resonance_drill" and int(raw[ore]) > 0 and Catalog.ORES.has(ore):
			_resonant_samples[ore] = true

func record_export(units: int) -> void:
	_freight_units += maxi(0, units)

func record_jump(source: int, dest: int) -> void:
	if _round_trip or source < 0 or dest < 0 or source == dest or maxi(source,dest) >= _world_count:
		return
	var route := "%d/%d" % [source,dest]
	if _phase_routes.has("%d/%d" % [dest,source]):
		_round_trip = true
		_phase_routes.clear()
	else:
		_phase_routes[route] = true

func _metric(id: String) -> int:
	match id:
		"powered_cut": return _powered_units
		"freight_units": return _freight_units
		"round_trip": return int(_round_trip)
		"resonant_samples": return _resonant_samples.size()
		"cut_profiles":
			var count := 0
			for tool in ["auger_drill","industrial_drill","laser_drill"]:
				count += int(_cut_profiles.has(tool))
			return count
		"outer_samples":
			var count := 0
			for ore in ["nickel","amber","iridium","aether"]:
				count += int(int(_lifetime_ores.get(ore,0)) > 0)
			return count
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
	return Catalog.RECIPES.has(id) and bool(_recipe_row(id).enabled)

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
	var detail := "%s · %s · %d cr + %d XP" % [quest.desc, progress, contract_pay(id), quest.xp]
	for kit in quest.get("kits",{}):
		detail += " · %d × %s" % [quest.kits[kit],Catalog.RECIPES[kit].name]
	if quest.has("perk"):
		detail += " · " + str(quest.perk)
	if _claimed.has(id):
		return _row(id, quest.name, detail, "Filed", false)
	if quest.has("previous") and not claimed(quest.previous):
		detail += " · File “%s” first" % Catalog.CONTRACTS[quest.previous].name
		return _row(id,quest.name,detail,"Prior commission",false)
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
				_remove_ore(ore, int(rec.cost[ore]))
			for part in rec.get("parts", {}):
				items[part] = int(items[part]) - int(rec.parts[part])
				if items[part] == 0:
					items.erase(part)
			if rec.get("equipment", false):
				_equipment[id] = true
				if Catalog.TOOLS.has(id):
					equip(id)
				_stats.clear()
			elif rec.has("outputs"):
				for kit in rec.outputs:
					items[kit] = int(items.get(kit, 0)) + int(rec.outputs[kit])
			else:
				var product: String = rec.get("product", id)
				items[product] = int(items.get(product, 0)) + int(rec.count)
			_batches += 1
			_gain_xp(6)
			return "Fabricated %s" % rec.name
		"research":
			var upgrade: Dictionary = Catalog.RESEARCH[id]
			credits -= int(upgrade.cost)
			_research[id] = true
			_stats.clear()
			_gain_xp(5)
			return "Installed %s" % upgrade.name
		"market":
			if id.begins_with("sell_"):
				var earned := 0
				var ore_id := id.trim_prefix("sell_")
				for ore in Catalog.ORES:
					if ore_id == "all" or ore_id == ore:
						earned += _sale_value(ore)
						_remove_ore(ore, amount_of(ore))
				credits += earned
				lifetime_credits += earned
				return "Sold cargo for %d cr" % earned
			if id.begins_with("buy_freight_"):
				credits -= int(selection.price)
				freight_rank += 1
				_stats.clear()
				return "Freight %d · +%d pack · +%d per bore" % [freight_rank, PACK_PER_RANK, HOPPER_PER_RANK]
			var purchase := id.trim_prefix("buy_")
			var article: Dictionary = Catalog.STOCK[purchase]
			credits -= stock_price(purchase)
			if purchase == "hovercraft":
				_equipment[purchase] = true
			else:
				items[purchase] = int(items.get(purchase, 0)) + 1
			return "Purchased %s" % article.name
		"contracts":
			var quest: Dictionary = Catalog.CONTRACTS[id]
			var pay := contract_pay(id)
			_claimed[id] = true
			for kit in quest.get("kits",{}):
				items[kit] = int(items.get(kit,0)) + int(quest.kits[kit])
			_stats.clear()
			credits += pay
			lifetime_credits += pay
			_gain_xp(int(quest.xp))
			if id == "atlas":
				return "System atlas complete! Awarded %d cr." % pay
			return "%s filed · +%d cr" % [quest.name, pay]
	return "Unavailable"

func serialize() -> Dictionary:
	return {
		"credits": credits, "xp": xp, "level": level, "cargo": cargo.duplicate(),
		"vehicle_cargo": vehicle_cargo.duplicate(), "selected_tool": _selected_tool,
		"tool_energy": tool_energy, "assay_remainder": _assay_remainder.duplicate(), "xp_remainder":_xp_remainder,
		"specialist": {"powered_units": _powered_units, "freight_units": _freight_units,
			"cut_profiles": _cut_profiles.duplicate(), "resonant_samples": _resonant_samples.duplicate(),
			"phase_routes": _phase_routes.duplicate(), "round_trip": _round_trip},
		"items": items.duplicate(), "equipment": _equipment.duplicate(), "research": _research.duplicate(),
		"claimed": _claimed.duplicate(), "landings": _landings.duplicate(), "samples": _samples.duplicate(),
		"best_cut": _best_cut.duplicate(), "lifetime_ores": _lifetime_ores.duplicate(), "batches": _batches,
		"lifetime_credits": lifetime_credits, "freight_rank": freight_rank,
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

func _restore_specialist(raw: Variant) -> void:
	var saved: Dictionary = raw if raw is Dictionary else {}
	_powered_units = maxi(0,int(saved.get("powered_units",0)))
	_freight_units = maxi(0,int(saved.get("freight_units",0)))
	_cut_profiles = _flags(saved.get("cut_profiles",{}),Catalog.TOOLS.keys())
	_resonant_samples = _flags(saved.get("resonant_samples",{}),Catalog.ORES.keys())
	_round_trip = saved.get("round_trip",false) == true
	_phase_routes.clear()
	var routes: Variant = saved.get("phase_routes",{})
	if routes is Dictionary and not _round_trip:
		for src in _world_count:
			for dst in _world_count:
				var route := "%d/%d" % [src,dst]
				if src != dst and routes.get(route,false) == true:
					_phase_routes[route] = true

func restore(data: Dictionary) -> void:
	credits = maxi(0, int(data.get("credits", 18)))
	# Saves from before the counter began start it at the credits on hand.
	var paid: Variant = data.get("lifetime_credits", credits)
	lifetime_credits = maxi(0, int(paid)) if (paid is int or paid is float) else credits
	level = maxi(1, int(data.get("level", 1)))
	xp = maxi(0, int(data.get("xp", 0)))
	var fraction: Variant = data.get("xp_remainder", 0.0)
	_xp_remainder = 0.0
	if (fraction is float or fraction is int) and fraction >= 0.0 and fraction < 1.0:
		_xp_remainder = float(fraction)
	_gain_xp(0)
	cargo = _counts(data.get("cargo", {}), Catalog.ORES.keys())
	vehicle_cargo = _counts(data.get("vehicle_cargo", {}), Catalog.ORES.keys())
	var kit_ids := []
	var equipment_ids := []
	for id in Catalog.RECIPES:
		if Catalog.RECIPES[id].get("equipment", false):
			equipment_ids.append(id)
		elif not Catalog.RECIPES[id].has("outputs"):
			kit_ids.append(id)
	# Older expeditions carried pneumatic sections. Each section becomes one belt kit.
	var inventory: Variant = data.get("items", {"dynamite": 1, "floor": 2, "wall": 2, "door": 1, "window": 1})
	items = _counts(inventory, kit_ids)
	var converted := int(_counts(inventory, ["pipe"]).get("pipe", 0))
	if converted > 0:
		items["belt"] = int(items.get("belt", 0)) + converted
	var equipment = data.get("equipment", {})
	_equipment = _flags(equipment, equipment_ids)
	var selected: String = str(data.get("selected_tool", ""))
	_selected_tool = selected if owns_tool(selected) else ""
	_assay_remainder.clear()
	var fractions: Variant = data.get("assay_remainder", {})
	if fractions is Dictionary:
		for id in Catalog.ORES:
			if fractions.get(id) is float or fractions.get(id) is int:
				_assay_remainder[id] = clampf(float(fractions[id]), 0.0, 0.999999)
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
	var rank: Variant = data.get("freight_rank", 0)
	freight_rank = clampi(int(rank), 0, mini(_landings.size(), freight_limit())) if rank is int or rank is float else 0
	_stats.clear()
	tool_energy = clampf(float(data.get("tool_energy", stat("tool_capacity"))), 0.0, stat("tool_capacity"))
	_restore_specialist(data.get("specialist", {}))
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
