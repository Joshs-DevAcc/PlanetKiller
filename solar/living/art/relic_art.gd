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
			Kit.prism(st, Transform3D(Basis(Vector3.RIGHT, .14), Vector3(0, 3.35 + k * .45, .2)), .06, .98, .98, 12, COPPER_DARK, COPPER_DARK, false),
		tower_at, rng.randf() * TAU)
	# Fence posts with a sagging wire.
	var fence_yaw := rng.randf() * TAU
	_put(ctx, "fence", func(st):
		for k in 7:
			var h := 1.1 if k % 3 != 2 else .6
			Kit.prism(st, Transform3D(Basis(Vector3.BACK, (k % 2) * .08), Vector3(k * 1.3 - 3.9, -.3, 0)), h + .3, .06, .05, 4, Color("#5a4636"), Color("#7a6248"))
			if k < 6:
				var a := Vector3(k * 1.3 - 3.9, .85, 0)
				var b := a + Vector3(1.3, -.1 if k % 2 == 0 else .05, 0)
				Kit.box(st, Transform3D(Basis(Vector3.BACK, (b - a).angle_to(Vector3.RIGHT) * signf(a.y - b.y)), (a + b) * .5), Vector3(1.3, .015, .015), INK),
		Vector3(0, 0, 0).lerp(Vector3(-1, 0, 4.4).rotated(Vector3.UP, rng.randf_range(-.5, .5)), 1.0), fence_yaw)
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

# --- Stubs, filled in world by world --------------------------------------------
static func _frozen_lab(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _geothermal_plant(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _botanical_lab(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _buried_temple(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _refinery(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _collapsed_dome(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _underground_city(ctx: Dictionary) -> void: _frontier_settlement(ctx)
static func _lost_civilization(ctx: Dictionary) -> void: _frontier_settlement(ctx)
