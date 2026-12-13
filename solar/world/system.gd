extends Node3D
## All gravity wells, terrain volumes and orbits share one coordinate frame.
## Planet IDs are saved, so the order of these entries is part of the save format.

const Body := preload("res://solar/world/body.gd")
const SKY_SHADER := preload("res://solar/world/deep_space.gdshader")
const HALO := preload("res://solar/world/halo.gdshader")
const RINGS := preload("res://solar/world/rings.gdshader")
const NAMES := ["Vesper", "Rime", "Cinder", "Verdance", "Aurelia", "Ferrum", "Canopy", "Obsidia", "Ilyra"]
const GEOLOGY := ["Copper shelves and rose quartz", "Cobalt icefields and crystal geodes", "Volcanic gold and solar prism", "Malachite ridges and crystal-lined hollows", "Golden dunes and buried prism reefs", "Bare alloy escarpments · deep nickel lodes", "Cloud forest and buried amber nodules", "Basalt calderas · iridium in the roots of volcanic ridges", "Low-gravity fluted reefs · aether geodes near the core"]
const CENTERS := [Vector3.ZERO, Vector3(-108,28,-112), Vector3(108,-12,-148), Vector3(-175,16,88), Vector3(157,35,117), Vector3(-340,-38,-210), Vector3(319,70,-242), Vector3(-327,92,338), Vector3(345,-68,300)]
const RADII := [22.0,17.0,19.0,18.0,20.0, 16.0,19.0,17.0,18.0]
const SURFACE_G := [10.8, 8.4, 9.6, 7.2, 10.4, 14.4,8.2,12.8,4.3]
const TINTS := [Color("#ff9a75"), Color("#87e1ff"), Color("#ef99d4"), Color("#70f4b3"), Color("#ffc772"), Color("#c4d2da"),Color("#90e9b5"),Color("#ff7356"),Color("#b5aaff")]
const STONE_TINTS := [Color("#c38b71"), Color("#9abecb"), Color("#766b78"), Color("#528c71"), Color("#ccb07f"), Color("#697881"),Color("#617e54"),Color("#6a4553"),Color("#8683b6")]
const ROUTE_THRESHOLD := 0.5
## World size schemes. 0 is the original band of 16-26 m worlds and stays with
## saves that predate it. 1 gives each expedition giants, large worlds, a dwarf
## and an even bigger Ilyra. Saved as world.sizes, absent means 0.
const CURRENT_SIZES := 1
const SIZE_CLASSES := {"giant": Vector2(33.0, 39.0), "large": Vector2(26.0, 31.0), "standard": Vector2(19.0, 23.5), "dwarf": Vector2(12.0, 14.5)}
## A world this size (the old average) keeps the 50% route gate.
const ROUTE_REFERENCE_RADIUS := 21.6
const SUN_DIR := Vector3(-0.78,0.42,0.46)

var bodies: Array[Body] = []
var fractures: Array[bool] = []
var centers: Array[Vector3] = []
var radii: Array[float] = []
var inherited_permits: Array[int] = []
const Orbits := preload("res://solar/world/orbits.gd")
const CURRENT_LAYOUT := 3
const Sites = preload("res://solar/living/sites.gd")
const Habitat = preload("res://solar/living/habitat.gd")
var sites := {}
var habitats := {}
var quality := 2

func set_quality(value: int) -> void:
	quality = value
	for plants in habitats.values():
		plants.set_quality(quality)

func reserved_site(id: int, point: Vector3) -> bool:
	return sites.has(id) and sites[id].near_site(point,4.25)

var orbits := Orbits.new()
var orbit_seconds := 0.0
var layout_version := 0
var size_scheme := CURRENT_SIZES
var debris: Array[Node3D] = []
var decorations: Array[Node3D] = []
var expedition_seed := 0
var cloud_field: NoiseTexture2D
# Dry worlds carry sparse streaks of dust. Ice, forests and reefs have a thicker veil.
const CLOUD_COVER := [0.54, 0.68, 0.25, 0.8, 0.48, 0.15, 0.87, 0.28, 0.77]


func _ready() -> void:
	_environment()
	_build_bodies()


