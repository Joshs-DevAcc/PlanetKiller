extends RefCounted
## Builds every Living Worlds animal from faceted parts on a CreatureRig.
##
## Each species function describes its silhouette with a handful of helpers:
## _torso, _neck_head, _leg, _tail, _wing. Meshes are cached per species, part
## and detail level, so every animal of a kind shares them.
##
## Levels of detail: the torso and head have a full and a coarse mesh that swap
## at the detail distance. Small ornaments (eyes, spines, filaments, antennae)
## disappear at the detail distance. Everything is culled at the far distance,
## where gameplay can switch to collection.distant_mesh() in a MultiMesh.

const Kit := preload("res://solar/living/art/mesh_kit.gd")
const Rig := preload("res://solar/living/art/creature_rig.gd")

## Detail per graphics preset. Distances are for a 1.2 m animal and scale with size.
const QUALITY := {
	"Low": {"seg": 6, "coarse": 4, "detail": 16.0, "far": 90.0, "ornament": 0.5},
	"Medium": {"seg": 8, "coarse": 5, "detail": 26.0, "far": 150.0, "ornament": 0.75},
	"High": {"seg": 10, "coarse": 5, "detail": 40.0, "far": 220.0, "ornament": 1.0},
	"Ultra": {"seg": 14, "coarse": 6, "detail": 60.0, "far": 320.0, "ornament": 1.0},
}

## Vesper sandstone bands, shared with the surface arches.
const BANDS := [Color("#7a3d27"), Color("#b8643d"), Color("#d98d5c"), Color("#9c4f30"), Color("#e2a678"), Color("#a85a37")]

static func quality_name(quality: String) -> String:
	var q := quality.strip_edges().capitalize()
	if q == "Custom" or not QUALITY.has(q):
		return "Medium" if q != "Distant" else "Low"
	return q

## species: 0 or 1 on every world. Returns a posed CreatureRig at its feet.
static func build(world_id: int, species: int, quality := "Medium") -> Node3D:
	var rig: Node3D = Rig.new()
	rig.world_id = world_id
	rig.species = species
	rig.quality = quality_name(quality)
	var builders := [
		[_vesper_grazer, _vesper_runner],
		[_rime_crawler, _rime_glider],
		[_cinder_beetle, _cinder_lizard],
		[_verdance_grazer, _verdance_pollinator],
		[_aurelia_burrower, _aurelia_sailback],
		[_ferrum_scavenger, _ferrum_compass],
		[_canopy_climber, _canopy_moth],
		[_obsidia_crawler, _obsidia_glider],
		[_ilyra_titan, _ilyra_leviathan],
	]
	var w := clampi(world_id, 0, builders.size() - 1)
	var s := clampi(species, 0, 1)
	var c := _ctx(rig, w, s)
	(builders[w][s] as Callable).call(c)
	rig.name = rig.species_key.to_pascal_case()
	rig.settle()
	return rig

static func _ctx(rig: Node3D, w: int, s: int) -> Dictionary:
	var q: Dictionary = QUALITY[rig.quality]
	return {"rig": rig, "key": "w%d_s%d" % [w, s], "q": q, "seg": int(q.seg), "coarse": int(q.coarse), "size": 1.0, "orn": float(q.ornament)}

## Call first in every species: sets identity, size and visibility distances.
static func _identity(c: Dictionary, key: String, title: String, plan: String, height: float, length: float) -> void:
	var rig = c.rig
	rig.species_key = key
	rig.display_name = title
	rig.plan = plan
	rig.height = height
	rig.length = length
	rig.radius = maxf(length, height) * 0.5
	c.size = clampf(maxf(height, length * 0.6) / 1.2, 0.6, 7.0)
	c.key = key

static func _range(c: Dictionary, which: String) -> float:
	return float(c.q[which]) * float(c.size)

static func _mesh(c: Dictionary, part: String, seg: int, build: Callable, thin := false) -> ArrayMesh:
	return Kit.cached("%s/%s/%d" % [c.key, part, seg], build, thin)

## tier 0 = always until far, 1 = ornament (gone at detail distance).
static func _inst(c: Dictionary, parent: Node3D, mesh: Mesh, at := Vector3.ZERO, tier := 0, name := "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visibility_range_end = _range(c, "detail" if tier == 1 else "far")
	m.visibility_range_end_margin = 2.0 * float(c.size)
	if name != "":
		m.name = name
	m.set_meta("tier", tier)
	parent.add_child(m)
	return m

## A part with a full mesh up close and a coarse one beyond the detail distance.
## build receives (st, seg).
static func _core(c: Dictionary, parent: Node3D, part: String, build: Callable, at := Vector3.ZERO, thin := false) -> MeshInstance3D:
	var fine := _mesh(c, part, int(c.seg), func(st): build.call(st, int(c.seg)), thin)
	var near := _inst(c, parent, fine, at, 0, part.to_pascal_case())
	near.visibility_range_end = _range(c, "detail")
	near.set_meta("fine", true)
	var coarse := _mesh(c, part, int(c.coarse), func(st): build.call(st, int(c.coarse)), thin)
	var far := _inst(c, parent, coarse, at, 0, part.to_pascal_case() + "Far")
	far.visibility_range_begin = _range(c, "detail")
	far.visibility_range_begin_margin = 2.0 * float(c.size)
	far.set_meta("coarse", true)
	return near

static func _node(parent: Node3D, name: String, at := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.position = at
	n.rotation = rot
	parent.add_child(n)
	return n

static func _body(c: Dictionary, hip_height: float) -> Node3D:
	var b := _node(c.rig, "Body", Vector3(0, hip_height, 0))
	c.rig.body = b
	return b

## Places the neck pivot at `at` on the body and the head at the neck tip.
## elevation: neck angle above horizontal (radians).
static func _neck_head(c: Dictionary, parent: Node3D, at: Vector3, neck_len: float, neck_r: float, elevation: float, top: Color, belly: Color) -> Node3D:
	var neck := _node(parent, "Neck", at)
	c.rig.neck = neck
	var e := PI * 0.5 + elevation
	var x := Transform3D(Basis(Vector3.RIGHT, e), Vector3.ZERO)
	if neck_len > 0.01:
		_core(c, neck, "neck", func(st, seg): Kit.limb(st, x, neck_len, neck_r, neck_r * 0.72, seg, top, belly))
	var tip := Vector3(0, cos(PI * 0.5 - elevation), -sin(PI * 0.5 - elevation)) * neck_len
	var head := _node(neck, "Head", tip)
	c.rig.head = head
	return head

static func _eyes(c: Dictionary, head: Node3D, at: Vector3, r: float, color := Color("#15110f"), glow := 0.0) -> void:
	var paint := Kit.glow(color, glow) if glow > 0.0 else color
	var eye := _mesh(c, "eye", 4, func(st): Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(r, r, r), 6, paint.lightened(0.15), paint, 0.0, 1))
	for side in [-1.0, 1.0]:
		_inst(c, head, eye, Vector3(at.x * side, at.y, at.z), 1, "Eye")

## Adds one leg. spec keys: upper, lower, r, mode (0 upright, 1 sprawl), hip0, knee0,
## walk, run (gait offsets 0-1), knee_dir, fold_hip, fold_knee, top, low, foot ("hoof", "claw", "pad", "tip").
static func _leg(c: Dictionary, parent: Node3D, at: Vector3, side: float, spec: Dictionary, part := "leg") -> Dictionary:
	var hip := _node(parent, "Hip", at)
	var upper: float = spec.upper
	var lower: float = spec.lower
	var r: float = spec.r
	var top: Color = spec.top
	var low: Color = spec.get("low", top.darkened(0.25))
	var thigh: float = spec.get("thigh", 0.0)
	_core(c, hip, part + "_u", func(st, seg):
		Kit.limb(st, Transform3D.IDENTITY, upper, r, r * 0.72, maxi(4, seg / 2 + 1), top, top.lerp(low, 0.5))
		if thigh > 0.0:
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -upper * 0.38, 0)), Vector3(r * thigh, upper * 0.5, r * thigh * 1.15), seg, top, top.lerp(low, 0.3), 0.03, 7))
	var knee := _node(hip, "Knee", Vector3(0, -upper, 0))
	var foot_kind: String = spec.get("foot", "pad")
	_core(c, knee, part + "_l", func(st, seg):
		Kit.limb(st, Transform3D.IDENTITY, lower, r * 0.72, r * 0.42, maxi(4, seg / 2 + 1), top.lerp(low, 0.5), low)
		match foot_kind:
			"hoof":
				Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -lower - r * 0.15, -r * 0.25)), Vector3(r * 0.75, r * 0.45, r * 0.95), maxi(5, seg / 2 + 2), low.darkened(0.3), low.darkened(0.45))
			"claw":
				for k in 3:
					var a := (float(k) - 1.0) * 0.45
					Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.45).rotated(Vector3.UP, a), Vector3(0, -lower, 0)), r * 1.6, r * 0.28, 3, low, low.darkened(0.5), -0.4, 2)
			"pad":
				Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -lower - r * 0.12, -r * 0.3)), Vector3(r * 0.7, r * 0.35, r * 1.1), maxi(5, seg / 2 + 2), low, low.darkened(0.2))
			_:
				pass
	)
	var foot := _node(knee, "Foot", Vector3(0, -lower - r * (0.5 if foot_kind != "tip" else 0.4), 0))
	var hip0: Vector3 = spec.get("hip0", Vector3.ZERO)
	var knee0: Vector3 = spec.get("knee0", Vector3.ZERO)
	var mode: int = spec.get("mode", 0)
	if mode == 1:
		hip0 = Vector3(hip0.x, hip0.y * side, hip0.z * side)
		knee0 = Vector3(knee0.x, knee0.y * side, knee0.z * side)
	hip.rotation = hip0
	knee.rotation = knee0
	var leg := {"hip": hip, "knee": knee, "foot": foot, "side": side, "mode": mode, "hip0": hip0, "knee0": knee0,
		"walk": float(spec.get("walk", 0.0)), "run": float(spec.get("run", spec.get("walk", 0.0))),
		"knee_dir": float(spec.get("knee_dir", -1.0)), "fold_hip": float(spec.get("fold_hip", 0.0)), "fold_knee": float(spec.get("fold_knee", 0.9))}
	c.rig.legs.append(leg)
	return leg

