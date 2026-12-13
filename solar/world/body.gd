extends Node3D
## One editable volume. Positive density is rock. Surface nets and collision share
## the same indexed triangles, including newly exposed tunnel ceilings.

signal excavated(pockets: PackedVector3Array, brush: float)

const CHUNK := 9
const ISO := 128
const FINE_SPACING := 0.75
# A fine sample occupies exactly 27/64 m³. Credits and inventories stay integral.
const SAMPLE_SHARE := 27
const WHOLE_UNIT := 64
const MATERIALS := ["stone", "iron", "copper", "quartz", "cobalt", "crystal", "gold", "prism", "nickel", "amber", "iridium", "aether"]
const ORE_COLORS := [Color.WHITE, Color("#a48782"), Color("#d48456"), Color("#e5b3c5"),
	Color("#528abb"), Color("#84e8e1"), Color("#ecc176"), Color("#e083ca"), Color("#bdcfd2"), Color("#ffb651"), Color("#d4bde6"), Color("#8bffee")]
const SOILS := [Color("#c18365"), Color("#a8c6d0"), Color("#766b78"), Color("#79aa89"), Color("#e2bd75"),Color("#aab7ba"),Color("#719960"),Color("#a4655b"),Color("#9b88b9")]
const ROCKS := [Color("#7d5953"), Color("#506d86"), Color("#4b414f"), Color("#325f50"), Color("#ab7052"),Color("#4d606f"),Color("#524832"),Color("#48394a"),Color("#51476f")]
const LINING := [3,5,7,5,7,8,9,10,11]
const TERRAIN := preload("res://solar/world/regolith.gdshader")
const STONE_TEXTURE := preload("res://art/cleaved_stone.png")

var index: int
var radius: float
var size: int
var origin: Vector3
var density := PackedByteArray()
var ores := PackedByteArray()
var corners := PackedInt32Array()
var edges := PackedInt32Array()
var ground := FastNoiseLite.new()
var veins := FastNoiseLite.new()
var initial_solid := 0
var remaining := 0
var terrain_revision := 0
var changed := false
var encoded_density := ""
var chunks := {}
var terrain_material := ShaderMaterial.new()
var body := StaticBody3D.new()
var craters: Array[Vector4] = []
var buttes := PackedVector3Array()
var geodes := PackedVector3Array()
var cavity_sizes := PackedFloat32Array()
var formations: Array[Node3D] = []
var layout := 0
var spacing := 1.0
var carry := {}
var _prepared_chunks := {}
var _batch_depth := 0
var _batch_dirty := {}
var _batch_points := PackedVector3Array()
var _batch_brush := 0.0
var branch_points := PackedVector3Array()
var branch_bounds := AABB()
var arch_points := PackedVector3Array()
var arch_bounds := AABB()
var arch_axis := Vector3.UP
var _arch_walk := Vector3.RIGHT
var _arch_width := 1.8
var climate_axis := Vector3.UP
var ridge_axis := Vector3.UP
var cave_axis := Vector3.UP
var cave_points := PackedVector3Array()
var cave_bounds := AABB()


func build(id: int, body_radius: float, expedition_seed: int, layout_version := 0) -> void:
	prepare(id,body_radius,expedition_seed,layout_version)
	generate_data()
	finish_build()


