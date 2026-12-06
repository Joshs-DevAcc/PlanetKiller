extends RefCounted
## Base-building expansion: the new construction pieces, utility fixtures,
## decorations and field supplies. Data lives here; geometry is furnish();
## lights and moving parts are decorate(). Behaviour runs in base_services.gd.

const CONSTRUCTION := ["foundation", "glass_wall", "archway", "shutter", "railing", "skylight", "ramp"]
const UTILITY := ["lamp_post", "floodlight", "beacon", "locker", "medbay", "jump_pad", "turret", "crusher"]
const DECOR := ["flag", "planter", "crates", "mess_table", "bench", "antenna"]
const SUPPLIES := ["headlamp", "suit_liner", "repair_patch", "fuel_cell", "power_cell"]

## Snap families used by outposts.layout().
const PANELS := ["foundation", "skylight"]
const WALLS := ["glass_wall", "archway", "shutter", "railing"]

const LOCKER_CAPACITY := 160

const SIZES := {
	"foundation": Vector3(2.8, 0.18, 2.8), "skylight": Vector3(2.8, 0.18, 2.8),
	"glass_wall": Vector3(2.8, 2.45, 0.22), "archway": Vector3(2.8, 2.45, 0.22),
	"shutter": Vector3(2.8, 2.45, 0.22), "railing": Vector3(2.8, 1.1, 0.14),
	"ramp": Vector3(2.6, 1.2, 2.8),
	"lamp_post": Vector3(0.5, 2.7, 0.5), "floodlight": Vector3(1.1, 3.5, 1.1),
	"beacon": Vector3(0.9, 4.6, 0.9), "locker": Vector3(1.4, 1.95, 0.8),
	"medbay": Vector3(1.6, 2.1, 1.2), "jump_pad": Vector3(1.9, 0.32, 1.9),
	"turret": Vector3(1.2, 1.7, 1.2), "crusher": Vector3(1.8, 1.75, 1.6),
	"flag": Vector3(1.4, 3.3, 0.4), "planter": Vector3(1.5, 0.95, 0.75),
	"crates": Vector3(1.5, 1.3, 1.3), "mess_table": Vector3(2.1, 1.0, 1.3),
	"bench": Vector3(1.8, 0.55, 0.5), "antenna": Vector3(0.9, 4.0, 0.9),
}

