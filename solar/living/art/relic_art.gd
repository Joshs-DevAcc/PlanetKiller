extends RefCounted
## Living Worlds ruins: one set piece per call, assembled from pooled modules.
##
## Each world has its own story told by its ruins (see docs/LIVING_ART.md):
## Vesper frontier settlement, Rime frozen lab, Cinder geothermal plant,
## Verdance botanical lab, Aurelia buried temple, Ferrum refinery, Canopy
## collapsed dome, Obsidia underground city, Ilyra lost civilization.
##
## The origin is the centre of the footprint at ground level. Foundations run
## 0.6 m below y = 0 so the piece sits into uneven terrain. Nothing collides;
## gameplay adds its own shapes if a ruin should be walkable.

const Kit := preload("res://solar/living/art/mesh_kit.gd")

const COPPER := Color("#b4673a")
const COPPER_DARK := Color("#6e3b24")
const INK := Color("#23262a")
const PAINT := Color("#d8cdb4")
const LAMP := Color("#ffc46a")

static func build(world_id: int, seed_value: int, quality := "Medium") -> Node3D:
	var w := clampi(world_id, 0, 8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(["relic", w, seed_value])
	var root := Node3D.new()
	root.name = ["FrontierSettlement", "FrozenLab", "GeothermalPlant", "BotanicalLab", "BuriedTemple", "Refinery", "CollapsedDome", "UndergroundCity", "LostCivilization"][w]
	var reach := {"Low": 0.6, "Medium": 0.85, "High": 1.0, "Ultra": 1.4}.get(quality.capitalize(), 0.85) as float
	var ctx := {"root": root, "rng": rng, "w": w, "reach": reach, "footprint": 4.0}
	match w:
		0: _frontier_settlement(ctx)
		1: _frozen_lab(ctx)
		2: _geothermal_plant(ctx)
		3: _botanical_lab(ctx)
		4: _buried_temple(ctx)
		5: _refinery(ctx)
		6: _collapsed_dome(ctx)
		7: _underground_city(ctx)
		_: _lost_civilization(ctx)
	root.set_meta("footprint", ctx.footprint)
	root.set_meta("theme", root.name)
	return root

## Places a pooled module. detail = true hides it beyond 70 m (scaled by quality).
static func _put(ctx: Dictionary, part: String, build: Callable, at: Vector3, yaw := 0.0, tilt := Vector3.ZERO, detail := false, thin := false) -> MeshInstance3D:
	var mesh := Kit.cached("relic/%d/%s" % [ctx.w, part], build, thin)
	var m := MeshInstance3D.new()
	m.name = part.to_pascal_case()
	m.mesh = mesh
	m.position = at
	m.rotation = Vector3(tilt.x, yaw, tilt.z)
	m.visibility_range_end = (70.0 if detail else 360.0) * float(ctx.reach)
	m.visibility_range_end_margin = 6.0
	if detail:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(ctx.root as Node3D).add_child(m)
	ctx.footprint = maxf(float(ctx.footprint), Vector2(at.x, at.z).length() + 1.5)
	return m

static func _scatter(ctx: Dictionary, part: String, build: Callable, count: int, radius: float) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * radius
		_put(ctx, part, build, Vector3(cos(a) * r, 0, sin(a) * r), rng.randf() * TAU, Vector3(rng.randf_range(-.15, .15), 0, rng.randf_range(-.15, .15)), true)

static func _rubble(st: SurfaceTool, col: Color, n: int, spread: float, size: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in n:
		var p := Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		var s := size * rng.randf_range(.4, 1.0)
		Kit.box(st, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-.4, .4), rng.randf() * TAU, rng.randf_range(-.4, .4))), p + Vector3.UP * s * .3), Vector3(s, s * .6, s * .8), Kit.facet(col, i, .15))