# Call prepare and finish_build only on the main thread. Each worker owns
# one detached planet and computes plain volume and geometry arrays.
func prepare(id: int, body_radius: float, expedition_seed: int, layout_version: int) -> void:
	index = id
	radius = body_radius
	layout = layout_version
	spacing = FINE_SPACING if layout >= 3 else 1.0
	size = 2 * ceili((radius + 5.0) / spacing) + 1
	origin = Vector3.ONE * (-0.5 * float(size - 1) * spacing)
	ground.seed = 43621 + id * 993 + expedition_seed
	ground.frequency = 0.105
	ground.fractal_octaves = 3
	veins.seed = 87792 + id * 303 + expedition_seed
	veins.frequency = 0.195
	veins.fractal_octaves = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 74719 + id + expedition_seed
	for n in 9:
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		craters.append(Vector4(v.x, v.y, v.z, rng.randf_range(0.13, 0.38)))
	for n in 5:
		buttes.append(Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized())
	# A split pair of sediment towers overlooks the first landing site.
	if id == 0:
		buttes.append(Vector3(-0.25,0.94,0.19).normalized())
		buttes.append(Vector3(-0.36,0.91,0.26).normalized())
	for n in 5:
		var dir := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		if n == 0:
			dir = Vector3(0.05,0.93,0.36).normalized()
		geodes.append(dir*(radius-rng.randf_range(6.6,10.1)))
		cavity_sizes.append(rng.randf_range(1.65,2.6))
	if layout >= 2:
		_prepare_landscape(rng)
	body.set_meta("solar_body", id)
	body.name = "Bedrock"
	add_child(body)
	terrain_material.shader = TERRAIN
	terrain_material.set_shader_parameter("stone_tex", STONE_TEXTURE)
	terrain_material.set_shader_parameter("biome", float(id))
	terrain_material.set_shader_parameter("reference_radius", radius)
	terrain_material.set_shader_parameter("climate_axis", climate_axis)
	terrain_material.set_shader_parameter("living_provinces", layout == 2 and index == 8)
	if layout >= 3:
		terrain_material.set_shader_parameter("regional_biomes", true)
		terrain_material.set_shader_parameter("ridge_axis", ridge_axis)
	var plane := size * size
	corners = PackedInt32Array([0,1,size,size+1,plane,plane+1,plane+size,plane+size+1])
	edges = PackedInt32Array([1,size,plane])


func generate_data() -> void:
	_generate()
	var count := ceili(float(size - 1) / CHUNK)
	for z in count:
		for y in count:
			for x in count:
				var chunk := Vector3i(x,y,z)
				var buffers := _geometry(chunk)
				if not buffers.is_empty():
					_prepared_chunks[chunk] = buffers


func finish_build() -> void:
	for key: Vector3i in _prepared_chunks:
		_apply_geometry(key, _prepared_chunks[key])
	_prepared_chunks.clear()


func _prepare_landscape(rng: RandomNumberGenerator) -> void:
	climate_axis = Vector3(rng.randf_range(-.33,.33),1,rng.randf_range(-.33,.33)).normalized()
	ridge_axis = Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
	# Vesper's first gallery sits on the ridge near the north landing shelf.
	cave_axis = Vector3(-.30,.88,.36).normalized() if index == 0 else buttes[0]
	if layout >= 3:
		# Keep the shuttle's northern approach and walk-out shelf clear.
		if cave_axis.y > .88:
			cave_axis = -cave_axis
		arch_axis = cave_axis.cross(Vector3.UP).normalized()
		if arch_axis.is_zero_approx():
			arch_axis = Vector3.RIGHT
		if rng.randi_range(0,1) == 1:
			arch_axis = -arch_axis
		_arch_walk = Vector3.UP.rotated(arch_axis,rng.randf_range(.4,2.7))
		_arch_width = rng.randf_range(1.7,2.15)
		# A horizontal cut through a transverse ridge leaves a real
		# destructible stone bridge that supports the player and structures.
		var bridge := arch_axis * (radius + .15)
		arch_points = PackedVector3Array([bridge - _arch_walk*6.8, bridge, bridge + _arch_walk*6.8])
		arch_bounds = AABB(bridge, Vector3.ZERO).expand(arch_points[0]).expand(arch_points[2]).grow(3.75)
	var across := cave_axis.cross(Vector3.FORWARD if absf(cave_axis.z) < .88 else Vector3.UP).normalized()
	var left := (cave_axis * radius + across * 7.8).normalized()
	var right := (cave_axis * radius - across * 7.5).normalized()
	var bend := across.cross(cave_axis) * 1.1
	var chamber := cave_axis * (radius - 1.75)
	cave_points = PackedVector3Array([
		left * (shell(left)+2.15), chamber + across*3.2 + bend,
		chamber, chamber - across*3.4 - bend*.6, right*(shell(right)+2.15)])
	geodes[0] = chamber
	cavity_sizes[0] = 2.65
	cave_bounds = AABB(cave_points[0], Vector3.ZERO)
	for point in cave_points:
		cave_bounds = cave_bounds.expand(point)
	cave_bounds = cave_bounds.grow(4.0)
	if layout >= 3:
		# Branch downhill from the walkable gallery to a second geode.
		var downhill := across.cross(cave_axis)
		if downhill.y > 0.0:
			downhill = -downhill
		var turn := rng.randf_range(-2.6,2.6)
		var spur := (cave_axis*radius + downhill*rng.randf_range(7.2,9.4) + across*turn).normalized()
		geodes[1] = spur * (radius - 5.0)
		cavity_sizes[1] = 2.45
		branch_points = PackedVector3Array([chamber, chamber + downhill*2.8 - cave_axis + across*turn,
			geodes[1].lerp(chamber,.33) - across*turn*.23, geodes[1]])
		branch_bounds = AABB(chamber,Vector3.ZERO)
		for p in branch_points:
			branch_bounds = branch_bounds.expand(p)
		branch_bounds = branch_bounds.grow(3.6)