const RECIPES := {
	# Construction
	"foundation": {"name": "Rock foundation", "desc": "A deep footing block that keeps a deck level over broken rock.", "group": "Construction", "cost": {"stone": 6}, "count": 2},
	"glass_wall": {"name": "Glazed wall", "desc": "A floor-to-ceiling window panel. Snaps to a deck edge like a wall.", "group": "Construction", "cost": {"stone": 2, "quartz": 2}, "count": 1, "tech": "construction_frames"},
	"archway": {"name": "Open archway", "desc": "A wall frame with a walk-through opening and no door to operate.", "group": "Construction", "cost": {"stone": 3, "iron": 1}, "count": 1},
	"shutter": {"name": "Roll-up shutter", "desc": "A wide garage shutter. Press E on it to roll it up or down.", "group": "Construction", "cost": {"iron": 3, "copper": 1}, "count": 1, "tech": "construction_frames"},
	"railing": {"name": "Safety railing", "desc": "A waist-high rail for deck edges and walkways.", "group": "Construction", "cost": {"iron": 1}, "count": 2},
	"skylight": {"name": "Skylight panel", "desc": "A glass ceiling deck that lets the sky in.", "group": "Construction", "cost": {"iron": 1, "quartz": 2}, "count": 1, "tech": "construction_frames"},
	"ramp": {"name": "Loading ramp", "desc": "A gentle half-story ramp. Walk up onto platforms and raised decks.", "group": "Construction", "cost": {"stone": 3, "iron": 2}, "count": 1, "tech": "construction_frames"},
	# Utility
	"lamp_post": {"name": "Lamp post", "desc": "A warm work light for a base or a cave mouth.", "group": "Utility", "cost": {"stone": 2, "copper": 2}, "count": 1},
	"floodlight": {"name": "Floodlight mast", "desc": "A tall mast that throws a wide beam across a pit.", "group": "Utility", "cost": {"iron": 3, "copper": 2, "quartz": 1}, "count": 1, "tech": "base_power"},
	"beacon": {"name": "Survey beacon", "desc": "A pulsing mast you can spot from far across a world.", "group": "Utility", "cost": {"iron": 2, "copper": 2}, "count": 1, "level": 2},
	"locker": {"name": "Storage locker", "desc": "Holds 160 units of ore. Right-click to deposit or withdraw.", "group": "Utility", "cost": {"iron": 4, "stone": 2}, "count": 1, "level": 2},
	"medbay": {"name": "Med station", "desc": "Right-click to fully repair your suit.", "group": "Utility", "cost": {"iron": 2, "copper": 4, "quartz": 2}, "count": 1, "tech": "base_power"},
	"jump_pad": {"name": "Jump pad", "desc": "Step on it to launch about 12 m straight up. No jet fuel needed.", "group": "Utility", "cost": {"iron": 3, "copper": 3, "quartz": 1}, "count": 1, "tech": "base_power"},
	"turret": {"name": "Sentry turret", "desc": "Shoots cave creatures that come within 18 m of it.", "group": "Utility", "cost": {"iron": 6, "copper": 4, "quartz": 2}, "count": 1, "tech": "arc_capacitor"},
	"crusher": {"name": "Basalt crusher", "desc": "Right-click to crush every 10 basalt in your pack into 2 iron.", "group": "Utility", "cost": {"iron": 5, "stone": 6, "copper": 2}, "count": 1, "tech": "base_power"},
	# Decor
	"flag": {"name": "Expedition flag", "desc": "Plant your colours on a new world.", "group": "Decor", "cost": {"stone": 1, "copper": 1}, "count": 1},
	"planter": {"name": "Hydroponic planter", "desc": "A trough of hardy greens under a grow strip.", "group": "Decor", "cost": {"stone": 2, "copper": 1}, "count": 1},
	"crates": {"name": "Supply crates", "desc": "A strapped stack of cargo crates.", "group": "Decor", "cost": {"stone": 2}, "count": 1},
	"mess_table": {"name": "Mess table", "desc": "A crew table with a lamp, for the base kitchen.", "group": "Decor", "cost": {"stone": 2, "iron": 1}, "count": 1},
	"bench": {"name": "Crew bench", "desc": "A simple steel bench.", "group": "Decor", "cost": {"iron": 1}, "count": 1},
	"antenna": {"name": "Radio mast", "desc": "A lattice mast with a blinking tip.", "group": "Decor", "cost": {"iron": 2, "copper": 1}, "count": 1},
	# Supplies (not placed)
	"headlamp": {"name": "Helmet headlamp", "desc": "Lights the way ahead whenever you are underground.", "group": "Supplies", "cost": {"copper": 2, "quartz": 1}, "equipment": true},
	"suit_liner": {"name": "Plated suit liner", "desc": "+25 suit integrity and 10% armour against creature attacks.", "group": "Supplies", "cost": {"iron": 6, "copper": 3, "cobalt": 2}, "level": 4, "equipment": true, "bonus": {"suit_integrity": 25.0, "suit_armor": 0.1}},
	"repair_patch": {"name": "Suit repair patch", "desc": "Applies itself when your suit drops below 30%, restoring 50 integrity.", "group": "Supplies", "cost": {"copper": 2, "quartz": 1}, "count": 2, "level": 2},
	"fuel_cell": {"name": "Jet fuel cell", "desc": "Refills an empty jetpack in mid-air, once per cell.", "group": "Supplies", "cost": {"copper": 2, "iron": 1}, "count": 2, "level": 2},
	"power_cell": {"name": "Tool power cell", "desc": "Refills a powered tool the moment its cell runs dry.", "group": "Supplies", "cost": {"copper": 3, "quartz": 1}, "count": 2, "tech": "powered_spindles"},
}

## Shop prices for the few kits the station also sells.
const STOCK := {
	"lamp_post": {"name": "Lamp post", "price": 18},
	"repair_patch": {"name": "Suit repair patch", "price": 30},
	"fuel_cell": {"name": "Jet fuel cell", "price": 26},
}