## A wall panel with a broken top edge. Built in XY, centred on x, standing on y = 0.
static func _broken_wall(st: SurfaceTool, x: Transform3D, width: float, height: float, depth: float, col: Color, top: Color, seed_value: int, window := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cols := maxi(2, int(width / 0.6))
	var cw := width / cols
	for i in cols:
		var h := height * (1.0 if rng.randf() < .45 else rng.randf_range(.35, .95))
		var cx := -width * .5 + cw * (i + .5)
		if window and i > 0 and i < cols - 1 and h > height * .7:
			Kit.box(st, x * Transform3D(Basis(), Vector3(cx, .45, 0)), Vector3(cw, .9, depth), col, top)
			Kit.box(st, x * Transform3D(Basis(), Vector3(cx, h - (h - 1.7) * .5, 0)), Vector3(cw, maxf(h - 1.7, .1), depth), col, top)
		else:
			Kit.box(st, x * Transform3D(Basis(), Vector3(cx, h * .5 - .3, 0)), Vector3(cw * 1.01, h + .6, depth), Kit.facet(col, i, .12), top)

# --- Vesper: frontier settlement -------------------------------------------------

## A first-wave homestead: a prefab cabin with a ribbed copper roof half fallen
## in, a water tower leaning on one leg, a fence line and a faded survey sign.
static func _frontier_settlement(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var wall := Color("#8c7c66")
	var sand := Color("#c4875a")
	var cabin_yaw := rng.randf_range(-.4, .4)
	_put(ctx, "slab", func(st): Kit.box(st, Transform3D(Basis(), Vector3(0, -.25, 0)), Vector3(5.2, .7, 3.8), Color("#7a6a58"), Color("#a08a70"), .2), Vector3.ZERO, cabin_yaw)
	_put(ctx, "cabin_walls", func(st):
		_broken_wall(st, Transform3D(Basis(), Vector3(0, 0, -1.7)), 5.0, 2.6, .16, wall, PAINT, 3, true)
		_broken_wall(st, Transform3D(Basis(Vector3.UP, PI * .5), Vector3(-2.45, 0, 0)), 3.4, 2.6, .16, wall, PAINT, 4)
		_broken_wall(st, Transform3D(Basis(Vector3.UP, PI * .5), Vector3(2.45, 0, 0)), 3.4, 1.4, .16, wall, PAINT, 5)
		# Door frame and a stripe of the old survey paint.
		Kit.box(st, Transform3D(Basis(), Vector3(-1.0, 2.2, -1.62)), Vector3(1.6, .16, .04), COPPER, COPPER.lightened(.1))
		Kit.box(st, Transform3D(Basis(), Vector3(1.2, 1.6, -1.62)), Vector3(.9, .5, .03), Color("#3a6a7a"), Color("#3a6a7a")),
		Vector3.ZERO, cabin_yaw)
	# Ribbed roof sheet sliding off the back wall.
	_put(ctx, "roof_sheet", func(st):
		for k in 9:
			Kit.box(st, Transform3D(Basis(), Vector3(-2.2 + k * .55, 0, 0)), Vector3(.5, .05, 2.6), COPPER.lerp(COPPER_DARK, float(k % 3) / 3.0), COPPER.lightened(.15))
			Kit.box(st, Transform3D(Basis(), Vector3(-1.95 + k * .55, .04, 0)), Vector3(.06, .08, 2.6), COPPER_DARK, COPPER), Vector3(0.2, 1.9, -.2).rotated(Vector3.UP, cabin_yaw), cabin_yaw, Vector3(.42, 0, .1))
	# Water tower on three legs, one buckled.
	var tower_at := Vector3(rng.randf_range(3.6, 4.6), 0, rng.randf_range(-2.5, 2.5))
	_put(ctx, "water_tower", func(st):
		for k in 3:
			var a := TAU * k / 3
			var foot := Vector3(cos(a), 0, sin(a)) * 1.0
			var lean := Basis(Vector3(-sin(a), 0, cos(a)), .12 if k > 0 else .32)
			Kit.prism(st, Transform3D(lean, foot), 3.4 if k > 0 else 2.7, .07, .06, 5, INK, INK)
		Kit.prism(st, Transform3D(Basis(Vector3.RIGHT, .14), Vector3(0, 3.2, .2)), 1.5, .95, .95, 12, Color("#7a8a8a"), Color("#9aa8a6"))
		Kit.dome(st, Transform3D(Basis(Vector3.RIGHT, .14), Vector3(0, 4.7, .4)), .95, 12, COPPER, COPPER_DARK, 0.0, 1, .05)
		for k in 3:
			Kit.prism(st, Transform3D(Basis(Vector3.RIGHT, .14), Vector3(0, 3.35 + k * .45, .2)), .06, .98, .98, 12, COPPER_DARK, COPPER_DARK, false)
	, tower_at, rng.randf() * TAU)
	# Fence posts with a sagging wire.
	var fence_yaw := rng.randf() * TAU
	_put(ctx, "fence", func(st):
		for k in 7:
			var h := 1.1 if k % 3 != 2 else .6
			Kit.prism(st, Transform3D(Basis(Vector3.BACK, (k % 2) * .08), Vector3(k * 1.3 - 3.9, -.3, 0)), h + .3, .06, .05, 4, Color("#5a4636"), Color("#7a6248"))
			if k < 6:
				var a := Vector3(k * 1.3 - 3.9, .85, 0)
				var b := a + Vector3(1.3, -.1 if k % 2 == 0 else .05, 0)
				Kit.box(st, Transform3D(Basis(Vector3.BACK, (b - a).angle_to(Vector3.RIGHT) * signf(a.y - b.y)), (a + b) * .5), Vector3(1.3, .015, .015), INK)
	, Vector3(0, 0, 0).lerp(Vector3(-1, 0, 4.4).rotated(Vector3.UP, rng.randf_range(-.5, .5)), 1.0), fence_yaw)
	# The settlement sign: a copper post with a faded plate and a dead work lamp.
	_put(ctx, "sign", func(st):
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -.3, 0)), 2.6, .07, .06, 6, COPPER_DARK, COPPER)
		Kit.box(st, Transform3D(Basis(Vector3.BACK, .06), Vector3(.45, 2.0, 0)), Vector3(1.0, .55, .05), PAINT.darkened(.1), PAINT)
		Kit.box(st, Transform3D(Basis(Vector3.BACK, .06), Vector3(.45, 2.0, .03)), Vector3(.8, .08, .01), COPPER, COPPER)
		Kit.box(st, Transform3D(Basis(Vector3.BACK, .06), Vector3(.3, 1.86, .03)), Vector3(.5, .05, .01), INK, INK)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 2.4, -.1)), Vector3(.09, .07, .09), 6, Kit.glow(LAMP, .15), INK),
		Vector3(-3.6, 0, -2.6).rotated(Vector3.UP, rng.randf_range(-.4, .4)), rng.randf_range(-.6, .6), Vector3.ZERO, true)
	_scatter(ctx, "crate", func(st):
		Kit.box(st, Transform3D(Basis(), Vector3(0, .3, 0)), Vector3(.7, .6, .55), Color("#7a5a3a"), Color("#9a7a52"), .04)
		Kit.box(st, Transform3D(Basis(), Vector3(0, .3, 0)), Vector3(.74, .08, .59), COPPER_DARK, COPPER), 3 + rng.randi() % 3, 4.5)
	_put(ctx, "rubble", func(st): _rubble(st, sand, 14, 3.4, .45, 7), Vector3.ZERO, rng.randf() * TAU, Vector3.ZERO, true)

