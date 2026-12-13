extends RefCounted
## Living Worlds vegetation: one clump per call, built from pooled meshes.
##
## Every world has three biomes (Ilyra has five). Each biome is a short list of
## plant kinds with a weight, a scale range, a wind response and a footprint, so
## gameplay can either call vegetation() for a node or read kinds() and fill a
## MultiMesh. Plants stand on y = 0 with their root at the origin; the bend in
## the shared shader only moves geometry above the root.

const Kit := preload("res://solar/living/art/mesh_kit.gd")

const VARIANTS := 3

## [kind, weight, scale_min, scale_max, sway, footprint (m), visible to (m)]
const BIOMES := [
	[ # Vesper: mesa scrub, canyon floor, wind-cut highlands
		[["tuft_dry", 6, .8, 1.25, .9, .35, 70.0], ["copper_brush", 3, .75, 1.3, .35, .55, 110.0], ["salt_lichen", 2, .8, 1.4, 0.0, .4, 50.0]],
		[["tube_reeds", 4, .8, 1.3, .55, .45, 100.0], ["salt_lichen", 3, .9, 1.5, 0.0, .4, 50.0], ["tuft_dry", 2, .7, 1.0, .9, .3, 60.0]],
		[["stone_pine", 2, .7, 1.25, .12, 1.6, 320.0], ["copper_brush", 3, .8, 1.2, .35, .55, 110.0], ["tuft_dry", 4, .8, 1.2, .9, .35, 70.0]],
	],
	[ # Rime: fern meadow, crystal field, sheltered moss
		[["frost_fern", 5, .8, 1.3, .45, .5, 90.0], ["tuft_frost", 4, .8, 1.2, .8, .3, 60.0]],
		[["ice_crystals", 4, .7, 1.4, 0.0, .5, 140.0], ["tuft_frost", 2, .7, 1.0, .8, .3, 60.0]],
		[["snow_spruce", 2, .7, 1.3, .1, 1.4, 320.0], ["moss_cushion", 4, .8, 1.4, 0.0, .45, 60.0], ["frost_fern", 2, .7, 1.1, .45, .5, 90.0]],
	],
	[ # Cinder: ash grass, ember shrubs, basalt cups
		[["tuft_ash", 6, .8, 1.2, .7, .3, 60.0], ["ember_shrub", 2, .7, 1.1, .25, .5, 130.0]],
		[["ember_shrub", 4, .8, 1.3, .25, .55, 130.0], ["vent_caps", 2, .8, 1.3, 0.0, .45, 90.0]],
		[["basalt_cups", 4, .8, 1.4, 0.0, .45, 70.0], ["vent_caps", 3, .8, 1.3, 0.0, .45, 90.0], ["tuft_ash", 2, .8, 1.1, .7, .3, 60.0]],
	],
	[ # Verdance: flowering meadow, ridge forest, wetland
		[["tuft_green", 6, .8, 1.3, 1.0, .35, 70.0], ["meadow_flowers", 4, .8, 1.3, .9, .4, 70.0], ["broadleaf_shrub", 1, .8, 1.2, .3, .7, 130.0]],
		[["crown_tree", 2, .8, 1.3, .1, 2.2, 360.0], ["broadleaf_shrub", 3, .8, 1.3, .3, .7, 130.0], ["tuft_green", 3, .8, 1.2, 1.0, .35, 70.0]],
		[["marsh_reeds", 5, .8, 1.3, .7, .45, 100.0], ["meadow_flowers", 2, .8, 1.2, .9, .4, 70.0], ["moss_cushion_green", 2, .8, 1.3, 0.0, .45, 60.0]],
	],
	[ # Aurelia: dune grass, ribbed pillars, oasis fans
		[["dune_grass", 6, .8, 1.4, 1.1, .4, 80.0], ["tuft_dry_gold", 2, .8, 1.1, .9, .3, 60.0]],
		[["rib_pillar", 3, .7, 1.4, 0.0, .5, 220.0], ["dune_grass", 3, .8, 1.2, 1.1, .4, 80.0]],
		[["fan_palm", 2, .8, 1.3, .2, 1.4, 320.0], ["dune_grass", 3, .9, 1.3, 1.1, .4, 80.0], ["meadow_flowers_gold", 2, .8, 1.2, .9, .4, 70.0]],
	],
	[ # Ferrum: rust mats, wire shrubs, lodestone reeds
		[["rust_mat", 5, .8, 1.5, 0.0, .5, 60.0], ["tuft_rust", 4, .8, 1.2, .7, .3, 60.0]],
		[["wire_shrub", 4, .8, 1.3, .2, .55, 130.0], ["rust_mat", 2, .8, 1.3, 0.0, .5, 60.0]],
		[["lode_reeds", 4, .8, 1.3, .4, .45, 110.0], ["tuft_rust", 3, .8, 1.1, .7, .3, 60.0]],
	],
	[ # Canopy: fern floor, giant trunks, glow understory
		[["fern", 5, .8, 1.4, .4, .6, 100.0], ["toadstools", 3, .7, 1.3, 0.0, .35, 60.0], ["tuft_green", 2, .8, 1.1, 1.0, .35, 70.0]],
		[["giant_tree", 2, .8, 1.25, .06, 3.0, 420.0], ["fern", 4, .8, 1.3, .4, .6, 100.0]],
		[["glow_fungus", 4, .8, 1.4, 0.0, .45, 90.0], ["fern", 3, .7, 1.2, .4, .6, 100.0], ["toadstools", 2, .8, 1.2, 0.0, .35, 60.0]],
	],
	[ # Obsidia: ash ferns, glass spines, vent tubeworms
		[["ash_fern", 5, .8, 1.3, .35, .5, 90.0], ["tuft_ash", 3, .8, 1.1, .7, .3, 60.0]],
		[["glass_spines", 4, .7, 1.4, 0.0, .5, 160.0], ["ash_fern", 2, .8, 1.1, .35, .5, 90.0]],
		[["tubeworms", 4, .8, 1.4, .15, .45, 110.0], ["basalt_cups", 2, .8, 1.2, 0.0, .45, 70.0]],
	],
	[ # Ilyra: ice highlands, reef groves, volcanic barrens, crown meadows, aether shallows
		[["ice_crystals_aether", 3, .8, 1.5, 0.0, .55, 160.0], ["frost_fern", 3, .8, 1.2, .45, .5, 90.0], ["tuft_frost", 2, .8, 1.1, .8, .3, 60.0]],
		[["coral_fan", 4, .8, 1.5, .25, .6, 160.0], ["reef_crystal", 3, .8, 1.5, 0.0, .5, 180.0], ["reef_tree", 1, .8, 1.2, .08, 1.8, 360.0]],
		[["charred_spire", 3, .8, 1.4, 0.0, .5, 200.0], ["ember_shrub", 3, .8, 1.2, .25, .55, 130.0], ["basalt_cups", 2, .8, 1.2, 0.0, .45, 70.0]],
		[["crown_grass", 6, .8, 1.3, 1.0, .35, 80.0], ["crown_bloom", 3, .8, 1.3, .7, .45, 100.0]],
		[["aether_kelp", 4, .8, 1.5, .6, .45, 130.0], ["float_bulbs", 3, .8, 1.3, .3, .4, 120.0]],
	],
]

