class_name Recipes
extends RefCounted
## Crafting recipes, used from the inventory screen (press I).
## inputs and outputs map a block or item id (see blocks.gd) to a whole number.
## Crafting takes from base storage first, then from your backpack, and puts the
## result in storage.

const LIST := [
	{"name": "Planks",      "inputs": {Blocks.LOG: 1},                    "outputs": {Blocks.PLANKS: 6}},
	{"name": "Stone Brick", "inputs": {Blocks.STONE: 2},                  "outputs": {Blocks.STONE_BRICK: 1}},
	{"name": "Iron Bar",    "inputs": {Blocks.IRON: 2, Blocks.COAL: 1},   "outputs": {Blocks.IRON_BAR: 1}},
	{"name": "Gold Bar",    "inputs": {Blocks.GOLD: 2, Blocks.COAL: 1},   "outputs": {Blocks.GOLD_BAR: 1}},
]