static func _glyphs(st: SurfaceTool, x: Transform3D, w: float, h: float, col: Color, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rows := maxi(1, int(h / 0.22))
	var cols := maxi(1, int(w / 0.18))
	for r in rows:
		for c in cols:
			if rng.randf() < 0.35:
				continue
			var gw := rng.randf_range(0.04, 0.12)
			var gh := rng.randf_range(0.04, 0.14)
			Kit.box(st, x * Transform3D(Basis(), Vector3(-w * 0.5 + (c + 0.5) * w / cols, -h * 0.5 + (r + 0.5) * h / rows, 0)), Vector3(gw, gh, 0.02), col, col)

static func _pipe(st: SurfaceTool, from: Vector3, to: Vector3, r: float, col: Color) -> void:
	var d := to - from
	var axis := Vector3.UP.cross(d.normalized())
	var b := Basis(axis.normalized(), Vector3.UP.angle_to(d.normalized())) if axis.length() > 0.001 else (Basis() if d.y >= 0 else Basis(Vector3.RIGHT, PI))
	Kit.prism(st, Transform3D(b, from), d.length(), r, r, 8, col, col.lightened(0.1))

# --- Rime: frozen lab --------------------------------------------------------------

## A research station overtaken by ice: two capsule pods, one tipped into a
## drift, a mast with a frozen dish and a pipe run under rime.
static func _frozen_lab(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var panel := Color("#dfe6e8")
	var teal := Color("#3a7a8a")
	var ice := Color("#bfe6f4")
	var pod := func(st: SurfaceTool) -> void:
		var side := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(2.0, 1.3, 0))
		Kit.prism(st, side, 4.0, 1.2, 1.2, 12, panel, panel)
		Kit.dome(st, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-2.0, 1.3, 0)), 1.2, 12, panel, teal.darkened(0.4), 0.0, 1, 0.06)
		Kit.dome(st, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(2.0, 1.3, 0)), 1.2, 12, panel, teal.darkened(0.4), 0.4, 2, 0.06)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.3, 1.19)), Vector3(3.6, 0.18, 0.04), teal, teal)
		for k in 3:
			Kit.box(st, Transform3D(Basis(), Vector3(-1.2 + k * 1.2, 1.7, 1.12)), Vector3(0.6, 0.35, 0.06), Kit.glow(Color("#9ad8f0"), 0.25), INK)
		for k in 4:
			Kit.box(st, Transform3D(Basis(), Vector3(-1.5 + k, 0.0, 0)), Vector3(0.2, 0.4, 2.0), INK, INK)
	_put(ctx, "pod", pod, Vector3(-1.5, -0.1, 0), rng.randf_range(-0.3, 0.3))
	_put(ctx, "pod", pod, Vector3(3.8, -0.5, 3.0), rng.randf_range(0.8, 1.6), Vector3(0.18, 0, 0.32))
	_put(ctx, "mast", func(st):
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.4, 0)), 6.5, 0.1, 0.06, 6, INK, INK)
		for k in 6:
			Kit.box(st, Transform3D(Basis(Vector3.UP, k * 0.5), Vector3(0, 0.6 + k * 0.95, 0)), Vector3(0.5, 0.04, 0.04), INK, INK)
		Kit.dome(st, Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0, 5.2, -0.3)), 0.9, 10, panel, panel.darkened(0.2), 0.0, 3, 0.05)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 6.1, 0)), Vector3(0.12, 0.12, 0.12), Kit.glow(Color("#ff5a4a"), 0.6), INK)
		for k in 7:
			Kit.crystal(st, Transform3D(Basis(Vector3.FORWARD, -1.4 + k * 0.1), Vector3(0, 2.0 + k * 0.6, 0)), 0.3, 0.03, ice, Color.WHITE, 5)
	, Vector3(1.2, 0, -3.2), rng.randf() * TAU)
	_put(ctx, "pipes", func(st):
		_pipe(st, Vector3(-4, 0.4, -1.5), Vector3(4, 0.4, -1.5), 0.16, Color("#7a8a90"))
		_pipe(st, Vector3(-4, 0.75, -1.5), Vector3(4, 0.75, -1.5), 0.1, teal)
		for k in 5:
			Kit.box(st, Transform3D(Basis(), Vector3(-3.5 + k * 1.75, 0.2, -1.5)), Vector3(0.12, 0.9, 0.6), INK, INK)
		Kit.lump(st, Transform3D(Basis(), Vector3(0.5, 0, -1.5)), Vector3(1.3, 0.5, 0.6), 8, ice.lightened(0.3), ice, 4),
		Vector3.ZERO, rng.randf_range(-0.2, 0.2))
	_put(ctx, "ice_shelf", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 9
		for k in 7:
			Kit.lump(st, Transform3D(Basis(), Vector3(r.randf_range(-4, 5), -0.2, r.randf_range(-2, 4))), Vector3(r.randf_range(0.8, 1.8), r.randf_range(0.3, 0.8), r.randf_range(0.8, 1.6)), 8, Color("#f4fbff"), ice, k)
		for k in 9:
			Kit.crystal(st, Transform3D(Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.1, 0.6)), Vector3(r.randf_range(-4, 5), 0, r.randf_range(-2, 4))), r.randf_range(0.5, 1.4), 0.1, ice, Color.WHITE)
	, Vector3.ZERO, rng.randf() * TAU)
	_scatter(ctx, "crate", func(st): Kit.box(st, Transform3D(Basis(), Vector3(0, 0.3, 0)), Vector3(0.8, 0.6, 0.6), teal, panel, 0.05), 3, 4.5)

# --- Cinder: geothermal plant ---------------------------------------------------