func regenerate(seed_value: int, layout := CURRENT_LAYOUT, sizes := CURRENT_SIZES) -> void:
	# Keep the system node alive so a pilot, camera or workbench can hold it
	# across expeditions. The new volumes and their colliders swap together.
	for terrain in bodies:
		terrain.free()
	for group in decorations:
		group.free()
	for field in debris:
		field.free()
	bodies.clear()
	dressings.clear()
	sites.clear()
	habitats.clear()
	decorations.clear()
	debris.clear()
	inherited_permits.clear()
	orbit_seconds = 0.0
	layout_version = layout
	size_scheme = sizes
	expedition_seed = seed_value
	_build_bodies()


static func _layout_radii(expedition_seed: int,layout_version: int,centers: Array[Vector3],sizes := 0) -> Array[float]:
	var radii: Array[float] = []
	radii.assign(RADII)
	# A fixed starting orbit keeps the station above Vesper. The remaining routes,
	# body sizes and terrain are reproducible from the expedition's saved seed.
	if layout_version > 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = expedition_seed
		var rotation_angle := rng.randf_range(-0.46, 0.46)
		for i in NAMES.size():
			radii[i] = float(rng.randi_range(15, 18)) if i == 0 else RADII[i] + rng.randi_range(-3, 3)
			if i > 0:
				centers[i] = centers[i].rotated(Vector3.UP, rotation_angle + rng.randf_range(-0.18, 0.18)) * rng.randf_range(0.86,1.16)
				centers[i].y += rng.randf_range(-9.0,9.0)
	if layout_version >= 2:
		radii[Orbits.CROWN] = 29.0
	if layout_version >= 3:
		for i in radii.size():
			radii[i] *= 1.08
		if sizes >= 1:
			_vary_sizes(expedition_seed, radii)
	return radii