static func biome_count(world_id: int) -> int:
	return (BIOMES[clampi(world_id, 0, BIOMES.size() - 1)] as Array).size()

## The plant kinds of one biome, each with its pooled mesh variants, for MultiMesh use.
static func kinds(world_id: int, biome: int) -> Array[Dictionary]:
	var w := clampi(world_id, 0, BIOMES.size() - 1)
	var list: Array = BIOMES[w][clampi(biome, 0, biome_count(w) - 1)]
	var out: Array[Dictionary] = []
	for row in list:
		var meshes: Array[Mesh] = []
		for v in VARIANTS:
			meshes.append(plant_mesh(row[0], v))
		out.append({"kind": row[0], "weight": row[1], "scale_min": row[2], "scale_max": row[3], "sway": row[4], "footprint": row[5], "visible_to": row[6], "meshes": meshes})
	return out

static func build(world_id: int, biome: int, seed_value: int, quality := "Medium") -> Node3D:
	var w := clampi(world_id, 0, BIOMES.size() - 1)
	var list: Array = BIOMES[w][clampi(biome, 0, biome_count(w) - 1)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([w, biome, seed_value])
	var total := 0
	for row in list:
		total += int(row[1])
	var pick := rng.randi_range(0, total - 1)
	var row: Array = list[0]
	for r in list:
		pick -= int(r[1])
		if pick < 0:
			row = r
			break
	var reach := {"Low": 0.55, "Medium": 0.8, "High": 1.0, "Ultra": 1.35}.get(quality.capitalize(), 0.8) as float
	var root := Node3D.new()
	root.name = String(row[0]).to_pascal_case()
	var m := MeshInstance3D.new()
	m.name = "Plant"
	m.mesh = plant_mesh(row[0], rng.randi_range(0, VARIANTS - 1))
	m.rotation.y = rng.randf() * TAU
	var s := rng.randf_range(row[2], row[3])
	m.scale = Vector3(s, s * rng.randf_range(0.9, 1.1), s)
	m.visibility_range_end = float(row[6]) * reach
	m.visibility_range_end_margin = 4.0
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if float(row[5]) > 0.9 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	m.set_instance_shader_parameter("sway", float(row[4]))
	root.set_meta("kind", row[0])
	root.set_meta("footprint", float(row[5]) * s)
	root.set_meta("sway", float(row[4]))
	return root

static func plant_mesh(kind: String, variant: int) -> ArrayMesh:
	var thin := kind.begins_with("tuft") or kind in ["dune_grass", "crown_grass", "frost_fern", "fern", "ash_fern", "meadow_flowers", "meadow_flowers_gold", "aether_kelp", "coral_fan", "marsh_reeds"]
	return Kit.cached("plant/%s/%d" % [kind, variant], func(st): _draw(st, kind, variant), thin)

static func _draw(st: SurfaceTool, kind: String, variant: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([kind, variant])
	var I := Transform3D.IDENTITY
	match kind:
		"tuft_dry": _tuft(st, rng, 22, .45, Color("#7d6a44"), Color("#d6b47a"))
		"tuft_dry_gold": _tuft(st, rng, 20, .4, Color("#8a6a34"), Color("#f0d08a"))
		"tuft_frost": _tuft(st, rng, 18, .32, Color("#5f7d86"), Color("#dff1f5"))
		"tuft_ash": _tuft(st, rng, 16, .3, Color("#3a3436"), Color("#8a7d72"))
		"tuft_green": _tuft(st, rng, 26, .5, Color("#3f5f3a"), Color("#a9c27a"))
		"tuft_rust": _tuft(st, rng, 18, .34, Color("#5a3a2a"), Color("#b87a4a"))
		"dune_grass": _tuft(st, rng, 16, .75, Color("#7b6a3a"), Color("#e8d49a"), .55)
		"crown_grass": _tuft(st, rng, 24, .55, Color("#4a4a7a"), Kit.glow(Color("#c8c0ff"), .35))
		"copper_brush": _brush(st, rng, 9, .55, Color("#4e3426"), Color("#b5532f"), Color("#e48a52"))
		"wire_shrub": _brush(st, rng, 11, .6, Color("#3a3f44"), Color("#6f7a80"), Color("#c9d3d6"))
		"ember_shrub": _brush(st, rng, 8, .5, Color("#251d1e"), Color("#5a2a20"), Kit.glow(Color("#ff8a3a"), .8))
		"salt_lichen": _rosettes(st, rng, 5, Color("#c9b49a"), Color("#e8dccb"), .14)
		"rust_mat": _rosettes(st, rng, 6, Color("#8a4a2a"), Color("#c8743a"), .16)
		"basalt_cups": _cups(st, rng, Color("#2e292c"), Color("#7a6a5a"), Color("#c9b27a"))
		"moss_cushion": _cushions(st, rng, Color("#4a6a6a"), Color("#bcd8d4"))
		"moss_cushion_green": _cushions(st, rng, Color("#3a5a32"), Color("#8db06a"))
		"tube_reeds": _reeds(st, rng, 7, .9, Color("#7a3f2a"), Color("#d98d5c"), true)
		"marsh_reeds": _reeds(st, rng, 11, 1.2, Color("#3f5a32"), Color("#b2b56a"), false)
		"lode_reeds": _reeds(st, rng, 8, .9, Color("#3d454c"), Kit.glow(Color("#7fc4e8"), .6), true)
		"stone_pine": _tree(st, rng, 2.4, .16, Color("#5a3e2e"), Color("#5d6a46"), "flat")
		"snow_spruce": _tree(st, rng, 3.0, .14, Color("#4a3a32"), Color("#3f5a58"), "spire")
		"crown_tree": _tree(st, rng, 4.2, .24, Color("#54483c"), Color("#4f7a4f"), "round")
		"giant_tree": _tree(st, rng, 9.0, .55, Color("#4a3a2c"), Color("#3f6a44"), "giant")
		"fan_palm": _tree(st, rng, 3.4, .14, Color("#8a6a44"), Color("#7a8a3a"), "palm")
		"reef_tree": _tree(st, rng, 3.6, .2, Color("#5a5687"), Kit.glow(Color("#a8e4ff"), .35), "reef")
		"broadleaf_shrub": _shrub(st, rng, Color("#4a3c2e"), Color("#5f8a4a"), .8)
		"frost_fern": _fern(st, rng, 7, .5, Color("#4f7a86"), Color("#dbeef4"))
		"fern": _fern(st, rng, 9, .7, Color("#2f5a32"), Color("#8ab86a"))
		"ash_fern": _fern(st, rng, 7, .55, Color("#2a2428"), Color("#7a6a72"))
		"meadow_flowers": _flowers(st, rng, Color("#4a6a3a"), [Color("#e8d26a"), Color("#f2f0e4"), Color("#c87a9a")])
		"meadow_flowers_gold": _flowers(st, rng, Color("#7a6a34"), [Color("#f2b84a"), Color("#e86a3a")])
		"crown_bloom": _flowers(st, rng, Color("#3a3a6a"), [Kit.glow(Color("#d8c8ff"), .6), Kit.glow(Color("#9ae8ff"), .6)], 1.6)
		"ice_crystals": _crystals(st, rng, 6, .7, Color("#9fd0e4"), Color("#f2fbff"), 0.0)
		"ice_crystals_aether": _crystals(st, rng, 6, .8, Color("#a8c4f0"), Color("#e8f4ff"), .4)
		"reef_crystal": _crystals(st, rng, 5, 1.0, Color("#6a7ad0"), Color("#c8f0ff"), .6)
		"glass_spines": _crystals(st, rng, 7, .9, Color("#1c1720"), Color("#6d5a78"), .0, true)
		"charred_spire": _crystals(st, rng, 3, 1.4, Color("#241c1c"), Kit.glow(Color("#e2662a"), .5), 0.0, true)
		"rib_pillar": _pillar(st, rng, Color("#8a7a3a"), Color("#d8c27a"), Color("#f2c84a"))
		"vent_caps": _caps(st, rng, 4, Color("#3a2a24"), Color("#c26a3a"), Kit.glow(Color("#ffb05a"), .5))
		"toadstools": _caps(st, rng, 5, Color("#d8ccb4"), Color("#a84a3a"), Color("#f2e6cc"))
		"glow_fungus": _caps(st, rng, 6, Color("#2a3a3a"), Kit.glow(Color("#6ae0c8"), .75), Kit.glow(Color("#c8fff0"), .9))
		"tubeworms": _tubes(st, rng, Color("#3a2a30"), Kit.glow(Color("#ff6a4a"), .7))
		"coral_fan": _coral(st, rng, Color("#6a5a9a"), Kit.glow(Color("#b8a8ff"), .3))
		"aether_kelp": _kelp(st, rng, Color("#3a5a8a"), Kit.glow(Color("#9ae8ff"), .55))
		"float_bulbs": _bulbs(st, rng, Color("#4a5a8a"), Kit.glow(Color("#c8f4ff"), .8))
		_: _tuft(st, rng, 12, .4, Color("#666655"), Color("#aaa088"))

static func _blade(st: SurfaceTool, root: Vector3, dir: Vector3, h: float, w: float, base: Color, tip: Color, lean := .35) -> void:
	var side := dir.cross(Vector3.UP).normalized() * w
	var mid := root + Vector3.UP * h * .55 + dir * h * lean * .4
	var end := root + Vector3.UP * h + dir * h * lean
	Kit.quad(st, root - side, root + side, mid + side * .6, mid - side * .6, base)
	Kit.tri(st, mid - side * .6, mid + side * .6, end, base.lerp(tip, .8))

static func _tuft(st: SurfaceTool, rng: RandomNumberGenerator, blades: int, h: float, base: Color, tip: Color, lean := .3) -> void:
	for i in blades:
		var a := rng.randf() * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		var root := dir * rng.randf_range(0, .14)
		_blade(st, root, dir, h * rng.randf_range(.55, 1.1), rng.randf_range(.012, .026), base.lerp(tip, rng.randf() * .25), tip.lerp(base, rng.randf() * .3), lean * rng.randf_range(.5, 1.3))

static func _brush(st: SurfaceTool, rng: RandomNumberGenerator, stems: int, h: float, wood: Color, leaf: Color, tip: Color) -> void:
	for i in stems:
		var a := TAU * i / stems + rng.randf_range(-.3, .3)
		var dir := Vector3(cos(a), 0, sin(a))
		var top := dir * rng.randf_range(.12, .3) + Vector3.UP * h * rng.randf_range(.6, 1.0)
		_branch_to(st, Vector3.ZERO, top, .018, wood)
		for k in 5:
			var p := top * rng.randf_range(.45, 1.0)
			var d := (dir + Vector3(rng.randf_range(-.6, .6), rng.randf_range(.1, .8), rng.randf_range(-.6, .6))).normalized()
			var side := d.cross(Vector3.UP).normalized() * .035
			Kit.tri(st, p - side, p + side, p + d * rng.randf_range(.08, .16), leaf.lerp(tip, rng.randf()))
			Kit.tri(st, p + side, p - side, p + d * .12 + Vector3.UP * .03, tip)

static func _rosettes(st: SurfaceTool, rng: RandomNumberGenerator, count: int, dark: Color, light: Color, r: float) -> void:
	for i in count:
		var c := Vector3(rng.randf_range(-.25, .25), 0, rng.randf_range(-.25, .25))
		var rr := r * rng.randf_range(.6, 1.3)
		var n := 7
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			var p0 := c + Vector3(cos(a0), 0, sin(a0)) * rr
			var p1 := c + Vector3(cos(a1), 0, sin(a1)) * rr
			var col := Kit.facet(dark.lerp(light, rng.randf_range(.2, .9)), k)
			Kit.tri(st, c + Vector3.UP * .03, p1 + Vector3.UP * .005, p0 + Vector3.UP * .005, col)
			Kit.tri(st, p0 + Vector3.UP * .005, p1 + Vector3.UP * .005, (p0 + p1) * .5 + ((p0 + p1) * .5 - c) * .4 + Vector3.UP * .018, light)

static func _cups(st: SurfaceTool, rng: RandomNumberGenerator, stone: Color, cup: Color, rim: Color) -> void:
	Kit.lump(st, Transform3D.IDENTITY, Vector3(.22, .12, .2), 6, stone.lightened(.1), stone.darkened(.2), rng.randi())
	for i in 6:
		var p := Vector3(rng.randf_range(-.18, .18), .12 + rng.randf_range(0, .08), rng.randf_range(-.18, .18))
		Kit.prism(st, Transform3D(Basis(), p), .05, .015, .03 * rng.randf_range(.8, 1.4), 5, cup, rim)

static func _cushions(st: SurfaceTool, rng: RandomNumberGenerator, dark: Color, light: Color) -> void:
	for i in 4:
		var p := Vector3(rng.randf_range(-.2, .2), 0, rng.randf_range(-.2, .2))
		Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(.14, .07, .13) * rng.randf_range(.7, 1.3), 7, light, dark, .12, rng.randi())

static func _reeds(st: SurfaceTool, rng: RandomNumberGenerator, count: int, h: float, base: Color, tip: Color, hollow: bool) -> void:
	for i in count:
		var p := Vector3(rng.randf_range(-.18, .18), 0, rng.randf_range(-.18, .18))
		var hh := h * rng.randf_range(.5, 1.1)
		var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0, .18))
		Kit.prism(st, Transform3D(lean, p), hh, .025, .018, 5, base.lerp(tip, .3), tip, true)
		if hollow:
			Kit.prism(st, Transform3D(lean, p + lean * Vector3(0, hh, 0)), .03, .02, .028, 5, tip, base.darkened(.4))
		else:
			Kit.ellipsoid(st, Transform3D(lean, p + lean * Vector3(0, hh * .9, 0)), Vector3(.03, .09, .03), 5, tip.darkened(.3), base.darkened(.2))

