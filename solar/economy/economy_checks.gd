extends RefCounted

const Progression = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")

static func run(check: Callable) -> void:
	preload("res://solar/economy/technology_checks.gd").run(check)
	_freight(check)
	var pace := Progression.new()
	pace.gain_xp(390)
	check.call(pace.level == 6 and pace.xp == 0 and pace.xp_next() == 148, "the first five level costs still total 390 XP before progression slows")
	pace.gain_xp(9610)
	check.call(pace.level >= 15 and pace.level <= 17, "10,000 XP reaches advanced research without racing past it (level %d)" % pace.level)
	pace.restore({"level":132, "xp":2300})
	check.call(pace.level == 132 and pace.xp == 2300, "returning miners keep levels and banked XP above the research tree")
	var state := Progression.new()
	check.call(state.has_vehicle("shuttle") and not state.has_vehicle("hovercraft") and state.tool_id() == "pick", "solar expedition starts with a shuttle and survey pick")
	check.call(state.rows("research").size() == Catalog.RESEARCH.size() and state.rows("contracts").size() == Catalog.CONTRACTS.size(), "research and survey terminals list every entry")
	var start := state.serialize()
	check.call(state.perform("craft", "bore_drill") == "Unavailable" and state.perform("market", "buy_hovercraft") == "Unavailable" and state.perform("craft", "unknown") == "Unavailable" and state.serialize() == start, "unaffordable, locked and stale actions preserve balances")
	check.call(state.consume("dynamite") and not state.consume("dynamite"), "a charge cannot be consumed twice")

	state.visit(0)
	var visit_xp := state.xp
	state.visit(0)
	check.call(state.xp == visit_xp, "repeat landings do not farm discovery experience")
	state.collect({"stone": 5, "iron": 3}, 0)
	check.call(state.perform("contracts", "first_cut") != "Unavailable", "an eight-unit starter cut qualifies for the first contract")
	var balance := state.credits
	check.call(state.perform("contracts", "first_cut") == "Unavailable" and state.credits == balance, "an assay contract pays only once")
	state.collect({"stone": 3}, 0)
	check.call(state.perform("craft", "alloy_pick") != "Unavailable" and state.tool_id() == "alloy_pick" and state.stat("radius") > 1.55, "a starter-surface vein can supply a permanent alloy pickaxe")
	check.call(state.perform("craft", "alloy_pick") == "Unavailable", "permanent equipment cannot be fabricated twice")

	state.collect({"stone": 200, "quartz": 3}, 0)
	check.call(state.cargo_used() == 120 and state.cargo.get("quartz", 0) == 3 and not state.can_mine(), "an oversized cut keeps the valuable gems and respects the larger starting backpack")
	var free_atlas := state.atlas_complete()
	check.call(not free_atlas and state.perform("contracts", "atlas") == "Unavailable", "the atlas requires samples from all five planets")
	balance = state.credits
	state.perform("market", "sell_quartz")
	check.call(state.credits == balance + 45 and state.cargo_used() == 117, "selling one gem lot pays its assay price and keeps other ores")
	state.perform("market", "sell_all")
	check.call(state.can_mine() and state.cargo_used() == 0 and state.tool_id() == "alloy_pick", "selling the entire hold immediately frees more mining capacity")
	check.call(state.perform("research", "harmonics") == "Unavailable" and state.perform("research", "edge") != "Unavailable", "research enforces prerequisites and unlocks the first branch from mined credits")

	var returning := Progression.new()
	returning.restore({"equipment":{"bore_drill":true}, "selected_tool":"bore_drill", "level":2})
	check.call(returning.tool_id() == "bore_drill" and returning.tool_energy_cost() > 0.0, "a returning drill owner keeps the equipped tool without new prerequisites")
	state.collect({"iron":20},0)
	state.perform("market","sell_all")
	check.call(state.perform("research","powered_spindles") != "Unavailable" and state.perform("craft","bore_drill") == "Unavailable", "first-world mining buys powered spindle research and the broad drill still needs an auger")

	# Follow the public fabrication path from the alloy pick to the prism cutter.
	var fabricated := true
	for id in ["floor", "wall", "door", "window", "dynamite", "hovercraft", "extractor", "liner", "auger_drill", "bore_drill", "prism_drill"]:
		var recipe: Dictionary = Catalog.RECIPES[id]
		if id == "prism_drill":
			for body in range(1,5):
				state.visit(body)
				state.collect({"stone":1},body)
			state.collect({"crystal": 3}, 1)
			state.collect({"prism": 1}, 2)
			state.perform("contracts", "prospector")
			state.perform("contracts", "visitor")
			state.perform("contracts", "rime")
			state.perform("contracts", "sun")
		var before := int(state.items.get(id, 0))
		state.collect(recipe.cost, 0 if id != "prism_drill" else 2)
		fabricated = state.perform("craft", id) != "Unavailable" and fabricated
		if recipe.get("equipment", false) == false:
			fabricated = int(state.items.get(id, 0)) == before + int(recipe.count) and fabricated
	check.call(fabricated and state.tool_id() == "prism_drill" and state.has_vehicle("hovercraft"), "the original crafting recipes remain attainable through public mining, leveling and fabrication")
	check.call(state.perform("contracts", "atlas") != "Unavailable" and state.atlas_complete(), "visiting, sampling and finding a deep prism completes the system atlas")
	check.call(state.perform("contracts", "builder") != "Unavailable", "multiple fabrication batches earn the local maker contract")
	check.call(state.perform("contracts", "remnant") == "Unavailable", "late reclamation rewards remain locked before excavating a planet")
	state.record_excavation(1, 0.96)
	state.record_excavation(1, 0.03)
	var cut_rewards := true
	for claim_id in ["deep_cut", "pit", "hemisphere", "remnant"]:
		cut_rewards = state.perform("contracts", claim_id) != "Unavailable" and cut_rewards
	check.call(cut_rewards, "reclamation contracts track the furthest actual excavation and award each tier")

	var initial_speed := state.stat("ship_speed")
	var installed := true
	for id in Catalog.STARTER_RESEARCH:
		if id != "edge":
			# Late research is funded by return trips to the deep Cinder deposits.
			for shipment in 8:
				if state.credits >= int(Catalog.RESEARCH[id].cost) and state.level >= int(Catalog.RESEARCH[id].level):
					break
				state.collect({"prism": 12, "gold": 15, "stone": 15}, 2)
				state.perform("market", "sell_all")
			installed = state.perform("research", id) != "Unavailable" and installed
	check.call(installed and state.stat("ship_speed") > initial_speed and state.stat("cargo_capacity") == 285 and state.stat("cooldown") < 0.3 and state.stat("bore_capacity") == 52 and state.stat("bore_interval") < 1.7, "all original research nodes can be installed in order and affect gameplay")
	state.collect({"prism": 12}, 2)
	state.perform("market", "sell_all")
	var purchased := true
	for id in ["floor", "wall", "window", "door", "dynamite", "extractor"]:
		var before := int(state.items.get(id, 0))
		purchased = state.perform("market", "buy_" + id) != "Unavailable" and int(state.items.get(id, 0)) == before + 1 and purchased
	check.call(purchased and state.perform("market", "buy_hovercraft") == "Unavailable", "the terminal stocks all construction kits and charges and rejects a duplicate hovercraft")
	var buyer := Progression.new()
	buyer.collect({"quartz": 60}, 0)
	buyer.perform("market", "sell_all")
	check.call(buyer.perform("market","buy_hovercraft") == "Unavailable" and buyer.credits >= 800, "the hull purchase also requires level three")
	buyer.collect({"iron": 60}, 0)
	buyer.perform("market", "sell_all")
	check.call(buyer.perform("market", "buy_hovercraft") != "Unavailable" and buyer.has_vehicle("hovercraft"), "selling a gem lot can fund the hovercraft without fabricating it")

	var stored := state.serialize()
	var reloaded := Progression.new()
	reloaded.restore(JSON.parse_string(JSON.stringify(stored)))
	var previous := Progression.new()
	previous.restore({"equipment":{"rover":true},"research":{"tracks":true,"axles":true},"claimed":{"atlas":true},"landings":{"0":true,"2":true}})
	check.call(previous.has_vehicle("hovercraft") and previous.installed("hover_vector") and previous.atlas_complete(),"legacy rover ownership and its upgrades transfer into the hovercraft tree; completed atlases remain filed")
	check.call(state.stat("hover_speed") > 12.0 and state.stat("hover_radius") > 3.6 and state.stat("hover_reach") > 8 and state.stat("hover_cycle") < .50,"specializing the surface craft improves handling, cutter reach and throughput")
	check.call(reloaded.serialize() == stored and reloaded.tool_id() == "prism_drill" and reloaded.atlas_complete(), "JSON save round-trip preserves cargo, kits, equipment, research, contracts and level")