## A chain of tapering segments pointing +Z (backward) from at.
static func _tail(c: Dictionary, parent: Node3D, at: Vector3, segs: int, length: float, r: float, top: Color, tip: Color, droop := 0.15) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var p := parent
	var seg_len := length / segs
	var pos := at
	for i in segs:
		# Positive pitch turns a +Z tail downward.
		var n := _node(p, "Tail%d" % i, pos, Vector3(droop if i == 0 else droop * 0.3, 0, 0))
		var r0 := r * (1.0 - float(i) / segs)
		var r1 := r * (1.0 - float(i + 1) / segs) + 0.008
		var col0 := top.lerp(tip, float(i) / segs)
		var col1 := top.lerp(tip, float(i + 1) / segs)
		# A limb hangs -Y; turn it to run +Z.
		var x := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		_core(c, n, "tail%d" % i, func(st, seg): Kit.limb(st, x, seg_len * 1.08, r0, r1, maxi(4, seg - 2), col0, col1))
		out.append(n)
		c.rig.tail.append(n)
		p = n
		pos = Vector3(0, 0, seg_len)
	return out

## A wing (or fin) root at `at`. The outline is in the wing plane: x is span
## outward, y is chord forward. side -1 mirrors it to the left.
static func _wing(c: Dictionary, parent: Node3D, at: Vector3, side: float, outline: PackedVector2Array, root_col: Color, tip_col: Color, part: String, extra := {}) -> Node3D:
	var root := _node(parent, ("WingR" if side > 0 else "WingL"), at)
	var holder := _node(root, "Membrane")
	holder.scale = Vector3(side, 1, 1)
	var veins: int = extra.get("veins", 4)
	var flat := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO)
	var mesh := _mesh(c, part, 0, func(st): Kit.panel(st, flat, outline, root_col, tip_col, veins), true)
	var m := _inst(c, holder, mesh, Vector3.ZERO, 0, "Panel")
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	c.rig.wings.append({"root": root, "side": side, "fold": float(extra.get("fold", 1.2)), "dihedral": float(extra.get("dihedral", 0.1)),
		"pitch": float(extra.get("pitch", 0.0)), "rate": float(extra.get("rate", 1.0)), "offset": float(extra.get("offset", 0.0)),
		"rest_lift": float(extra.get("rest_lift", 0.15))})
	return root

static func _feeler(c: Dictionary, parent: Node3D, at: Vector3, rot: Vector3, length: float, r: float, base: Color, tip: Color, part := "feeler") -> Node3D:
	var n := _node(parent, "Feeler", at, rot)
	_inst(c, n, _mesh(c, part, 0, func(st): Kit.horn(st, Transform3D.IDENTITY, length, r, 4, base, tip, 0.6, 4)), Vector3.ZERO, 1)
	c.rig.feelers.append(n)
	return n

# --- Vesper -----------------------------------------------------------------

## Ledgeback grazer: a low, broad lichen scraper. Its back is a stack of plates
## in the same copper bands as Vesper's sandstone, so a resting herd reads as
## a scatter of weathered ledges until one lifts its head.
static func _vesper_grazer(c: Dictionary) -> void:
	_identity(c, "ledgeback_grazer", "Ledgeback grazer", "quad", 1.15, 2.2)
	var rig = c.rig
	rig.walk_speed = 0.9
	rig.run_speed = 3.6
	rig.stride = 1.05
	rig.swing = 0.36
	rig.lift = 0.5
	rig.bob = 0.025
	rig.rest_drop = 0.32
	rig.graze_pitch = 0.75
	var hide := Color("#8a5136")
	var belly := Color("#d8b08a")
	var b := _body(c, 0.62)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(0.48, 0.34, 0.86), seg, hide, belly, 0.05, 11)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.04, -0.52)), Vector3(0.44, 0.33, 0.42), seg, hide.darkened(0.05), belly, 0.04, 12))
	# Overlapping back plates, banded like Vesper's arches.
	var plates := _mesh(c, "plates", int(c.seg), func(st):
		for row in 5:
			var z := -0.62 + row * 0.3
			var w := 0.5 - absf(z + 0.1) * 0.2
			for side in [-1.0, 0.0, 1.0]:
				var band: Color = BANDS[(row * 2 + int(side + 1.0)) % BANDS.size()]
				var basis := Basis(Vector3.FORWARD, side * 0.75) * Basis(Vector3.RIGHT, 0.22)
				var at := Vector3(side * w * 0.55, 0.31 - absf(side) * 0.12, z)
				var radii := Vector3(0.27, 0.075, 0.21) if side == 0.0 else Vector3(0.22, 0.06, 0.19)
				Kit.ellipsoid(st, Transform3D(basis, at), radii, 10, band.lightened(0.06), band.darkened(0.25), 0.1, row * 3 + int(side) + 5)
	)
	_inst(c, b, plates, Vector3.ZERO, 0, "Plates")
	var head := _neck_head(c, b, Vector3(0, 0.08, -0.82), 0.34, 0.2, 0.25, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.0, -0.12)), Vector3(0.2, 0.17, 0.26), seg, hide, belly, 0.04, 21)
		# The broad scraping lip.
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.09, -0.34)), Vector3(0.19, 0.07, 0.12), seg, Color("#5d3a2a"), Color("#3c2a22"), 0.0, 22)
		# Brow shelf.
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(0, 0.12, -0.14)), Vector3(0.22, 0.05, 0.14), seg, BANDS[2], BANDS[0], 0.06, 23))
	_eyes(c, head, Vector3(0.15, 0.04, -0.22), 0.028)
	var jaw := _node(head, "Jaw", Vector3(0, -0.1, -0.18))
	c.rig.jaw = jaw
	_inst(c, jaw, _mesh(c, "jaw", 0, func(st): Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.02, -0.1)), Vector3(0.14, 0.05, 0.14), 6, belly.darkened(0.2), belly.darkened(0.4))), Vector3.ZERO, 1)
	var leg := {"upper": 0.3, "lower": 0.3, "r": 0.13, "top": hide, "low": Color("#4a3026"), "foot": "hoof", "knee_dir": -1.0}
	for side in [-1.0, 1.0]:
		var front := leg.duplicate()
		front.merge({"hip0": Vector3(0.05, 0, side * 0.08), "knee0": Vector3(-0.1, 0, 0), "walk": 0.5 if side > 0 else 0.0, "run": 0.1 if side > 0 else 0.0, "fold_hip": -0.5, "fold_knee": 1.3})
		_leg(c, b, Vector3(side * 0.34, -0.12, -0.55), side, front)
		var hind := leg.duplicate()
		hind.merge({"upper": 0.33, "r": 0.15, "hip0": Vector3(0.25, 0, 0), "knee0": Vector3(-0.42, 0, 0), "walk": 0.75 if side > 0 else 0.25, "run": 0.6 if side > 0 else 0.5, "fold_hip": 0.7, "fold_knee": 1.2})
		_leg(c, b, Vector3(side * 0.34, -0.08, 0.55), side, hind)
	_tail(c, b, Vector3(0, 0.08, 0.8), 3, 0.5, 0.1, hide, BANDS[3], 0.5)

