extends RefCounted
## Research added in the discipline expansion: three new disciplines (Trade and
## Commerce, Geology and Prospecting, Power Systems) and further upgrades for every
## existing discipline. Entries are merged after technology.gd, so each node only
## requires nodes defined earlier in the catalog or earlier in this table.
##
## Saves store research by id, so these ids must never be renamed. A save made
## before this table existed simply loads with all of them locked.
##
## New bonus keys read by progression.gd:
##   xp_bonus        fraction of extra experience from recovered ore
##   stock_discount  fraction off station stock prices (capped at 40%)
##   contract_bonus  fraction of extra pay when filing a commission
##   rare_recovery   extra concentrate from ores worth RARE_PRICE cr or more
##   rare_sale       extra sale value for ores worth RARE_PRICE cr or more

const RESEARCH := {
	# Trade and Commerce. The starter Trade nodes (assay, exchange, syndicate) live here too.
	"market_contacts": {"name": "Market contacts", "branch": "Trade and Commerce", "level": 3, "cost": 240, "requires": ["assay"], "desc": "Station stock costs 10% less.", "bonus": {"stock_discount": 0.10}},
	"contract_brokers": {"name": "Commission brokers", "branch": "Trade and Commerce", "level": 4, "cost": 420, "requires": ["assay"], "desc": "Filed commissions pay 15% more credits.", "bonus": {"contract_bonus": 0.15}},
	"bulk_brokerage": {"name": "Bulk brokerage", "branch": "Trade and Commerce", "level": 8, "cost": 1900, "requires": ["exchange"], "desc": "+10% ore sale value.", "bonus": {"sale_bonus": 0.10}},
	"quartermaster": {"name": "Quartermaster's ledger", "branch": "Trade and Commerce", "level": 9, "cost": 2300, "requires": ["market_contacts", "contract_brokers"], "desc": "Station stock costs another 15% less.", "bonus": {"stock_discount": 0.15}},
	"guild_arbitration": {"name": "Guild arbitration", "branch": "Trade and Commerce", "level": 12, "cost": 3600, "requires": ["quartermaster", "syndicate"], "desc": "Filed commissions pay another 25% more credits.", "bonus": {"contract_bonus": 0.25}},
	"gem_futures": {"name": "Gem futures desk", "branch": "Trade and Commerce", "level": 15, "cost": 5200, "requires": ["bulk_brokerage", "syndicate"], "desc": "Ores worth 30 cr or more sell for 15% more. Deep strata pay off.", "bonus": {"rare_sale": 0.15}},

	# Geology and Prospecting.
	"field_notes": {"name": "Field notebooks", "branch": "Geology and Prospecting", "level": 1, "cost": 40, "desc": "Recovered ore earns 10% more experience.", "bonus": {"xp_bonus": 0.10}},
	"core_sampler": {"name": "Core sampler", "branch": "Geology and Prospecting", "level": 3, "cost": 220, "requires": ["field_notes"], "desc": "Recover 4% more concentrate from hand-tool cuts.", "bonus": {"recovery": 0.04}},
	"stratigraphy": {"name": "Stratigraphic survey", "branch": "Geology and Prospecting", "level": 5, "cost": 650, "requires": ["field_notes"], "desc": "Recovered ore earns another 15% more experience.", "bonus": {"xp_bonus": 0.15}},
	"spectral_sorting": {"name": "Spectral sorting", "branch": "Geology and Prospecting", "level": 6, "cost": 820, "requires": ["core_sampler"], "desc": "Recover 10% more concentrate from ores worth 30 cr or more.", "bonus": {"rare_recovery": 0.10}},
	"vein_tracing": {"name": "Vein tracing", "branch": "Geology and Prospecting", "level": 9, "cost": 1700, "requires": ["spectral_sorting", "stratigraphy"], "desc": "Recover another 4% more concentrate from hand-tool cuts.", "bonus": {"recovery": 0.04}},
	"deep_assay": {"name": "Deep-core assay", "branch": "Geology and Prospecting", "level": 14, "cost": 3400, "requires": ["vein_tracing"], "sample": "iridium", "desc": "Recover 12% more concentrate from ores worth 30 cr or more.", "bonus": {"rare_recovery": 0.12}},
	"planetary_census": {"name": "Planetary census", "branch": "Geology and Prospecting", "level": 17, "cost": 4600, "requires": ["deep_assay"], "desc": "Recovered ore earns another 20% more experience.", "bonus": {"xp_bonus": 0.20}},

	# Power Systems: the tool cell that powered hand tools draw from.
	"cell_casing": {"name": "Insulated cell casing", "branch": "Power Systems", "level": 2, "cost": 140, "desc": "+15 tool energy capacity.", "bonus": {"tool_capacity": 15.0}},
	"fast_contacts": {"name": "Fast-charge contacts", "branch": "Power Systems", "level": 3, "cost": 260, "requires": ["cell_casing"], "desc": "+1.5 tool energy recharged per second.", "bonus": {"tool_recharge": 1.5}},
	"load_balancing": {"name": "Load balancing", "branch": "Power Systems", "level": 5, "cost": 540, "requires": ["fast_contacts"], "desc": "Powered tools use 10% less energy per cut.", "bonus": {"tool_efficiency": 0.10}},
	"dense_cells": {"name": "High-density cells", "branch": "Power Systems", "level": 7, "cost": 1050, "requires": ["cell_casing", "load_balancing"], "desc": "+35 tool energy capacity.", "bonus": {"tool_capacity": 35.0}},
	"suit_bus": {"name": "Shared suit bus", "branch": "Power Systems", "level": 8, "cost": 1300, "requires": ["fast_contacts", "intake"], "desc": "The suit cell tops up the jetpack: +0.35 fuel regenerated per second.", "bonus": {"jet_recharge": 0.35}},
	"regen_couplings": {"name": "Regenerative couplings", "branch": "Power Systems", "level": 10, "cost": 1800, "requires": ["dense_cells"], "desc": "+2.5 tool energy recharged per second.", "bonus": {"tool_recharge": 2.5}},
	"fusion_cell": {"name": "Micro-fusion cell", "branch": "Power Systems", "level": 16, "cost": 4800, "requires": ["regen_couplings", "suit_bus"], "sample": "prism", "desc": "+60 tool energy capacity and +4 energy recharged per second.", "bonus": {"tool_capacity": 60.0, "tool_recharge": 4.0}},

	# Mining Tools.
	"balanced_haft": {"name": "Balanced haft", "branch": "Mining Tools", "level": 3, "cost": 300, "requires": ["handle"], "desc": "Cuts cycle 0.03 s faster.", "bonus": {"cooldown": -0.03}},
	"tempered_edge": {"name": "Cryo-tempered edge", "branch": "Mining Tools", "level": 4, "cost": 520, "requires": ["bearings"], "desc": "+0.15 m cut radius.", "bonus": {"radius": 0.15}},
	"core_bit": {"name": "Diamond core bit", "branch": "Mining Tools", "level": 11, "cost": 2200, "requires": ["industrial_drilling"], "desc": "Drive the cutter 0.4 m farther into each face.", "bonus": {"penetration": 0.4}},
	"articulated_boom": {"name": "Articulated boom", "branch": "Mining Tools", "level": 13, "cost": 3000, "requires": ["shank", "laser_optics"], "desc": "+1.5 m tool reach.", "bonus": {"reach": 1.5}},

	# Weapons and Destruction.
	"stable_flux": {"name": "Stabilized flux", "branch": "Weapons and Destruction", "level": 3, "cost": 260, "requires": ["charge"], "desc": "+0.4 m flux charge radius.", "bonus": {"blast_radius": 0.4}},
	"tamping_rods": {"name": "Tamping rods", "branch": "Weapons and Destruction", "level": 5, "cost": 640, "requires": ["shaped_charge"], "desc": "Drive blasts 0.4 m farther into rock.", "bonus": {"blast_depth": 0.4}},
	"fuse_sequencer": {"name": "Delay-fuse sequencer", "branch": "Weapons and Destruction", "level": 16, "cost": 4600, "requires": ["resonant_blasting"], "desc": "Drive blasts another 0.8 m into rock.", "bonus": {"blast_depth": 0.8}},
	# The arc pistol and suit, for the fauna in deep caves. "capacitor_bank" was
	# already a bore upgrade, so the pistol's capacitor node is "arc_capacitor".
	"arc_pistol_tuning": {"name": "Arc pistol tuning", "branch": "Weapons and Destruction", "level": 2, "cost": 120, "desc": "Arc pistol shots deal 8 more damage.", "bonus": {"pistol_damage": 8.0}},
	"suit_plating": {"name": "Suit plating", "branch": "Weapons and Destruction", "level": 3, "cost": 200, "desc": "+40 suit integrity.", "bonus": {"suit_integrity": 40.0}},
	"arc_capacitor": {"name": "Arc capacitor bank", "branch": "Weapons and Destruction", "level": 5, "cost": 520, "requires": ["arc_pistol_tuning"], "desc": "The arc pistol fires 1.5 more shots per second.", "bonus": {"pistol_rate": 1.5}},
	"medical_weave": {"name": "Medical weave", "branch": "Weapons and Destruction", "level": 6, "cost": 700, "requires": ["suit_plating"], "desc": "The suit repairs 6 more integrity per second and starts 2 s sooner after a hit.", "bonus": {"suit_regen": 6.0, "suit_regen_delay": -2.0}},
	"ceramic_carapace": {"name": "Ceramic carapace", "branch": "Weapons and Destruction", "level": 9, "cost": 1600, "requires": ["medical_weave"], "desc": "+80 suit integrity, and the suit shrugs off a quarter of every hit.", "bonus": {"suit_integrity": 80.0, "suit_armor": 0.25}},
	"arc_lance": {"name": "Arc lance", "branch": "Weapons and Destruction", "level": 11, "cost": 2400, "requires": ["arc_capacitor"], "desc": "Arc pistol shots deal 26 more damage and reach 10 m farther.", "bonus": {"pistol_damage": 26.0, "pistol_range": 10.0}},

	# Cargo and Inventory.
	"load_harness": {"name": "Load-bearing harness", "branch": "Cargo and Inventory", "level": 3, "cost": 210, "requires": ["pannier"], "desc": "+40 cargo units.", "bonus": {"cargo_capacity": 40.0}},
	"pod_partitions": {"name": "Pod partitions", "branch": "Cargo and Inventory", "level": 7, "cost": 1100, "requires": ["cargo_sockets"], "desc": "A fitted Skimrunner pod holds 120 more units.", "bonus": {"vehicle_capacity": 120.0}},
	"vacuum_sleeves": {"name": "Vacuum-sealed sleeves", "branch": "Cargo and Inventory", "level": 8, "cost": 1400, "requires": ["compression"], "desc": "Each rack stacks another 15% more ore.", "bonus": {"stack_bonus": 0.15}},
	"exo_spine": {"name": "Exo-frame spine", "branch": "Cargo and Inventory", "level": 14, "cost": 3600, "requires": ["mass_storage", "freight"], "desc": "+150 cargo units before stacking and compression.", "bonus": {"cargo_capacity": 150.0}},

	# Character Mobility.
	"grip_soles": {"name": "Grip soles", "branch": "Character Mobility", "level": 2, "cost": 90, "requires": ["gait"], "desc": "Walk 0.3 m/s faster.", "bonus": {"walk_speed": 0.3}},
	"spring_heels": {"name": "Spring heels", "branch": "Character Mobility", "level": 5, "cost": 520, "requires": ["climbing_boots"], "desc": "Add 0.6 m/s to takeoff impulse.", "bonus": {"jump_bonus": 0.6}},
	"sprint_tendons": {"name": "Sprint tendons", "branch": "Character Mobility", "level": 7, "cost": 950, "requires": ["field_runner", "powered_legs"], "desc": "Add 1.4 m/s to sprint speed.", "bonus": {"sprint_bonus": 1.4}},
	"kinetic_weave": {"name": "Kinetic weave suit", "branch": "Character Mobility", "level": 12, "cost": 2600, "requires": ["tunnel_stride", "spring_heels"], "desc": "Walk 0.5 m/s faster, sprint 1 m/s faster and jump 0.5 m/s higher.", "bonus": {"walk_speed": 0.5, "sprint_bonus": 1.0, "jump_bonus": 0.5}},

	# Jetpack Technology.
	"lean_burn": {"name": "Lean-burn injectors", "branch": "Jetpack Technology", "level": 7, "cost": 1050, "requires": ["mixture"], "desc": "A unit of fuel delivers another 15% more burn time.", "bonus": {"jet_efficiency": 0.15}},
	"afterburner": {"name": "Afterburner ring", "branch": "Jetpack Technology", "level": 9, "cost": 1700, "requires": ["flight_limit"], "desc": "+3 m/s² jetpack thrust and a 1.2 m/s higher flight limit.", "bonus": {"jet_force": 3.0, "jet_speed": 1.2}},
	"composite_tanks": {"name": "Composite tanks", "branch": "Jetpack Technology", "level": 11, "cost": 2300, "requires": ["lean_burn", "tanks"], "desc": "+3.5 s jetpack fuel.", "bonus": {"jet_capacity": 3.5}},

	# Industrial Equipment.
	"sweep_boom": {"name": "Sweep boom", "branch": "Industrial Equipment", "level": 3, "cost": 220, "requires": ["indexer"], "desc": "Newly deployed open-pit bores dig a pit 1.5 m wider in radius, and deeper with it.", "bonus": {"bore_width": 1.5}},
	"bench_planner": {"name": "Bench planner", "branch": "Industrial Equipment", "level": 6, "cost": 700, "requires": ["sweep_boom"], "desc": "Newly deployed open-pit bores dig a pit 2 m wider in radius, with another turn of ramp.", "bonus": {"bore_width": 2.0}},
	"wear_plates": {"name": "Hardened wear plates", "branch": "Industrial Equipment", "level": 5, "cost": 480, "requires": ["indexer"], "desc": "Each bore holds 20 more units.", "bonus": {"bore_capacity": 20.0}},
	"capacitor_bank": {"name": "Bore capacitor bank", "branch": "Industrial Equipment", "level": 9, "cost": 1500, "requires": ["stator_windings"], "desc": "Recharge bore accumulators faster again. This raises sustained digging, not just the stroke timer.", "bonus": {"bore_recharge": 0.15}},
	"cavity_probe": {"name": "Long-range cavity probe", "branch": "Industrial Equipment", "level": 10, "cost": 1800, "requires": ["cavity_guides"], "desc": "The bore searches four more empty strokes before it stops.", "bonus": {"bore_void_limit": 4.0}},
	"strip_gantry": {"name": "Strip-mining gantry", "branch": "Industrial Equipment", "level": 11, "cost": 2400, "requires": ["bench_planner", "bore_cartridge"], "desc": "Newly deployed open-pit bores dig a pit 2.5 m wider in radius, reaching far deeper.", "bonus": {"bore_width": 2.5}},
	"quad_head": {"name": "Quad-head cartridge", "branch": "Industrial Equipment", "level": 17, "cost": 4400, "requires": ["tri_head", "capacitor_bank"], "desc": "A bore makes a fourth cut per stroke.", "bonus": {"bore_output": 1.0}},

	# Automation and Logistics.
	"spill_guards": {"name": "Spill guards", "branch": "Automation and Logistics", "level": 4, "cost": 300, "requires": ["freight_network"], "desc": "Central storage holds 48 additional units.", "bonus": {"storage_capacity": 48.0}},
	"magnetic_rollers": {"name": "Magnetic rollers", "branch": "Automation and Logistics", "level": 9, "cost": 1500, "requires": ["belt_bearings", "line_speed"], "desc": "Moves ore along the belt another 50% faster. The dispatch rate is unchanged.", "bonus": {"freight_velocity": 0.5}},
	"silo_stacks": {"name": "Silo stacks", "branch": "Automation and Logistics", "level": 14, "cost": 3300, "requires": ["freight_trunk"], "desc": "Add 360 units to each stockpile.", "bonus": {"storage_capacity": 360.0}},

	# Base Construction.
	"anchored_footings": {"name": "Anchored footings", "branch": "Base Construction", "level": 3, "cost": 180, "requires": ["construction_frames"], "desc": "Expand central storage by 32 units.", "bonus": {"storage_capacity": 32.0}},
	"survey_uplink": {"name": "Survey uplink", "branch": "Base Construction", "level": 8, "cost": 1300, "requires": ["base_power"], "desc": "Bases relay survey data to the commission board. Filed commissions pay 10% more credits.", "bonus": {"contract_bonus": 0.10}},
	"bonded_warehouse": {"name": "Bonded warehouse", "branch": "Base Construction", "level": 11, "cost": 2100, "requires": ["load_bays"], "desc": "Expand central storage by 160 units.", "bonus": {"storage_capacity": 160.0}},

	# Flight and Space Travel.
	"trim_thrusters": {"name": "Trim thrusters", "branch": "Flight and Space Travel", "level": 2, "cost": 130, "requires": ["drive"], "desc": "+10 m/s shuttle speed.", "bonus": {"ship_speed": 10.0}},
	"ion_wake": {"name": "Ion wake drive", "branch": "Flight and Space Travel", "level": 12, "cost": 2900, "requires": ["cruise_coils"], "desc": "+30 m/s shuttle speed and 8 m/s² more braking.", "bonus": {"ship_speed": 30.0, "ship_brake": 8.0}},

	# Hovercraft.
	"ceramic_skids": {"name": "Ceramic skids", "branch": "Hovercraft", "equipment": "hovercraft", "level": 4, "cost": 300, "requires": ["hover_skirt"], "desc": "Float 0.3 m higher over broken ground.", "bonus": {"hover_height": 0.3}},
	"turbine_boost": {"name": "Turbine boosters", "branch": "Hovercraft", "equipment": "hovercraft", "level": 8, "cost": 1600, "requires": ["hover_vector"], "desc": "+3 m/s surface speed and quicker acceleration.", "bonus": {"hover_speed": 3.0, "hover_accel": 4.0}},
	"cutter_drum": {"name": "Rotary cutter drum", "branch": "Hovercraft", "equipment": "hovercraft", "level": 9, "cost": 2100, "requires": ["hover_survey_array"], "desc": "+0.6 m cutter radius and faster cutter cycles.", "bonus": {"hover_radius": 0.6, "hover_cycle": -0.06}},

	# Advanced Technology.
	"prism_focusing": {"name": "Prism focusing", "branch": "Advanced Technology", "level": 11, "cost": 1900, "requires": ["cryoceramics"], "sample": "prism", "desc": "Focus cuts through a solar prism: +0.2 m cut radius and +1 m reach.", "bonus": {"radius": 0.2, "reach": 1.0}},
	"amber_gaskets": {"name": "Amber gaskets", "branch": "Advanced Technology", "level": 13, "cost": 2400, "requires": ["biopolymers"], "desc": "Seal powered tools with amber: 10% less energy per cut.", "bonus": {"tool_efficiency": 0.10}},
	"core_tap": {"name": "Core tap", "branch": "Advanced Technology", "level": 22, "cost": 7200, "requires": ["phase_recovery"], "sample": "aether", "desc": "Draw power from a planet's core: recover 6% more concentrate and +40 tool energy capacity.", "bonus": {"recovery": 0.06, "tool_capacity": 40.0}},
}