static func _freight(check: Callable) -> void:
	var eco := Progression.new()
	eco.set_world_count(9)
	eco.credits = 1300000
	var first: String = eco.freight_offer().id
	check.call(eco.perform("market",first) == "Unavailable", "freight ranks require distinct landings even with enough money")
	eco.visit(0)
	eco.credits = 3999
	check.call(eco.perform("market",first) == "Unavailable" and eco.credits == 3999, "freight rejects an unaffordable rank without charging")
	eco.credits = 1300000
	var all_paid := true
	for i in 9:
		eco.visit(i)
		var offer := eco.freight_offer()
		var balance := eco.credits
		var income := eco.lifetime_credits
		if not offer.enabled or eco.perform("market",offer.id) == "Unavailable":
			all_paid = false
			break
		eco.visit(i)
		all_paid = all_paid and balance - eco.credits == offer.price and eco.lifetime_credits == income
		all_paid = all_paid and eco.hold_capacity() == 120 + 60 * (i+1) and eco.stat("bore_capacity") == 16 + 8 * (i+1)
		all_paid = all_paid and not eco.freight_offer().enabled and eco.perform("market",offer.id) == "Unavailable"
		if i == 0:
			eco.visit(1)
			check.call(eco.freight_offer().enabled and eco.perform("market",first) == "Unavailable", "a stale rank cannot spend credits on its unlocked successor")
	check.call(all_paid and eco.credits == 0 and eco.freight_rank == 9 and eco.next_landing_xp() == 0, "nine freight ranks cost 1.3M and increase both live capacities exactly once per world")
	var equivalent := Progression.new()
	equivalent.gain_xp(9072)
	check.call(eco.level == equivalent.level and eco.xp == equivalent.xp, "only first landings award the nine discovery grants")
	var packed := eco.serialize()
	eco.restore(JSON.parse_string(JSON.stringify(packed)))
	check.call(eco.freight_rank == 9 and eco.collect({"stone":800},0).stone == 660 and not eco.can_mine(), "a restored freight pack collects up to its new limit")
	eco.restore({"landings":{"0":true}, "research":{"market_contacts":true}})
	check.call(eco.freight_rank == 0 and eco.hold_capacity() == 120 and eco.freight_offer().price == 3600, "a legacy slot keeps landing eligibility and trade discounts without inheriting freight")
	eco.restore({"landings":{"0":true}, "freight_rank":55})
	check.call(eco.freight_rank == 1 and eco.stat("bore_capacity") == 24, "invalid stored ranks are bounded by real landings")
