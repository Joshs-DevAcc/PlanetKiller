extends RefCounted

# Raw assay lots. Prices are credits per unit at any ship terminal.
const Technology = preload("res://solar/economy/technology.gd")
const Blueprints = preload("res://solar/industry/blueprints.gd")
const Expansion = preload("res://solar/economy/research_expansion.gd")
const BaseKits = preload("res://solar/industry/base_kits.gd")
const Arsenal = preload("res://solar/economy/arsenal.gd")

## Ores at or above this price count as rare for Geology and Trade research.
const RARE_PRICE := 30

const ORES := {
	"stone": {"name": "Basalt", "price": 2},
	"iron": {"name": "Iron", "price": 5},
	"copper": {"name": "Copper", "price": 7},
	"quartz": {"name": "Rose quartz", "price": 15},
	"cobalt": {"name": "Cobalt", "price": 19},
	"crystal": {"name": "Rime crystal", "price": 31},
	"gold": {"name": "Gold", "price": 35},
	"prism": {"name": "Solar prism", "price": 70},
	"nickel": {"name": "Deep nickel", "price": 27},
	"amber": {"name": "Alien amber", "price": 43},
	"iridium": {"name": "Iridium", "price": 65},
	"aether": {"name": "Aether crystal", "price": 96},
}

const BASE_STATS := {
	"radius": 1.55, "reach": 5.0, "cooldown": 0.44, "cargo_capacity": 120.0,
	"tool_capacity": 75.0, "tool_recharge": 7.0, "tool_efficiency": 1.0,
	"jet_efficiency": 1.0, "jet_speed": 6.2, "jet_turn": 0.0, "jet_brake": 0.0,
	"jet_stability": 0.0, "jet_vector": 0.0, "jet_hover": 0.0, "walk_speed": 5.4,
	"sprint_bonus": 0.0, "jump_bonus": 0.0, "ship_brake": 0.0,
	"bore_efficiency": 1.0, "bore_output": 1.0, "freight_rate": 1.0, "storage_capacity": 96.0,
	"freight_velocity": 1.0, "bore_void_limit": 3.0, "bore_recharge": 0.22,
	"jet_force": 17.0, "jet_capacity": 6.5, "jet_recharge": 0.85,
	"hover_speed": 4.1, "hover_height": 1.45, "hover_accel": 8.0,
	"hover_radius": 1.05, "hover_reach": 4.4, "hover_cycle": 0.82, "ship_speed": 48.0, "blast_radius": 4.8, "sale_bonus": 0.0,
	"bore_interval": 3.6, "bore_capacity": 16.0, "bore_width": 8.0,
	"xp_bonus": 0.0, "stock_discount": 0.0, "contract_bonus": 0.0, "rare_recovery": 0.0, "rare_sale": 0.0,
	"suit_integrity": 100.0, "suit_regen": 6.0, "suit_regen_delay": 5.0, "suit_armor": 0.0,
	"pistol_damage": 14.0, "pistol_rate": 3.0, "pistol_range": 22.0,
	"pistol_capacity": 10.0, "pistol_reload": 1.4, "pistol_chain": 0.0, "pistol_stun": 0.0,
	"pistol_bore": 0.0, "pistol_bounty": 0.0, "grapple_range": 0.0, "grapple_speed": 0.0,
}

const TOOL_ORDER := ["pick", "alloy_pick", "auger_drill", "bore_drill", "prism_drill", "industrial_drill", "laser_drill", "plasma_drill", "resonance_drill"]
const STARTER_TOOLS := {
	"pick": {"name": "Survey pick", "bonus": {}},
	"alloy_pick": {"name": "Alloy pickaxe", "bonus": {"radius": 0.25, "reach": 0.4}},
	"bore_drill": {"name": "Bore drill", "energy": 3.65, "bonus": {"radius": 0.60, "cooldown": -0.10}},
	"prism_drill": {"name": "Prism drill", "energy": 4.7, "bonus": {"radius": 0.95, "cooldown": -0.14, "reach": 0.8}},
}

