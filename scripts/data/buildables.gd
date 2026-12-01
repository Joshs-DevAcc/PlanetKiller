class_name Buildables
extends RefCounted
## Pieces you can place in build mode (press B). Positions snap to a grid.
## size is the box size in meters (x wide, y tall, z deep) before rotation.

const GRID := 0.5

## cost is money, materials is block/item id -> count (taken from storage, then backpack).
## Removing a piece gives back all its materials and half the money.
const PIECES := [
	{"id": "wood_floor",  "name": "Wood Floor",  "cost": 0,   "materials": {Blocks.PLANKS: 4},      "size": Vector3(2.0, 0.2, 2.0),  "color": Color(0.7, 0.5, 0.3)},
	{"id": "wall",        "name": "Wood Wall",   "cost": 0,   "materials": {Blocks.PLANKS: 4},      "size": Vector3(2.0, 2.5, 0.2),  "color": Color(0.6, 0.42, 0.24)},
	{"id": "window",      "name": "Window",      "cost": 0,   "materials": {Blocks.PLANKS: 3},      "size": Vector3(2.0, 2.5, 0.2),  "color": Color(0.6, 0.42, 0.24)},
	{"id": "door",        "name": "Door",        "cost": 0,   "materials": {Blocks.PLANKS: 3},      "size": Vector3(2.0, 2.5, 0.2),  "color": Color(0.5, 0.33, 0.18)},
	{"id": "roof",        "name": "Ramp / Roof", "cost": 0,   "materials": {Blocks.PLANKS: 4},      "size": Vector3(2.0, 1.0, 2.0),  "color": Color(0.55, 0.25, 0.18)},
	{"id": "floor",       "name": "Stone Floor", "cost": 0,   "materials": {Blocks.STONE_BRICK: 3}, "size": Vector3(2.0, 0.25, 2.0), "color": Color(0.58, 0.57, 0.56)},
	{"id": "brick_wall",  "name": "Stone Wall",  "cost": 0,   "materials": {Blocks.STONE_BRICK: 4}, "size": Vector3(2.0, 2.5, 0.25), "color": Color(0.6, 0.58, 0.55)},
	{"id": "ladder",      "name": "Ladder",      "cost": 0,   "materials": {Blocks.PLANKS: 3},      "size": Vector3(0.9, 3.0, 0.2),  "color": Color(0.6, 0.42, 0.22)},
	{"id": "lamp",        "name": "Lamp",        "cost": 10,  "materials": {Blocks.PLANKS: 1, Blocks.COAL: 1}, "size": Vector3(0.3, 2.2, 0.3), "color": Color(1.0, 0.85, 0.5)},
	{"id": "beacon",      "name": "Mine Beacon", "cost": 150, "materials": {Blocks.IRON_BAR: 2},    "size": Vector3(0.5, 2.5, 0.5),  "color": Color(0.3, 0.9, 1.0)},
]

## Fraction of the cost you get back when you remove a piece.
const REFUND := 0.5 # of the money cost; materials come back in full
## How far away you can build, in meters.
const REACH := 8.0


static func index_of(id: String) -> int:
	for i in PIECES.size():
		if PIECES[i]["id"] == id:
			return i
	return -1