## Dust runner: a tall, light biped that sprints across the mesas. Fringe
## filaments along its neck flare when it flees; dark bands break its outline.
static func _vesper_runner(c: Dictionary) -> void:
	_identity(c, "dust_runner", "Dust runner", "biped", 1.35, 1.9)
	var rig = c.rig
	rig.walk_speed = 1.6
	rig.run_speed = 8.5
	rig.stride = 1.6
	rig.swing = 0.55
	rig.lift = 0.85
	rig.bob = 0.05
	rig.rest_drop = 0.42
	rig.graze_pitch = 0.6
	var hide := Color("#c47a4a")
	var belly := Color("#efd2ae")
	var stripe := Color("#5a2f22")
	var b := _body(c, 0.95)
	b.rotation.x = 0.0
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(0, 0.02, -0.08)), Vector3(0.23, 0.25, 0.46), seg, hide, belly, 0.03, 31)
		# A dark saddle with notched edges breaks the outline on the pans.
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.18), Vector3(0, 0.12, -0.02)), Vector3(0.2, 0.17, 0.36), seg, stripe, stripe.lightened(0.25), 0.12, 33)
		# Haunches.
		for side in [-1.0, 1.0]:
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(side * 0.13, -0.04, 0.08)), Vector3(0.11, 0.2, 0.17), seg, hide, belly, 0.04, 34))
	var head := _neck_head(c, b, Vector3(0, 0.12, -0.42), 0.5, 0.075, 1.0, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.02, -0.06)), Vector3(0.085, 0.09, 0.13), seg, hide, belly, 0.0, 41)
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, -0.02, -0.2)), Vector3(0.05, 0.045, 0.12), seg, hide.darkened(0.1), belly, 0.0, 42))
	_eyes(c, head, Vector3(0.07, 0.05, -0.1), 0.022, Color("#2a1a10"))
	# Crest filaments on the head and along the neck.
	var fringe := _mesh(c, "fringe", 0, func(st):
		for k in 7:
			var t := float(k) / 6.0
			var outline := PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0.02), Vector2(0.015, 0.2 - t * 0.06), Vector2(-0.01, 0.17 - t * 0.06)])
			var x := Transform3D(Basis(Vector3.RIGHT, -0.9 - t * 0.3), Vector3(0, 0.05 + t * 0.02, 0.06 + t * 0.07))
			Kit.panel(st, x, outline, BANDS[1], Color("#f3c89a"), 0), true)
	_inst(c, head, fringe, Vector3.ZERO, 1, "Fringe")
	for side in [-1.0, 1.0]:
		_leg(c, b, Vector3(side * 0.15, -0.08, 0.06), side, {"upper": 0.42, "lower": 0.55, "r": 0.075, "top": hide, "low": Color("#4c2e22"),
			"foot": "claw", "thigh": 1.9, "hip0": Vector3(0.55, 0, 0), "knee0": Vector3(-1.05, 0, 0), "walk": 0.0 if side < 0 else 0.5, "run": 0.0 if side < 0 else 0.5,
			"fold_hip": 0.9, "fold_knee": 1.0})
		# Small forearms folded under the chest.
		var arm := _node(b, "Arm", Vector3(side * 0.13, -0.06, -0.32), Vector3(0.9, 0, side * 0.15))
		_inst(c, arm, _mesh(c, "arm", 0, func(st): Kit.limb(st, Transform3D.IDENTITY, 0.16, 0.03, 0.018, 4, hide, stripe)), Vector3.ZERO, 1)
	_tail(c, b, Vector3(0, 0.08, 0.3), 4, 0.95, 0.085, hide, stripe, 0.05)


# --- Shared body plans ----------------------------------------------------------

## Six sprawling legs in a tripod gait. y: yaw of each pair (front, middle, hind).
static func _six_legs(c: Dictionary, b: Node3D, z: Array, x: float, spec: Dictionary) -> void:
	var yaws := [0.55, 0.0, -0.55]
	for pair in 3:
		for side in [-1.0, 1.0]:
			var leg: Dictionary = spec.duplicate()
			var tri: bool = (pair % 2 == 0) == (side > 0)
			leg.merge({"mode": 1, "hip0": Vector3(0, yaws[pair], spec.get("splay", 1.15)), "knee0": Vector3(0, 0, -spec.get("bend", 1.75)),
				"walk": 0.0 if tri else 0.5, "run": 0.0 if tri else 0.5, "foot": spec.get("foot", "tip")}, true)
			_leg(c, b, Vector3(side * x, 0, z[pair]), side, leg, "leg%d" % pair)

## Four legs. sprawl = true for lizards and climbers (trot), false for upright walkers.
static func _four_legs(c: Dictionary, b: Node3D, front: Vector3, hind: Vector3, spec_front: Dictionary, spec_hind: Dictionary, sprawl := false) -> void:
	for side in [-1.0, 1.0]:
		var f := spec_front.duplicate()
		var h := spec_hind.duplicate()
		if sprawl:
			f.merge({"mode": 1, "walk": 0.0 if side > 0 else 0.5, "run": 0.0 if side > 0 else 0.5}, true)
			h.merge({"mode": 1, "walk": 0.5 if side > 0 else 0.0, "run": 0.5 if side > 0 else 0.0}, true)
		else:
			f.merge({"walk": 0.5 if side > 0 else 0.0, "run": 0.1 if side > 0 else 0.0}, true)
			h.merge({"walk": 0.75 if side > 0 else 0.25, "run": 0.6 if side > 0 else 0.5}, true)
		_leg(c, b, Vector3(side * front.x, front.y, front.z), side, f, "fleg")
		_leg(c, b, Vector3(side * hind.x, hind.y, hind.z), side, h, "hleg")

static func _flier_setup(c: Dictionary, cruise: float, rate: float, amp: float, glide: float) -> void:
	var rig = c.rig
	rig.flier = true
	rig.cruise_height = cruise
	rig.flap_rate = rate
	rig.flap_amp = amp
	rig.glide_share = glide

static func _mirror(outline: PackedVector2Array, sx := 1.0, sy := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in outline:
		out.append(Vector2(p.x * sx, p.y * sy))
	return out

# --- Rime -----------------------------------------------------------------------

## Frost crawler: a slow six-legged grazer of ice films with breath-grown spines.
static func _rime_crawler(c: Dictionary) -> void:
	_identity(c, "frost_crawler", "Frost crawler", "hexapod", 0.75, 1.6)
	var rig = c.rig
	rig.walk_speed = 0.6
	rig.run_speed = 2.4
	rig.stride = 0.55
	rig.swing = 0.35
	rig.lift = 0.6
	rig.bob = 0.012
	rig.rest_drop = 0.22
	rig.graze_pitch = 0.4
	var shell := Color("#5c7f92")
	var belly := Color("#c6dce4")
	var ice := Color("#e8f8ff")
	var b := _body(c, 0.45)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.02, -0.2)), Vector3(0.34, 0.2, 0.36), seg, shell, belly, 0.06, 51)
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.1), Vector3(0, 0.05, 0.35)), Vector3(0.38, 0.24, 0.5), seg, shell.darkened(0.1), belly, 0.08, 52))
	var spines := _mesh(c, "spines", 0, func(st):
		var rng := RandomNumberGenerator.new()
		rng.seed = 53
		for k in int(16 * float(c.orn)) + 4:
			var at := Vector3(rng.randf_range(-0.25, 0.25), 0.2 + rng.randf_range(0.0, 0.08), rng.randf_range(-0.3, 0.7))
			var tilt := Basis(Vector3.FORWARD, at.x * 1.6) * Basis(Vector3.RIGHT, rng.randf_range(-0.3, 0.3))
			Kit.crystal(st, Transform3D(tilt, at), rng.randf_range(0.14, 0.34), 0.03, Kit.glow(Color("#9fd8ee"), 0.15), ice, 5))
	_inst(c, b, spines, Vector3.ZERO, 0, "Spines")
	var head := _neck_head(c, b, Vector3(0, 0.0, -0.52), 0.0, 0.1, 0.0, shell, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.1)), Vector3(0.2, 0.13, 0.18), seg, shell, belly, 0.04, 54)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.4).rotated(Vector3.UP, side * 0.4), Vector3(side * 0.08, -0.06, -0.24)), 0.14, 0.03, 4, belly, ice, 0.5, 2))
	_eyes(c, head, Vector3(0.12, 0.05, -0.2), 0.022, Color("#0e1a22"))
	for side in [-1.0, 1.0]:
		_feeler(c, head, Vector3(side * 0.07, 0.08, -0.22), Vector3(-0.9, side * 0.3, side * 0.4), 0.32, 0.012, shell, ice)
	_six_legs(c, b, [-0.32, 0.05, 0.42], 0.26, {"upper": 0.3, "lower": 0.42, "r": 0.045, "top": shell, "low": Color("#2e4452"), "splay": 1.2, "bend": 1.85, "fold_knee": 0.6})