## A cooling tower split down one side, a steam manifold over a vent and a
## turbine hall whose roof has gone. The vent still glows.
static func _geothermal_plant(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var concrete := Color("#6a6264")
	var rust := Color("#7a3a24")
	var vent := Kit.glow(Color("#ff6a2a"), 0.9)
	_put(ctx, "tower", func(st):
		var rings := 6
		for k in rings:
			var y0 := k * 1.2
			var t0 := float(k) / rings
			var t1 := float(k + 1) / rings
			var r0 := 2.4 - sin(t0 * PI) * 0.9
			var r1 := 2.4 - sin(t1 * PI) * 0.9
			for s in 16:
				if k >= 3 and s >= 13:
					continue  # the split
				var a0 := TAU * s / 16
				var a1 := TAU * (s + 1) / 16
				var p := func(a: float, r: float, y: float) -> Vector3: return Vector3(cos(a) * r, y, sin(a) * r)
				Kit.quad(st, p.call(a1, r0, y0), p.call(a0, r0, y0), p.call(a0, r1, y0 + 1.2), p.call(a1, r1, y0 + 1.2), Kit.facet(concrete, s + k, 0.1))
				Kit.quad(st, p.call(a0, r0 - 0.15, y0), p.call(a1, r0 - 0.15, y0), p.call(a1, r1 - 0.15, y0 + 1.2), p.call(a0, r1 - 0.15, y0 + 1.2), concrete.darkened(0.4))
		Kit.prism(st, Transform3D(Basis(), Vector3(0, 6.9, 0)), 0.3, 2.45, 2.45, 16, concrete.lightened(0.1), concrete, false),
		Vector3(-3.5, -0.3, -1.5), rng.randf() * TAU)
	_put(ctx, "manifold", func(st):
		for k in 3:
			_pipe(st, Vector3(-3, 1.2 + k * 0.5, 0), Vector3(3, 1.2 + k * 0.5, 0), 0.22 - k * 0.05, rust.lerp(Color("#9a5a34"), k * 0.3))
		for k in 4:
			Kit.box(st, Transform3D(Basis(), Vector3(-2.5 + k * 1.6, 0.6, 0)), Vector3(0.18, 1.8, 0.9), INK, INK)
		_pipe(st, Vector3(2.8, 1.2, 0), Vector3(2.8, -0.4, 1.5), 0.2, rust)
		Kit.lump(st, Transform3D(Basis(), Vector3(2.8, -0.3, 1.8)), Vector3(0.9, 0.3, 0.9), 8, Color("#2a2224"), Color("#1a1416"), 5)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(2.8, 0.05, 1.8)), Vector3(0.45, 0.08, 0.45), 8, vent, vent),
		Vector3(1.5, 0, 2.0), rng.randf_range(-0.4, 0.4))
	_put(ctx, "turbine_hall", func(st):
		_broken_wall(st, Transform3D(Basis(), Vector3(0, 0, -1.8)), 4.5, 3.2, 0.3, concrete, concrete.lightened(0.1), 11, true)
		_broken_wall(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.2, 0, 0)), 3.6, 2.4, 0.3, concrete, concrete.lightened(0.1), 12)
		Kit.prism(st, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(1.2, 0.9, 0)), 2.4, 0.8, 0.8, 12, Color("#5a5a60"), Color("#7a7a80"))
		for k in 6:
			Kit.box(st, Transform3D(Basis(Vector3.BACK, 0.2 + k * 0.05), Vector3(-1.8 + k * 0.7, 3.0 - k * 0.1, -1.2)), Vector3(0.12, 0.12, 3.0), rust, rust.lightened(0.1))
	, Vector3(4.0, 0, -3.0), rng.randf_range(-0.5, 0.5))
	_put(ctx, "rubble", func(st): _rubble(st, concrete, 16, 4.0, 0.6, 13), Vector3.ZERO, rng.randf() * TAU, Vector3.ZERO, true)

# --- Verdance: botanical lab --------------------------------------------------------

