extends RefCounted
## Faceted, vertex-painted mesh primitives for every Living Worlds asset.
##
## Each builder appends flat-shaded triangles to a SurfaceTool through a
## Transform3D, so a part can combine several shapes into one draw call. Finished
## meshes live in a static cache keyed by a string, so a herd of forty grazers
## shares one set of meshes and two materials.
##
## Vertex alpha is a glow mask: 1 is matte paint, 0 is fully emissive. Use
## glow(color) to paint a lit seam.

const SOLID_SHADER := preload("res://solar/living/art/living_art.gdshader")
const THIN_SHADER := preload("res://solar/living/art/living_thin.gdshader")

static var _cache := {}
static var _solid: ShaderMaterial
static var _thin: ShaderMaterial

static func solid_material() -> ShaderMaterial:
	if _solid == null:
		_solid = ShaderMaterial.new()
		_solid.shader = SOLID_SHADER
	return _solid

static func thin_material() -> ShaderMaterial:
	if _thin == null:
		_thin = ShaderMaterial.new()
		_thin.shader = THIN_SHADER
	return _thin

static func cache_size() -> int:
	return _cache.size()

static func clear_cache() -> void:
	_cache.clear()

## Returns the cached mesh for key, building it with build(st) on first use.
static func cached(key: String, build: Callable, thin := false) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call(st)
	var mesh := st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, thin_material() if thin else solid_material())
	_cache[key] = mesh
	return mesh

static func glow(color: Color, amount := 1.0) -> Color:
	return Color(color.r, color.g, color.b, 1.0 - amount)

static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	# Godot treats clockwise triangles as front faces, so emit a, c, b for a
	# normal that follows the right-hand rule on a, b, c.
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(c)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(b)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(st, a, b, c, color)
	tri(st, a, c, d, color)

## A small deterministic shade change so neighbouring facets read as painted.
static func facet(color: Color, i: int, amount := 0.06) -> Color:
	var k := float((i * 7919) % 13) / 12.0 - 0.5
	var out := color.lightened(k * amount) if k > 0.0 else color.darkened(-k * amount)
	out.a = color.a
	return out

## Ellipsoid with countershading from belly (bottom) to top colour.
## jitter roughens the silhouette; seed keeps the roughness repeatable.
static func ellipsoid(st: SurfaceTool, x: Transform3D, radii: Vector3, seg: int, top: Color, belly: Color, jitter := 0.0, seed_value := 0) -> void:
	var rings := maxi(3, seg / 2)
	var sides := maxi(4, seg)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var grid := []
	for r in rings + 1:
		var row := []
		var v := PI * float(r) / rings
		for s in sides:
			var u := TAU * float(s) / sides
			var p := Vector3(sin(v) * cos(u), cos(v), sin(v) * sin(u))
			if r > 0 and r < rings and jitter > 0.0:
				p *= 1.0 + rng.randf_range(-jitter, jitter)
			row.append(p * radii)
		grid.append(row)
	for r in rings:
		for s in sides:
			var s2 := (s + 1) % sides
			var a: Vector3 = grid[r][s]
			var b: Vector3 = grid[r][s2]
			var c: Vector3 = grid[r + 1][s2]
			var d: Vector3 = grid[r + 1][s]
			var h := clampf(((a.y + c.y) * 0.5 / maxf(radii.y, 0.001)) * 0.5 + 0.5, 0.0, 1.0)
			var col := facet(belly.lerp(top, smoothstep(0.25, 0.7, h)), r * sides + s)
			if r == 0:
				tri(st, x * a, x * c, x * d, col)
			elif r == rings - 1:
				tri(st, x * a, x * b, x * c, col)
			else:
				quad(st, x * a, x * b, x * c, x * d, col)

## Tapered tube hanging down -Y from the origin: a limb whose pivot is its top.
## bend pushes the middle ring sideways for a curved silhouette.
static func limb(st: SurfaceTool, x: Transform3D, length: float, r0: float, r1: float, seg: int, c0: Color, c1: Color, bend := Vector3.ZERO) -> void:
	var sides := maxi(3, seg)
	var levels := [0.0, 0.5, 1.0]
	var radius := [r0, lerpf(r0, r1, 0.5) * 1.06, r1]
	var rings := []
	for i in levels.size():
		var t: float = levels[i]
		var centre := Vector3(0, -length * t, 0) + bend * sin(PI * t)
		var ring := []
		for s in sides:
			var u := TAU * float(s) / sides
			ring.append(centre + Vector3(cos(u), 0, sin(u)) * float(radius[i]))
		rings.append(ring)
	for i in rings.size() - 1:
		var col := facet(c0.lerp(c1, float(i) / (rings.size() - 1)), i)
		for s in sides:
			var s2 := (s + 1) % sides
			quad(st, x * rings[i][s], x * rings[i][s2], x * rings[i + 1][s2], x * rings[i + 1][s], facet(col, s))
	var top := Vector3(0, r0 * 0.4, 0)
	var bottom := Vector3(0, -length - r1 * 0.6, 0) + Vector3.ZERO
	for s in sides:
		var s2 := (s + 1) % sides
		tri(st, x * top, x * rings[0][s2], x * rings[0][s], c0)
		tri(st, x * bottom, x * rings[-1][s], x * rings[-1][s2], c1)

