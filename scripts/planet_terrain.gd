extends RefCounted
## Reference surface and seeded geology for a small, fully sampled planetoid.
## Configure once before dispatching slices. Workers only read these resources.

const RADIUS := WorldConfig.PLANET_RADIUS
var center := WorldConfig.WORLD_SIZE * 0.5
var hills := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var veins := FastNoiseLite.new()
var layer_warp := FastNoiseLite.new()
var tunnel_a := FastNoiseLite.new()
var tunnel_b := FastNoiseLite.new()
var caverns := FastNoiseLite.new()
var chambers := PackedVector3Array()
var chamber_radii := PackedFloat32Array()


func configure(seed_value: int) -> void:
	_set_noise(hills, seed_value, 0.078)
	_set_noise(detail, seed_value + 3, 0.24)
	_set_noise(veins, seed_value + 101, 0.18)
	_set_noise(layer_warp, seed_value + 55, 0.11)
	_set_noise(tunnel_a, seed_value + 201, 0.045)
	_set_noise(tunnel_b, seed_value + 202, 0.048)
	_set_noise(caverns, seed_value + 203, 0.057)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 901
	chambers.clear()
	chamber_radii.clear()
	for depth: float in [6.8, 10.5, 13.0, 15.9]:
		var dir := random_direction(rng)
		chambers.append(center + dir * (radius_at(dir) - depth))
		chamber_radii.append(rng.randf_range(2.1, 2.65))


func _set_noise(field: FastNoiseLite, seed_value: int, frequency: float) -> void:
	field.seed = seed_value
	field.frequency = frequency
	field.fractal_type = FastNoiseLite.FRACTAL_NONE


static func random_direction(rng: RandomNumberGenerator) -> Vector3:
	var latitude := rng.randf_range(-1.0, 1.0)
	var longitude := rng.randf_range(0.0, TAU)
	var horizontal := sqrt(maxf(0.0, 1.0 - latitude * latitude))
	return Vector3(horizontal * cos(longitude), latitude, horizontal * sin(longitude))


## The smooth north cap grades into the same solid shell as the rest of the terrain.
func radius_at(dir: Vector3) -> float:
	var p := dir * RADIUS
	var radius := RADIUS + 1.25 * hills.get_noise_3dv(p) + 0.31 * detail.get_noise_3dv(p)
	if dir.y <= 0.81:
		return radius
	return lerpf(radius, RADIUS / dir.y, smoothstep(0.81, 0.91, dir.y))


func depth_at(p: Vector3) -> float:
	var delta := p - center
	var distance := delta.length()
	if distance < 0.001:
		return RADIUS
	return radius_at(delta / distance) - distance


func bed_warp(p: Vector3) -> float:
	return 0.43 * layer_warp.get_noise_3dv(p)


func north_surface_height(x: float, z: float) -> float:
	var at := Vector3(x, center.y + RADIUS + 4.0, z)
	if Vector2(x - center.x, z - center.z).length_squared() < 80.0:
		return center.y + RADIUS
	var previous := depth_at(at)
	while at.y >= center.y:
		at.y -= 0.75
		var depth := depth_at(at)
		if depth >= 0.0:
			return at.y + 0.75 * depth / maxf(0.000001, depth - previous)
		previous = depth
	# A column outside the silhouette has no north surface.
	return center.y


func generate_slice(z: int, size: Vector3i, vs: float, table: PackedFloat32Array, stride: int) -> Array:
	var dens := PackedByteArray()
	var mats := PackedByteArray()
	dens.resize(size.x * size.y)
	mats.resize(dens.size())
	var bound := RADIUS + 4.0 + 2.0 * vs
	var north_y := center.y + RADIUS
	for y in size.y:
		for x in size.x:
			var p := Vector3(x, y, z) * vs
			var delta := p - center
			if delta.length_squared() > bound * bound:
				continue
			var distance := delta.length()
			var depth := radius_at(delta / maxf(0.001, distance)) - distance
			var d := clampi(int(128.0 + depth / vs * 64.0), 0, 255)
			if d == 0:
				continue
			var id := Blocks.STONE
			var north_offset := Vector2(delta.x, delta.z)
			if absf(p.y - north_y) <= 1.55 and (north_offset.length_squared() <= WorldConfig.BASE_RADIUS * WorldConfig.BASE_RADIUS or north_offset.distance_squared_to(Vector2(6, -5)) <= 5.76):
				id = Blocks.BASE_FLOOR
			elif distance <= WorldConfig.CORE_RADIUS:
				id = Blocks.CORE
				d = 255
			elif depth < WorldConfig.GRASS_DEPTH:
				id = Blocks.GRASS
			elif depth < WorldConfig.PLANET_DIRT_DEPTH + 0.25 * layer_warp.get_noise_3dv(p):
				id = Blocks.DIRT
			else:
				var wobble := bed_warp(p)
				if depth + wobble >= WorldConfig.PLANET_MAGMA_DEPTH:
					id = Blocks.MAGMA_ROCK
				elif depth + wobble >= WorldConfig.PLANET_BASALT_DEPTH:
					id = Blocks.BASALT
				var row := clampi(floori(depth * 2.0), 0, int(table.size() / stride) - 1) * stride
				if table[row] > 0.0 and veins.get_noise_3dv(p) > lerpf(0.64, 0.52, depth / RADIUS):
					var key := hash(Vector3i((p / 1.7).floor()))
					var pick := float(key & 0xffff) / 65535.0
					for j in int(table[row]):
						if pick <= table[row + 2 + 2 * j]:
							id = int(table[row + 1 + 2 * j])
							break
				if depth > 2.7:
					var tunnel := maxf(absf(tunnel_a.get_noise_3dv(p)), absf(tunnel_b.get_noise_3dv(p)))
					var cave_sdf := minf((tunnel - 0.105) * 18.0, (0.54 - caverns.get_noise_3dv(p)) * 18.0)
					for j in chambers.size():
						cave_sdf = minf(cave_sdf, p.distance_to(chambers[j]) - chamber_radii[j])
					# Leave a roof above the tunnels and a rock collar around the core.
					cave_sdf = maxf(cave_sdf, maxf(4.0 - depth, 2.8 - distance))
					d = mini(d, clampi(int(128.0 + cave_sdf / vs * 64.0), 0, 255))
			var i := x + y * size.x
			dens[i] = d
			mats[i] = id
	return [dens, mats]