static func _tree(st: SurfaceTool, rng: RandomNumberGenerator, h: float, r: float, bark: Color, leaf: Color, style: String) -> void:
	var lean := Vector3(rng.randf_range(-.18, .18), 1, rng.randf_range(-.18, .18)).normalized()
	var trunk_basis := Basis(Vector3.UP.cross(lean).normalized(), Vector3.UP.angle_to(lean)) if Vector3.UP.cross(lean).length() > .001 else Basis()
	match style:
		"palm":
			trunk_basis = Basis(Vector3.RIGHT, .25)
	Kit.prism(st, Transform3D(trunk_basis, Vector3.ZERO), h, r, r * .55, 7, bark, bark.lightened(.1), false)
	# Root flare.
	for k in 4:
		var a := TAU * k / 4 + rng.randf()
		Kit.horn(st, Transform3D(Basis(Vector3(sin(a), 0, -cos(a)), 1.15), Vector3.ZERO), r * 2.2, r * .45, 4, bark.darkened(.15), bark, 0.0, 1)
	var top := trunk_basis * Vector3(0, h, 0)
	match style:
		"flat":
			for k in 3:
				var p := top + Vector3(rng.randf_range(-.6, .6), rng.randf_range(-.6, .1), rng.randf_range(-.6, .6))
				_branch_to(st, trunk_basis * Vector3(0, h * .6, 0), p, r * .5, bark)
				Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(.9, .22, .75) * rng.randf_range(.7, 1.1), 8, leaf.lightened(.12), leaf.darkened(.25), .18, rng.randi())
		"spire":
			for k in 5:
				var y := h * (.25 + k * .16)
				var rr := (1.0 - float(k) / 5.0) * .95 + .2
				Kit.horn(st, Transform3D(trunk_basis, trunk_basis * Vector3(0, y, 0)), .9, rr, 7, leaf.darkened(.15), leaf.lightened(.35), 0.0, 1)
		"round":
			for k in 6:
				var p := top + Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(-.7, .5), rng.randf_range(-1.2, 1.2))
				_branch_to(st, trunk_basis * Vector3(0, h * .55, 0), p, r * .45, bark)
				Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(.95, .7, .9) * rng.randf_range(.7, 1.15), 8, leaf.lightened(.18), leaf.darkened(.2), .16, rng.randi())
		"giant":
			for k in 9:
				var a := TAU * k / 9 + rng.randf_range(-.3, .3)
				var p := top + Vector3(cos(a) * rng.randf_range(1.5, 3.2), rng.randf_range(-2.0, 1.0), sin(a) * rng.randf_range(1.5, 3.2))
				_branch_to(st, trunk_basis * Vector3(0, h * rng.randf_range(.5, .8), 0), p, r * .35, bark)
				Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(1.6, .8, 1.5) * rng.randf_range(.7, 1.2), 8, leaf.lightened(.14), leaf.darkened(.25), .18, rng.randi())
			# Hanging vines.
			for k in 8:
				var p := top + Vector3(rng.randf_range(-2.5, 2.5), -.6, rng.randf_range(-2.5, 2.5))
				Kit.limb(st, Transform3D(Basis(), p), rng.randf_range(1.5, 3.5), .025, .012, 3, leaf.darkened(.3), leaf)
		"palm":
			for k in 8:
				var a := TAU * k / 8 + rng.randf_range(-.2, .2)
				var frond := PackedVector2Array([Vector2(0, 0), Vector2(.7, .3), Vector2(1.6, .26), Vector2(2.4, .02), Vector2(2.7, -.3), Vector2(2.0, -.12), Vector2(1.2, -.16), Vector2(.5, -.16)])
				var b := Basis(Vector3.UP, a) * Basis(Vector3.BACK, -rng.randf_range(.15, .5)) * Basis(Vector3.RIGHT, PI * .5)
				Kit.panel(st, Transform3D(b, top), frond, leaf.darkened(.15), leaf.lightened(.2), 3)
		"reef":
			for k in 5:
				var p := top + Vector3(rng.randf_range(-1, 1), rng.randf_range(-.8, .6), rng.randf_range(-1, 1))
				_branch_to(st, trunk_basis * Vector3(0, h * .5, 0), p, r * .5, bark)
				Kit.crystal(st, Transform3D(Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0, .5)), p), rng.randf_range(.8, 1.5), .14, leaf.darkened(.1), leaf)
				Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(.55, .35, .5), 7, bark.lightened(.25), bark, .2, rng.randi())