## A glasshouse whose ribs still stand, planters gone wild and a sealed seed vault.
static func _botanical_lab(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var frame := Color("#e4e0d0")
	var glass := Color("#a8d0c8")
	var green := Color("#4f7a4f")
	_put(ctx, "glasshouse", func(st):
		for k in 7:
			var z := -3.0 + k * 1.0
			for s in 10:
				var a0 := PI * s / 10
				var a1 := PI * (s + 1) / 10
				var p0 := Vector3(cos(a0) * 2.6, sin(a0) * 2.6, z)
				var p1 := Vector3(cos(a1) * 2.6, sin(a1) * 2.6, z)
				if k == 6 and s > 6:
					continue
				_pipe(st, p0, p1, 0.06, frame)
		for s in 11:
			var a := PI * s / 10
			_pipe(st, Vector3(cos(a) * 2.6, sin(a) * 2.6, -3.0), Vector3(cos(a) * 2.6, sin(a) * 2.6, 3.0 if s < 7 else 1.0), 0.04, frame)
		var r := RandomNumberGenerator.new()
		r.seed = 21
		for k in 6:
			for s in 10:
				if r.randf() < 0.55:
					continue
				var a0 := PI * s / 10
				var a1 := PI * (s + 1) / 10
				var z := -3.0 + k * 1.0
				var c := Kit.glow(glass, 0.08)
				Kit.quad(st, Vector3(cos(a0) * 2.58, sin(a0) * 2.58, z), Vector3(cos(a1) * 2.58, sin(a1) * 2.58, z), Vector3(cos(a1) * 2.58, sin(a1) * 2.58, z + 1), Vector3(cos(a0) * 2.58, sin(a0) * 2.58, z + 1), c)
	, Vector3(0, 0, 0), rng.randf_range(-0.4, 0.4), Vector3.ZERO, false, true)
	_put(ctx, "planters", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 22
		for side in [-1.0, 1.0]:
			Kit.box(st, Transform3D(Basis(), Vector3(side * 1.3, 0.25, 0)), Vector3(0.8, 0.5, 5.4), Color("#8a7a62"), Color("#4a3a2a"))
			for k in 9:
				Kit.ellipsoid(st, Transform3D(Basis(), Vector3(side * 1.3 + r.randf_range(-0.2, 0.2), 0.6 + r.randf_range(0, 0.4), -2.4 + k * 0.6)), Vector3(0.35, 0.4, 0.35) * r.randf_range(0.7, 1.4), 7, green.lightened(r.randf() * 0.2), green.darkened(0.3), 0.2, k + int(side) * 20)
			for k in 4:
				Kit.ellipsoid(st, Transform3D(Basis(), Vector3(side * 1.3 + r.randf_range(-0.2, 0.2), 1.0 + r.randf_range(0, 0.4), -2.2 + k * 1.3)), Vector3(0.07, 0.07, 0.07), 5, [Color("#e8d26a"), Color("#c87a9a")][k % 2], Color("#a86a4a"))
	, Vector3.ZERO, 0.0)
	_put(ctx, "vault", func(st):
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.0, 0)), Vector3(2.6, 2.6, 1.6), Color("#b8b4a4"), Color("#5a7a4a"), 0.2)
		Kit.prism(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.0, -0.82)), 0.12, 0.8, 0.8, 16, COPPER, COPPER.lightened(0.1))
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.0, -0.95)), Vector3(1.2, 0.12, 0.06), COPPER_DARK, COPPER_DARK)
		Kit.box(st, Transform3D(Basis(), Vector3(0.6, 1.8, -0.82)), Vector3(0.14, 0.14, 0.04), Kit.glow(Color("#8af07a"), 0.7), INK)
		for k in 8:
			Kit.limb(st, Transform3D(Basis(Vector3.BACK, (k - 4) * 0.12), Vector3(-1.2 + k * 0.34, 2.3, -0.81)), 1.2 + (k % 3) * 0.5, 0.03, 0.015, 3, green.darkened(0.2), green)
	, Vector3(rng.randf_range(-1, 1), -0.2, -5.0), rng.randf_range(-0.3, 0.3))
	_scatter(ctx, "pot", _pot, 4 + rng.randi() % 3, 5.0)

static func _pot(st: SurfaceTool) -> void:
	Kit.prism(st, Transform3D(Basis(), Vector3.ZERO), 0.45, 0.18, 0.26, 8, Color("#a86a4a"), Color("#3a2a1a"))
	Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 0.55, 0)), Vector3(0.25, 0.22, 0.25), 7, Color("#6f9a5a"), Color("#3f5a32"), 0.2, 3)

# --- Aurelia: buried temple -------------------------------------------------------

## Stepped sandstone half swallowed by dunes, gold-banded columns and a lintel
## whose glyphs still glow faintly.
static func _buried_temple(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var stone := Color("#d2a86a")
	var dark := Color("#8f6638")
	var gold := Color("#f2c84a")
	var glyph := Kit.glow(Color("#ffd27a"), 0.7)
	var sand := Color("#ecd09a")
	_put(ctx, "steps", func(st):
		for k in 4:
			Kit.box(st, Transform3D(Basis(), Vector3(0, -0.2 + k * 0.5, k * 0.9)), Vector3(9.0 - k * 1.6, 0.9, 6.0 - k * 1.8), Kit.facet(stone, k, 0.12), stone.lightened(0.08), 0.1)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.9, 2.9)), Vector3(2.6, 1.6, 1.2), dark, stone)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.4, 2.25)), Vector3(1.2, 1.4, 0.1), Color("#2a1a10"), Color("#2a1a10")),
		Vector3.ZERO, rng.randf_range(-0.3, 0.3))
	var column := func(st: SurfaceTool) -> void:
		Kit.box(st, Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.9, 0.4, 0.9), dark, stone)
		Kit.prism(st, Transform3D(Basis(), Vector3(0, 0.2, 0)), 3.6, 0.34, 0.3, 10, stone, stone)
		for k in 3:
			Kit.prism(st, Transform3D(Basis(), Vector3(0, 1.0 + k * 1.0, 0)), 0.12, 0.35, 0.35, 10, gold, gold, false)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 3.9, 0)), Vector3(0.85, 0.3, 0.85), dark, stone)
	for i in 4:
		var x := -3.2 + i * 2.1
		var fallen := i == 3 and rng.randf() < 0.7
		_put(ctx, "column", column, Vector3(x, -0.4 if not fallen else 0.2, -2.6), rng.randf_range(-0.1, 0.1), Vector3(0, 0, 1.45) if fallen else Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.04, 0.04)))
	_put(ctx, "lintel", func(st):
		Kit.box(st, Transform3D(Basis(), Vector3.ZERO), Vector3(5.0, 0.7, 0.8), stone, stone.lightened(0.1))
		_glyphs(st, Transform3D(Basis(), Vector3(0, 0, -0.41)), 4.4, 0.5, glyph, 31),
		Vector3(-1.1, 3.75, -2.6), 0.0, Vector3(0, 0, 0.06))
	_put(ctx, "obelisk", func(st):
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.5, 0)), 4.6, 0.55, 0.38, 4, stone, stone)
		Kit.horn(st, Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 4.1, 0)), 0.7, 0.53, 4, gold, gold.lightened(0.2), 0.0, 1)
		_glyphs(st, Transform3D(Basis(), Vector3(0, 2.0, -0.4)), 0.5, 3.2, glyph, 32),
		Vector3(rng.randf_range(4.5, 6.0), 0, rng.randf_range(-1.0, 2.0)), rng.randf() * TAU, Vector3(0.12, 0, 0.05))
	_put(ctx, "drifts", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 33
		for k in 6:
			Kit.lump(st, Transform3D(Basis(), Vector3(r.randf_range(-5, 5), -0.3, r.randf_range(-3, 4))), Vector3(r.randf_range(1.5, 3.0), r.randf_range(0.5, 1.2), r.randf_range(1.2, 2.4)), 9, sand.lightened(0.05), sand.darkened(0.1), k)
	, Vector3.ZERO, rng.randf() * TAU)