## Snow glider: long-winged and pale, with two tail streamers.
static func _rime_glider(c: Dictionary) -> void:
	_identity(c, "snow_glider", "Snow glider", "flier", 0.45, 1.1)
	_flier_setup(c, 14.0, 0.5, 0.55, 0.7)
	var rig = c.rig
	rig.walk_speed = 0.5
	rig.run_speed = 9.0
	rig.stride = 0.25
	rig.rest_drop = 0.06
	var white := Color("#eef4f6")
	var grey := Color("#8ea4b0")
	var b := _body(c, 0.3)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.11, 0.1, 0.3), seg, grey.lightened(0.3), white, 0.02, 61))
	var head := _neck_head(c, b, Vector3(0, 0.04, -0.26), 0.08, 0.05, 0.6, white, white)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.01, -0.04)), Vector3(0.06, 0.06, 0.08), seg, white, white, 0.0, 62)
		Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, -0.005, -0.1)), 0.09, 0.02, 4, Color("#3a4248"), Color("#22282c")))
	_eyes(c, head, Vector3(0.045, 0.025, -0.07), 0.012)
	var wing := PackedVector2Array([Vector2(0, 0.1), Vector2(0.35, 0.14), Vector2(0.8, 0.1), Vector2(1.25, 0.02), Vector2(1.5, -0.08), Vector2(1.2, -0.12), Vector2(0.9, -0.2), Vector2(0.5, -0.24), Vector2(0.15, -0.2), Vector2(0, -0.14)])
	for side in [-1.0, 1.0]:
		_wing(c, b, Vector3(side * 0.08, 0.06, -0.05), side, wing, white, grey, "wing", {"fold": 1.35, "dihedral": 0.12, "rest_lift": 0.05})
	var streamer := _mesh(c, "streamer", 0, func(st):
		Kit.panel(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), PackedVector2Array([Vector2(-0.03, 0), Vector2(0.03, 0), Vector2(0.02, 0.6), Vector2(0.0, 0.75), Vector2(-0.02, 0.6)]), white, grey.darkened(0.3), 0), true)
	var tails := _tail(c, b, Vector3(0, 0.02, 0.26), 1, 0.12, 0.06, grey, white, 0.05)
	for side in [-1.0, 1.0]:
		var n := _node(tails[0], "Streamer", Vector3(side * 0.03, 0, 0.1), Vector3(0, side * 0.12, 0))
		_inst(c, n, streamer, Vector3.ZERO, 1)
	for side in [-1.0, 1.0]:
		_leg(c, b, Vector3(side * 0.05, -0.06, 0.02), side, {"upper": 0.1, "lower": 0.12, "r": 0.015, "top": grey, "low": Color("#3a4248"), "foot": "claw",
			"hip0": Vector3(0.3, 0, 0), "knee0": Vector3(-0.6, 0, 0), "walk": 0.0 if side < 0 else 0.5, "fold_knee": 0.5})

# --- Cinder ---------------------------------------------------------------------

## Ember beetle: wing cases cracked by glowing seams that store the day's heat.
static func _cinder_beetle(c: Dictionary) -> void:
	_identity(c, "ember_beetle", "Ember beetle", "hexapod", 0.45, 0.85)
	var rig = c.rig
	rig.walk_speed = 0.7
	rig.run_speed = 2.8
	rig.stride = 0.3
	rig.lift = 0.6
	rig.bob = 0.006
	rig.rest_drop = 0.1
	rig.graze_pitch = 0.3
	var shell := Color("#2a2224")
	var seam := Kit.glow(Color("#ff7a2a"), 0.9)
	var b := _body(c, 0.26)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.0, -0.18)), Vector3(0.14, 0.09, 0.12), seg, shell, shell.lightened(0.15), 0.0, 71)
		for side in [-1.0, 1.0]:
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.FORWARD, side * 0.12), Vector3(side * 0.085, 0.04, 0.14)), Vector3(0.11, 0.12, 0.3), seg, shell.lightened(0.08), shell, 0.03, 72 + int(side)))
	var seams := _mesh(c, "seams", 0, func(st):
		Kit.box(st, Transform3D(Basis(), Vector3(0, 0.155, 0.14)), Vector3(0.018, 0.02, 0.56), seam, seam)
		var rng := RandomNumberGenerator.new()
		rng.seed = 74
		for k in 9:
			var side := -1.0 if k % 2 == 0 else 1.0
			var z := rng.randf_range(-0.08, 0.38)
			Kit.box(st, Transform3D(Basis(Vector3.UP, side * rng.randf_range(0.4, 1.1)) * Basis(Vector3.FORWARD, side * 0.5), Vector3(side * 0.08, 0.13, z)), Vector3(0.012, 0.012, rng.randf_range(0.08, 0.16)), seam, seam))
	_inst(c, b, seams, Vector3.ZERO, 0, "Seams")
	var head := _neck_head(c, b, Vector3(0, -0.01, -0.29), 0.0, 0.05, 0.0, shell, shell)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.04)), Vector3(0.08, 0.06, 0.07), seg, shell, shell, 0.0, 75)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.3).rotated(Vector3.UP, -side * 0.5), Vector3(side * 0.04, -0.01, -0.09)), 0.09, 0.015, 3, shell, Color("#7a3a20"), -0.7, 2))
	_eyes(c, head, Vector3(0.055, 0.02, -0.08), 0.014, Color("#ffb46a"), 0.6)
	for side in [-1.0, 1.0]:
		_feeler(c, head, Vector3(side * 0.04, 0.04, -0.09), Vector3(-0.7, side * 0.4, side * 0.3), 0.16, 0.006, shell, Color("#ff9a4a"))
	_six_legs(c, b, [-0.17, -0.06, 0.06], 0.1, {"upper": 0.16, "lower": 0.22, "r": 0.018, "top": shell, "low": Color("#140f10"), "splay": 1.25, "bend": 1.9, "fold_knee": 0.7})

## Cinder lizard: flat and fast, with a glowing throat fan and a banded tail.
static func _cinder_lizard(c: Dictionary) -> void:
	_identity(c, "cinder_lizard", "Cinder lizard", "sprawl", 0.35, 1.5)
	var rig = c.rig
	rig.walk_speed = 1.0
	rig.run_speed = 6.5
	rig.stride = 0.5
	rig.swing = 0.6
	rig.lift = 0.5
	rig.bob = 0.008
	rig.rest_drop = 0.1
	rig.graze_pitch = 0.3
	var hide := Color("#3e3236")
	var belly := Color("#8a6a5a")
	var ember := Color("#ff6a2a")
	var b := _body(c, 0.2)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(0.14, 0.08, 0.36), seg, hide, belly, 0.04, 81)
		for k in 5:
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.07, -0.24 + k * 0.12)), Vector3(0.05, 0.025, 0.04), maxi(5, seg - 3), Kit.glow(ember, 0.5), hide, 0.0, 82 + k))
	var head := _neck_head(c, b, Vector3(0, 0.02, -0.34), 0.1, 0.07, 0.25, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.08)), Vector3(0.08, 0.05, 0.13), seg, hide, belly, 0.03, 88)
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0, -0.05, -0.02)), Vector3(0.05, 0.06, 0.07), seg, Kit.glow(ember, 0.7), Kit.glow(Color("#ffc06a"), 0.8), 0.0, 89))
	_eyes(c, head, Vector3(0.06, 0.03, -0.1), 0.014, Color("#ffcf6a"), 0.3)
	var leg := {"upper": 0.13, "lower": 0.14, "r": 0.03, "top": hide, "low": Color("#1e1618"), "foot": "claw", "hip0": Vector3(0, 0.2, 1.2), "knee0": Vector3(0, 0, -1.6), "fold_knee": 0.4}
	var hind := leg.duplicate()
	hind.merge({"upper": 0.15, "r": 0.035, "hip0": Vector3(0, -0.3, 1.2)}, true)
	_four_legs(c, b, Vector3(0.1, -0.02, -0.22), Vector3(0.1, -0.02, 0.24), leg, hind, true)
	_tail(c, b, Vector3(0, 0, 0.34), 5, 0.75, 0.07, hide, ember.darkened(0.5), -0.05)

# --- Verdance -------------------------------------------------------------------