static func _branch_to(st: SurfaceTool, from: Vector3, to: Vector3, r: float, bark: Color) -> void:
	var d := to - from
	var axis := Vector3.DOWN.cross(d.normalized())
	var b := Basis(axis.normalized(), Vector3.DOWN.angle_to(d.normalized())) if axis.length() > .001 else Basis()
	Kit.limb(st, Transform3D(b, from), d.length(), r, r * .5, 5, bark, bark.lightened(.08))

static func _shrub(st: SurfaceTool, rng: RandomNumberGenerator, bark: Color, leaf: Color, h: float) -> void:
	for k in 5:
		var p := Vector3(rng.randf_range(-.35, .35), h * rng.randf_range(.4, .9), rng.randf_range(-.35, .35))
		_branch_to(st, Vector3.ZERO, p, .03, bark)
		Kit.ellipsoid(st, Transform3D(Basis(), p), Vector3(.3, .22, .28) * rng.randf_range(.7, 1.2), 7, leaf.lightened(.15), leaf.darkened(.2), .2, rng.randi())

static func _fern(st: SurfaceTool, rng: RandomNumberGenerator, fronds: int, length: float, base: Color, tip: Color) -> void:
	for i in fronds:
		var a := TAU * i / fronds + rng.randf_range(-.2, .2)
		var l := length * rng.randf_range(.7, 1.1)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, -rng.randf_range(.6, 1.15))
		var outline := PackedVector2Array([Vector2(0, 0)])
		var leaflets := 6
		for k in leaflets:
			var t := float(k + 1) / (leaflets + 1)
			outline.append(Vector2(.07 * (1.0 - t) + .02, t * l))
			outline.append(Vector2(.02, (t + .5 / (leaflets + 1)) * l))
		outline.append(Vector2(0, l))
		for k in range(leaflets - 1, -1, -1):
			var t := float(k + 1) / (leaflets + 1)
			outline.append(Vector2(-.02, (t + .5 / (leaflets + 1)) * l))
			outline.append(Vector2(-.07 * (1.0 - t) - .02, t * l))
		# Panel lies in XY; tip it over so y runs outward and up.
		Kit.panel(st, Transform3D(b, Vector3.ZERO), outline, base, tip, 1)