# --- Ferrum: refinery --------------------------------------------------------------

## A smelter stack, an ore hopper on legs, a gantry with a snapped conveyor and
## a crane arm frozen mid-swing.
static func _refinery(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var steel := Color("#6a737a")
	var rust := Color("#8a4a2a")
	var hazard := Color("#d8a03a")
	_put(ctx, "smelter", func(st):
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.4, 0)), 3.0, 1.6, 1.4, 10, steel, steel)
		Kit.prism(st, Transform3D(Basis(), Vector3(0, 2.6, 0)), 6.0, 0.6, 0.45, 10, rust, rust.lightened(0.1))
		for k in 4:
			Kit.prism(st, Transform3D(Basis(), Vector3(0, 3.2 + k * 1.4, 0)), 0.15, 0.62 - k * 0.04, 0.62 - k * 0.04, 10, INK, INK, false)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 0.7, -1.4)), Vector3(0.9, 0.7, 0.2), Kit.glow(Color("#ff7a3a"), 0.35), INK)
		for k in 5:
			Kit.box(st, Transform3D(Basis(Vector3.UP, k * 0.6), Vector3(0, 1.6, 0) + Vector3(cos(k * 1.26), 0, sin(k * 1.26)) * 1.45), Vector3(0.12, 3.6, 0.12), INK, INK)
	, Vector3(-3.0, 0, -1.0), rng.randf() * TAU)
	_put(ctx, "hopper", func(st):
		for k in 4:
			var a := TAU * k / 4 + PI * 0.25
			Kit.prism(st, Transform3D(Basis(), Vector3(cos(a), 0, sin(a)) * 0.9 + Vector3(0, -0.4, 0)), 3.2, 0.08, 0.08, 4, hazard, hazard)
		Kit.horn(st, Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 4.6, 0)), 1.6, 1.3, 4, steel, steel.darkened(0.3), 0.0, 1)
		Kit.prism(st, Transform3D(Basis(), Vector3(0, 4.6, 0)), 0.8, 1.3 * 0.71, 1.3 * 0.71, 4, steel, Color("#3a3634"), true)
		Kit.lump(st, Transform3D(Basis(), Vector3(0, 5.2, 0)), Vector3(0.7, 0.25, 0.7), 7, Color("#7a6a5a"), rust, 41),
		Vector3(2.2, 0, -2.5), rng.randf_range(-0.3, 0.3))
	_put(ctx, "gantry", func(st):
		for k in 4:
			Kit.prism(st, Transform3D(Basis(), Vector3(-4 + k * 2.4, -0.4, 0)), 3.0 - (1.4 if k == 3 else 0.0), 0.1, 0.1, 4, INK, INK)
		Kit.box(st, Transform3D(Basis(), Vector3(-1.6, 2.6, 0)), Vector3(5.6, 0.18, 0.9), steel, steel)
		for k in 14:
			Kit.box(st, Transform3D(Basis(), Vector3(-4.2 + k * 0.4, 2.75, 0)), Vector3(0.3, 0.05, 0.8), Color("#2a2a2c"), Color("#3a3a3c"))
		Kit.box(st, Transform3D(Basis(Vector3.BACK, -0.6), Vector3(2.1, 1.7, 0)), Vector3(2.6, 0.18, 0.9), steel, rust)
		for k in 3:
			Kit.box(st, Transform3D(Basis(), Vector3(-3.4 + k * 1.1, 2.9, 0)), Vector3(0.4, 0.3, 0.4), Color("#5a524a"), Color("#8a8070"))
	, Vector3(0.5, 0, 2.6), rng.randf_range(-0.4, 0.4))
	_put(ctx, "crane", func(st):
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.4, 0)), 5.0, 0.25, 0.2, 6, hazard, hazard)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 4.7, 0)), Vector3(0.7, 0.6, 0.7), hazard.darkened(0.2), hazard)
		Kit.box(st, Transform3D(Basis(Vector3.BACK, 0.25), Vector3(2.2, 5.3, 0)), Vector3(4.6, 0.22, 0.22), hazard, hazard)
		Kit.limb(st, Transform3D(Basis(), Vector3(4.3, 5.8, 0)), 3.2, 0.02, 0.02, 3, INK, INK)
		Kit.box(st, Transform3D(Basis(), Vector3(4.3, 2.4, 0)), Vector3(0.4, 0.3, 0.2), INK, rust),
		Vector3(4.5, 0, 0.5), rng.randf() * TAU, Vector3(0, 0, 0.04))
	_scatter(ctx, "ingot", func(st): Kit.box(st, Transform3D(Basis(), Vector3(0, 0.12, 0)), Vector3(0.6, 0.22, 0.25), Color("#8a8e90"), Color("#b7c0c4"), 0.05), 6, 5.0)
	_put(ctx, "rubble", func(st): _rubble(st, rust, 14, 4.0, 0.4, 42), Vector3.ZERO, rng.randf() * TAU, Vector3.ZERO, true)