## Curved cone rising +Y from the origin, curling toward -Z by curl (radians).
## Horns, spines, crystals, antennae and thorns.
static func horn(st: SurfaceTool, x: Transform3D, length: float, r0: float, seg: int, base: Color, tip: Color, curl := 0.0, steps := 3) -> void:
	var sides := maxi(3, seg)
	var rings := []
	var pos := Vector3.ZERO
	var dir := Vector3.UP
	for i in steps + 1:
		var t := float(i) / steps
		var ring := []
		var r := r0 * (1.0 - t)
		var side := Vector3.RIGHT
		var fwd := dir.cross(side).normalized()
		for s in sides:
			var u := TAU * float(s) / sides
			ring.append(pos + (side * cos(u) + fwd * sin(u)) * r)
		rings.append(ring)
		pos += dir * (length / steps)
		dir = dir.rotated(Vector3.RIGHT, -curl / steps)
	for i in steps:
		var col := facet(base.lerp(tip, float(i + 1) / steps), i)
		for s in sides:
			var s2 := (s + 1) % sides
			if i == steps - 1:
				tri(st, x * rings[i][s], x * rings[i][s2], x * rings[i + 1][0], facet(col, s))
			else:
				quad(st, x * rings[i][s], x * rings[i][s2], x * rings[i + 1][s2], x * rings[i + 1][s], facet(col, s))
	for s in sides:
		tri(st, x * Vector3.ZERO, x * rings[0][(s + 1) % sides], x * rings[0][s], base.darkened(0.2))

## Flat double-sided panel from an outline in the local XY plane.
## Colour runs from root (first point) to the furthest point. Veins add darker ribs.
static func panel(st: SurfaceTool, x: Transform3D, outline: PackedVector2Array, root_col: Color, tip_col: Color, veins := 0) -> void:
	if outline.size() < 3:
		return
	var centre := Vector2.ZERO
	for p in outline:
		centre += p
	centre /= outline.size()
	var far := 0.001
	for p in outline:
		far = maxf(far, p.distance_to(outline[0]))
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var t := ((a + b) * 0.5).distance_to(outline[0]) / far
		var col := facet(root_col.lerp(tip_col, clampf(t, 0.0, 1.0)), i, 0.08)
		tri(st, x * Vector3(centre.x, centre.y, 0), x * Vector3(a.x, a.y, 0), x * Vector3(b.x, b.y, 0), col)
	for v in veins:
		var target := outline[int(float(v + 1) / (veins + 1) * (outline.size() - 1))]
		var a := outline[0]
		var dir := (target - a)
		var n := Vector2(-dir.y, dir.x).normalized() * 0.012
		var vein := root_col.darkened(0.35)
		vein.a = root_col.a
		quad(st, x * Vector3(a.x + n.x, a.y + n.y, 0.002), x * Vector3(target.x * 0.96 + n.x, target.y * 0.96 + n.y, 0.002), x * Vector3(target.x * 0.96 - n.x, target.y * 0.96 - n.y, 0.002), x * Vector3(a.x - n.x, a.y - n.y, 0.002), vein)