func climate(direction: Vector3, elevation := 0.0) -> float:
	var latitude := direction.dot(climate_axis) + .14*sin(direction.x*5.0+direction.z*3.0) + .21*cos(direction.y*4.2+direction.z*3.8)*sin(direction.x*3.7-direction.z*1.2)
	if layout < 3:
		return latitude
	var moisture := sin(direction.dot(ridge_axis)*6.2 + direction.x*2.3) * cos(direction.y*3.3-direction.z*2.7)
	return latitude + .17*moisture + .055*clampf(elevation,-3.0,3.0)


# Input points are planet-local metres, shared with the terrain shader.
func _zone(direction: Vector3, elevation: float) -> float:
	var count := 5 if index == 8 else 3
	return clampf((1.0-climate(direction,elevation))*.5*count - .5, 0.0, count-1.0)


func biome_at(point: Vector3) -> int:
	return roundi(_zone(point.normalized(), point.length()-radius))


func biome_weights(point: Vector3) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(5 if index == 8 else 3)
	var zone := _zone(point.normalized(), point.length()-radius)
	var lo := floori(zone)
	var blend := smoothstep(.26,.74,zone-lo)
	result[lo] = 1.0-blend
	if blend > 0.0:
		result[lo+1] = blend
	return result


# Blend landforms across climate boundaries. Periodic beds cut into ridges
# and plains at different rates without using longitude seams or UV poles.
func _regional_height(normal: Vector3, h: float, variation: float) -> float:
	var zone := _zone(normal,h-radius)
	var first := 1.0-smoothstep(.26,.74,zone)
	var last := smoothstep(1.26,1.74,zone)
	var middle := 1.0-first-last
	var wrinkle := normal.dot(ridge_axis)*radius + variation*2.4
	var cut := 1.0 - smoothstep(.03,.45,absf(sin(wrinkle*.48)))
	var ledge := smoothstep(-.04,.12,variation) - .5
	var wave := sin(wrinkle*1.37)
	match index:
		0: h += -1.65*cut*first + ledge*2.7*middle - .7*last
		1: h += first*(.95-1.2*cut) + middle*ledge*2.1 - last*.55*(h-radius)
		2: h += first*cut*1.65 - middle*.48*(h-radius) + last*wave*.43
		3: h += first*wave*.22 + middle*ledge*2.8 - last*cut*.72
		4: h += first*wave*.66 + middle*cut*1.25 + last*ledge
		5: h += first*ledge*2.9 + middle*wave*.53 - last*cut*1.3
		6: h += first*variation + middle*ledge*2.25 + last*cut*1.36
		7: h += first*wave*.45 + middle*cut*1.75 - last*ledge
		8:
			var temperate := 1.0-smoothstep(.26,.74,absf(zone-2.0))
			var plateau := smoothstep(3.26,3.74,zone)
			h += first*1.1 + middle*cut*1.55 + temperate*wave*.33
			h += plateau*ledge*2.7 - (last-temperate-plateau)*cut*1.38
	var saddle := normal.dot(arch_axis)
	if saddle > .65:
		var along := absf(normal.dot(_arch_walk))*radius
		var broad := absf(normal.dot(arch_axis.cross(_arch_walk)))*radius
		var bridge := (1.0-smoothstep(1.35,3.85,along)) * (1.0-smoothstep(3.0,6.4,broad))
		h = lerpf(h,radius+3.45+variation*.5,bridge)
		var exit := smoothstep(3.2,5.1,along)*(1.0-smoothstep(6.5,8.5,along))
		h = lerpf(h,radius-.72,exit*(1.0-smoothstep(1.9,3.8,broad)))
	# Protect the gallery roof even when a canyon crosses the ridge.
	h = maxf(h,radius-3.75+6.2*smoothstep(.90,.98,normal.dot(cave_axis)))
	return lerpf(h,radius+.18,smoothstep(.965,.991,normal.y))