static func _flowers(st: SurfaceTool, rng: RandomNumberGenerator, stem: Color, petals: Array, size := 1.0) -> void:
	_tuft(st, rng, 8, .3, stem.darkened(.1), stem.lightened(.2))
	for i in 5:
		var p := Vector3(rng.randf_range(-.15, .15), 0, rng.randf_range(-.15, .15))
		var h := rng.randf_range(.25, .45)
		Kit.prism(st, Transform3D(Basis(), p), h, .008, .006, 3, stem, stem, false)
		var col: Color = petals[rng.randi() % petals.size()]
		var head := p + Vector3.UP * h
		for k in 5:
			var a := TAU * k / 5
			var dir := Vector3(cos(a), .25, sin(a)) * .05 * size
			var side := Vector3(-sin(a), 0, cos(a)) * .022 * size
			Kit.tri(st, head, head + dir + side, head + dir * 1.6, col)
			Kit.tri(st, head, head + dir * 1.6, head + dir - side, Kit.facet(col, k, .1))
		Kit.ellipsoid(st, Transform3D(Basis(), head + Vector3.UP * .01), Vector3(.015, .012, .015) * size, 4, Color("#e8b03a"), Color("#a86a2a"))

static func _crystals(st: SurfaceTool, rng: RandomNumberGenerator, count: int, h: float, base: Color, tip: Color, glow: float, shard := false) -> void:
	Kit.lump(st, Transform3D.IDENTITY, Vector3(.2, .08, .18), 6, base.darkened(.3), base.darkened(.5), rng.randi())
	for i in count:
		var tilt := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(.05, .6))
		var l := h * rng.randf_range(.35, 1.0)
		var t := tip if glow <= 0.0 else Kit.glow(tip, glow)
		if shard:
			Kit.horn(st, Transform3D(tilt, Vector3(rng.randf_range(-.12, .12), 0, rng.randf_range(-.12, .12))), l, l * .12, 4, base, t, rng.randf_range(-.2, .2), 2)
		else:
			Kit.crystal(st, Transform3D(tilt, Vector3(rng.randf_range(-.12, .12), 0, rng.randf_range(-.12, .12))), l, l * .13, base, t)

