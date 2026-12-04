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

static func run(check: Callable) -> void:
	_contracts(check)
	var state := Progression.new()
	state.restore({"credits": 300000, "level": 24, "equipment":{"hovercraft": true}})
	var counts := {}
	for id in Catalog.RESEARCH:
		var group := TreeMap.group_for(id)
		counts[group] = int(counts.get(group,0)) + 1
	var populated := counts.size() == 11
	for group in TreeMap.GROUPS:
		populated = populated and int(counts.get(group,0)) >= 4
	check.call(populated and Catalog.RESEARCH.size() >= 80, "all eleven research disciplines have multiple real specializations")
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
	for id in ["frame_pack","pack_press","pod","pod_extender","alloy_pick","bore_drill","industrial_drill","laser_drill","plasma_drill","resonance_drill"]:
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