func shell(normal: Vector3) -> float:
	var variation := ground.get_noise_3dv(normal * radius)
	var ripple := 0.20 * sin(normal.x * 13.0 + normal.y * 5.1 + 2.0 * variation)
	var h := radius + variation * (2.65 if index == 1 else 1.95) + ripple
	if index == 3:
		h += 1.2 * (1.0 - absf(sin(variation * 5.5 + normal.z * 12)))
	elif index == 4:
		h += 0.8 * sin(normal.x * 17 + variation * 2 + normal.z * 5)
	elif index == 5:
		h += 1.3 * floor((variation + 0.6) * 3.0) / 3.0
	elif index == 6:
		h += 1.4 * smoothstep(-0.3,0.45,variation) - 0.8
	elif index == 7:
		h += 1.5 * (1.0 - absf(sin(normal.y*8.0 + variation*4.0)))
	elif index == 8:
		h += 1.6 * sin(normal.x*9.0 + normal.z*6.0 + variation*3.0)
	for crater in craters:
		var chord := 2.0 - 2.0 * normal.dot(Vector3(crater.x, crater.y, crater.z))
		var aperture := crater.w * crater.w
		if chord < 1.46 * aperture:
			var u := maxf(0.0, chord / aperture)
			h += -1.12 * pow(maxf(0.0, 1.0 - u), 1.8) + 0.48 * maxf(0.0, 1.0 - absf(u - 0.86) * 3.7)
	for tower in buttes:
		var chord := 2.0 - 2.0 * normal.dot(tower)
		if chord < 0.018:
			var profile := 1.0-smoothstep(0.001,0.016,chord)
			h += 2.6*profile*profile
	if layout >= 2:
		# A folded belt of hills gives each seeded globe a long, legible skyline.
		var fold := absf(normal.dot(ridge_axis) + .17*sin(normal.z*4.0+normal.x*3.0) + variation*.15)
		var crest := 1.0-smoothstep(.03,.34,fold)
		var gallery_ridge := smoothstep(.905,.987,normal.dot(cave_axis))
		h = radius + (h-radius)*.73 + 2.4*crest*crest - .68
		h += 2.8*gallery_ridge
		if layout >= 3:
			h = _regional_height(normal,h,variation)
		# Keep crests and tunnel mouths inside the editable volume's air border.
		h = clampf(h,radius-3.75,radius+3.85)
	return h