## Scheme 1: Vesper keeps its tutorial size. The seven worlds between it and
## Ilyra draw two giants, two large worlds, two standard worlds and a dwarf in
## a seeded order. Rime, the first route, is never a giant. Ilyra stays the
## largest body because it anchors the orbits. A separate generator leaves the
## route layout and every other seeded choice unchanged.
static func _vary_sizes(expedition_seed: int, radii: Array[float]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = expedition_seed ^ 0x5172e5
	var classes := ["giant", "giant", "large", "large", "standard", "standard", "dwarf"]
	for i in range(classes.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: String = classes[i]
		classes[i] = classes[j]
		classes[j] = swap
	if classes[0] == "giant":
		var later := rng.randi_range(1, classes.size() - 1)
		while classes[later] == "giant":
			later = later % (classes.size() - 1) + 1
		classes[0] = classes[later]
		classes[later] = "giant"
	var largest := 0.0
	for n in classes.size():
		var band: Vector2 = SIZE_CLASSES[classes[n]]
		radii[n + 1] = snappedf(rng.randf_range(band.x, band.y), 0.1)
		largest = maxf(largest, radii[n + 1])
	radii[Orbits.CROWN] = snappedf(maxf(41.0, largest + 3.0) + rng.randf_range(0.0, 2.5), 0.1)

# Validate the complete fine-grid payload before switching slots. A malformed
# volume must fall back to the backup, never silently regenerate a mined world.
static func valid_volumes(data: Dictionary) -> bool:
	if data.get("layout",0) != 3: return false
	var positions: Array[Vector3] = []
	positions.assign(CENTERS)
	var sizes := _layout_radii(int(data.get("seed",0)),3,positions,int(data.get("sizes",0)))
	for i in NAMES.size():
		if not data.has(str(i)): continue
		var entry: Variant = data[str(i)]
		if not entry is Dictionary: return false
		if entry.get("fractured",false) == true: continue
		var encoded: Variant = entry.get("density","")
		if not encoded is String or encoded.is_empty(): return false
		var side := 2 * ceili((sizes[i]+5.0)/Body.FINE_SPACING)+1
		var bytes := side*side*side
		var raw := Marshalls.base64_to_raw(encoded)
		if raw.is_empty() or raw.decompress(bytes,FileAccess.COMPRESSION_DEFLATE).size() != bytes: return false
	return true


func _build_bodies() -> void:
	centers.assign(CENTERS)
	fractures.resize(body_count())
	fractures.fill(false)
	radii = _layout_radii(expedition_seed,layout_version,centers,size_scheme)
	if layout_version >= 2:
		# Varied worlds push their lanes apart so neighbours never touch.
		orbits.configure(expedition_seed, radii if size_scheme >= 1 and layout_version >= 3 else [])
		_position_orbits(orbit_seconds)
	# Detached volumes share no mutable resources. Only the main thread builds
	# collision, render meshes, and children, always in planet index order.
	var jobs := PackedInt64Array()
	var generation_start := Time.get_ticks_msec()
	for i in body_count():
		var terrain := Body.new()
		terrain.name = NAMES[i]
		terrain.position = center_of(i)
		terrain.prepare(i, radius_of(i), expedition_seed, layout_version)
		bodies.append(terrain)
		jobs.append(WorkerThreadPool.add_task(terrain.generate_data))
	for i in body_count():
		WorkerThreadPool.wait_for_task_completion(jobs[i])
		var terrain := bodies[i]
		add_child(terrain)
		terrain.finish_build()
		if layout_version >= 3:
			var campus := Sites.new()
			terrain.add_child(campus)
			sites[i] = campus
			campus.setup(terrain,expedition_seed)
		_decorate(i)
		var field := Node3D.new()
		field.name = "%sFragments" % NAMES[i]
		add_child(field)
		field.position = center_of(i)
		debris.append(field)
	print("System generated in %d ms (layout %d)" % [Time.get_ticks_msec()-generation_start,layout_version])


# The station and Vesper share a translating reference frame. Subtracting
# Vesper's position preserves station construction while every inter-world
# distance, gravity query and collider uses the same live ephemeris.
func _position_orbits(seconds: float) -> void:
	orbit_seconds = seconds
	var origin := orbits.position_at(0,seconds)
	for i in body_count():
		centers[i] = orbits.position_at(i,seconds) - origin
		if i < bodies.size():
			bodies[i].position = centers[i]
			decorations[i].position = centers[i]
			debris[i].position = centers[i]


func advance_orbits(delta: float) -> void:
	if layout_version >= 2:
		_position_orbits(orbit_seconds + maxf(0.0,delta))


func body_count() -> int:
	return NAMES.size()


func geology(i: int) -> String:
	if layout_version >= 2:
		if i == Orbits.CROWN:
			return "Ice highlands, reef groves and volcanic barrens. Aether geodes lie beneath all three."
		if i == 0:
			return "Copper shelves and rose quartz. Explore the twin cave mouths on the northern landing ridge."
	return GEOLOGY[clampi(i,0,body_count()-1)]


## "Giant world · 37 m radius" for the system chart.
func size_label(i: int) -> String:
	var r := radius_of(i)
	var kind := "Dwarf world" if r < 16.0 else "Standard world" if r < 25.0 else "Large world" if r < 32.5 else "Giant world"
	if i == Orbits.CROWN and layout_version >= 2: kind = "Crownworld"
	return "%s · %d m radius" % [kind, roundi(r)]


func can_land(i: int) -> bool:
	if i < 0 or i >= body_count():
		return false
	return i == 0 or i in inherited_permits or progress(i-1) >= route_threshold(i-1)


## The share of world i to clear before the next route opens. Bigger worlds
## ask for a smaller share so a giant is a longer job, not a wall: a 36 m
## giant opens at 18%, which is still about 1.7 times the ore of an average
## world at 50%.
func route_threshold(i: int) -> float:
	if size_scheme < 1 or layout_version < 3:
		return ROUTE_THRESHOLD
	var scale := pow(ROUTE_REFERENCE_RADIUS / maxf(1.0, radius_of(i)), 2.0)
	return snappedf(ROUTE_THRESHOLD * clampf(scale, 0.25, 1.0), 0.01)


func unlock_hint(i: int) -> String:
	if can_land(i) or i < 1 or i >= body_count():
		return ""
	return "%s unlocks at %d%% of %s. You have cleared %.1f%%." % [body_name(i),roundi(route_threshold(i-1)*100.0),body_name(i-1),progress(i-1)*100.0]


func inherit_landing(i: int) -> void:
	if i > 0 and i < body_count() and i not in inherited_permits:
		inherited_permits.append(i)


func center_of(i: int) -> Vector3:
	return centers[clampi(i,0,body_count()-1)]


func radius_of(i: int) -> float:
	return radii[clampi(i,0,body_count()-1)]


func body_name(i: int) -> String:
	return NAMES[clampi(i,0,NAMES.size()-1)]


func surface_point(i: int, outward: Vector3) -> Vector3:
	if i < 0 or i >= bodies.size() or is_fractured(i):
		return center_of(i)
	return center_of(i) + bodies[i].surface(outward)


func nearest_body(pos: Vector3) -> int:
	var closest := 0
	var best := INF
	for i in body_count():
		var distance := pos.distance_to(center_of(i)) - radius_of(i)
		if distance < best:
			best = distance
			closest = i
	return closest


func gravity_at(pos: Vector3) -> Vector3:
	var pull := Vector3.ZERO
	for i in body_count():
		if fractures[i]:
			continue
		var delta := center_of(i) - pos
		var distance := delta.length()
		var r := radius_of(i)
		var surface_g := float(SURFACE_G[i]) * float(bodies[i].remaining) / maxf(1.0,bodies[i].initial_solid)
		if distance < r:
			pull += delta * (surface_g / r)
		else:
			pull += delta * (surface_g*r*r / (distance*distance*distance))
	return pull


func mine(i: int, world_pos: Vector3, brush: float) -> Dictionary:
	if i < 0 or i >= bodies.size() or is_fractured(i):
		return {}
	return bodies[i].mine(world_pos - center_of(i), brush)


func mine_stroke(i: int, points: PackedVector3Array, brush: float, report: Dictionary) -> Dictionary:
	if i < 0 or i >= bodies.size() or is_fractured(i):
		return {}
	var local := PackedVector3Array()
	var center := center_of(i)
	for p in points:
		local.append(p - center)
	return bodies[i].mine_stroke(local, brush, report)


func scan(pos: Vector3) -> String:
	var i := nearest_body(pos)
	if is_fractured(i):
		return ""
	return bodies[i].mineral_at(pos - center_of(i))


func progress(i: int) -> float:
	if i < 0 or i >= bodies.size():
		return 0.0
	if fractures[i]:
		return 1.0
	var body := bodies[i]
	return clampf(1.0 - float(body.remaining) / maxf(1.0, body.initial_solid), 0.0, 1.0)


func is_fractured(i: int) -> bool:
	return i >= 0 and i < fractures.size() and fractures[i]


func fracture(i: int) -> bool:
	if i < 0 or i >= bodies.size() or fractures[i]:
		return false
	fractures[i] = true
	if sites.has(i):
		sites[i].enabled = false
		sites[i].refresh()
	bodies[i].hide()
	bodies[i].body.collision_layer = 0
	bodies[i].body.collision_mask = 0
	if dressings.has(i) and is_instance_valid(dressings[i]):
		dressings[i].set_active(false)
	decorations[i].hide()
	if debris[i].get_child_count() == 0:
		_fragments(i)
	debris[i].set_meta("age",0.0)
	_drift(i,0.0)
	debris[i].show()
	return true


func serialize() -> Dictionary:
	var out := {"layout": layout_version, "permits": inherited_permits.duplicate()}
	if size_scheme > 0:
		out["sizes"] = size_scheme
	if layout_version >= 2:
		out["orbit_seconds"] = orbit_seconds
	if expedition_seed != 0:
		out["seed"] = expedition_seed
	for i in bodies.size():
		if fractures[i]:
			out[str(i)] = {"fractured": true}
		elif bodies[i].changed:
			out[str(i)] = {"density": bodies[i].serialize()}
			if layout_version >= 3:
				out[str(i)].carry = bodies[i].carry.duplicate()
	return out


func restore(data: Dictionary) -> void:
	var saved_seed := int(data.get("seed",0))
	var saved_layout := int(data.get("layout",0))
	var saved_sizes := int(data.get("sizes",0))
	if saved_seed != expedition_seed or saved_layout != layout_version or saved_sizes != size_scheme:
		regenerate(saved_seed, saved_layout, saved_sizes)
	if layout_version >= 2:
		var seconds := float(data.get("orbit_seconds",0.0))
		_position_orbits(maxf(0.0,seconds) if is_finite(seconds) else 0.0)
	inherited_permits.clear()
	var permits = data.get("permits",[])
	if permits is Array:
		for id in permits:
			if id is int:
				inherit_landing(id)
	for i in bodies.size():
		var entry = data.get(str(i), {})
		if not entry is Dictionary:
			continue
		if bool(entry.get("fractured",false)):
			fracture(i)
			debris[i].set_meta("age",5.0)
			_drift(i,0.0)
			continue
		# Repeated restores may switch slots while a system is still alive.
		if fractures[i]:
			fractures[i] = false
			bodies[i].show()
			bodies[i].body.collision_layer = 1
			bodies[i].body.collision_mask = 1
			if dressings.has(i) and is_instance_valid(dressings[i]):
				dressings[i].set_active(true)
			decorations[i].show()
			debris[i].hide()
		var encoded = entry.get("density","")
		if encoded is String and not encoded.is_empty():
			bodies[i].restore(encoded)
		elif bodies[i].changed:
			bodies[i].reset_volume()
		if sites.has(i):
			sites[i].enabled = true
			sites[i].refresh()
		if habitats.has(i): habitats[i].refresh()
		bodies[i].carry.clear()
		if layout_version >= 3 and entry.get("carry") is Dictionary:
			for ore in Body.MATERIALS:
				var value: Variant = entry.carry.get(ore,0)
				if value is int and value > 0 and value < 64:
					bodies[i].carry[ore] = value
		if dressings.has(i) and is_instance_valid(dressings[i]):
			dressings[i].refresh()
		_refresh_air(i)


var environment: Environment
var sun: DirectionalLight3D
## Rubble and arches per world index (not created on headless builds).
var dressings := {}

func _environment() -> void:
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky_mat.set_shader_parameter("sun_direction",SUN_DIR.normalized())
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#aabed8")
	env.ambient_light_energy = 0.36
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX keeps bright ore and lamps from clipping while the rock beds hold contrast.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 4.0
	env.tonemap_exposure = 1.1
	# Emissive lamps, ore glints and exhaust bloom softly; contact shadows ground the cuts.
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.8
	env.ssao_light_affect = 0.20
	# A short bounce picks up warm ledges around cave mouths and equipment.
	var renderer := str(ProjectSettings.get_setting_with_override("rendering/renderer/rendering_method"))
	if RenderingServer.has_method("get_current_rendering_method"):
		renderer = str(RenderingServer.call("get_current_rendering_method"))
	env.set_meta(&"bounce_supported",renderer == "forward_plus")
	if renderer == "forward_plus":
		env.ssil_enabled = true
		env.ssil_radius = 2.25
		env.ssil_intensity = 0.60
		env.ssil_normal_rejection = 0.88
	# Cave haze: off until the pilot is under rock with the setting enabled.
	# Lit only by real lights, so the headlamp and cave mouths draw beams.
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = .012
	env.volumetric_fog_albedo = Color("#e6cfb4")
	env.volumetric_fog_emission = Color.BLACK
	env.volumetric_fog_ambient_inject = .15
	env.volumetric_fog_anisotropy = .55
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.2
	env_node.environment = env
	environment = env
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("#ffdfb5")
	# A slightly firmer sun with softer shadow edges rakes across the bedding.
	sun.light_energy = 1.62
	sun.shadow_enabled = true
	# The grazing sun used to stamp its soft-shadow sample grid on slopes.
	sun.shadow_blur = 1.1
	sun.shadow_bias = .12
	sun.shadow_normal_bias = 1.5
	sun.directional_shadow_split_1 = .065
	sun.directional_shadow_split_2 = .19
	sun.directional_shadow_split_3 = .46
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 85.0
	add_child(sun)
	sun.look_at(-SUN_DIR, Vector3.UP)
	# A cool, low-energy rim defines night-side silhouettes in open space.
	var rim := DirectionalLight3D.new()
	rim.light_color = Color("#8eadd4")
	rim.light_energy = .18
	rim.light_specular = .35
	add_child(rim)
	rim.look_at(Vector3(-.58,-.23,.78),Vector3.UP)


func _decorate(i: int) -> void:
	var group := Node3D.new()
	group.position = center_of(i)
	add_child(group)
	decorations.append(group)
	# The dummy renderer has no primitive GPU meshes. Terrain collision still
	# uses the complete surface-net mesh on headless builds.
	if DisplayServer.get_name() == "headless":
		return
	# Share one tileable noise field. The shader projects it in body space so
	# clouds follow a moving world and the poles have no texture seam.
	if cloud_field == null:
		var weather := FastNoiseLite.new()
		weather.frequency = 0.014
		weather.fractal_octaves = 5
		weather.fractal_gain = 0.55
		cloud_field = NoiseTexture2D.new()
		cloud_field.noise = weather
		cloud_field.seamless = true
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = radius_of(i) + 7.5
	shell_mesh.height = shell_mesh.radius * 2.0
	shell_mesh.radial_segments = 64
	shell_mesh.rings = 32
	var atmosphere := MeshInstance3D.new()
	atmosphere.name = "Atmosphere"
	atmosphere.mesh = shell_mesh
	atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = HALO
	mat.set_shader_parameter("tint", Color("#a1dcec") if i == 8 and layout_version >= 2 else TINTS[i])
	mat.set_shader_parameter("body_radius", radius_of(i))
	mat.set_shader_parameter("shell_radius", shell_mesh.radius)
	mat.set_shader_parameter("cloud_field", cloud_field)
	mat.set_shader_parameter("cloud_cover", CLOUD_COVER[i])
	mat.set_shader_parameter("drift_phase", fposmod(expedition_seed * .371 + i * 1.61, TAU))
	mat.set_shader_parameter("polar_lights", i == 1 or i == 8)
	mat.set_shader_parameter("sun_direction",SUN_DIR.normalized())
	atmosphere.material_override = mat
	group.add_child(atmosphere)
	bodies[i].excavated.connect(_refresh_air.bind(i).unbind(2))
	if i == 2:
		var belt := MeshInstance3D.new()
		belt.mesh = _ring_mesh(radius_of(i))
		belt.rotation_degrees = Vector3(-16,11,18)
		belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dust := ShaderMaterial.new()
		dust.shader = RINGS
		dust.set_shader_parameter("sun_direction",SUN_DIR.normalized())
		dust.set_shader_parameter("body_radius",radius_of(i))
		belt.material_override = dust
		group.add_child(belt)
	if layout_version >= 3:
		var plants := Habitat.new()
		bodies[i].add_child(plants)
		plants.setup(bodies[i],expedition_seed)
		plants.set_quality(quality)
		habitats[i] = plants
	_outcrops(i)
	if layout_version >= 2:
		preload("res://solar/world/landmarks.gd").populate(bodies[i],expedition_seed+793+i)
		_cave_crystals(i)
	if layout_version >= 2:
		dressings[i] = preload("res://solar/world/surface_dressing.gd").populate(bodies[i],i,expedition_seed+3301+i*17)
	if i in [3,6]:
		preload("res://solar/world/flora.gd").populate(bodies[i],expedition_seed+2107+i,i==6)
	elif layout_version >= 2 and i == 8:
		preload("res://solar/world/flora.gd").populate(bodies[i],expedition_seed+2107+i,true,true)
	bodies[i]._refresh_formations()


# As the gravity well weakens, dust and cloud cover gradually disperse.
# Discard the last wisps before breakup to keep exposed cores visible.
func _refresh_air(i: int) -> void:
	var atmosphere := decorations[i].get_node_or_null("Atmosphere") as MeshInstance3D
	if atmosphere == null:
		return
	var density := 1.0 - smoothstep(.12,.96,progress(i))
	atmosphere.visible = density > .01
	atmosphere.material_override.set_shader_parameter("air_density",density)


func _ring_mesh(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 160
	for j in segments+1:
		var angle := TAU*float(j)/segments
		var dir := Vector3(cos(angle),0,sin(angle))
		for band in 2:
			st.set_uv(Vector2(float(j)/segments,float(band)))
			st.set_normal(Vector3.UP)
			st.add_vertex(dir*r*(1.44 if band == 0 else 2.30))
		if j < segments:
			for k in [0,1,2,1,3,2]:
				st.add_index(j*2+k)
	return st.commit()


func _rock_material(tint: Color, rare: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.32 if rare else 0.83
	mat.metallic = 0.23 if rare else 0.03
	if rare:
		mat.emission_enabled = true
		mat.emission = tint.darkened(0.53)
		mat.emission_energy_multiplier = 0.28
	return mat


func _outcrop_material(stone: Color, mineral: Color, crystal: bool) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://solar/world/outcrop.gdshader")
	surface.set_shader_parameter("stone",stone)
	surface.set_shader_parameter("mineral",mineral)
	surface.set_shader_parameter("crystal",crystal)
	surface.set_shader_parameter("grain_tex",Body.STONE_TEXTURE)
	return surface


func _spire(seed_value: int, scale_top: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var foot := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var crown := Vector3(rng.randf_range(-0.25,0.25),1.2,rng.randf_range(-0.2,0.2))
	var sides := 6
	for j in sides:
		var a := TAU*float(j)/sides
		var dir := Vector3(cos(a),0,sin(a))*rng.randf_range(0.75,1.12)
		foot.append(dir+Vector3.DOWN*0.13)
		shoulder.append(dir*scale_top + Vector3.UP*rng.randf_range(0.66,0.95))
	for j in sides:
		var k := (j+1)%sides
		for pt in [foot[j],foot[k],shoulder[k],foot[j],shoulder[k],shoulder[j], shoulder[j],shoulder[k],crown]:
			st.add_vertex(pt)
	st.generate_normals()
	return st.commit()


func _stratified_stone(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var outline := PackedVector3Array()
	for i in 8:
		var a := TAU*i/8.0+rng.randf_range(-.09,.09)
		outline.append(Vector3(cos(a),0,sin(a)*.71)*rng.randf_range(.77,1.13))
	var rings := PackedVector2Array([Vector2(.76,-.2),Vector2(1.03,.17),Vector2(.91,.39),Vector2(.97,.46),Vector2(.66,.71)])
	for i in outline.size():
		var j := (i+1)%outline.size()
		for band in range(rings.size()-1):
			var lower := rings[band]
			var upper := rings[band+1]
			var a := outline[i]*lower.x + Vector3.UP*(lower.y+outline[i].x*.08)
			var b := outline[j]*lower.x + Vector3.UP*(lower.y+outline[j].x*.08)
			var c := outline[j]*upper.x + Vector3.UP*(upper.y+outline[j].x*.08)
			var d := outline[i]*upper.x + Vector3.UP*(upper.y+outline[i].x*.08)
			st.set_color(Color("#b6afa3") if band==2 else Color("#eee4d1"))
			for pt in [a,b,c,a,c,d]: st.add_vertex(pt)
		st.set_color(Color.WHITE)
		var top := rings[rings.size()-1]
		for v in [outline[i],outline[j],Vector3.ZERO]:
			st.add_vertex(v*top.x + Vector3.UP*(top.y+v.x*.08))
	st.generate_normals()
	return st.commit()

func _outcrops(i: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7573 + i + expedition_seed
	var terrain := bodies[i]
	var base := _stratified_stone(741+i)
	var crystal := _spire(451+i,0.91)
	var materials := []
	for j in Body.ORE_COLORS.size():
		var tint: Color = STONE_TINTS[i] if j == 0 else Body.ORE_COLORS[j]
		materials.append(_outcrop_material(STONE_TINTS[i],tint,j >= 3 and j%2 == 1))
	for j in 110:
		var dir := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		var at := terrain.surface(dir)
		var foot := at - dir * 0.62
		var mineral := Body.MATERIALS.find(terrain.mineral_at(foot))
		# Natural exits with rich ore grow several facets from the same seam.
		var east := dir.cross(Vector3.RIGHT if absf(dir.y)>0.90 else Vector3.UP).normalized()
		var crystal_seam := mineral >= 3 and mineral%2 == 1
		var count := rng.randi_range(2,4) if crystal_seam else rng.randi_range(1,3)
		for k in count:
			var lump := MeshInstance3D.new()
			lump.mesh = crystal if crystal_seam else base
			lump.material_override = materials[maxi(0,mineral)]
			var width := rng.randf_range(0.12,0.29) if crystal_seam else rng.randf_range(0.22,0.69)
			var height := width*rng.randf_range(2.0,3.7) if crystal_seam else width*rng.randf_range(0.42,0.95)
			var radial := (at+east*rng.randf_range(-.45,.45)+east.cross(dir)*rng.randf_range(-.45,.45)).normalized()
			var pose := terrain.surface_frame(radial,.05,rng.randf()*TAU)
			lump.transform = pose
			lump.scale = Vector3(width,height,width*rng.randf_range(0.7,1.0))
			lump.set_meta("root",pose.origin-pose.basis.y*.09)
			lump.visibility_range_end = 64.0
			terrain.add_child(lump)
			terrain.formations.append(lump)


func _cave_crystals(i: int) -> void:
	var terrain := bodies[i]
	var rng := RandomNumberGenerator.new()
	rng.seed = expedition_seed+587*i
	var mineral: Color = Body.ORE_COLORS[Body.LINING[i]]
	var skin := _outcrop_material(STONE_TINTS[i],mineral,true)
	var mesh := _spire(187+i,.64)
	var lit := false
	# Walk out of the actual air pocket and root facets just inside its wall.
	for sample in 36:
		var ray := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		var inset := terrain.geodes[0]
		var runs := 0
		while runs < 13 and terrain._sample(inset) < Body.ISO+15:
			inset += ray*.30
			runs += 1
		if runs == 13 or runs < 4:
			continue
		var inward := -ray
		var east := inward.cross(Vector3.BACK if absf(inward.z)<.85 else Vector3.UP).normalized()
		var facet := MeshInstance3D.new()
		facet.mesh = mesh
		facet.material_override = skin
		var width := rng.randf_range(.16,.32)
		facet.transform = Transform3D(Basis(east,inward,east.cross(inward)),inset).scaled_local(
			Vector3(width,rng.randf_range(.48,.98),width))
		facet.set_meta("root",inset)
		facet.visibility_range_end = 56.0
		terrain.add_child(facet)
		terrain.formations.append(facet)
		if not lit and absf(ray.dot(terrain.cave_axis)) < .70:
			var bounce := OmniLight3D.new()
			bounce.light_color = mineral
			bounce.light_energy = 1.7
			bounce.omni_range = 4.8
			facet.add_child(bounce)
			bounce.global_position = terrain.to_global(inset+inward*.98)
			lit = true


func _fragments(i: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var r := radius_of(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19218+i
	var geology := _rock_material(STONE_TINTS[i],false)
	var mesh := _spire(900+i,0.72)
	for j in 47:
		var shard := MeshInstance3D.new()
		shard.mesh = mesh
		shard.material_override = geology
		var size_factor := rng.randf_range(0.6,3.2)
		shard.scale = Vector3(size_factor,size_factor*rng.randf_range(0.65,1.8),size_factor*rng.randf_range(0.65,1.65))
		shard.rotation = Vector3(rng.randf()*TAU,rng.randf()*TAU,rng.randf()*TAU)
		var direction := Vector3(rng.randfn(),rng.randfn()*0.55,rng.randfn()).normalized()
		shard.set_meta("origin",direction*r*rng.randf_range(0.20,0.89))
		shard.set_meta("drift",direction*r*rng.randf_range(0.25,0.82))
		shard.set_meta("axis",Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized())
		shard.set_meta("rate",rng.randf_range(0.06,0.31))
		debris[i].add_child(shard)


func _drift(i: int, delta: float) -> void:
	var field := debris[i]
	var age := float(field.get_meta("age",0.0))+delta
	field.set_meta("age",age)
	var separation := 1.0-exp(-minf(age,12.0)*1.5)
	field.rotate_y(delta*0.035)
	for shard: Node3D in field.get_children():
		shard.position = Vector3(shard.get_meta("origin")) + Vector3(shard.get_meta("drift"))*separation
		shard.rotate(shard.get_meta("axis"),float(shard.get_meta("rate"))*delta)


func _process(delta: float) -> void:
	for i in debris.size():
		if fractures[i]:
			_drift(i,delta)