# Recipes consume ore directly from cargo. Permanent equipment equips on fabrication.
const STARTER_RECIPES := {
	"floor": {"name": "Deck panels", "desc": "Two flat foundation panels", "cost": {"stone": 3}, "count": 2},
	"wall": {"name": "Bulkheads", "desc": "Two solid wall panels", "cost": {"stone": 4, "iron": 1}, "count": 2},
	"door": {"name": "Airlock door", "desc": "A hinged entrance for an outpost", "cost": {"stone": 2, "copper": 1}, "count": 1},
	"window": {"name": "Observation window", "desc": "A framed pane for the view", "cost": {"stone": 2, "quartz": 1}, "count": 1},
	"dynamite": {"name": "Flux dynamite", "desc": "Single-use mining charge", "cost": {"stone": 2, "copper": 1}, "count": 1},
	"alloy_pick": {"name": "Alloy pickaxe", "desc": "Wider cut and longer reach", "cost": {"stone": 8, "iron": 3}, "equipment": true},
	"hovercraft": {"name": "Skimrunner hovercraft", "desc": "A surface skimmer with independent lift and a light cutter. V deploys it.", "cost": {"stone": 20, "iron": 12, "copper": 8, "quartz": 4}, "level": 3, "equipment": true},
	"extractor": {"name": "Automatic bore", "desc": "Key 8 deploys a surface rig; collect its hopper with RMB", "cost": {"stone": 8, "iron": 5, "copper": 4}, "level": 2, "count": 1},
	"bore_drill": {"name": "Bore drill", "desc": "Faster excavation with a broad cutter", "cost": {"iron": 12, "copper": 8, "quartz": 4}, "level": 4, "requires": "auger_drill", "equipment": true},
	"prism_drill": {"name": "Prism drill", "desc": "A broad, fast cutter powered by its prism core", "cost": {"cobalt": 5, "crystal": 3, "gold": 3, "prism": 1}, "level": 4, "requires": "bore_drill", "equipment": true},
}

# Shop equipment and consumables. Ore prices and purchases intentionally use different markets.
const STARTER_STOCK := {
	"dynamite": {"name": "Flux dynamite", "price": 22},
	"floor": {"name": "Deck panel", "price": 12},
	"wall": {"name": "Bulkhead", "price": 15},
	"door": {"name": "Airlock door", "price": 24},
	"window": {"name": "Observation window", "price": 30},
	"hovercraft": {"name": "Skimrunner hovercraft", "price": 800, "level": 3},
	"extractor": {"name": "Automatic bore", "price": 220},
}

