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

# --- STUBS (replaced as each world is drawn) ---
static func _rime_crawler(c: Dictionary) -> void: _vesper_grazer(c)
static func _rime_glider(c: Dictionary) -> void: _vesper_runner(c)
static func _cinder_beetle(c: Dictionary) -> void: _vesper_grazer(c)
static func _cinder_lizard(c: Dictionary) -> void: _vesper_runner(c)
static func _verdance_grazer(c: Dictionary) -> void: _vesper_grazer(c)
static func _verdance_pollinator(c: Dictionary) -> void: _vesper_runner(c)
static func _aurelia_burrower(c: Dictionary) -> void: _vesper_grazer(c)
static func _aurelia_sailback(c: Dictionary) -> void: _vesper_runner(c)
static func _ferrum_scavenger(c: Dictionary) -> void: _vesper_grazer(c)
static func _ferrum_compass(c: Dictionary) -> void: _vesper_runner(c)
static func _canopy_climber(c: Dictionary) -> void: _vesper_grazer(c)
static func _canopy_moth(c: Dictionary) -> void: _vesper_runner(c)
static func _obsidia_crawler(c: Dictionary) -> void: _vesper_grazer(c)
static func _obsidia_glider(c: Dictionary) -> void: _vesper_runner(c)
static func _ilyra_titan(c: Dictionary) -> void: _vesper_grazer(c)
static func _ilyra_leviathan(c: Dictionary) -> void: _vesper_runner(c)