## Mossback herd grazer: tall, long-necked, carrying a little garden on its back.
static func _verdance_grazer(c: Dictionary) -> void:
	_identity(c, "mossback_grazer", "Mossback herd grazer", "quad", 2.3, 2.4)
	var rig = c.rig
	rig.walk_speed = 1.1
	rig.run_speed = 6.0
	rig.stride = 1.6
	rig.swing = 0.38
	rig.lift = 0.6
	rig.bob = 0.04
	rig.rest_drop = 0.55
	rig.graze_pitch = 1.25
	var hide := Color("#7a6a52")
	var belly := Color("#d8ccb0")
	var moss := Color("#5f8a4a")
	var b := _body(c, 1.25)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3.ZERO), Vector3(0.42, 0.42, 0.85), seg, hide, belly, 0.04, 91)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.3, -0.05)), Vector3(0.36, 0.2, 0.72), seg, moss, moss.darkened(0.3), 0.18, 92))
	var garden := _mesh(c, "garden", 0, func(st):
		var rng := RandomNumberGenerator.new()
		rng.seed = 93
		for k in int(14 * float(c.orn)) + 4:
			var at := Vector3(rng.randf_range(-0.22, 0.22), 0.46, rng.randf_range(-0.55, 0.5))
			var petal := [Color("#e8d26a"), Color("#f2f0e4"), Color("#c87a9a")][k % 3] as Color
			Kit.prism(st, Transform3D(Basis(), at), rng.randf_range(0.06, 0.16), 0.008, 0.006, 3, moss, moss, false)
			Kit.ellipsoid(st, Transform3D(Basis(), at + Vector3.UP * 0.15), Vector3(0.035, 0.02, 0.035), 5, petal, petal.darkened(0.2)))
	_inst(c, b, garden, Vector3.ZERO, 1, "Garden")
	var head := _neck_head(c, b, Vector3(0, 0.25, -0.78), 0.95, 0.15, 1.0, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, -0.02, -0.12)), Vector3(0.13, 0.14, 0.24), seg, hide, belly, 0.02, 94)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.1, -0.3)), Vector3(0.1, 0.08, 0.1), seg, hide.darkened(0.25), belly, 0.0, 95)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.FORWARD, side * 0.6), Vector3(side * 0.08, 0.1, -0.02)), 0.36, 0.04, 5, Color("#d8c8a0"), Color("#6a5a40"), 2.2, 5)
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.FORWARD, side * 1.1), Vector3(side * 0.15, 0.06, 0.02)), Vector3(0.04, 0.1, 0.03), 5, hide, belly, 0.0, 96))
	_eyes(c, head, Vector3(0.11, 0.04, -0.17), 0.025)
	var front := {"upper": 0.55, "lower": 0.6, "r": 0.1, "top": hide, "low": Color("#3a3226"), "foot": "hoof", "hip0": Vector3(0.05, 0, 0), "knee0": Vector3(-0.1, 0, 0), "fold_hip": -0.5, "fold_knee": 1.6}
	var hind := {"upper": 0.55, "lower": 0.62, "r": 0.12, "top": hide, "low": Color("#3a3226"), "foot": "hoof", "thigh": 1.6, "hip0": Vector3(0.3, 0, 0), "knee0": Vector3(-0.55, 0, 0), "fold_hip": 0.9, "fold_knee": 1.3}
	_four_legs(c, b, Vector3(0.28, -0.15, -0.55), Vector3(0.28, -0.1, 0.55), front, hind)
	_tail(c, b, Vector3(0, 0.15, 0.85), 3, 0.6, 0.07, hide, Color("#3a3226"), 0.9)

## Lantern pollinator: four wings and a softly lit abdomen.
static func _verdance_pollinator(c: Dictionary) -> void:
	_identity(c, "lantern_pollinator", "Lantern pollinator", "insect_flier", 0.25, 0.4)
	_flier_setup(c, 1.6, 4.0, 0.7, 0.0)
	var rig = c.rig
	rig.walk_speed = 0.3
	rig.run_speed = 5.0
	rig.stride = 0.12
	rig.rest_drop = 0.02
	var fur := Color("#c8a04a")
	var dark := Color("#3a2a1a")
	var lamp := Kit.glow(Color("#ffe07a"), 0.8)
	var b := _body(c, 0.12)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.03)), Vector3(0.05, 0.05, 0.06), seg, fur, fur.darkened(0.2), 0.15, 101)
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(0, -0.02, 0.09)), Vector3(0.045, 0.045, 0.09), seg, dark, lamp, 0.0, 102)
		for k in 3:
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.4), Vector3(0, -0.01 - k * 0.018, 0.06 + k * 0.035)), Vector3(0.048, 0.048, 0.012), maxi(5, seg - 3), dark, dark, 0.0, 103 + k))
	var head := _neck_head(c, b, Vector3(0, 0.01, -0.08), 0.0, 0.02, 0.0, fur, fur)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.02)), Vector3(0.035, 0.035, 0.03), seg, dark, dark, 0.0, 106)
		Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.9), Vector3(0, -0.02, -0.04)), 0.07, 0.005, 3, dark, dark, 0.3, 2))
	_eyes(c, head, Vector3(0.026, 0.01, -0.03), 0.014, Color("#2a3a2a"))
	for side in [-1.0, 1.0]:
		_feeler(c, head, Vector3(side * 0.012, 0.03, -0.03), Vector3(-0.5, side * 0.3, side * 0.2), 0.07, 0.003, dark, fur)
	var fore := PackedVector2Array([Vector2(0, 0.01), Vector2(0.06, 0.03), Vector2(0.16, 0.02), Vector2(0.2, -0.02), Vector2(0.14, -0.05), Vector2(0.05, -0.04)])
	var hind := PackedVector2Array([Vector2(0, 0), Vector2(0.05, 0.0), Vector2(0.12, -0.02), Vector2(0.11, -0.06), Vector2(0.04, -0.05)])
	var membrane := Color(0.9, 0.95, 0.9)
	for side in [-1.0, 1.0]:
		_wing(c, b, Vector3(side * 0.035, 0.04, -0.04), side, fore, membrane, Color("#c8e0d0"), "forewing", {"fold": 1.2, "dihedral": 0.2, "veins": 3, "rate": 1.0})
		_wing(c, b, Vector3(side * 0.035, 0.035, -0.01), side, hind, membrane, Color("#c8e0d0"), "hindwing", {"fold": 1.3, "dihedral": 0.15, "veins": 2, "rate": 1.0, "offset": 0.12})
	for pair in 3:
		for side in [-1.0, 1.0]:
			_leg(c, b, Vector3(side * 0.025, -0.03, -0.05 + pair * 0.03), side, {"upper": 0.04, "lower": 0.06, "r": 0.005, "top": dark, "low": dark, "foot": "tip", "mode": 1,
				"hip0": Vector3(0, 0.4 - pair * 0.4, 1.0), "knee0": Vector3(0, 0, -1.4), "walk": 0.0 if (pair % 2 == 0) == (side > 0) else 0.5, "fold_knee": 0.3}, "leg%d" % pair)

# --- Aurelia --------------------------------------------------------------------

## Dune burrower: a sand swimmer with a shovel-plated head.
static func _aurelia_burrower(c: Dictionary) -> void:
	_identity(c, "dune_burrower", "Dune burrower", "serpent", 0.4, 3.2)
	var rig = c.rig
	rig.walk_speed = 1.2
	rig.run_speed = 5.0
	rig.stride = 1.2
	rig.wave = 0.42
	var hide := Color("#c49a5a")
	var belly := Color("#f0dcae")
	var band := Color("#8a5a30")
	var b := _body(c, 0.2)
	var head := _node(b, "Head", Vector3(0, 0.02, -0.15))
	rig.head = head
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.12)), Vector3(0.18, 0.13, 0.24), seg, hide, belly, 0.03, 111)
		# Shovel plates.
		for k in 3:
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.5 + k * 0.15), Vector3(0, 0.06 - k * 0.02, -0.25 + k * 0.08)), Vector3(0.2 - k * 0.02, 0.03, 0.12), 7, band.lightened(k * 0.15), band.darkened(0.2), 0.0, 112 + k))
	_eyes(c, head, Vector3(0.13, 0.06, -0.12), 0.016)
	var p := b
	var segs := 9
	for i in segs:
		var n := _node(p, "Spine%d" % i, Vector3(0, 0, 0.32 if i > 0 else 0.1))
		var r := 0.19 * (1.0 - float(i) / (segs + 1)) + 0.03
		var col := band if i % 2 == 0 else hide
		_core(c, n, "seg%d" % i, func(st, seg):
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, 0.16)), Vector3(r, r * 0.85, 0.2), seg, col, belly, 0.05, 120 + i)
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, r * 0.75, 0.1)), r * 0.6, r * 0.25, 4, col.darkened(0.2), belly, 0.4, 2))
		rig.spine.append(n)
		p = n