static func _pillar(st: SurfaceTool, rng: RandomNumberGenerator, dark: Color, light: Color, bloom: Color) -> void:
	var h := rng.randf_range(1.0, 1.8)
	Kit.prism(st, Transform3D.IDENTITY, h, .2, .16, 10, light, light.lightened(.1), true)
	for k in 10:
		var a := TAU * k / 10
		Kit.prism(st, Transform3D(Basis(), Vector3(cos(a), 0, sin(a)) * .17), h * .97, .035, .03, 4, dark, dark, false)
	if rng.randf() < .7:
		var arm_h := h * rng.randf_range(.4, .6)
		var side := Vector3(1, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		_branch_to(st, Vector3(0, arm_h, 0), Vector3(0, arm_h, 0) + side * .35 + Vector3.UP * .1, .1, light)
		Kit.prism(st, Transform3D(Basis(), side * .35 + Vector3(0, arm_h + .1, 0)), h * .4, .11, .09, 8, light, light.lightened(.1))
	for k in 3:
		Kit.ellipsoid(st, Transform3D(Basis(), Vector3(rng.randf_range(-.08, .08), h + .03, rng.randf_range(-.08, .08))), Vector3(.05, .04, .05), 5, bloom, bloom.darkened(.3))

static func _caps(st: SurfaceTool, rng: RandomNumberGenerator, count: int, stalk: Color, cap: Color, spots: Color) -> void:
	for i in count:
		var p := Vector3(rng.randf_range(-.18, .18), 0, rng.randf_range(-.18, .18))
		var h := rng.randf_range(.08, .3)
		var r := h * rng.randf_range(.45, .8)
		Kit.prism(st, Transform3D(Basis(), p), h, r * .3, r * .22, 5, stalk, stalk, false)
		Kit.dome(st, Transform3D(Basis(), p + Vector3.UP * h * .92), r, 8, cap, spots.darkened(.4), 0.0, i, r * .3)
		for k in 3:
			var a := rng.randf() * TAU
			Kit.ellipsoid(st, Transform3D(Basis(), p + Vector3.UP * h + Vector3(cos(a), .55, sin(a)) * r * .6), Vector3.ONE * r * .12, 4, spots, spots)

static func _tubes(st: SurfaceTool, rng: RandomNumberGenerator, tube: Color, plume: Color) -> void:
	for i in 9:
		var p := Vector3(rng.randf_range(-.2, .2), 0, rng.randf_range(-.2, .2))
		var h := rng.randf_range(.2, .6)
		Kit.prism(st, Transform3D(Basis(), p), h, .03, .025, 5, tube, tube.lightened(.2), false)
		for k in 5:
			var a := TAU * k / 5
			Kit.horn(st, Transform3D(Basis(Vector3(sin(a), 0, -cos(a)), .6), p + Vector3.UP * h), .08, .01, 3, plume, plume, .5, 2)

static func _coral(st: SurfaceTool, rng: RandomNumberGenerator, base: Color, tip: Color) -> void:
	for i in 3:
		var a := rng.randf() * TAU
		var outline := PackedVector2Array([Vector2(0, 0)])
		var lobes := 7
		for k in lobes + 1:
			var t := float(k) / lobes
			var ang := lerpf(-1.1, 1.1, t)
			var rr := rng.randf_range(.45, .7) * (1.0 if k % 2 == 0 else .82)
			outline.append(Vector2(sin(ang) * rr, cos(ang) * rr + .05))
		Kit.panel(st, Transform3D(Basis(Vector3.UP, a), Vector3(rng.randf_range(-.1, .1), 0, rng.randf_range(-.1, .1))), outline, base, tip, 5)

static func _kelp(st: SurfaceTool, rng: RandomNumberGenerator, base: Color, tip: Color) -> void:
	for i in 5:
		var a := rng.randf() * TAU
		var l := rng.randf_range(.8, 1.6)
		var outline := PackedVector2Array([Vector2(-.02, 0), Vector2(.02, 0), Vector2(.07, l * .3), Vector2(.04, l * .7), Vector2(.0, l), Vector2(-.05, l * .6), Vector2(-.06, l * .25)])
		Kit.panel(st, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, rng.randf_range(-.2, .2)), Vector3(rng.randf_range(-.15, .15), 0, rng.randf_range(-.15, .15))), outline, base, tip, 1)

static func _bulbs(st: SurfaceTool, rng: RandomNumberGenerator, stalk: Color, bulb: Color) -> void:
	for i in 4:
		var p := Vector3(rng.randf_range(-.15, .15), 0, rng.randf_range(-.15, .15))
		var h := rng.randf_range(.4, .9)
		Kit.prism(st, Transform3D(Basis(Vector3(1, 0, 0), rng.randf_range(-.15, .15)), p), h, .012, .008, 3, stalk, stalk, false)
		Kit.ellipsoid(st, Transform3D(Basis(), p + Vector3.UP * (h + .06)), Vector3(.07, .09, .07) * rng.randf_range(.7, 1.3), 7, bulb, bulb.darkened(.2))