func _ore(p: Vector3, depth: float) -> int:
	var vein := veins.get_noise_3dv(p)
	# Clusters follow 3D noise through the rock. A deposit keeps its identity
	# across several cuts; rare families only occur in their planet's depth band.
	if index == 0 and depth > 2.6 and vein > 0.20:
		return 3
	if index == 1 and depth > 4.0 and vein > 0.20:
		return 5
	if index == 1 and vein < -0.21:
		return 4
	if index == 2 and depth > 5.0 and vein > 0.21:
		return 7
	if index == 2 and depth > 1.8 and vein < -0.21:
		return 6
	if index == 3 and depth > 3.0:
		if vein < -0.16:
			return 4
		if vein > 0.20:
			return 5
	if index == 4:
		if depth > 4.5 and vein > 0.13:
			return 7
		if depth > 1.0 and vein < -0.13:
			return 6
	if index >= 5 and depth > 2.5 + (index-5)*0.85 and vein > 0.16 + (index-5)*0.018:
		return LINING[index]
	if vein > 0.12:
		return 2
	if vein < -0.11:
		return 1
	return 0


func _generate() -> void:
	density.resize(size * size * size)
	ores.resize(density.size())
	var n := 0
	for z in size:
		for y in size:
			for x in size:
				var p := origin + Vector3(x,y,z) * spacing
				var distance := p.length()
				if distance <= radius + 4.7:
					var direction := p / maxf(0.0001, distance)
					# Deep rock needs no expensive surface samples.
					var depth := radius - distance
					if depth < 4.1:
						depth = shell(direction) - distance
					var sdf := depth
					var crystal_lining := false
					var in_gallery := layout >= 2 and cave_bounds.has_point(p)
					var in_branch := layout >= 3 and branch_bounds.has_point(p)
					if depth > 3.2 or in_gallery or in_branch:
						for j in geodes.size():
							var dist_sq := p.distance_squared_to(geodes[j])
							var outer := cavity_sizes[j]+2.2
							if dist_sq < outer*outer:
								var wall := sqrt(dist_sq) - cavity_sizes[j]
								sdf = minf(sdf,wall)
								crystal_lining = crystal_lining or wall < 0.92
					if in_gallery:
						var span := 1.92 + .30*ground.get_noise_3dv(p*1.45)
						for j in range(1,cave_points.size()):
							var nearest := Geometry3D.get_closest_point_to_segment(p,cave_points[j-1],cave_points[j])
							var offset := p-nearest
							# The weathered footwall leaves a broad walking shelf.
							var passage := maxf(offset.length()-span,-1.32-offset.dot(cave_axis))
							sdf = minf(sdf,passage)
					if in_branch:
						for j in range(1,branch_points.size()):
							var nearest := Geometry3D.get_closest_point_to_segment(p,branch_points[j-1],branch_points[j])
							var offset := p - nearest
							sdf = minf(sdf,maxf(offset.length()-1.73,-1.25-offset.dot(cave_axis)))
					if layout >= 3 and arch_bounds.has_point(p):
						var offset := p-arch_points[1]
						var wall := offset.slide(_arch_walk).length()-_arch_width
						sdf = minf(sdf,maxf(wall,-1.26-offset.dot(arch_axis)))
					density[n] = _encode(sdf)
					if density[n] > 0:
						ores[n] = LINING[index] if crystal_lining else _ore(p, depth)
					if density[n] >= ISO:
						initial_solid += 1
				n += 1
	terrain_revision += 1
	remaining = initial_solid


func _encode(distance: float) -> int:
	return clampi(roundi(127.5 + distance * (64.0 / spacing)), 0, 255)


func _idx(p: Vector3i) -> int:
	return p.x + size * (p.y + size * p.z)


func _grid(p: Vector3) -> Vector3i:
	return Vector3i(((p - origin) / spacing).round())


func solid_at(p: Vector3) -> bool:
	var g := _grid(p)
	return g.x >= 0 and g.y >= 0 and g.z >= 0 and g.x < size and g.y < size and g.z < size and density[_idx(g)] >= ISO


func surface(direction: Vector3) -> Vector3:
	var dir := direction.normalized()
	if dir.is_zero_approx():
		dir = Vector3.UP
	# Interpolate the actual edited field, including the lip of a dug shaft.
	var high := radius + 4.0
	var interval := spacing * 0.75
	var low := high - interval
	while low > -radius - 3.0 and _sample(dir * low) < ISO:
		high = low
		low -= interval
	if low <= -radius - 3.0:
		return Vector3.ZERO
	for j in 6:
		var mid := (low + high) * 0.5
		if _sample(dir * mid) >= ISO:
			low = mid
		else:
			high = mid
	return dir * ((low + high) * 0.5)