## Sailback: a dune-crest basker with a veined dorsal sail.
static func _aurelia_sailback(c: Dictionary) -> void:
	_identity(c, "sailback", "Sailback", "quad", 1.7, 2.6)
	var rig = c.rig
	rig.walk_speed = 0.9
	rig.run_speed = 4.5
	rig.stride = 1.1
	rig.swing = 0.42
	rig.bob = 0.025
	rig.rest_drop = 0.3
	rig.graze_pitch = 0.6
	var hide := Color("#b88a4a")
	var belly := Color("#ecd8a8")
	var sail_root := Color("#c25a2a")
	var sail_tip := Color("#f2c06a")
	var b := _body(c, 0.62)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(0.32, 0.3, 0.75), seg, hide, belly, 0.04, 131))
	var sail := _mesh(c, "sail", 0, func(st):
		var outline := PackedVector2Array([Vector2(0, 0)])
		for k in 9:
			var t := float(k) / 8.0
			outline.append(Vector2(0.62 - t * 1.3, 0.25 + sin(t * PI) * 0.85 + (0.06 if k % 2 == 0 else 0.0)))
		outline.append(Vector2(-0.75, 0))
		Kit.panel(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.22, 0)), outline, sail_root, sail_tip, 7)
		for k in 8:
			var z := -0.6 + k * 0.17
			Kit.horn(st, Transform3D(Basis(), Vector3(0, 0.2, z)), 0.25 + sin(float(k + 1) / 9.0 * PI) * 0.8, 0.02, 4, sail_root.darkened(0.3), sail_tip.darkened(0.2), 0.0, 1), true)
	_inst(c, b, sail, Vector3.ZERO, 0, "Sail")
	var head := _neck_head(c, b, Vector3(0, 0.05, -0.72), 0.35, 0.13, 0.4, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.14)), Vector3(0.13, 0.12, 0.25), seg, hide, belly, 0.02, 133)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.08, -0.06)), Vector3(0.1, 0.05, 0.1), seg, sail_root, hide, 0.0, 134))
	_eyes(c, head, Vector3(0.1, 0.04, -0.2), 0.02)
	var front := {"upper": 0.3, "lower": 0.3, "r": 0.09, "top": hide, "low": Color("#5a3a22"), "foot": "claw", "hip0": Vector3(0, 0, 0.35), "knee0": Vector3(0, 0, -0.6), "fold_knee": 0.6}
	var hind := front.duplicate()
	hind.merge({"upper": 0.34, "r": 0.11, "hip0": Vector3(0, 0, 0.3)}, true)
	_four_legs(c, b, Vector3(0.22, -0.1, -0.45), Vector3(0.22, -0.05, 0.45), front, hind, true)
	_tail(c, b, Vector3(0, 0.05, 0.7), 4, 1.1, 0.12, hide, sail_root, 0.15)

# --- Ferrum ---------------------------------------------------------------------

## Iron scavenger: lean and wary, with metallic dorsal spines.
static func _ferrum_scavenger(c: Dictionary) -> void:
	_identity(c, "iron_scavenger", "Iron scavenger", "quad", 1.0, 1.6)
	var rig = c.rig
	rig.walk_speed = 1.3
	rig.run_speed = 7.0
	rig.stride = 1.0
	rig.swing = 0.5
	rig.lift = 0.7
	rig.bob = 0.03
	rig.rest_drop = 0.35
	rig.graze_pitch = 0.9
	var hide := Color("#5a5450")
	var belly := Color("#a89a8a")
	var metal := Color("#b7c0c4")
	var rust := Color("#8a4a2a")
	var b := _body(c, 0.62)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.02, -0.12)), Vector3(0.22, 0.26, 0.4), seg, hide, belly, 0.05, 141)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.02, 0.25)), Vector3(0.18, 0.2, 0.3), seg, hide.darkened(0.05), belly, 0.04, 142))
	var spines := _mesh(c, "spines", 0, func(st):
		for k in 11:
			var z := -0.42 + k * 0.08
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 0.25 - absf(z + 0.1) * 0.12, z)), 0.18 - absf(z + 0.12) * 0.12, 0.025, 4, rust, metal, 0.3, 2))
	_inst(c, b, spines, Vector3.ZERO, 0, "Spines")
	var head := _neck_head(c, b, Vector3(0, 0.12, -0.42), 0.22, 0.09, 0.45, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.08)), Vector3(0.1, 0.1, 0.13), seg, hide, belly, 0.03, 143)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.03, -0.24)), Vector3(0.06, 0.05, 0.12), seg, hide.darkened(0.2), belly, 0.0, 144)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.FORWARD, side * 0.35) * Basis(Vector3.RIGHT, 0.3), Vector3(side * 0.06, 0.08, -0.02)), 0.12, 0.035, 4, hide, rust, 0.0, 1))
	_eyes(c, head, Vector3(0.07, 0.04, -0.16), 0.017, Color("#c8d0a0"), 0.25)
	var front := {"upper": 0.28, "lower": 0.32, "r": 0.06, "top": hide, "low": Color("#2a2624"), "foot": "pad", "hip0": Vector3(0.05, 0, 0), "knee0": Vector3(-0.1, 0, 0), "fold_hip": -0.5, "fold_knee": 1.5}
	var hind := {"upper": 0.3, "lower": 0.34, "r": 0.07, "top": hide, "low": Color("#2a2624"), "foot": "pad", "thigh": 1.6, "hip0": Vector3(0.35, 0, 0), "knee0": Vector3(-0.7, 0, 0), "fold_hip": 0.8, "fold_knee": 1.3}
	_four_legs(c, b, Vector3(0.14, -0.12, -0.28), Vector3(0.14, -0.08, 0.32), front, hind)
	_tail(c, b, Vector3(0, 0.08, 0.5), 3, 0.5, 0.05, hide, metal, -0.3)

## Compass beetle: a lodestone horn that settles toward the world's north pole.
static func _ferrum_compass(c: Dictionary) -> void:
	_identity(c, "compass_beetle", "Compass beetle", "hexapod", 0.35, 0.6)
	var rig = c.rig
	rig.walk_speed = 0.5
	rig.run_speed = 2.0
	rig.stride = 0.22
	rig.bob = 0.004
	rig.rest_drop = 0.08
	rig.graze_pitch = 0.25
	var shell := Color("#6a747a")
	var sheen := Color("#c9d3d6")
	var needle := Kit.glow(Color("#7fc4e8"), 0.7)
	var b := _body(c, 0.2)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.02, 0.06)), Vector3(0.12, 0.09, 0.18), seg, sheen, shell.darkened(0.3), 0.0, 151)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.12)), Vector3(0.09, 0.06, 0.07), seg, shell, shell.darkened(0.3), 0.0, 152)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 0.105, 0.06)), Vector3(0.008, 0.01, 0.34), Color("#2a3034"), Color("#2a3034")))
	var head := _neck_head(c, b, Vector3(0, 0, -0.19), 0.0, 0.04, 0.0, shell, shell)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.03)), Vector3(0.06, 0.045, 0.05), seg, shell, shell.darkened(0.3), 0.0, 153)
		Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.1), Vector3(0, 0.02, -0.06)), 0.2, 0.022, 5, shell.darkened(0.2), needle, -0.4, 3)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.12, -0.22)), Vector3(0.016, 0.016, 0.016), 5, needle, needle, 0.0, 154))
	_eyes(c, head, Vector3(0.04, 0.015, -0.06), 0.01)
	_six_legs(c, b, [-0.1, 0.0, 0.1], 0.08, {"upper": 0.11, "lower": 0.16, "r": 0.014, "top": shell, "low": Color("#22282c"), "splay": 1.2, "bend": 1.85, "fold_knee": 0.6})

# --- Canopy ---------------------------------------------------------------------

## Bough climber: wide-eyed, long-fingered, with a coiled grasping tail.
static func _canopy_climber(c: Dictionary) -> void:
	_identity(c, "bough_climber", "Bough climber", "sprawl", 0.5, 1.3)
	var rig = c.rig
	rig.walk_speed = 0.8
	rig.run_speed = 4.0
	rig.stride = 0.45
	rig.swing = 0.55
	rig.lift = 0.6
	rig.bob = 0.015
	rig.rest_drop = 0.12
	rig.graze_pitch = 0.5
	var fur := Color("#5a6a3a")
	var belly := Color("#c8c09a")
	var stripe := Color("#2e3a22")
	var b := _body(c, 0.3)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(0.14, 0.13, 0.28), seg, fur, belly, 0.08, 161)
		for k in 3:
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.08, -0.12 + k * 0.12)), Vector3(0.12, 0.06, 0.03), maxi(5, seg - 3), stripe, stripe, 0.0, 162 + k))
	var head := _neck_head(c, b, Vector3(0, 0.05, -0.27), 0.06, 0.07, 0.6, fur, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.02, -0.06)), Vector3(0.1, 0.09, 0.09), seg, fur, belly, 0.05, 166)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.02, -0.13)), Vector3(0.045, 0.04, 0.05), seg, belly, belly, 0.0, 167)
		for side in [-1.0, 1.0]:
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.FORWARD, side * 0.5), Vector3(side * 0.09, 0.1, -0.02)), Vector3(0.05, 0.07, 0.015), 6, fur, belly.darkened(0.2), 0.0, 168))
	_eyes(c, head, Vector3(0.055, 0.04, -0.12), 0.032, Color("#c8a83a"), 0.25)
	var leg := {"upper": 0.15, "lower": 0.17, "r": 0.03, "top": fur, "low": stripe, "foot": "claw", "hip0": Vector3(0, 0.25, 1.0), "knee0": Vector3(0, 0, -1.5), "fold_knee": 0.5}
	var hind := leg.duplicate()
	hind.merge({"upper": 0.17, "r": 0.035, "hip0": Vector3(0, -0.3, 1.0)}, true)
	_four_legs(c, b, Vector3(0.1, -0.03, -0.16), Vector3(0.1, -0.03, 0.18), leg, hind, true)
	var tail := _tail(c, b, Vector3(0, 0.04, 0.26), 6, 0.8, 0.04, fur, stripe, -0.35)
	for i in tail.size():
		if i > 2:
			tail[i].rotation.x = -0.45  # the curl at the tip