# --- Canopy: collapsed dome ---------------------------------------------------------

## A habitat dome broken open by a tree that grew through it, ring beams on
## the forest floor and a vine-hung airlock.
static func _collapsed_dome(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var shell := Color("#c8c4b4")
	var inner := Color("#5a5a4a")
	var vine := Color("#3f6a44")
	_put(ctx, "dome", func(st):
		Kit.dome(st, Transform3D(Basis(), Vector3(0, -0.2, 0)), 5.0, 18, shell, inner, 0.75, 51, 0.18)
		for k in 6:
			var a := TAU * k / 6
			Kit.box(st, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0, sin(a)) * 4.9 + Vector3(0, 0.1, 0)), Vector3(0.3, 0.6, 1.2), COPPER_DARK, COPPER)
		var r := RandomNumberGenerator.new()
		r.seed = 52
		for k in 14:
			var a := r.randf() * TAU
			var h := r.randf_range(0.3, 2.6)
			Kit.limb(st, Transform3D(Basis(), Vector3(cos(a) * 5.05, h + r.randf_range(0.5, 1.5), sin(a) * 5.05)), r.randf_range(0.8, 2.0), 0.035, 0.02, 3, vine.darkened(0.2), vine)
	, Vector3.ZERO, rng.randf() * TAU)
	var Flora := load("res://solar/living/art/flora_art.gd")
	var tree := MeshInstance3D.new()
	tree.mesh = Flora.plant_mesh("giant_tree", rng.randi_range(0, 2))
	tree.position = Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
	tree.scale = Vector3.ONE * 0.9
	tree.visibility_range_end = 420.0 * float(ctx.reach)
	tree.name = "GrownThrough"
	(ctx.root as Node3D).add_child(tree)
	_put(ctx, "ring_beams", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 53
		for k in 5:
			var a := r.randf() * TAU
			var at := Vector3(cos(a), 0, sin(a)) * r.randf_range(5.5, 8.0)
			Kit.box(st, Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.BACK, r.randf_range(-0.2, 0.2)), at + Vector3(0, 0.15, 0)), Vector3(r.randf_range(2.0, 3.5), 0.25, 0.3), shell.darkened(0.1), shell)
		for k in 8:
			var a := r.randf() * TAU
			Kit.box(st, Transform3D(Basis.from_euler(Vector3(r.randf_range(-0.6, 0.6), r.randf() * TAU, r.randf_range(-0.6, 0.6))), Vector3(cos(a), 0, sin(a)) * r.randf_range(4.0, 7.0) + Vector3(0, 0.2, 0)), Vector3(r.randf_range(0.6, 1.4), 0.08, r.randf_range(0.5, 1.0)), shell, shell.lightened(0.1))
	, Vector3.ZERO, rng.randf() * TAU, Vector3.ZERO, true)
	_put(ctx, "airlock", func(st):
		Kit.prism(st, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 1.3, 1.0)), 2.2, 1.3, 1.3, 12, shell, shell)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 1.1, 1.0)), Vector3(1.1, 1.9, 0.1), INK, INK)
		Kit.box(st, Transform3D(Basis(), Vector3(0.7, 2.2, 0.95)), Vector3(0.14, 0.14, 0.04), Kit.glow(Color("#ffb04a"), 0.5), INK)
		for k in 9:
			Kit.limb(st, Transform3D(Basis(Vector3.BACK, (k - 4) * 0.1), Vector3(-1.0 + k * 0.25, 2.6, 0.9)), 0.8 + (k % 3) * 0.6, 0.03, 0.015, 3, vine, vine.lightened(0.2))
	, Vector3(0, 0, 4.6), 0.0)

# --- Obsidia: underground city -------------------------------------------------------

## The surface entrance to a city cut into basalt: terraces with doorways,
## carved pillars, lanterns and a stair that drops into the dark.
static func _underground_city(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var basalt := Color("#2e2a33")
	var carved := Color("#4a3e50")
	var lantern := Kit.glow(Color("#ffa060"), 0.85)
	_put(ctx, "terraces", func(st):
		for k in 3:
			Kit.box(st, Transform3D(Basis(), Vector3(0, 0.6 + k * 1.8, -2.5 - k * 1.6)), Vector3(10.0 - k * 2.0, 2.6 + k * 0.4, 2.0), Kit.facet(basalt, k, 0.1), carved, 0.3)
			for d in 3 - k + 1:
				var x := -3.0 + k * 1.0 + d * 2.0
				Kit.box(st, Transform3D(Basis(), Vector3(x, 0.4 + k * 1.8 + 0.4, -1.45 - k * 1.6)), Vector3(0.9, 1.5, 0.12), Color("#0e0c10"), Color("#0e0c10"))
				Kit.box(st, Transform3D(Basis(), Vector3(x, 0.4 + k * 1.8 + 1.3, -1.45 - k * 1.6)), Vector3(1.2, 0.18, 0.18), carved, carved.lightened(0.15))
				if (d + k) % 2 == 0:
					Kit.box(st, Transform3D(Basis(), Vector3(x, 0.4 + k * 1.8 + 0.5, -1.47 - k * 1.6)), Vector3(0.5, 0.6, 0.05), Kit.glow(Color("#ff8a4a"), 0.35), INK)
	, Vector3.ZERO, rng.randf_range(-0.3, 0.3))
	var pillar := func(st: SurfaceTool) -> void:
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.3, 0)), 3.6, 0.4, 0.32, 6, carved, basalt)
		for k in 4:
			Kit.prism(st, Transform3D(Basis(), Vector3(0, 0.3 + k * 0.8, 0)), 0.12, 0.42 - k * 0.02, 0.42 - k * 0.02, 6, basalt.lightened(0.15), basalt, false)
		Kit.box(st, Transform3D(Basis(), Vector3(0, 3.4, 0)), Vector3(1.0, 0.25, 1.0), carved, carved.lightened(0.1))
		Kit.limb(st, Transform3D(Basis(), Vector3(0, 3.3, -0.5)), 0.5, 0.01, 0.01, 3, INK, INK)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 2.7, -0.5)), Vector3(0.12, 0.16, 0.12), 6, lantern, INK)
	for i in 2:
		_put(ctx, "pillar", pillar, Vector3(-2.2 + i * 4.4, 0, 0.4), 0.0)
	_put(ctx, "stair", func(st):
		for k in 7:
			Kit.box(st, Transform3D(Basis(), Vector3(0, -0.15 - k * 0.3, k * 0.45)), Vector3(1.8, 0.3, 0.5), basalt.lightened(0.05), carved)
		for side in [-1.0, 1.0]:
			Kit.box(st, Transform3D(Basis(Vector3.RIGHT, -0.58), Vector3(side * 1.05, -0.6, 1.4)), Vector3(0.3, 0.5, 3.6), carved, carved.lightened(0.1))
	, Vector3(0, 0, 1.4), 0.0)
	_put(ctx, "glass", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 61
		for k in 10:
			Kit.horn(st, Transform3D(Basis(Vector3(r.randf_range(-1, 1), 0, r.randf_range(-1, 1)).normalized(), r.randf_range(0.1, 0.7)), Vector3(r.randf_range(-5, 5), 0, r.randf_range(-1, 4))), r.randf_range(0.4, 1.2), 0.12, 4, Color("#1c1720"), Color("#6d5a78"), 0.0, 1)
	, Vector3.ZERO, rng.randf() * TAU, Vector3.ZERO, true)

