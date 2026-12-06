extends RefCounted
## The arc pistol's Weapons tree and the grappling hook. Merged into
## Catalog.RESEARCH and Catalog.RECIPES after every other table, so nodes here may
## require any earlier id. Saves store ids: never rename one.
##
## Stats read by the game (base values in Catalog.BASE_STATS):
##   pistol_capacity  rounds per magazine          pistol_reload  seconds to reload
##   pistol_chain     extra creatures an arc jumps to (within 6 m)
##   pistol_stun      seconds a hit freezes a creature
##   pistol_bore      radius in m of the rock pocket a shot carves (0 = none)
##   pistol_bounty    extra fraction of every creature bounty
##   grapple_range    metres of grapple line (0 = no launcher)
##   grapple_speed    reel speed in m/s

const RESEARCH := {
	# Magazine line.
	"extended_cell": {"name": "Extended charge cell", "branch": "Weapons", "level": 2, "cost": 110, "desc": "The arc pistol holds 6 more rounds.", "bonus": {"pistol_capacity": 6.0}},
	"quick_cradle": {"name": "Quick-swap cradle", "branch": "Weapons", "level": 3, "cost": 190, "requires": ["extended_cell"], "desc": "Reload 0.4 s faster.", "bonus": {"pistol_reload": -0.4}},
	"drum_cell": {"name": "Drum cell", "branch": "Weapons", "level": 7, "cost": 900, "requires": ["quick_cradle"], "desc": "12 more rounds per magazine and a 0.3 s faster reload.", "bonus": {"pistol_capacity": 12.0, "pistol_reload": -0.3}},
	# Control line.
	"stun_coils": {"name": "Stun coils", "branch": "Weapons", "level": 4, "cost": 280, "requires": ["arc_pistol_tuning"], "desc": "Every hit freezes a creature for 0.7 s.", "bonus": {"pistol_stun": 0.7}},
	"trophy_rig": {"name": "Trophy rig", "branch": "Weapons", "level": 4, "cost": 320, "requires": ["stun_coils"], "desc": "Creatures you repel pay 50% more bounty.", "bonus": {"pistol_bounty": 0.5}},
	"chain_arc": {"name": "Chain arc", "branch": "Weapons", "level": 6, "cost": 780, "requires": ["arc_capacitor"], "desc": "Each shot arcs on to 1 more creature within 6 m.", "bonus": {"pistol_chain": 1.0}},
	"forked_lightning": {"name": "Forked lightning", "branch": "Weapons", "level": 10, "cost": 2100, "requires": ["chain_arc", "stun_coils"], "desc": "Each shot arcs on to 2 more creatures.", "bonus": {"pistol_chain": 2.0}},
	# Range and rock line.
	"focusing_barrel": {"name": "Focusing barrel", "branch": "Weapons", "level": 3, "cost": 210, "requires": ["arc_pistol_tuning"], "desc": "Shots reach 8 m farther.", "bonus": {"pistol_range": 8.0}},
	"rock_splitter": {"name": "Rock-splitter rounds", "branch": "Weapons", "level": 8, "cost": 1300, "requires": ["focusing_barrel"], "desc": "Shots that strike rock blast out a 0.7 m pocket and send its ore to cargo.", "bonus": {"pistol_bore": 0.7}},
	"seismic_rounds": {"name": "Seismic rounds", "branch": "Weapons", "level": 12, "cost": 2900, "requires": ["rock_splitter", "arc_lance"], "desc": "Rock pockets grow by 0.5 m.", "bonus": {"pistol_bore": 0.5}},
	# Capstone.
	"overcharge": {"name": "Overcharged coils", "branch": "Weapons", "level": 13, "cost": 3400, "requires": ["arc_lance", "drum_cell"], "desc": "Shots deal 20 more damage and fire 1 more time per second.", "bonus": {"pistol_damage": 20.0, "pistol_rate": 1.0}},

	# Grappling hook upgrades.
	"grapple_winch": {"name": "Geared winch", "branch": "Character Mobility", "level": 3, "cost": 180, "desc": "The grapple reels you in 7 m/s faster.", "bonus": {"grapple_speed": 7.0}},
	"long_line": {"name": "Long line", "branch": "Character Mobility", "level": 5, "cost": 460, "requires": ["grapple_winch"], "desc": "The grapple line reaches 14 m farther.", "bonus": {"grapple_range": 14.0}},
}

const RECIPES := {
	"grapple": {"name": "Grapple launcher", "desc": "G fires a hook at what you aim at and reels you to it. G again lets go.", "cost": {"stone": 8, "iron": 4, "copper": 2}, "level": 1, "equipment": true, "bonus": {"grapple_range": 26.0, "grapple_speed": 15.0}},
}
