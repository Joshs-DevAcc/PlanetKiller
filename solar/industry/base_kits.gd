extends RefCounted
## Base-building expansion: the new construction pieces, utility fixtures,
## decorations and field supplies. Data lives here; geometry is furnish();
## lights and moving parts are decorate(). Behaviour runs in base_services.gd.

const CONSTRUCTION := ["foundation", "glass_wall", "archway", "shutter", "railing", "skylight", "ramp"]
const UTILITY := ["lamp_post", "floodlight", "beacon", "locker", "medbay", "jump_pad", "turret", "crusher"]
const DECOR := ["flag", "planter", "crates", "mess_table", "bench", "antenna", "wall_lamp", "wall_shelf", "banner", "wall_screen", "potted_fern", "toolbox", "lantern"]
const SUPPLIES := ["headlamp", "suit_liner", "repair_patch", "fuel_cell", "power_cell"]

## Snap families used by outposts.layout().
const PANELS := ["foundation", "skylight"]
const WALLS := ["glass_wall", "archway", "shutter", "railing"]

## Decor placement (decor_snap.gd). Wall mounts hang on a wall face or bare
## rock; their model's back sits at z = 0 and faces out along +z.
const WALL_MOUNTS := ["wall_lamp", "wall_shelf", "banner", "wall_screen"]
## Small pieces that can also stand on a table, shelf, locker or crate stack.
const TABLETOP := ["potted_fern", "toolbox", "lantern", "planter"]
## Fixtures with a usable top: [height, centre x, centre z, half x, half z].
const SURFACES := {
	"mess_table": [0.825, 0.0, 0.0, 1.0, 0.55], "bench": [0.525, 0.0, 0.0, 0.9, 0.22],
	"wall_shelf": [0.0, 0.0, 0.17, 0.6, 0.16], "locker": [1.95, 0.0, 0.0, 0.7, 0.4],
	"crates": [1.155, -0.3, 0.05, 0.27, 0.27],
}
## Hosts a wall mount can hang on.
const MOUNT_HOSTS := ["wall", "bulkhead", "support", "railing"]

const LOCKER_CAPACITY := 160

const SIZES := {
	"foundation": Vector3(2.8, 0.73, 2.8), "skylight": Vector3(2.8, 0.18, 2.8),
	"glass_wall": Vector3(2.8, 2.45, 0.22), "archway": Vector3(2.8, 2.45, 0.22),
	"shutter": Vector3(2.8, 2.45, 0.22), "railing": Vector3(2.8, 1.1, 0.14),
	"ramp": Vector3(2.6, 1.2, 2.8),
	"lamp_post": Vector3(0.5, 2.7, 0.5), "floodlight": Vector3(1.1, 3.5, 1.1),
	"beacon": Vector3(0.9, 4.6, 0.9), "locker": Vector3(1.4, 1.95, 0.8),
	"medbay": Vector3(1.6, 2.1, 1.2), "jump_pad": Vector3(1.9, 0.32, 1.9),
	"turret": Vector3(1.2, 1.7, 1.2), "crusher": Vector3(1.8, 1.75, 1.6),
	"flag": Vector3(1.4, 3.3, 0.4), "planter": Vector3(1.5, 0.95, 0.75),
	"crates": Vector3(1.5, 1.3, 1.3), "mess_table": Vector3(2.1, 1.0, 1.3),
	"bench": Vector3(1.8, 0.55, 0.5), "antenna": Vector3(0.9, 4.35, 0.9),
	"wall_lamp": Vector3(0.3, 0.42, 0.26), "wall_shelf": Vector3(1.2, 0.3, 0.34),
	"banner": Vector3(0.8, 1.3, 0.08), "wall_screen": Vector3(0.96, 0.6, 0.08),
	"potted_fern": Vector3(0.36, 0.62, 0.36), "toolbox": Vector3(0.56, 0.28, 0.26),
	"lantern": Vector3(0.2, 0.36, 0.2),
}