func surface_frame(direction: Vector3, inset: float, yaw: float) -> Transform3D:
	var point := surface(direction)
	# Meshed ground can tilt sharply away from radial up on a hillside.
	var normal := Vector3(
		_sample(point-Vector3.RIGHT*.40)-_sample(point+Vector3.RIGHT*.40),
		_sample(point-Vector3.UP*.40)-_sample(point+Vector3.UP*.40),
		_sample(point-Vector3.BACK*.40)-_sample(point+Vector3.BACK*.40)).normalized()
	if normal.dot(direction) < .16:
		normal = direction
	var east := normal.cross(Vector3.RIGHT if absf(normal.y)>.9 else Vector3.UP).normalized()
	return Transform3D(Basis(east,normal,east.cross(normal)).rotated(normal,yaw),point-normal*inset)


func _sample(p: Vector3) -> float:
	var g := (p - origin) / spacing
	var a := Vector3i(g.floor())
	if a.x < 0 or a.y < 0 or a.z < 0 or a.x >= size-1 or a.y >= size-1 or a.z >= size-1:
		return 0.0
	var i := _idx(a)
	var t := g - Vector3(a)
	var bottom := lerpf(lerpf(density[i], density[i+1], t.x), lerpf(density[i+size], density[i+size+1], t.x), t.y)
	i += size * size
	var top := lerpf(lerpf(density[i], density[i+1], t.x), lerpf(density[i+size], density[i+size+1], t.x), t.y)
	return lerpf(bottom, top, t.z)


func mineral_at(p: Vector3) -> String:
	var g := _grid(p).clampi(0, size - 1)
	return MATERIALS[ores[_idx(g)]]


func mine(p: Vector3, brush: float) -> Dictionary:
	return mine_stroke(PackedVector3Array([p]), brush, {})


# Batching never defers field edits or rewards. Tools and subsequent
# contacts see the new field immediately. Only rebuild each chunk once.
func begin_batch() -> void:
	_batch_depth += 1


func end_batch() -> void:
	assert(_batch_depth > 0)
	_batch_depth -= 1
	if _batch_depth != 0 or _batch_dirty.is_empty():
		return
	for chunk: Vector3i in _batch_dirty:
		_mesh_chunk(chunk)
	_batch_dirty.clear()
	_refresh_formations()
	var points := _batch_points
	var brush := _batch_brush
	_batch_points = PackedVector3Array()
	_batch_brush = 0.0
	excavated.emit(points,brush)


func mine_stroke(points: PackedVector3Array, brush: float, report: Dictionary) -> Dictionary:
	var rewards := {}
	report.removed_samples = 0
	report.blocked = false
	if brush <= 0.0:
		return rewards
	var room := maxi(0, int(report.get("max_units", density.size())))
	if room == 0:
		report.blocked = true
		return rewards
	begin_batch()
	var dirty := {}
	for p in points:
		if p.length() > radius + brush + 4.0:
			continue
		var before := remaining
		room = _mine_pocket(p, brush, rewards, dirty, room)
		report.removed_samples += before - remaining
		if before > remaining and p.length() <= brush + 4.0:
			report.core = true
		if room < 0:
			report.blocked = true
			break
	if not dirty.is_empty():
		terrain_revision += 1
		_batch_dirty.merge(dirty)
		_batch_points.append_array(points)
		_batch_brush = maxf(_batch_brush, brush)
	end_batch()
	return rewards