# --- Ilyra: lost civilization -------------------------------------------------------

## Fluted lilac spires, a ring gate still charged with aether and fallen
## glyph slabs. Older than every human ruin in the system.
static func _lost_civilization(ctx: Dictionary) -> void:
	var rng: RandomNumberGenerator = ctx.rng
	var stone := Color("#8a84c0")
	var pale := Color("#d8d4f0")
	var aether := Kit.glow(Color("#a8e4ff"), 0.9)
	var spire := func(st: SurfaceTool) -> void:
		Kit.prism(st, Transform3D(Basis(), Vector3(0, -0.5, 0)), 6.5, 0.9, 0.35, 8, stone, pale)
		for k in 8:
			var a := TAU * k / 8
			Kit.prism(st, Transform3D(Basis(Vector3(sin(a), 0, -cos(a)), 0.1), Vector3(cos(a) * 0.8, -0.5, sin(a) * 0.8)), 5.5, 0.12, 0.04, 4, pale, pale)
		Kit.crystal(st, Transform3D(Basis(), Vector3(0, 6.0, 0)), 1.6, 0.3, Kit.glow(Color("#6a7ad0"), 0.3), aether)
		for k in 3:
			Kit.prism(st, Transform3D(Basis(), Vector3(0, 1.4 + k * 1.5, 0)), 0.08, 0.86 - k * 0.15, 0.86 - k * 0.15, 8, aether, aether, false)
	_put(ctx, "spire", spire, Vector3(-4.0, 0, -2.0), rng.randf() * TAU)
	_put(ctx, "spire", spire, Vector3(4.2, 0, -2.8), rng.randf() * TAU, Vector3(0.0, 0, -0.1))
	_put(ctx, "gate", func(st):
		var segs := 20
		for k in segs:
			var a0 := PI * 1.15 * k / segs - PI * 0.075
			var a1 := PI * 1.15 * (k + 1) / segs - PI * 0.075
			var p0 := Vector3(cos(a0) * 3.0, sin(a0) * 3.0 + 0.4, 0)
			var p1 := Vector3(cos(a1) * 3.0, sin(a1) * 3.0 + 0.4, 0)
			_pipe(st, p0, p1, 0.32, stone if k % 4 else pale)
			var q0 := Vector3(cos(a0) * 2.62, sin(a0) * 2.62 + 0.4, 0)
			var q1 := Vector3(cos(a1) * 2.62, sin(a1) * 2.62 + 0.4, 0)
			_pipe(st, q0, q1, 0.05, aether)
		Kit.box(st, Transform3D(Basis(), Vector3(0, -0.2, 0)), Vector3(7.2, 0.5, 1.4), stone.darkened(0.2), pale),
		Vector3(0, 0, 0), rng.randf_range(-0.3, 0.3))
	_put(ctx, "slabs", func(st):
		var r := RandomNumberGenerator.new()
		r.seed = 71
		for k in 4:
			var x := Transform3D(Basis.from_euler(Vector3(r.randf_range(-1.4, -0.3), r.randf() * TAU, 0)), Vector3(r.randf_range(-5, 5), 0.4, r.randf_range(1.5, 4.5)))
			Kit.box(st, x, Vector3(1.4, 2.2, 0.3), stone, pale)
			_glyphs(st, x * Transform3D(Basis(), Vector3(0, 0, -0.16)), 1.1, 1.8, aether, 72 + k)
	, Vector3.ZERO, rng.randf() * TAU)
	_put(ctx, "plinth", func(st):
		for k in 3:
			Kit.box(st, Transform3D(Basis(Vector3.UP, k * 0.3), Vector3(0, -0.3 + k * 0.35, 0)), Vector3(2.4 - k * 0.6, 0.35, 2.4 - k * 0.6), stone, pale, 0.2)
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(0, 1.5, 0)), Vector3(0.45, 0.45, 0.45), 10, aether, aether),
		Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-6.0, -4.5)), 0.0)