## Luminous moth: broad wings with glowing eyespots.
static func _canopy_moth(c: Dictionary) -> void:
	_identity(c, "luminous_moth", "Luminous moth", "insect_flier", 0.2, 0.3)
	_flier_setup(c, 2.5, 1.6, 0.85, 0.2)
	var rig = c.rig
	rig.walk_speed = 0.2
	rig.run_speed = 3.0
	rig.stride = 0.1
	rig.rest_drop = 0.0
	var fur := Color("#6a6a52")
	var wing_col := Color("#5a6248")
	var spot := Kit.glow(Color("#8af0c8"), 0.9)
	var b := _body(c, 0.07)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.01)), Vector3(0.03, 0.03, 0.04), seg, fur, fur.darkened(0.2), 0.2, 171)
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, -0.005, 0.06)), Vector3(0.025, 0.025, 0.06), seg, fur.darkened(0.15), Kit.glow(Color("#8af0c8"), 0.4), 0.1, 172))
	var head := _neck_head(c, b, Vector3(0, 0, -0.05), 0.0, 0.01, 0.0, fur, fur)
	_inst(c, head, _mesh(c, "head", 0, func(st): Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.012)), Vector3(0.018, 0.018, 0.016), 6, fur, fur, 0.0, 173)), Vector3.ZERO, 0)
	for side in [-1.0, 1.0]:
		var f := _node(head, "Plume", Vector3(side * 0.008, 0.012, -0.02), Vector3(-0.6, side * 0.5, side * 0.2))
		_inst(c, f, _mesh(c, "plume", 0, func(st): Kit.panel(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), PackedVector2Array([Vector2(0, 0), Vector2(0.015, 0.03), Vector2(0.008, 0.07), Vector2(-0.008, 0.07), Vector2(-0.015, 0.03)]), fur, Color("#c8c0a0"), 3), true), Vector3.ZERO, 1)
		rig.feelers.append(f)
	var fore := PackedVector2Array([Vector2(0, 0.02), Vector2(0.08, 0.06), Vector2(0.2, 0.06), Vector2(0.26, 0.0), Vector2(0.2, -0.06), Vector2(0.08, -0.05)])
	var hindw := PackedVector2Array([Vector2(0, -0.02), Vector2(0.06, -0.02), Vector2(0.16, -0.06), Vector2(0.15, -0.13), Vector2(0.06, -0.11)])
	var spots := _mesh(c, "eyespot", 0, func(st):
		var flat := Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3(0.17, 0.004, -0.0))
		Kit.panel(st, flat, PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0.0), Vector2(0.021, 0.021), Vector2(0, 0.03), Vector2(-0.021, 0.021), Vector2(-0.03, 0), Vector2(-0.021, -0.021), Vector2(0, -0.03), Vector2(0.021, -0.021), Vector2(0.03, 0.0)]), spot, spot, 0), true)
	for side in [-1.0, 1.0]:
		var w := _wing(c, b, Vector3(side * 0.02, 0.02, -0.01), side, fore, wing_col, wing_col.lightened(0.25), "forewing", {"fold": 0.9, "dihedral": 0.3, "veins": 4, "rest_lift": 0.0})
		_inst(c, w.get_child(0), spots, Vector3.ZERO, 0)
		_wing(c, b, Vector3(side * 0.02, 0.018, 0.02), side, hindw, wing_col.darkened(0.1), Kit.glow(Color("#8af0c8"), 0.3), "hindwing", {"fold": 1.0, "dihedral": 0.25, "veins": 3, "offset": 0.08, "rest_lift": 0.0})
	for pair in 3:
		for side in [-1.0, 1.0]:
			_leg(c, b, Vector3(side * 0.015, -0.02, -0.025 + pair * 0.02), side, {"upper": 0.03, "lower": 0.045, "r": 0.004, "top": fur, "low": fur.darkened(0.4), "foot": "tip", "mode": 1,
				"hip0": Vector3(0, 0.4 - pair * 0.4, 1.0), "knee0": Vector3(0, 0, -1.4), "walk": 0.0 if (pair % 2 == 0) == (side > 0) else 0.5, "fold_knee": 0.3}, "leg%d" % pair)

# --- Obsidia --------------------------------------------------------------------

## Glass crawler: a carapace grown into shards of volcanic glass.
static func _obsidia_crawler(c: Dictionary) -> void:
	_identity(c, "glass_crawler", "Glass crawler", "hexapod", 0.8, 1.4)
	var rig = c.rig
	rig.walk_speed = 0.8
	rig.run_speed = 3.6
	rig.stride = 0.5
	rig.lift = 0.65
	rig.bob = 0.01
	rig.rest_drop = 0.2
	rig.graze_pitch = 0.35
	var shell := Color("#1e1a22")
	var glass := Color("#3a2a48")
	var shine := Color("#a88ac8")
	var b := _body(c, 0.42)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.18)), Vector3(0.26, 0.16, 0.24), seg, shell, shell.lightened(0.1), 0.1, 181)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.03, 0.25)), Vector3(0.3, 0.2, 0.38), seg, shell, shell.lightened(0.1), 0.1, 182))
	var shards := _mesh(c, "shards", 0, func(st):
		var rng := RandomNumberGenerator.new()
		rng.seed = 183
		for k in int(14 * float(c.orn)) + 6:
			var at := Vector3(rng.randf_range(-0.2, 0.2), 0.15, rng.randf_range(-0.3, 0.5))
			var tilt := Basis(Vector3.FORWARD, at.x * 2.4) * Basis(Vector3.RIGHT, rng.randf_range(-0.6, 0.4))
			Kit.horn(st, Transform3D(tilt, at), rng.randf_range(0.15, 0.4), rng.randf_range(0.04, 0.08), 4, glass, Kit.glow(shine, 0.2), 0.0, 1))
	_inst(c, b, shards, Vector3.ZERO, 0, "Shards")
	var head := _neck_head(c, b, Vector3(0, -0.02, -0.4), 0.0, 0.1, 0.0, shell, shell)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.08)), Vector3(0.15, 0.1, 0.12), seg, shell, shell, 0.05, 184)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.5).rotated(Vector3.UP, -side * 0.35), Vector3(side * 0.08, -0.04, -0.16)), 0.18, 0.03, 4, shell, glass, -0.8, 3))
	for k in 2:
		_eyes(c, head, Vector3(0.05 + k * 0.04, 0.06 - k * 0.02, -0.17), 0.013, Color("#ff5a3a"), 0.8)
	_six_legs(c, b, [-0.25, 0.02, 0.32], 0.2, {"upper": 0.32, "lower": 0.46, "r": 0.04, "top": shell, "low": glass, "splay": 1.05, "bend": 1.75, "fold_knee": 0.7})

## Ash glider: soot-dark membranes with ember-lit trailing edges.
static func _obsidia_glider(c: Dictionary) -> void:
	_identity(c, "ash_glider", "Ash glider", "flier", 0.5, 1.2)
	_flier_setup(c, 22.0, 0.45, 0.6, 0.75)
	var rig = c.rig
	rig.walk_speed = 0.4
	rig.run_speed = 10.0
	rig.stride = 0.25
	rig.rest_drop = 0.05
	var soot := Color("#2a2428")
	var ember := Kit.glow(Color("#ff6a2a"), 0.8)
	var b := _body(c, 0.3)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D.IDENTITY, Vector3(0.1, 0.09, 0.32), seg, soot, Color("#4a3a3a"), 0.04, 191))
	var head := _neck_head(c, b, Vector3(0, 0.03, -0.3), 0.1, 0.045, 0.3, soot, soot)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.05)), Vector3(0.05, 0.05, 0.1), seg, soot, soot, 0.0, 192)
		Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, 1.3), Vector3(0, 0.03, 0.02)), 0.16, 0.02, 4, soot, ember, 0.2, 2))
	_eyes(c, head, Vector3(0.035, 0.02, -0.09), 0.01, Color("#ff9a4a"), 0.7)
	var wing := PackedVector2Array([Vector2(0, 0.14), Vector2(0.4, 0.12), Vector2(0.9, 0.04), Vector2(1.35, -0.06), Vector2(1.1, -0.1), Vector2(0.95, -0.22), Vector2(0.7, -0.16), Vector2(0.5, -0.3), Vector2(0.25, -0.22), Vector2(0, -0.3)])
	for side in [-1.0, 1.0]:
		_wing(c, b, Vector3(side * 0.06, 0.05, -0.05), side, wing, soot, ember, "wing", {"fold": 1.3, "dihedral": 0.18, "veins": 5, "rest_lift": 0.1})
	_tail(c, b, Vector3(0, 0, 0.3), 3, 0.45, 0.04, soot, ember, 0.05)
	for side in [-1.0, 1.0]:
		_leg(c, b, Vector3(side * 0.05, -0.05, 0.05), side, {"upper": 0.12, "lower": 0.12, "r": 0.015, "top": soot, "low": soot, "foot": "claw",
			"hip0": Vector3(0.3, 0, 0), "knee0": Vector3(-0.6, 0, 0), "walk": 0.0 if side < 0 else 0.5, "fold_knee": 0.5})

