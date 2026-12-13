class_name Goals
extends RefCounted
## The goal list shown at the top right. Goals are done in order, and each pays a reward.
## stat is what is measured (see Game.goal_progress), target is the number to reach.

const LIST := [
	{"text": "Fill your backpack and sell it",        "stat": "earned",     "target": 20,    "reward": 25},
	{"text": "Chop a tree for logs",                   "stat": "logs",       "target": 1,     "reward": 15},
	{"text": "Craft planks (press I)",                 "stat": "crafted",    "target": 4,     "reward": 15},
	{"text": "Build something (press B)",              "stat": "built",      "target": 1,     "reward": 25},
	{"text": "Buy a better pickaxe",                   "stat": "tool",       "target": 1,     "reward": 40},
	{"text": "Dig down 10m",                           "stat": "depth",      "target": 10,    "reward": 50},
	{"text": "Defeat a monster",                       "stat": "kills",      "target": 1,     "reward": 60},
	{"text": "Craft an Iron Bar",                      "stat": "iron_bars",  "target": 1,     "reward": 80},
	{"text": "Get a jetpack",                          "stat": "jetpack",    "target": 1,     "reward": 120},
	{"text": "Build a house: 8 pieces",                "stat": "built",      "target": 8,     "reward": 150},
	{"text": "Reach 25m deep",                         "stat": "depth",      "target": 25,    "reward": 200},
	{"text": "Earn $5,000 in total",                   "stat": "earned",     "target": 5000,  "reward": 400},
	{"text": "Defeat 25 monsters",                     "stat": "kills",      "target": 25,    "reward": 600},
	{"text": "Reach 50m deep",                         "stat": "depth",      "target": 50,    "reward": 1000},
	{"text": "Get the Power Drill",                    "stat": "tool",       "target": 4,     "reward": 2000},
	{"text": "Reach the core (93m)",                   "stat": "depth",      "target": 93,    "reward": 5000},
	{"text": "Earn $100,000 in total",                 "stat": "earned",     "target": 100000, "reward": 10000},
]

const PLANET_DEPTHS := {5: 5, 10: 10, 13: 15, 15: 19}


static func for_world(index: int, legacy: bool) -> Dictionary:
	if index >= LIST.size():
		return {}
	if legacy or not PLANET_DEPTHS.has(index):
		return LIST[index]
	var goal: Dictionary = LIST[index].duplicate()
	goal["target"] = PLANET_DEPTHS[index]
	goal["text"] = "Reach the core region (19 m)" if index == 15 else "Reach %d m deep" % goal["target"]
	return goal