func _mine_pocket(p: Vector3, brush: float, rewards: Dictionary, dirty: Dictionary, room: int) -> int:
	var margin := Vector3.ONE * (brush + spacing * 2.1)
	var lo := Vector3i(((p - margin - origin) / spacing).floor()).clampi(1, size - 2)
	var hi := Vector3i(((p + margin - origin) / spacing).ceil()).clampi(1, size - 2)
	for z in range(lo.z, hi.z + 1):
		for y in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var g := Vector3i(x,y,z)
				var i := _idx(g)
				var old := int(density[i])
				if old == 0:
					continue
				var value := _encode((origin + Vector3(g) * spacing).distance_to(p) - brush)
				if value >= old:
					continue
				if old >= ISO and value < ISO:
					# Stop at the first solid sample beyond a bounded hopper.
					# Never debit the field or fractional ledger for refused ore.
					if room == 0:
						return -1
					remaining -= 1
					var key: String = MATERIALS[ores[i]]
					var share := WHOLE_UNIT
					if layout >= 3:
						share = int(carry.get(key,0)) + SAMPLE_SHARE
						if share == WHOLE_UNIT:
							carry.erase(key)
						else:
							carry[key] = share % WHOLE_UNIT
					if share >= WHOLE_UNIT:
						rewards[key] = int(rewards.get(key, 0)) + 1
						room -= 1
				density[i] = value
				changed = true
				encoded_density = ""
				# A changed sample touches adjacent cells, their normals, and
				# faces owned by the cells one step across a chunk boundary.
				var c0 := Vector3i((Vector3(g - Vector3i.ONE) / CHUNK).floor())
				var c1 := Vector3i((Vector3(g + Vector3i.ONE) / CHUNK).floor())
				for cz in range(c0.z, c1.z + 1):
					for cy in range(c0.y, c1.y + 1):
						for cx in range(c0.x, c1.x + 1):
							dirty[Vector3i(cx,cy,cz)] = true
	return room


func serialize() -> String:
	if not changed:
		return ""
	if encoded_density.is_empty():
		encoded_density = Marshalls.raw_to_base64(density.compress(FileAccess.COMPRESSION_DEFLATE))
	return encoded_density


func reset_volume() -> void:
	carry.clear()
	initial_solid = 0
	density.clear()
	_generate()
	changed = false
	encoded_density = ""
	_mesh_all()
	_refresh_formations()


func restore(encoded: String) -> void:
	if encoded.is_empty():
		return
	var raw := Marshalls.base64_to_raw(encoded)
	if raw.is_empty():
		return
	var loaded := raw.decompress(density.size(), FileAccess.COMPRESSION_DEFLATE)
	if loaded.size() != density.size():
		return
	density = loaded
	terrain_revision += 1
	encoded_density = encoded
	changed = true
	remaining = 0
	for sample in density:
		if sample >= ISO:
			remaining += 1
	_mesh_all()
	_refresh_formations()


func _mesh_all() -> void:
	var count := ceili(float(size - 1) / CHUNK)
	for z in count:
		for y in count:
			for x in count:
				_mesh_chunk(Vector3i(x,y,z))


func _mesh_chunk(chunk: Vector3i) -> void:
	_apply_geometry(chunk, _geometry(chunk))