const RECIPES := {
	# Construction
	"foundation": {"name": "Rock foundation", "desc": "A deep footing block that keeps a deck level over broken rock.", "group": "Construction", "cost": {"stone": 6}, "count": 2},
	"glass_wall": {"name": "Glazed wall", "desc": "A floor-to-ceiling window panel. Snaps to a deck edge like a wall.", "group": "Construction", "cost": {"stone": 2, "quartz": 2}, "count": 1, "tech": "construction_frames"},
	"archway": {"name": "Open archway", "desc": "A wall frame with a walk-through opening and no door to operate.", "group": "Construction", "cost": {"stone": 3, "iron": 1}, "count": 1},
	"shutter": {"name": "Roll-up shutter", "desc": "A wide garage shutter. Right-click it to roll it up or down.", "group": "Construction", "cost": {"iron": 3, "copper": 1}, "count": 1, "tech": "construction_frames"},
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
	"wall_lamp": {"name": "Wall sconce", "desc": "A warm lamp that hangs on a wall, a railing or bare cave rock.", "group": "Decor", "cost": {"copper": 1, "iron": 1}, "count": 2},
	"wall_shelf": {"name": "Wall shelf", "desc": "Hangs on a wall. Lanterns, ferns and toolboxes sit on top.", "group": "Decor", "cost": {"stone": 1, "iron": 1}, "count": 1},
	"banner": {"name": "Expedition banner", "desc": "A cloth banner for a wall or a rock face.", "group": "Decor", "cost": {"stone": 1, "copper": 1}, "count": 1},
	"wall_screen": {"name": "Status screen", "desc": "A glowing wall display for a control room.", "group": "Decor", "cost": {"copper": 2, "quartz": 1}, "count": 1},
	"potted_fern": {"name": "Potted fern", "desc": "A small plant for tables, shelves and deck corners.", "group": "Decor", "cost": {"stone": 1}, "count": 2},
	"toolbox": {"name": "Toolbox", "desc": "A red toolbox for a bench, a table or a shelf.", "group": "Decor", "cost": {"iron": 1}, "count": 1},
	"lantern": {"name": "Field lantern", "desc": "A small warm light for a table, a shelf or the ground.", "group": "Decor", "cost": {"copper": 1, "quartz": 1}, "count": 2},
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

# ---------------------------------------------------------------- geometry
# Fieldworks palette: blue-grey steel, dark trim, amber signal paint, mint
# status lamps. Extra materials below are shared by every placed piece.
static var _mats := {}

static func mat(id: String) -> StandardMaterial3D:
	if _mats.has(id): return _mats[id]
	var specs := {
		"crate": [Color("#8a6a43"), 0.05, 0.82, null], "strap": [Color("#3b4148"), 0.4, 0.6, null],
		"cloth": [Color("#e0703f"), 0.0, 0.9, null], "leaf": [Color("#5fae5a"), 0.0, 0.75, null],
		"leaf_dark": [Color("#3d7f45"), 0.0, 0.8, null], "soil": [Color("#2c2119"), 0.0, 1.0, null],
		"warm": [Color("#ffd59a"), 0.0, 0.3, Color("#ffc677")], "red": [Color("#e0524a"), 0.1, 0.4, Color("#ff4a3d")],
		"grow": [Color("#f3a6ff"), 0.0, 0.3, Color("#e98cff")], "rubber": [Color("#202326"), 0.0, 0.95, null],
		"clay": [Color("#b0613f"), 0.0, 0.85, null], "toolred": [Color("#c2412f"), 0.25, 0.5, null],
		"screen": [Color("#57efc6"), 0.0, 0.25, Color("#2fbf9a")],
	}
	var spec: Array = specs.get(id, [Color.MAGENTA, 0.0, 0.5, null])
	var m := StandardMaterial3D.new()
	m.albedo_color = spec[0]
	m.metallic = spec[1]
	m.roughness = spec[2]
	if spec[3] != null:
		m.emission_enabled = true
		m.emission = spec[3]
		m.emission_energy_multiplier = 2.2
	_mats[id] = m
	return m

static func _shape(parent: Node3D, mesh: Mesh, at: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	if mesh is PrimitiveMesh: (mesh as PrimitiveMesh).material = material
	var part := MeshInstance3D.new()
	part.mesh = mesh
	parent.add_child(part)
	part.position = at
	part.rotation = rot
	return part

static func _cyl(parent: Node3D, radius: float, height: float, at: Vector3, material: Material, top := -1.0, sides := 12) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius if top < 0.0 else top
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = sides
	c.rings = 1
	return _shape(parent, c, at, material)

static func _collide(parent: Node3D, size: Vector3, at: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	parent.add_child(collider)
	collider.position = at

## Static geometry. Fittings.install merges these meshes per kind.
static func furnish(b, body: StaticBody3D, kind: String) -> void:
	var steel: Material = b.steel
	var trim: Material = b.trim
	var amber: Material = b.signal_paint
	var lamp: Material = b.online
	match kind:
		"foundation":
			# The block stops 3 cm under the deck plate. A plate whose top face
			# shares the block's top plane z-fights into dark stripes.
			b._box(body, Vector3(2.8, 0.70, 2.8), Vector3(0, -0.20, 0), trim, false)
			b._box(body, Vector3(2.74, 0.05, 2.74), Vector3(0, 0.155, 0), steel, false)
			_collide(body, Vector3(2.8, 0.73, 2.8), Vector3(0, -0.185, 0))
			for s in [-1, 1]:
				b._box(body, Vector3(2.82, 0.07, 0.07), Vector3(0, 0.12, s * 1.38), amber, false)
				b._box(body, Vector3(0.07, 0.07, 2.82), Vector3(s * 1.38, 0.12, 0), amber, false)
			for x in [-1, 1]:
				for z in [-1, 1]:
					b._box(body, Vector3(0.5, 0.5, 0.06), Vector3(x * 0.9, -0.2, z * 1.405), steel, false)
		"skylight":
			# An open frame: only the rim and ribs are opaque, so the sky shows
			# through the glass from below.
			for side in [-1, 1]:
				b._box(body, Vector3(2.8, 0.13, 0.14), Vector3(0, 0.065, side * 1.33), trim, false)
			for i in 3:
				b._box(body, Vector3(0.12, 0.17, 2.8), Vector3((i - 1) * 1.34, 0.085, 0), steel, false)
			for i in 2:
				b._box(body, Vector3(1.22, 0.04, 2.6), Vector3((i - 0.5) * 1.34, 0.15, 0), b.glass, false)
			_collide(body, Vector3(2.8, 0.18, 2.8), Vector3(0, 0.09, 0))
		"glass_wall", "archway", "shutter":
			for s in [-1, 1]:
				b._box(body, Vector3(0.17 if kind != "archway" else 0.42, 2.45, 0.24), Vector3(s * (1.31 if kind != "archway" else 1.19), 1.225, 0), trim)
			b._box(body, Vector3(2.8, 0.18 if kind != "shutter" else 0.42, 0.27 if kind != "shutter" else 0.46), Vector3(0, 2.36 if kind != "shutter" else 2.24, 0), amber if kind != "shutter" else steel)
			if kind == "glass_wall":
				b._box(body, Vector3(2.5, 0.32, 0.18), Vector3(0, 0.16, 0), steel)
				b._box(body, Vector3(2.48, 1.95, 0.08), Vector3(0, 1.3, 0), b.glass)
				for x in [-0.42, 0.42]:
					b._box(body, Vector3(0.06, 1.95, 0.13), Vector3(x, 1.3, 0), trim, false)
			elif kind == "archway":
				b._box(body, Vector3(1.96, 0.32, 0.22), Vector3(0, 2.11, 0), steel)
				for s in [-1, 1]:
					b._box(body, Vector3(0.05, 2.0, 0.26), Vector3(s * 0.97, 1.0, 0), amber, false)
			else:
				for s in [-1, 1]:
					b._box(body, Vector3(0.09, 2.0, 0.3), Vector3(s * 1.2, 1.0, 0), steel, false)
				_cyl(body, 0.17, 2.4, Vector3(0, 2.24, 0.12), trim).rotation.z = PI / 2
		"railing":
			for x in [-1.3, 0.0, 1.3]:
				b._box(body, Vector3(0.08, 1.1, 0.08), Vector3(x, 0.55, 0), trim, false)
			b._box(body, Vector3(2.8, 0.07, 0.11), Vector3(0, 1.07, 0), amber, false)
			b._box(body, Vector3(2.8, 0.04, 0.05), Vector3(0, 0.58, 0), steel, false)
			b._box(body, Vector3(2.8, 0.12, 0.04), Vector3(0, 0.06, 0), amber, false)
			_collide(body, Vector3(2.8, 1.1, 0.14), Vector3(0, 0.55, 0))
		"ramp":
			var rise := 1.2
			var run := 2.8
			var slope := atan2(rise, run)
			var plate := BoxMesh.new()
			plate.size = Vector3(2.4, 0.08, sqrt(rise * rise + run * run))
			_shape(body, plate, Vector3(0, rise * 0.5, 0), steel, Vector3(slope, 0, 0))
			for s in [-1, 1]:
				var rail := BoxMesh.new()
				rail.size = Vector3(0.1, 0.18, plate.size.z)
				_shape(body, rail, Vector3(s * 1.25, rise * 0.5 + 0.06, 0), amber, Vector3(slope, 0, 0))
				b._box(body, Vector3(0.12, rise, 0.12), Vector3(s * 1.2, rise * 0.5, -1.34), trim, false)
			for i in 6:
				var cleat := BoxMesh.new()
				cleat.size = Vector3(2.3, 0.03, 0.05)
				var t := (i + 0.5) / 6.0
				_shape(body, cleat, Vector3(0, rise * t + 0.05, run * 0.5 - run * t), trim, Vector3(slope, 0, 0))
			var wedge := ConvexPolygonShape3D.new()
			wedge.points = PackedVector3Array([Vector3(-1.3, 0, 1.4), Vector3(1.3, 0, 1.4), Vector3(-1.3, 0, -1.4), Vector3(1.3, 0, -1.4), Vector3(-1.3, rise, -1.4), Vector3(1.3, rise, -1.4)])
			var col := CollisionShape3D.new()
			col.shape = wedge
			body.add_child(col)
		"lamp_post":
			b._box(body, Vector3(0.5, 0.1, 0.5), Vector3(0, 0.05, 0), trim)
			_cyl(body, 0.06, 2.4, Vector3(0, 1.3, 0), steel)
			b._box(body, Vector3(0.4, 0.12, 0.4), Vector3(0, 2.56, 0), trim, false)
			b._box(body, Vector3(0.3, 0.1, 0.3), Vector3(0, 2.46, 0), mat("warm"), false)
			b._box(body, Vector3(0.14, 0.06, 0.14), Vector3(0, 2.65, 0), amber, false)
			_collide(body, Vector3(0.16, 2.7, 0.16), Vector3(0, 1.35, 0))
		"floodlight":
			b._box(body, Vector3(1.1, 0.12, 1.1), Vector3(0, 0.06, 0), trim)
			for s in [-1, 1]:
				b._box(body, Vector3(0.08, 3.1, 0.08), Vector3(s * 0.22, 1.6, 0), steel, false)
			for h in [0.9, 1.8, 2.7]:
				b._box(body, Vector3(0.48, 0.05, 0.05), Vector3(0, h, 0), amber, false)
			b._box(body, Vector3(1.05, 0.08, 0.12), Vector3(0, 3.2, 0), trim, false)
			for s in [-1, 1]:
				b._box(body, Vector3(0.42, 0.3, 0.22), Vector3(s * 0.32, 3.36, -0.06), trim, false)
				b._box(body, Vector3(0.36, 0.24, 0.03), Vector3(s * 0.32, 3.36, -0.18), mat("warm"), false)
			_collide(body, Vector3(0.6, 3.5, 0.4), Vector3(0, 1.75, 0))
		"beacon":
			b._box(body, Vector3(0.9, 0.14, 0.9), Vector3(0, 0.07, 0), trim)
			_cyl(body, 0.32, 3.9, Vector3(0, 2.05, 0), steel, 0.07, 6)
			for h in [1.0, 2.0, 3.0]:
				b._box(body, Vector3(0.5 - h * 0.1, 0.12, 0.5 - h * 0.1), Vector3(0, h, 0), amber, false)
			var orb := SphereMesh.new()
			orb.radius = 0.24
			orb.height = 0.48
			_shape(body, orb, Vector3(0, 4.3, 0), mat("red"))
			_collide(body, Vector3(0.5, 4.6, 0.5), Vector3(0, 2.3, 0))
		"locker":
			b._box(body, Vector3(1.4, 1.9, 0.8), Vector3(0, 0.95, 0), steel)
			b._box(body, Vector3(0.02, 1.7, 0.02), Vector3(0, 0.95, -0.41), trim, false)
			for s in [-1, 1]:
				b._box(body, Vector3(0.05, 0.3, 0.05), Vector3(s * 0.1, 1.05, -0.43), amber, false)
				for v in 4:
					b._box(body, Vector3(0.42, 0.025, 0.02), Vector3(s * 0.38, 1.55 + v * 0.06, -0.41), trim, false)
			b._box(body, Vector3(1.44, 0.06, 0.84), Vector3(0, 1.92, 0), amber, false)
			b._box(body, Vector3(0.26, 0.12, 0.02), Vector3(0.45, 1.2, -0.41), lamp, false)
		"medbay":
			b._box(body, Vector3(1.6, 0.12, 1.2), Vector3(0, 0.06, 0), trim)
			b._box(body, Vector3(1.6, 2.1, 0.22), Vector3(0, 1.05, 0.49), steel)
			b._box(body, Vector3(1.6, 0.2, 1.2), Vector3(0, 2.0, 0), steel)
			for s in [-1, 1]:
				b._box(body, Vector3(0.12, 1.9, 0.12), Vector3(s * 0.74, 1.0, -0.54), amber)
			b._box(body, Vector3(0.5, 0.14, 0.03), Vector3(0, 1.45, 0.37), lamp, false)
			b._box(body, Vector3(0.14, 0.5, 0.03), Vector3(0, 1.45, 0.37), lamp, false)
			b._box(body, Vector3(1.3, 0.04, 0.9), Vector3(0, 1.9, 0), mat("warm"), false)
		"jump_pad":
			_cyl(body, 0.95, 0.22, Vector3(0, 0.11, 0), trim, -1.0, 20)
			_cyl(body, 0.88, 0.06, Vector3(0, 0.25, 0), amber, -1.0, 20)
			_cyl(body, 0.66, 0.08, Vector3(0, 0.27, 0), lamp, -1.0, 20)
			for i in 4:
				var chevron := BoxMesh.new()
				chevron.size = Vector3(0.1, 0.03, 0.32)
				_shape(body, chevron, Vector3(sin(i * PI / 2) * 0.77, 0.3, cos(i * PI / 2) * 0.77), trim, Vector3(0, i * PI / 2, 0))
			_collide(body, Vector3(1.6, 0.32, 1.6), Vector3(0, 0.16, 0))
		"turret":
			_cyl(body, 0.55, 0.3, Vector3(0, 0.15, 0), trim, 0.45, 8)
			_cyl(body, 0.18, 0.8, Vector3(0, 0.7, 0), steel)
			b._box(body, Vector3(0.9, 0.06, 0.06), Vector3(0, 0.32, 0), amber, false)
			_collide(body, Vector3(0.9, 1.7, 0.9), Vector3(0, 0.85, 0))
		"crusher":
			for x in [-1, 1]:
				for z in [-1, 1]:
					b._box(body, Vector3(0.12, 0.8, 0.12), Vector3(x * 0.76, 0.4, z * 0.66), trim, false)
			b._box(body, Vector3(1.7, 0.6, 1.5), Vector3(0, 1.0, 0), steel)
			_cyl(body, 0.85, 0.45, Vector3(0, 1.52, 0), trim, 0.6, 4).rotation.y = PI / 4
			b._box(body, Vector3(1.72, 0.08, 0.06), Vector3(0, 0.84, -0.76), amber, false)
			b._box(body, Vector3(0.5, 0.4, 0.6), Vector3(0, 0.55, -0.6), trim, false)
			_cyl(body, 0.2, 0.4, Vector3(0.95, 1.0, 0.3), amber).rotation.z = PI / 2
			b._box(body, Vector3(0.22, 0.1, 0.02), Vector3(-0.5, 1.12, -0.76), lamp, false)
		"flag":
			b._box(body, Vector3(0.4, 0.1, 0.4), Vector3(0, 0.05, 0), trim)
			_cyl(body, 0.035, 3.2, Vector3(0, 1.6, 0), steel)
			b._box(body, Vector3(1.0, 0.62, 0.03), Vector3(0.53, 2.82, 0), mat("cloth"), false)
			b._box(body, Vector3(1.0, 0.1, 0.035), Vector3(0.53, 2.7, 0), steel, false)
			b._box(body, Vector3(0.2, 0.2, 0.035), Vector3(0.4, 2.9, 0), amber, false)
			_collide(body, Vector3(0.12, 3.2, 0.12), Vector3(0, 1.6, 0))
		"planter":
			b._box(body, Vector3(1.5, 0.45, 0.7), Vector3(0, 0.225, 0), steel)
			b._box(body, Vector3(1.4, 0.04, 0.6), Vector3(0, 0.44, 0), mat("soil"), false)
			b._box(body, Vector3(1.52, 0.05, 0.72), Vector3(0, 0.47, 0), amber, false)
			for i in 7:
				var leaf := PrismMesh.new()
				leaf.size = Vector3(0.22, 0.32 + (i % 3) * 0.08, 0.22)
				_shape(body, leaf, Vector3(-0.6 + i * 0.2, 0.62 + (i % 3) * 0.04, (i % 2) * 0.16 - 0.08), mat("leaf" if i % 2 else "leaf_dark"), Vector3(0, i * 0.7, 0))
			for s in [-1, 1]:
				b._box(body, Vector3(0.04, 0.5, 0.04), Vector3(s * 0.72, 0.7, 0.3), trim, false)
			b._box(body, Vector3(1.48, 0.04, 0.08), Vector3(0, 0.93, 0.3), mat("grow"), false)
		"crates":
			var crates := [[Vector3(-0.38, 0.3, 0.0), 0.6], [Vector3(0.36, 0.25, -0.1), 0.5], [Vector3(-0.3, 0.88, 0.05), 0.55]]
			for c in crates:
				var size: float = c[1]
				b._box(body, Vector3.ONE * size, c[0], mat("crate"))
				b._box(body, Vector3(size + 0.02, size + 0.02, 0.06), c[0], mat("strap"), false)
				b._box(body, Vector3(0.06, size + 0.02, size + 0.02), c[0], mat("strap"), false)
		"mess_table":
			b._box(body, Vector3(2.0, 0.08, 1.1), Vector3(0, 0.76, 0), steel)
			b._box(body, Vector3(2.02, 0.03, 1.12), Vector3(0, 0.81, 0), amber, false)
			for x in [-1, 1]:
				for z in [-1, 1]:
					b._box(body, Vector3(0.08, 0.72, 0.08), Vector3(x * 0.9, 0.36, z * 0.46), trim, false)
			_cyl(body, 0.06, 0.16, Vector3(0.6, 0.9, 0.1), trim)
			_cyl(body, 0.12, 0.08, Vector3(0.6, 0.98, 0.1), mat("warm"), 0.05)
			b._box(body, Vector3(0.3, 0.04, 0.3), Vector3(-0.4, 0.84, -0.1), mat("crate"), false)
			_collide(body, Vector3(2.0, 0.8, 1.1), Vector3(0, 0.4, 0))
		"bench":
			b._box(body, Vector3(1.8, 0.08, 0.45), Vector3(0, 0.46, 0), steel)
			b._box(body, Vector3(1.82, 0.03, 0.47), Vector3(0, 0.51, 0), amber, false)
			for s in [-1, 1]:
				b._box(body, Vector3(0.08, 0.44, 0.38), Vector3(s * 0.78, 0.22, 0), trim)
		"wall_lamp":
			b._box(body, Vector3(0.18, 0.3, 0.03), Vector3(0, 0, 0.015), trim, false)
			b._box(body, Vector3(0.05, 0.05, 0.16), Vector3(0, 0.05, 0.1), steel, false)
			_cyl(body, 0.11, 0.15, Vector3(0, 0.08, 0.19), amber, 0.06, 10)
			_cyl(body, 0.07, 0.06, Vector3(0, -0.02, 0.19), mat("warm"), -1.0, 10)
			_collide(body, Vector3(0.24, 0.3, 0.26), Vector3(0, 0.02, 0.13))
		"wall_shelf":
			b._box(body, Vector3(1.2, 0.04, 0.32), Vector3(0, -0.02, 0.17), mat("crate"))
			b._box(body, Vector3(1.22, 0.035, 0.03), Vector3(0, -0.02, 0.33), amber, false)
			for x in [-0.42, 0.42]:
				b._box(body, Vector3(0.04, 0.26, 0.03), Vector3(x, -0.15, 0.015), trim, false)
				var brace := BoxMesh.new()
				brace.size = Vector3(0.035, 0.035, 0.33)
				_shape(body, brace, Vector3(x, -0.15, 0.14), trim, Vector3(-0.72, 0, 0))
		"banner":
			_cyl(body, 0.02, 0.86, Vector3(0, 0.62, 0.05), steel).rotation.z = PI / 2
			for x in [-0.4, 0.4]:
				b._box(body, Vector3(0.03, 0.03, 0.05), Vector3(x, 0.62, 0.025), trim, false)
			b._box(body, Vector3(0.76, 1.18, 0.02), Vector3(0, 0.02, 0.05), mat("cloth"), false)
			b._box(body, Vector3(0.76, 0.09, 0.026), Vector3(0, -0.36, 0.05), amber, false)
			b._box(body, Vector3(0.26, 0.26, 0.026), Vector3(0, 0.2, 0.05), trim, false)
			b._box(body, Vector3(0.12, 0.12, 0.03), Vector3(0, 0.2, 0.05), amber, false)
			b._box(body, Vector3(0.8, 0.04, 0.04), Vector3(0, -0.59, 0.05), steel, false)
			_collide(body, Vector3(0.8, 1.3, 0.08), Vector3(0, 0, 0.05))
		"wall_screen":
			b._box(body, Vector3(0.96, 0.6, 0.05), Vector3(0, 0, 0.025), trim)
			b._box(body, Vector3(0.86, 0.5, 0.02), Vector3(0, 0, 0.055), mat("screen"), false)
			for i in 4:
				var h := 0.08 + 0.06 * i
				b._box(body, Vector3(0.1, h, 0.012), Vector3(-0.24 + 0.16 * i, -0.19 + h * 0.5, 0.068), amber, false)
			b._box(body, Vector3(0.3, 0.025, 0.012), Vector3(0.22, 0.16, 0.068), b.standby, false)
			b._box(body, Vector3(0.22, 0.025, 0.012), Vector3(0.18, 0.1, 0.068), b.standby, false)
		"potted_fern":
			_cyl(body, 0.15, 0.22, Vector3(0, 0.11, 0), mat("clay"), 0.17, 10)
			_cyl(body, 0.15, 0.02, Vector3(0, 0.21, 0), mat("soil"), -1.0, 10)
			for i in 6:
				var frond := PrismMesh.new()
				frond.size = Vector3(0.1, 0.34 + (i % 2) * 0.08, 0.05)
				var lean := Vector3(0.45, i * TAU / 6.0, 0)
				_shape(body, frond, Vector3(sin(i * TAU / 6.0) * 0.07, 0.37, cos(i * TAU / 6.0) * 0.07), mat("leaf" if i % 2 else "leaf_dark"), lean)
			_collide(body, Vector3(0.3, 0.6, 0.3), Vector3(0, 0.3, 0))
		"toolbox":
			b._box(body, Vector3(0.56, 0.2, 0.26), Vector3(0, 0.1, 0), mat("toolred"))
			b._box(body, Vector3(0.57, 0.03, 0.27), Vector3(0, 0.2, 0), trim, false)
			b._box(body, Vector3(0.3, 0.03, 0.03), Vector3(0, 0.27, 0), steel, false)
			for x in [-0.14, 0.14]:
				b._box(body, Vector3(0.03, 0.06, 0.03), Vector3(x, 0.235, 0), steel, false)
			b._box(body, Vector3(0.06, 0.04, 0.01), Vector3(0, 0.15, -0.135), amber, false)
			_collide(body, Vector3(0.56, 0.28, 0.26), Vector3(0, 0.14, 0))
		"lantern":
			_cyl(body, 0.09, 0.04, Vector3(0, 0.02, 0), trim, -1.0, 8)
			_cyl(body, 0.065, 0.2, Vector3(0, 0.14, 0), mat("warm"), -1.0, 8)
			for i in 4:
				b._box(body, Vector3(0.015, 0.2, 0.015), Vector3(cos(i * PI / 2) * 0.075, 0.14, sin(i * PI / 2) * 0.075), trim, false)
			_cyl(body, 0.09, 0.06, Vector3(0, 0.27, 0), trim, 0.04, 8)
			b._box(body, Vector3(0.1, 0.06, 0.015), Vector3(0, 0.33, 0), steel, false)
			_collide(body, Vector3(0.18, 0.36, 0.18), Vector3(0, 0.18, 0))
		"antenna":
			b._box(body, Vector3(0.9, 0.12, 0.9), Vector3(0, 0.06, 0), trim)
			for x in [-1, 1]:
				for z in [-1, 1]:
					var leg := BoxMesh.new()
					leg.size = Vector3(0.05, 3.7, 0.05)
					_shape(body, leg, Vector3(x * 0.16, 1.95, z * 0.16), steel, Vector3(z * 0.055, 0, -x * 0.055))
			for h in 6:
				b._box(body, Vector3(0.5 - h * 0.05, 0.03, 0.03), Vector3(0, 0.5 + h * 0.6, 0), amber, false)
			_cyl(body, 0.02, 0.8, Vector3(0, 3.95, 0), steel)
			var dish := SphereMesh.new()
			dish.radius = 0.32
			dish.height = 0.18
			dish.is_hemisphere = true
			_shape(body, dish, Vector3(0.2, 3.0, 0), steel, Vector3(0, 0, PI / 2))
			_collide(body, Vector3(0.5, 4.0, 0.5), Vector3(0, 2.0, 0))

## Per-instance parts that the merged model cannot hold: lights, moving
## leaves, turret heads.
static func decorate(b, body: StaticBody3D, kind: String) -> void:
	match kind:
		"lamp_post":
			_light(body, OmniLight3D.new(), Vector3(0, 2.3, 0), Color("#ffd59a"), 1.6, 12.0)
		"mess_table":
			_light(body, OmniLight3D.new(), Vector3(0.6, 1.2, 0.1), Color("#ffd59a"), 0.6, 4.0)
		"wall_lamp":
			_light(body, OmniLight3D.new(), Vector3(0, -0.05, 0.3), Color("#ffd59a"), 0.9, 6.0)
		"lantern":
			_light(body, OmniLight3D.new(), Vector3(0, 0.2, 0), Color("#ffd59a"), 0.6, 4.5)
		"wall_screen":
			_light(body, OmniLight3D.new(), Vector3(0, 0, 0.3), Color("#57efc6"), 0.25, 2.0)
		"floodlight":
			var spot := SpotLight3D.new()
			_light(body, spot, Vector3(0, 3.3, -0.25), Color("#fff0d6"), 3.0, 34.0)
			spot.spot_angle = 42.0
			spot.rotation.x = -0.6
		"beacon", "antenna":
			var glow := OmniLight3D.new()
			_light(body, glow, Vector3(0, 4.35 if kind == "beacon" else 4.3, 0), Color("#ff6a4a"), 1.4, 9.0 if kind == "beacon" else 3.0)
			var pulse := glow.create_tween().set_loops()
			pulse.tween_property(glow, "light_energy", 0.15, 0.7 if kind == "beacon" else 0.4)
			pulse.tween_property(glow, "light_energy", 1.4, 0.7 if kind == "beacon" else 0.4)
		"medbay":
			_light(body, OmniLight3D.new(), Vector3(0, 1.75, 0), Color("#9ff7da"), 0.7, 3.5)
		"jump_pad":
			_light(body, OmniLight3D.new(), Vector3(0, 0.6, 0), Color("#57efc6"), 0.6, 3.0)
		"shutter":
			var leaf := MeshInstance3D.new()
			var slab := BoxMesh.new()
			slab.size = Vector3(2.4, 2.0, 0.1)
			slab.material = b.steel
			leaf.mesh = slab
			body.add_child(leaf)
			leaf.position = Vector3(0, 1.0, 0)
			for i in 9:
				var rib := MeshInstance3D.new()
				var bar := BoxMesh.new()
				bar.size = Vector3(2.38, 0.03, 0.12)
				bar.material = b.trim if i < 8 else b.signal_paint
				rib.mesh = bar
				leaf.add_child(rib)
				rib.position = Vector3(0, -0.95 + i * 0.235, 0)
			var shield := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = slab.size
			shield.shape = box
			body.add_child(shield)
			shield.position = leaf.position
			body.set_meta("leaf", leaf)
			leaf.set_meta("collision", shield)
		"turret":
			var head := Node3D.new()
			body.add_child(head)
			head.position = Vector3(0, 1.25, 0)
			var housing := MeshInstance3D.new()
			var shell := BoxMesh.new()
			shell.size = Vector3(0.62, 0.38, 0.62)
			shell.material = b.steel
			housing.mesh = shell
			head.add_child(housing)
			for s in [-1, 1]:
				var barrel := MeshInstance3D.new()
				var tube := CylinderMesh.new()
				tube.top_radius = 0.05
				tube.bottom_radius = 0.06
				tube.height = 0.7
				tube.material = b.trim
				barrel.mesh = tube
				head.add_child(barrel)
				barrel.position = Vector3(s * 0.13, 0, -0.55)
				barrel.rotation.x = PI / 2
			var eye := MeshInstance3D.new()
			var lens := BoxMesh.new()
			lens.size = Vector3(0.18, 0.08, 0.02)
			lens.material = b.warning
			eye.mesh = lens
			head.add_child(eye)
			eye.position = Vector3(0, 0.08, -0.32)
			body.set_meta("turret_head", head)

static func _light(body: Node3D, light: Light3D, at: Vector3, tint: Color, energy: float, reach: float) -> void:
	light.light_color = tint
	light.light_energy = energy
	light.shadow_enabled = false
	if light is OmniLight3D: (light as OmniLight3D).omni_range = reach
	if light is SpotLight3D: (light as SpotLight3D).spot_range = reach
	body.add_child(light)
	light.position = at

## Raise or lower a roll-up shutter. Open shutters stop blocking the way.
static func roll(body: StaticBody3D, opened: bool) -> void:
	body.set_meta("open", opened)
	var leaf: MeshInstance3D = body.get_meta("leaf")
	var shield: CollisionShape3D = leaf.get_meta("collision")
	shield.disabled = opened
	var tween := body.create_tween()
	tween.tween_property(leaf, "position:y", 2.05 if opened else 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(leaf, "scale:y", 0.1 if opened else 1.0, 0.45)