## Box with optional chamfer, top colour for the upper face and a darker base.
static func box(st: SurfaceTool, x: Transform3D, size: Vector3, side: Color, top: Color = Color(0, 0, 0, 0), chamfer := 0.0) -> void:
	if top.a == 0.0 and top.r == 0.0:
		top = side.lightened(0.12)
	var h := size * 0.5
	var c := minf(chamfer, minf(h.x, h.z) * 0.9)
	var low := side.darkened(0.12)
	# Body: an octagonal prism when chamfered, a plain box otherwise.
	var ring := PackedVector3Array()
	if c > 0.0:
		ring = PackedVector3Array([Vector3(-h.x + c, 0, -h.z), Vector3(h.x - c, 0, -h.z), Vector3(h.x, 0, -h.z + c), Vector3(h.x, 0, h.z - c),
			Vector3(h.x - c, 0, h.z), Vector3(-h.x + c, 0, h.z), Vector3(-h.x, 0, h.z - c), Vector3(-h.x, 0, -h.z + c)])
	else:
		ring = PackedVector3Array([Vector3(-h.x, 0, -h.z), Vector3(h.x, 0, -h.z), Vector3(h.x, 0, h.z), Vector3(-h.x, 0, h.z)])
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		quad(st, x * (b + Vector3(0, -h.y, 0)), x * (a + Vector3(0, -h.y, 0)), x * (a + Vector3(0, h.y, 0)), x * (b + Vector3(0, h.y, 0)), facet(side, i, 0.08))
	for i in range(1, n - 1):
		tri(st, x * (ring[0] + Vector3(0, h.y, 0)), x * (ring[i + 1] + Vector3(0, h.y, 0)), x * (ring[i] + Vector3(0, h.y, 0)), top)
		tri(st, x * (ring[0] - Vector3(0, h.y, 0)), x * (ring[i] - Vector3(0, h.y, 0)), x * (ring[i + 1] - Vector3(0, h.y, 0)), low)

## Upright prism (column, tank, stalk) standing on the origin.
static func prism(st: SurfaceTool, x: Transform3D, height: float, r0: float, r1: float, seg: int, side: Color, top: Color, capped := true) -> void:
	var sides := maxi(3, seg)
	for s in sides:
		var u0 := TAU * float(s) / sides
		var u1 := TAU * float(s + 1) / sides
		var a := Vector3(cos(u0), 0, sin(u0))
		var b := Vector3(cos(u1), 0, sin(u1))
		quad(st, x * (b * r0), x * (a * r0), x * (a * r1 + Vector3(0, height, 0)), x * (b * r1 + Vector3(0, height, 0)), facet(side, s, 0.1))
		if capped:
			tri(st, x * Vector3(0, height, 0), x * (b * r1 + Vector3(0, height, 0)), x * (a * r1 + Vector3(0, height, 0)), top)

## Open hemispherical shell (domes, shells, cups). broken > 0 tears the rim.
static func dome(st: SurfaceTool, x: Transform3D, radius: float, seg: int, outer: Color, inner: Color, broken := 0.0, seed_value := 0, thickness := 0.08) -> void:
	var rings := maxi(2, seg / 3)
	var sides := maxi(5, seg)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var limit := []
	for s in sides:
		limit.append(rings - int(round(rng.randf() * broken * rings)) if broken > 0.0 else rings)
	for r in rings:
		var v0 := (PI * 0.5) * float(r) / rings
		var v1 := (PI * 0.5) * float(r + 1) / rings
		for s in sides:
			if r >= int(limit[s]):
				continue
			var u0 := TAU * float(s) / sides
			var u1 := TAU * float(s + 1) / sides
			var p := func(v: float, u: float, rad: float) -> Vector3:
				return Vector3(cos(v) * cos(u), sin(v), cos(v) * sin(u)) * rad
			var a: Vector3 = p.call(v0, u0, radius)
			var b: Vector3 = p.call(v0, u1, radius)
			var c: Vector3 = p.call(v1, u1, radius)
			var d: Vector3 = p.call(v1, u0, radius)
			var col := facet(outer, r * sides + s, 0.1)
			if r == rings - 1:
				tri(st, x * a, x * c, x * b, col)
			else:
				quad(st, x * a, x * d, x * c, x * b, col)
			var ri := radius - thickness
			var ai: Vector3 = p.call(v0, u0, ri)
			var bi: Vector3 = p.call(v0, u1, ri)
			var ci: Vector3 = p.call(v1, u1, ri)
			var di: Vector3 = p.call(v1, u0, ri)
			if r == rings - 1:
				tri(st, x * ai, x * bi, x * ci, inner)
			else:
				quad(st, x * ai, x * bi, x * ci, x * di, inner)

## Irregular rock or crystal lump: a jittered low ellipsoid with a flattened base.
static func lump(st: SurfaceTool, x: Transform3D, radii: Vector3, seg: int, top: Color, bottom: Color, seed_value: int) -> void:
	ellipsoid(st, x * Transform3D(Basis(), Vector3(0, radii.y * 0.55, 0)), radii, seg, top, bottom, 0.22, seed_value)

## Hexagonal crystal prism with a pointed tip, standing +Y.
static func crystal(st: SurfaceTool, x: Transform3D, length: float, radius: float, col: Color, tip: Color, sides := 6) -> void:
	var body := length * 0.78
	prism(st, x, body, radius, radius * 0.92, sides, col, col, false)
	horn(st, x * Transform3D(Basis(), Vector3(0, body, 0)), length - body, radius * 0.92, sides, col, tip, 0.0, 1)