func _geometry(chunk: Vector3i) -> Array:
	var start := chunk * CHUNK
	var end := (start + Vector3i.ONE * CHUNK).clampi(0, size-1)
	if start.x >= end.x or start.y >= end.y or start.z >= end.z:
		return []
	var low := (start - Vector3i.ONE).clampi(0, size - 1)
	# A chunk owns faces where a positive-axis edge starts inside it. A
	# uniform sample block, including the high edge, cannot own any face.
	if _uniform(start, end):
		return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var grid_verts := {}
	var distances := PackedInt32Array()
	distances.resize(8)
	for z in range(low.z, end.z):
		for y in range(low.y, end.y):
			for x in range(low.x, end.x):
				var cell := Vector3i(x,y,z)
				var i := _idx(cell)
				var sign0 := density[i] >= ISO
				var mixed := false
				for j in range(1,8):
					if (density[i + corners[j]] >= ISO) != sign0:
						mixed = true
						break
				if not mixed:
					continue
				var total := 0
				var strongest := -1
				var mineral := 0
				for j in 8:
					var v := int(density[i + corners[j]])
					distances[j] = v
					total += v
					if v > strongest:
						strongest = v
						mineral = ores[i + corners[j]]
				var a := distances
				var gradient := Vector3(
					a[1]+a[3]+a[5]+a[7]-a[0]-a[2]-a[4]-a[6],
					a[2]+a[3]+a[6]+a[7]-a[0]-a[1]-a[4]-a[5],
					a[4]+a[5]+a[6]+a[7]-a[0]-a[1]-a[2]-a[3]) * 0.25
				var correction := gradient * ((127.5 - total * 0.125) / maxf(1.0, gradient.length_squared()))
				var location := origin + (Vector3(cell) + Vector3.ONE * 0.5 + correction.clampf(-0.48, 0.48)) * spacing
				grid_verts[i] = vertices.size()
				vertices.append(location)
				var normal := -gradient.normalized()
				normals.append(location.normalized() if normal.is_zero_approx() else normal)
				var depth := radius - location.length()
				var color: Color = SOILS[index].lerp(ROCKS[index], smoothstep(0.2, 5.0, depth))
				if mineral != 0:
					color = color.lerp(ORE_COLORS[mineral], 0.35 if mineral < 3 else 0.67)
				colors.append(color)
				uv.append(Vector2(float(mineral), depth))
	for z in range(maxi(1,start.z), end.z):
		for y in range(maxi(1,start.y), end.y):
			for x in range(maxi(1,start.x), end.x):
				var i := _idx(Vector3i(x,y,z))
				var inside := density[i] >= ISO
				for axis in 3:
					if (density[i + edges[axis]] >= ISO) == inside:
						continue
					var first := edges[(axis + 1) % 3]
					var second := edges[(axis + 2) % 3]
					# A face joins the four dual vertices around a crossing edge.
					var a := int(grid_verts[i])
					var b := int(grid_verts[i - first])
					var c := int(grid_verts[i - first - second])
					var d := int(grid_verts[i - second])
					if inside:
						indices.append_array(PackedInt32Array([a,d,c, a,c,b]))
					else:
						indices.append_array(PackedInt32Array([a,b,c, a,c,d]))
	if indices.is_empty():
		return []
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for j in indices.size():
		faces[j] = vertices[indices[j]]
	return [vertices, normals, colors, uv, indices, faces]


func _uniform(start: Vector3i, end: Vector3i) -> bool:
	var first := density[_idx(start)] >= ISO
	for z in range(start.z, end.z+1):
		for y in range(start.y, end.y+1):
			var i := start.x + size*(y + z*size)
			for x in range(start.x, end.x+1):
				if (density[i] >= ISO) != first:
					return false
				i += 1
	return true


func _apply_geometry(chunk: Vector3i, data: Array) -> void:
	if data.is_empty():
		if chunks.has(chunk):
			var old: Array = chunks[chunk]
			old[0].queue_free()
			old[1].queue_free()
			chunks.erase(chunk)
		return
	var mi: MeshInstance3D
	var collider: CollisionShape3D
	if chunks.has(chunk):
		mi = chunks[chunk][0]
		collider = chunks[chunk][1]
	else:
		mi = MeshInstance3D.new()
		collider = CollisionShape3D.new()
		add_child(mi)
		body.add_child(collider)
		chunks[chunk] = [mi, collider]
	if DisplayServer.get_name() != "headless":
		var buffers := []
		buffers.resize(Mesh.ARRAY_MAX)
		buffers[Mesh.ARRAY_VERTEX] = data[0]
		buffers[Mesh.ARRAY_NORMAL] = data[1]
		buffers[Mesh.ARRAY_COLOR] = data[2]
		buffers[Mesh.ARRAY_TEX_UV] = data[3]
		buffers[Mesh.ARRAY_INDEX] = data[4]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, buffers)
		mesh.surface_set_material(0, terrain_material)
		mi.mesh = mesh
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(data[5])
	collider.shape = shape


func _refresh_formations() -> void:
	for formation in formations:
		var foot: Vector3 = formation.get_meta("root")
		formation.visible = _sample(foot) >= ISO
