extends RefCounted
const Catalog = preload("res://solar/economy/catalog.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Head = preload("res://solar/economy/excavation_head.gd")
const TreeMap = preload("res://solar/ui/skill_map.gd")

class CutFixture extends RefCounted:
	var points := []
	var empty := false
	func mine_stroke(_body: int, positions: PackedVector3Array, _radius: float, _report: Dictionary) -> Dictionary:
		points.assign(positions)
		return {} if empty else {"iron": 2 * positions.size()}

static func _contracts(check: Callable) -> void:
	var eco := Progression.new()
	eco.set_world_count(9)
	eco.record_export(64)
	eco.record_powered_cut("pick",{"iron":500})
	check.call(eco.metric("powered_cut") == 0 and eco.perform("contracts","freight_commission") == "Unavailable","having a working freight line preserves its progress while earlier specialist qualifications are open")
	eco.record_powered_cut("bore_drill",{"iron":240})
	var before := int(eco.items.get("extractor",0))
	var filed := eco.perform("contracts","field_trial") != "Unavailable"
	filed = filed and eco.perform("contracts","freight_commission") != "Unavailable"
	check.call(filed and eco.items.extractor == before + 1 and eco.items.belt == 4 and eco.perform("contracts","field_trial") == "Unavailable","specialist awards grant working equipment exactly once")
	for tool in ["auger_drill","laser_drill","industrial_drill"]:
		eco.record_powered_cut(tool,{"stone":1})
	var recharge := eco.stat("tool_recharge")
	check.call(eco.perform("contracts","cutting_lab") != "Unavailable" and eco.stat("tool_recharge") == recharge + 2,"proving three distinct heads permanently improves tool recharge")
	eco.record_jump(1,1)
	eco.record_jump(0,1)
	eco.record_jump(0,1)
	eco.record_jump(1,2)
	var restored := Progression.new()
	restored.set_world_count(9)
	restored.restore(eco.serialize())
	check.call(restored.metric("round_trip") == 0 and restored.metric("freight_units") == 64 and restored.metric("cut_profiles") == 3,"individual specialist milestones and an outbound phase route survive a reload")
	restored.record_jump(1,0)
	check.call(restored.perform("contracts","phase_courier") != "Unavailable" and restored.items.teleporter == 1,"a verified return trip to the origin's phase pad awards a third relay kit")
	restored.collect({"nickel":1,"amber":1,"iridium":1,"aether":1},8)
	check.call(restored.perform("contracts","outer_assays") != "Unavailable" and restored.items.waveguide == 1,"four separate mineral assays award a waveguide and pressure vessel")
	restored.record_powered_cut("resonance_drill",{"stone":10,"iron":4,"gold":1,"aether":1})
	var storage := restored.stat("storage_capacity")
	check.call(restored.perform("contracts","reclamation_fellow") != "Unavailable" and restored.stat("storage_capacity") == storage + 300 and not restored.atlas_complete(),"the optional fellowship extends base storage independently of the atlas")

## The discipline expansion: new bonus keys reach the market, contracts, assays and XP,
## and saves from before the expansion load with every new node locked.
static func _expansion(check: Callable) -> void:
	var Expansion = preload("res://solar/economy/research_expansion.gd")
	var known := {}
	for table in [Catalog.STARTER_RESEARCH, Catalog.Technology.RESEARCH]:
		for id in table:
			known[id] = true
	var ordered := true
	for id in Expansion.RESEARCH:
		if known.has(id):
			ordered = false
		for parent in Expansion.RESEARCH[id].get("requires", []):
			ordered = ordered and known.has(parent) and int(Catalog.RESEARCH[parent].level) <= int(Expansion.RESEARCH[id].level)
		known[id] = true
	check.call(ordered, "expansion research never reuses an id and only requires earlier, lower-level nodes")
	var old := Progression.new()
	old.restore({"credits": 500, "research": {"edge": true, "assay": true, "not_a_node": true}})
	var locked := old.installed("edge") and old.installed("assay") and not old.installed("not_a_node")
	for id in Expansion.RESEARCH:
		locked = locked and not old.installed(id)
	check.call(locked and old.stat("xp_bonus") == 0.0 and old.stock_price("dynamite") == int(Catalog.STOCK.dynamite.price), "a save from before the expansion keeps its research and loads every new node locked")
	var eco := Progression.new()
	eco.credits = 100000
	eco.level = 30
	eco.collect({"gold": 10}, 0)
	var dynamite := eco.stock_price("dynamite")
	for id in ["pannier", "assay", "market_contacts", "contract_brokers", "quartermaster"]:
		eco.perform("research", id)
	check.call(eco.stock_price("dynamite") == roundi(Catalog.STOCK.dynamite.price * 0.75) and eco.stock_price("dynamite") < dynamite, "trade discounts lower station stock prices (%d → %d cr)" % [dynamite, eco.stock_price("dynamite")])
	var credits := eco.credits
	eco.perform("market", "buy_dynamite")
	check.call(credits - eco.credits == eco.stock_price("dynamite"), "buying stock charges the discounted price")
	credits = eco.credits
	eco.perform("contracts", "first_cut")
	check.call(eco.credits - credits == roundi(Catalog.CONTRACTS.first_cut.pay * 1.15), "commission brokers raise the pay of a filed contract")
	var xp_eco := Progression.new()
	var plain := Progression.new()
	xp_eco.credits = 1000
	xp_eco.perform("research", "field_notes")
	xp_eco.collect({"iron": 40}, 0)
	plain.collect({"iron": 40}, 0)
	check.call(xp_eco.xp + xp_eco.level * 1000 > plain.xp + plain.level * 1000, "field notebooks earn more experience from the same ore")
	var single := Progression.new()
	var batch := Progression.new()
	for eco_xp in [single, batch]:
		eco_xp.credits = 1000
		eco_xp.perform("research", "field_notes")
		eco_xp.collect({"iron": 1}, 0)
	for i in 20:
		single.collect({"iron": 1}, 0)
	batch.collect({"iron": 20}, 0)
	check.call(single.xp == batch.xp and single.level == batch.level, "bonus experience does not depend on how ore is batched")
	var resumed := Progression.new()
	resumed.restore(single.serialize())
	for ledger in [single,resumed]:
		ledger.collect({"iron":3},0)
	check.call(single.xp == resumed.xp, "a reload keeps fractional ore experience until the next full point")
	resumed.collect({"iron":7},0)
	resumed.restore({"research":{"field_notes":true}})
	resumed.collect({"iron":1},0)
	check.call(resumed.xp == 7, "switching to a legacy slot cannot carry fractional XP from another expedition")
	var geo := Progression.new()
	geo.credits = 100000
	geo.level = 30
	for id in ["field_notes", "core_sampler", "spectral_sorting"]:
		geo.perform("research", id)
	var cut := geo.assay_cut({"gold": 100, "iron": 100})
	check.call(cut.gold == 114 and cut.iron == 104, "spectral sorting recovers extra concentrate only from rare ores (gold %d, iron %d)" % [cut.gold, cut.iron])
	for id in ["pannier", "rack", "assay", "exchange", "drive", "freight", "syndicate", "bulk_brokerage", "gem_futures"]:
		geo.perform("research", id)
	check.call(is_equal_approx(geo.sale_multiplier("gold") - geo.sale_multiplier("iron"), 0.15), "the gem futures desk adds a premium only to ores worth 30 cr or more")
	var power := Progression.new()
	power.credits = 100000
	power.level = 30
	var cell := power.stat("tool_capacity")
	for id in ["cell_casing", "fast_contacts", "load_balancing", "dense_cells"]:
		power.perform("research", id)
	check.call(power.stat("tool_capacity") == cell + 50 and power.research_count() == 4, "power systems research enlarges the tool cell")

static func run(check: Callable) -> void:
	_contracts(check)
	_expansion(check)
	var state := Progression.new()
	state.restore({"credits": 300000, "level": 24, "equipment":{"hovercraft": true}})
	var counts := {}
	for id in Catalog.RESEARCH:
		var group := TreeMap.group_for(id)
		counts[group] = int(counts.get(group,0)) + 1
	# "Weapons" is the gun's own discipline; the other fourteen must stay populated.
	var populated := TreeMap.GROUPS.size() == 15 and TreeMap.GROUPS[0] == "Weapons"
	for group in counts:
		populated = populated and TreeMap.GROUPS.has(group)
	for group in TreeMap.GROUPS:
		populated = populated and int(counts.get(group,0)) >= 4
	check.call(populated and Catalog.RESEARCH.size() >= 140, "all fifteen research disciplines have multiple real specializations")
	var reachable := true
	for id in Catalog.RESEARCH:
		var entry: Dictionary = Catalog.RESEARCH[id]
		if entry.has("sample") and state.metric(entry.sample) == 0:
			reachable = reachable and state.perform("research", id) == "Unavailable"
			state.collect({entry.sample:1}, 0)
		if state.perform("research",id) == "Unavailable":
			reachable = false
			push_warning("Blocked research path: %s" % id)
	check.call(reachable, "all research paths resolve and discovery-gated technologies require real ore samples")
	# Fabricate in dependency order using the same transactions as the workshop.
	var built := true
	for id in ["frame_pack","pack_press","pod","pod_extender","alloy_pick","auger_drill","bore_drill","industrial_drill","laser_drill","plasma_drill","resonance_drill"]:
		var recipe: Dictionary = Catalog.RECIPES[id]
		for part in recipe.get("parts",{}):
			while int(state.items.get(part,0)) < int(recipe.parts[part]):
				state.collect(Catalog.RECIPES[part].cost,0)
				if state.perform("craft",part) == "Unavailable":
					built = false
					break
		state.collect(recipe.cost,0)
		built = state.perform("craft",id) != "Unavailable" and built
	check.call(built and state.tool_id() == "resonance_drill", "multi-stage workshop fabrication consumes real components through the planetary resonator")
	check.call(state.stat("cargo_capacity") >= 700 and state.stat("vehicle_capacity") >= 680, "frames, stacking sleeves and compression expand backpack and distinct mounted cargo capacity")
	state.perform("market","sell_all")
	state.vehicle_access = true
	var pack_size := int(state.stat("cargo_capacity"))
	state.collect({"gold":pack_size + 40},1)
	check.call(state.vehicle_load() == 40 and state.amount_of("gold") == pack_size + 40,"mounted cargo starts receiving overflow when the backpack fills")
	state.vehicle_access = false
	state.perform("market","sell_all")
	check.call(state.vehicle_load() == 40 and state.amount_of("gold") == 0,"unmounted market sales leave the parked vehicle cargo intact")
	var restored := Progression.new()
	restored.restore(state.serialize())
	restored.vehicle_access = true
	check.call(restored.vehicle_load() == 40 and restored.perform("market","sell_gold") != "Unavailable" and restored.vehicle_load() == 0, "returning to a saved vehicle exposes its stored ore to the market")
	var cuts := CutFixture.new()
	var energy := state.tool_energy
	var ore := Head.excavate(cuts,state,0,Vector3.UP*5,Vector3.UP,Vector3.RIGHT,false,false,{})
	check.call(cuts.points.size() == 4 and cuts.points[3].y < cuts.points[0].y and ore.iron >= 8 and state.tool_energy < energy, "a resonator consumes charge and excavates four pockets into the face")
	state.equip("plasma_drill")
	cuts.points.clear()
	Head.excavate(cuts,state,0,Vector3.UP*5,Vector3.UP,Vector3.RIGHT,false,false,{})
	check.call(cuts.points.size() == 3 and cuts.points[1].x * cuts.points[2].x < 0.0, "the plasma head widens a face sideways")
	cuts.empty = true
	energy = state.tool_energy
	Head.excavate(cuts,state,0,Vector3.UP*5,Vector3.UP,Vector3.RIGHT,false,false,{})
	check.call(is_equal_approx(energy,state.tool_energy), "an exhausted pocket consumes no tool charge or resources")
	state.recharge(120)
	check.call(is_equal_approx(state.tool_energy,state.stat("tool_capacity")), "field capacitors recharge only to capacity")
	state.equip("pick")
	check.call(state.tool_id() == "pick" and state.tool_energy_cost() == 0.0, "pilots can switch back to an unpowered pick in the workshop")