# Each entry improves a stat used during actual play. Prerequisites may cross disciplines.
const STARTER_RESEARCH := {
	"edge": {"name": "Carbide edge", "branch": "Excavation", "desc": "+0.22 m cut radius", "level": 1, "cost": 32, "bonus": {"radius": 0.22}},
	"handle": {"name": "Telescopic grip", "branch": "Excavation", "desc": "+1.2 m tool reach", "level": 2, "cost": 105, "requires": ["edge"], "bonus": {"reach": 1.2}},
	"bearings": {"name": "Sealed bearings", "branch": "Excavation", "desc": "Cuts cycle 0.05 s faster", "level": 2, "cost": 180, "requires": ["edge"], "bonus": {"cooldown": -0.05}},
	"harmonics": {"name": "Resonant cutter", "branch": "Excavation", "desc": "+0.45 m cut radius", "level": 5, "cost": 2800, "requires": ["handle", "bearings"], "bonus": {"radius": 0.45}},
	"pannier": {"name": "Cargo panniers", "branch": "Logistics", "desc": "+30 cargo units", "level": 1, "cost": 28, "bonus": {"cargo_capacity": 30.0}},
	"rack": {"name": "Stacking racks", "branch": "Logistics", "desc": "+65 cargo units", "level": 2, "cost": 190, "requires": ["pannier"], "bonus": {"cargo_capacity": 65.0}},
	"assay": {"name": "Field assayer", "branch": "Trade", "desc": "+15% ore sale value", "level": 2, "cost": 145, "requires": ["pannier"], "bonus": {"sale_bonus": 0.15}},
	"exchange": {"name": "Exchange charter", "branch": "Trade", "desc": "+20% ore sale value", "level": 6, "cost": 4100, "requires": ["assay", "rack"], "bonus": {"sale_bonus": 0.20}},
	"baffles": {"name": "Tank baffles", "branch": "Flight", "desc": "+2.5 s jetpack fuel", "level": 1, "cost": 38, "bonus": {"jet_capacity": 2.5}},
	"nozzles": {"name": "Vector nozzles", "branch": "Flight", "desc": "+4 m/s² jetpack thrust", "level": 2, "cost": 280, "requires": ["baffles"], "bonus": {"jet_force": 4.0}},
	"intake": {"name": "Recuperator", "branch": "Flight", "desc": "+0.55 fuel regenerated per second", "level": 2, "cost": 260, "requires": ["baffles"], "bonus": {"jet_recharge": 0.55}},
	"tanks": {"name": "Expedition tanks", "branch": "Flight", "desc": "+5 s jetpack fuel", "level": 5, "cost": 2550, "requires": ["intake", "nozzles"], "bonus": {"jet_capacity": 5.0}},
	"drive": {"name": "Transfer thrusters", "branch": "Vehicles", "desc": "+18 m/s shuttle speed", "level": 1, "cost": 65, "bonus": {"ship_speed": 18.0}},
	"vector": {"name": "Long-haul engines", "branch": "Vehicles", "desc": "+32 m/s shuttle speed", "level": 5, "cost": 2900, "requires": ["drive", "nozzles"], "bonus": {"ship_speed": 32.0}},
	"hover_skirt": {"name": "Contour suspension", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "Float 0.45 m higher over broken ground", "level": 3, "cost": 80, "bonus": {"hover_height": 0.45}},
	"hover_impeller": {"name": "Ducted impellers", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+3 m/s surface speed", "level": 3, "cost": 160, "requires": ["hover_skirt"], "bonus": {"hover_speed": 3.0}},
	"hover_coils": {"name": "Lift compensators", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+0.65 m clearance and quicker acceleration", "level": 4, "cost": 330, "requires": ["hover_impeller"], "bonus": {"hover_height": 0.65, "hover_accel": 5.0}},
	"hover_vector": {"name": "Vector vanes", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+6 m/s surface speed and faster braking", "level": 5, "cost": 850, "requires": ["hover_coils"], "bonus": {"hover_speed": 6.0, "hover_accel": 6.0}},
	"hover_splitter": {"name": "Twin scarifiers", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+0.85 m cutter radius", "level": 3, "cost": 190, "requires": ["hover_skirt"], "bonus": {"hover_radius": 0.85}},
	"hover_gimbal": {"name": "Survey gimbal", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+3 m reach and faster cutter cycles", "level": 4, "cost": 410, "requires": ["hover_splitter"], "bonus": {"hover_reach": 3.0, "hover_cycle": -0.16}},
	"hover_discharge": {"name": "Overburden chute", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+1 m cutter radius. Excess spoil is discarded when the hold fills.", "level": 5, "cost": 770, "requires": ["hover_gimbal"], "bonus": {"hover_radius": 1.0}},
	"hover_survey_array": {"name": "Resonance array", "branch": "Hovercraft", "equipment": "hovercraft", "desc": "+0.8 m cutter radius, +2 m reach and faster cycling", "level": 6, "cost": 1400, "requires": ["hover_discharge", "hover_vector"], "bonus": {"hover_radius": 0.8, "hover_reach": 2.0, "hover_cycle": -0.18}},
	"charge": {"name": "Flux lens", "branch": "Demolition", "desc": "+1 m dynamite cut radius", "level": 2, "cost": 175, "requires": ["edge"], "bonus": {"blast_radius": 1.0}},
	"lattice": {"name": "Prismatic lens", "branch": "Demolition", "desc": "+1.5 m dynamite cut radius", "level": 7, "cost": 5600, "requires": ["charge", "harmonics"], "bonus": {"blast_radius": 1.5}},
	"indexer": {"name": "Indexing motor", "branch": "Automation", "desc": "Bores cycle 0.7 s faster", "level": 2, "cost": 115, "requires": ["edge"], "bonus": {"bore_interval": -0.7}},
	"chutes": {"name": "Split-feed chutes", "branch": "Automation", "desc": "+12 hopper units per bore", "level": 2, "cost": 95, "requires": ["pannier"], "bonus": {"bore_capacity": 12.0}},
	"auger": {"name": "Twin-flight auger", "branch": "Automation", "desc": "Bores cycle 0.7 s faster", "level": 4, "cost": 760, "requires": ["indexer", "bearings"], "bonus": {"bore_interval": -0.7}},
	"hoppers": {"name": "Elevator hoppers", "branch": "Automation", "desc": "+24 hopper units per bore", "level": 4, "cost": 930, "requires": ["chutes", "rack"], "bonus": {"bore_capacity": 24.0}},
	"synchronous": {"name": "Synchronous spindles", "branch": "Automation", "desc": "Bores cycle 0.6 s faster", "level": 6, "cost": 2900, "requires": ["auger", "hoppers"], "bonus": {"bore_interval": -0.6}},
	"shank": {"name": "Diamond-studded shank", "branch": "Excavation", "desc": "+0.40 m cut radius and +1 m reach", "level": 7, "cost": 4350, "requires": ["harmonics", "auger"], "bonus": {"radius": 0.40, "reach": 1.0}},
	"freight": {"name": "Freight sling", "branch": "Logistics", "desc": "+70 personal cargo units", "level": 6, "cost": 2700, "requires": ["rack", "drive"], "bonus": {"cargo_capacity": 70.0}},
	"ion_pump": {"name": "Ion recovery pump", "branch": "Flight", "desc": "+0.6 fuel regenerated per second", "level": 6, "cost": 3300, "requires": ["tanks", "auger"], "bonus": {"jet_recharge": 0.60}},
	"transfer": {"name": "Transfer coils", "branch": "Vehicles", "desc": "+26 m/s shuttle speed", "level": 7, "cost": 3950, "requires": ["vector", "exchange"], "bonus": {"ship_speed": 26.0}},
	"syndicate": {"name": "Prospectors' syndicate", "branch": "Trade", "desc": "+15% ore sale value", "level": 7, "cost": 4200, "requires": ["exchange", "freight"], "bonus": {"sale_bonus": 0.15}},
}

static var STOCK := _combined([STARTER_STOCK, BaseKits.STOCK])
static var RECIPES := _combined([STARTER_RECIPES, Technology.RECIPES, Blueprints.RECIPES, BaseKits.RECIPES, Arsenal.RECIPES])
static var RESEARCH := _combined([STARTER_RESEARCH, Technology.RESEARCH, Expansion.RESEARCH, Arsenal.RESEARCH])
static var TOOLS := _combined([STARTER_TOOLS, Technology.TOOLS])
static var ASSAY_PRIORITY := _assay_priority()

static func _assay_priority() -> Array:
	var ores := ORES.keys()
	ores.sort_custom(func(a: String, b: String) -> bool: return int(ORES[a].price) > int(ORES[b].price))
	return ores

static func _combined(tables: Array) -> Dictionary:
	var result := {}
	for table in tables:
		result.merge(table)
	return result

const CONTRACTS := {
	"first_cut": {"name": "First core sample", "desc": "Recover 8 units of any ore", "metric": "mined", "target": 8, "pay": 35, "xp": 12},
	"builder": {"name": "Local fabrication", "desc": "Fabricate 3 batches at the bench", "metric": "crafts", "target": 3, "pay": 70, "xp": 22},
	"prospector": {"name": "Color in the spoil", "desc": "Discover 4 different ores", "metric": "ores", "target": 4, "pay": 95, "xp": 26},
	"deep_cut": {"name": "Open-pit survey", "desc": "Excavate 1% of any body", "metric": "excavation", "target": 100, "pay": 150, "xp": 40},
	"visitor": {"name": "Landing stamps", "desc": "Land on every world in the system", "metric": "visited", "target": 5, "pay": 135, "xp": 38},
	"rime": {"name": "Cold-spectrum assay", "desc": "Recover 3 rime crystals", "metric": "crystal", "target": 3, "pay": 140, "xp": 35},
	"sun": {"name": "Sunward specimen", "desc": "Recover 1 solar prism", "metric": "prism", "target": 1, "pay": 200, "xp": 50},
	"atlas": {"name": "Complete the system atlas", "desc": "Land on every world and recover a local sample from each, including a solar prism", "metric": "atlas", "target": 11, "pay": 650, "xp": 150},
	"pit": {"name": "Planetary cutaway", "desc": "Excavate 10% of any body", "metric": "excavation", "target": 1000, "pay": 800, "xp": 150},
	"hemisphere": {"name": "Half a world", "desc": "Excavate 50% of any body", "metric": "excavation", "target": 5000, "pay": 2000, "xp": 300},
	"remnant": {"name": "Remnant survey", "desc": "Excavate 95% of any body", "metric": "excavation", "target": 9500, "pay": 5000, "xp": 600},
	"field_trial": {"name": "Field trial", "desc": "Excavate 240 units with any powered handheld mining tool", "series": "specialist", "metric": "powered_cut", "target": 240, "pay": 180, "xp": 55, "kits": {"extractor": 1}},
	"freight_commission": {"name": "Commission the freight line", "desc": "Deliver 64 bore-mined units by belt into a stockpile", "series": "specialist", "previous": "field_trial", "metric": "freight_units", "target": 64, "pay": 450, "xp": 90, "kits": {"belt": 4, "filter": 1}},
	"cutting_lab": {"name": "Comparative cutting lab", "desc": "Make a successful cut with the powered auger, industrial tunnel drill and collimated laser", "series": "specialist", "previous": "freight_commission", "metric": "cut_profiles", "target": 3, "pay": 900, "xp": 150, "bonus": {"tool_recharge": 2.0}, "perk": "+2 tool energy per second"},
	"phase_courier": {"name": "Prove the return route", "desc": "Take a phase pad from one planetary base to another and make the return trip between the same planets", "series": "specialist", "previous": "cutting_lab", "metric": "round_trip", "target": 1, "pay": 1400, "xp": 230, "kits": {"teleporter": 1}},
	"outer_assays": {"name": "Outer system assays", "desc": "Recover deep nickel, alien amber, iridium and aether crystal", "series": "specialist", "previous": "phase_courier", "metric": "outer_samples", "target": 4, "pay": 1800, "xp": 360, "kits": {"waveguide": 1, "amber_chamber": 1}},
	"reclamation_fellow": {"name": "Reclamation fellowship", "desc": "Excavate four different minerals with the planetary resonator", "series": "specialist", "previous": "outer_assays", "metric": "resonant_samples", "target": 4, "pay": 3200, "xp": 500, "bonus": {"storage_capacity": 300.0, "recovery": 0.12}, "perk": "+300 central storage and 12% more handheld concentrate"},
}