# --- Ilyra ----------------------------------------------------------------------

## Crown titan: the system's largest animal, crowned with aether crystal.
static func _ilyra_titan(c: Dictionary) -> void:
	_identity(c, "crown_titan", "Crown titan", "quad", 7.5, 11.0)
	var rig = c.rig
	rig.walk_speed = 1.4
	rig.run_speed = 3.5
	rig.stride = 4.2
	rig.swing = 0.28
	rig.lift = 0.4
	rig.bob = 0.12
	rig.rest_drop = 1.6
	rig.graze_pitch = 0.75
	rig.blend_rate = 0.04
	var hide := Color("#5a5687")
	var belly := Color("#b8b4d8")
	var plate := Color("#3e3a66")
	var crystal := Color("#a8e4ff")
	var b := _body(c, 4.3)
	_core(c, b, "torso", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3.ZERO), Vector3(1.9, 1.9, 3.6), seg, hide, belly, 0.05, 201)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.4, -2.2)), Vector3(1.8, 1.8, 1.6), seg, hide, belly, 0.05, 202)
		for k in 5:
			Kit.ellipsoid(st, Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 1.55 - absf(k - 2) * 0.12, -2.0 + k * 1.05)), Vector3(1.5, 0.35, 0.65), seg, plate, plate.darkened(0.2), 0.1, 203 + k))
	var crown := _mesh(c, "crown", 0, func(st):
		var rng := RandomNumberGenerator.new()
		rng.seed = 210
		for k in int(26 * float(c.orn)) + 8:
			var at := Vector3(rng.randf_range(-1.0, 1.0), 1.75, rng.randf_range(-2.4, 2.4))
			var l := rng.randf_range(0.8, 2.6) * (1.0 - absf(at.z) * 0.18)
			var tilt := Basis(Vector3.FORWARD, at.x * 0.5) * Basis(Vector3.RIGHT, rng.randf_range(-0.25, 0.25))
			Kit.crystal(st, Transform3D(tilt, at), l, l * 0.12, Kit.glow(Color("#6a7ad0"), 0.25), Kit.glow(crystal, 0.85), 6))
	_inst(c, b, crown, Vector3.ZERO, 0, "Crown")
	var head := _neck_head(c, b, Vector3(0, 0.6, -3.3), 1.6, 0.85, 0.35, hide, belly)
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -0.7)), Vector3(0.8, 0.75, 1.2), seg, hide, belly, 0.04, 211)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.25, -1.75)), Vector3(0.55, 0.45, 0.5), seg, hide.darkened(0.15), belly, 0.03, 212)
		for side in [-1.0, 1.0]:
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, -1.9).rotated(Vector3.UP, side * 0.25), Vector3(side * 0.45, -0.55, -1.5)), 1.3, 0.16, 6, Color("#e8e4f4"), Color("#b8b4c8"), -1.2, 5)
		for k in 7:
			var a := -1.2 + k * 0.4
			Kit.crystal(st, Transform3D(Basis(Vector3.FORWARD, a * 0.6) * Basis(Vector3.RIGHT, -0.4), Vector3(sin(a) * 0.5, 0.55, -0.5)), 0.7 - absf(a) * 0.2, 0.09, Kit.glow(Color("#6a7ad0"), 0.3), Kit.glow(crystal, 0.9), 5))
	_eyes(c, head, Vector3(0.62, 0.15, -1.2), 0.11, Color("#c8f0ff"), 0.6)
	var front := {"upper": 1.9, "lower": 2.0, "r": 0.55, "top": hide, "low": Color("#2a2844"), "foot": "hoof", "hip0": Vector3(0.03, 0, 0), "knee0": Vector3(-0.05, 0, 0), "fold_hip": -0.4, "fold_knee": 1.3}
	var hind := {"upper": 2.0, "lower": 1.9, "r": 0.62, "top": hide, "low": Color("#2a2844"), "foot": "hoof", "thigh": 1.5, "hip0": Vector3(0.2, 0, 0), "knee0": Vector3(-0.35, 0, 0), "fold_hip": 0.7, "fold_knee": 1.2}
	_four_legs(c, b, Vector3(1.25, -0.6, -2.4), Vector3(1.25, -0.5, 2.3), front, hind)
	_tail(c, b, Vector3(0, 0.3, 3.4), 4, 3.6, 0.6, hide, plate, 0.6)

## Reef leviathan: drifts over the aether reefs on broad fins.
static func _ilyra_leviathan(c: Dictionary) -> void:
	_identity(c, "reef_leviathan", "Reef leviathan", "swimmer", 3.0, 16.0)
	_flier_setup(c, 18.0, 0.3, 0.4, 0.0)
	var rig = c.rig
	rig.walk_speed = 2.0
	rig.run_speed = 6.0
	rig.stride = 8.0
	rig.wave = 0.18
	rig.blend_rate = 0.03
	var hide := Color("#3a5a8a")
	var belly := Color("#c8dcf0")
	var glow := Kit.glow(Color("#9ae8ff"), 0.85)
	var b := _body(c, 1.5)
	var head := _node(b, "Head", Vector3(0, 0, -1.2))
	rig.head = head
	_core(c, head, "head", func(st, seg):
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, -1.2)), Vector3(1.3, 1.1, 2.2), seg, hide, belly, 0.03, 221)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.35, -2.6)), Vector3(0.9, 0.5, 0.9), seg, hide.darkened(0.1), belly, 0.0, 222)
		for k in 6:
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.2 - k * 0.12, -1.2 + k * 0.25) + Vector3(0.9 - k * 0.05, 0, 0)), Vector3(0.04, 0.4, 0.06), 5, glow, glow, 0.0, 223 + k)
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, -0.2 - k * 0.12, -1.2 + k * 0.25) - Vector3(0.9 - k * 0.05, 0, 0)), Vector3(0.04, 0.4, 0.06), 5, glow, glow, 0.0, 223 + k))
	_eyes(c, head, Vector3(1.0, 0.2, -2.0), 0.1, Color("#c8f4ff"), 0.7)
	var p := b
	var segs := 7
	for i in segs:
		var n := _node(p, "Spine%d" % i, Vector3(0, 0, 0.0 if i == 0 else 1.9))
		var t := float(i) / segs
		var r := 1.25 * (1.0 - t * 0.8)
		_core(c, n, "seg%d" % i, func(st, seg):
			Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0, 0.9)), Vector3(r, r * 0.88, 1.15), seg, hide, belly, 0.03, 230 + i)
			Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0, r * 0.82, 0.6)), r * 0.7, r * 0.18, 4, hide.darkened(0.2), glow, 0.6, 2))
		rig.spine.append(n)
		if i == segs - 1:
			_inst(c, n, _mesh(c, "fluke", 0, func(st):
				Kit.panel(st, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 1.8)), PackedVector2Array([Vector2(0, 0), Vector2(1.6, 1.4), Vector2(1.2, 1.7), Vector2(0, 1.0), Vector2(-1.2, 1.7), Vector2(-1.6, 1.4)]), hide, glow, 4), true), Vector3.ZERO, 0, "Fluke")
		if i == 3:
			for side in [-1.0, 1.0]:
				var trail := _node(n, "Filament", Vector3(side * r * 0.6, -r * 0.6, 0.6), Vector3(0.6, 0, 0))
				_inst(c, trail, _mesh(c, "filament", 0, func(st): Kit.limb(st, Transform3D.IDENTITY, 3.5, 0.05, 0.02, 4, glow, Kit.glow(Color("#e8fbff"), 1.0))), Vector3.ZERO, 1)
		p = n
	for side in [-1.0, 1.0]:
		var fin := _node(b, "Fin", Vector3(side * 1.0, -0.5, 0.2))
		var holder := _node(fin, "Membrane")
		holder.scale = Vector3(side, 1, 1)
		_inst(c, holder, _mesh(c, "fin", 0, func(st):
			Kit.panel(st, Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)), Vector3.ZERO), PackedVector2Array([Vector2(0, 0.6), Vector2(1.8, 0.2), Vector2(3.8, -0.9), Vector2(3.2, -1.4), Vector2(1.6, -1.2), Vector2(0, -0.8)]), hide, glow, 6), true), Vector3.ZERO, 0, "Panel")
		rig.fins.append({"root": fin, "side": side, "offset": 0.0})
