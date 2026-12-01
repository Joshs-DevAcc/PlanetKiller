class_name Buildables
extends RefCounted
## Pieces you can place in build mode (press B). Positions snap to a grid.
## size is the box size in meters (x wide, y tall, z deep) before rotation.

const GRID := 0.5

const PIECES := [
	{"id": "floor",  "name": "Stone Floor", "cost": 8,   "size": Vector3(2.0, 0.25, 2.0), "color": Color(0.55, 0.55, 0.58)},
	{"id": "wall",   "name": "Wood Wall",   "cost": 6,   "size": Vector3(2.0, 2.0, 0.25), "color": Color(0.55, 0.38, 0.22)},
	{"id": "ramp",   "name": "Ramp",        "cost": 12,  "size": Vector3(2.0, 1.0, 2.0),  "color": Color(0.5, 0.45, 0.4)},
	{"id": "ladder", "name": "Ladder",      "cost": 10,  "size": Vector3(0.9, 3.0, 0.2),  "color": Color(0.6, 0.42, 0.22)},
	{"id": "lamp",   "name": "Lamp",        "cost": 15,  "size": Vector3(0.3, 2.2, 0.3),  "color": Color(1.0, 0.85, 0.5)},
	{"id": "beacon", "name": "Mine Beacon", "cost": 150, "size": Vector3(0.5, 2.5, 0.5),  "color": Color(0.3, 0.9, 1.0)},
]

## Fraction of the cost you get back when you remove a piece.
const REFUND := 0.5
## How far away you can build, in meters.
const REACH := 8.0


static func index_of(id: String) -> int:
	for i in PIECES.size():
		if PIECES[i]["id"] == id:
			return i
	return -1
