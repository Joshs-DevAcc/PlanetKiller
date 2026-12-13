extends SceneTree
## Living Worlds art gallery. Renders model sheets, plant beds, ruins and
## degradation strips without starting the game.
##   godot --path . --fixed-fps 60 --resolution 1280x720 -s res://tests/living_art_gallery.gd -- <dir> <shot> ...
## Shots: species:W:S  flora:W  relic:W  vista:W  decay:W  lod:W:S  all:W
## (W world id 0-8, S species 0-1). "all:W" renders every shot for that world.

const LivingArt := preload("res://solar/living/art/collection.gd")

const GROUND := [Color("#b8714a"), Color("#d8e8ee"), Color("#3a3236"), Color("#6a8a5a"), Color("#d8b47a"),
	Color("#7a7c80"), Color("#4a5a3a"), Color("#2a2228"), Color("#8a88b8")]

var output := ""
var stage: Node3D
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	DirAccess.make_dir_recursive_absolute(output)
	var shots: Array = []
	for a in args.slice(1):
		if a.begins_with("all:"):
			var w := a.split(":")[1]
			shots.append_array(["vista:" + w, "hero:%s:0" % w, "hero:%s:1" % w, "species:%s:0" % w, "species:%s:1" % w, "flora:" + w, "relic:" + w, "decay:" + w])
		else:
			shots.append(a)
	for shot in shots:
		await _shot(shot)
	quit()

func _reset(world: int) -> void:
	if stage:
		stage.free()
	stage = Node3D.new()
	root.add_child(stage)
	var mood: Dictionary = LivingArt.mood(world, 0, 0.0)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = (mood.fog_color as Color).darkened(.35)
	sky_mat.sky_horizon_color = mood.fog_color
	sky_mat.ground_horizon_color = mood.fog_color
	sky_mat.ground_bottom_color = GROUND[world].darkened(.5)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = .8
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = mood.fog_color
	env.fog_density = float(mood.fog_density) * .6
	env.fog_sky_affect = .2
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = mood.sun_color
	sun.light_energy = float(mood.sun_energy) * 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(-35), 0)
	stage.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	plane.subdivide_width = 1
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = GROUND[world]
	gm.roughness = 1.0
	ground.material_override = gm
	stage.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 50
	stage.add_child(cam)
	cam.make_current()

func _look(from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)

func _shot(shot: String) -> void:
	var p := shot.split(":")
	var kind := p[0]
	var w := int(p[1]) if p.size() > 1 else 0
	var s := int(p[2]) if p.size() > 2 else 0
	_reset(w)
	match kind:
		"species": await _species(w, s)
		"flora": await _flora(w)
		"relic": await _relic(w)
		"vista": await _vista(w)
		"decay": await _decay(w)
		"lod": await _lod(w, s)
		"hero": await _hero(w, s)
		"terrain": await _terrain(w)
		"journal": await _journal(w, s)
	await _snap(shot.replace(":", "-"))

## One species in five states, side by side, frozen at a readable phase.
func _species(w: int, s: int) -> void:
	var probe = LivingArt.specimen(w, s, "Ultra")
	var size: float = maxf(probe.length, probe.height * 1.4)
	var flier: bool = probe.flier
	probe.free()
	var states := ["walk", "graze", "rest", "flee", "fly"] if flier else ["walk", "graze", "rest", "flee"]
	var gap := size * 1.25
	var rigs := []
	for i in states.size():
		var r = LivingArt.specimen(w, s, "Ultra")
		stage.add_child(r)
		r.position = Vector3((i - (states.size() - 1) * 0.5) * gap, 0, 0)
		r.rotation.y = -PI * 0.5 + 0.35
		if states[i] == "fly" or (flier and states[i] == "flee"):
			r.position.y = maxf(r.cruise_height * 0.25, size * 0.35)
		r.instant = true
		rigs.append([r, states[i]])
	for f in 3:
		for pair in rigs:
			pair[0].pose(0.18 + f * 0.0, pair[1], 0.0)
		await process_frame
	_look(Vector3(0, size * 0.75, gap * (2.1 + states.size() * 0.12)), Vector3(0, size * 0.32, 0))

func _flora(w: int) -> void:
	var biomes: int = LivingArt.biome_count(w)
	for b in biomes:
		var kinds: Array = LivingArt.vegetation_kinds(w, b)
		for k in kinds.size():
			for v in 3:
				var m := MeshInstance3D.new()
				m.mesh = kinds[k].meshes[v]
				m.position = Vector3((k * 3 + v) * 1.4 - 5.6, 0, (b - (biomes - 1) * 0.5) * 3.6)
				m.rotation.y = v * 1.3
				stage.add_child(m)
				m.set_instance_shader_parameter("sway", 0.0)
	var depth := biomes * 3.6
	_look(Vector3(0, depth * 0.45 + 2.5, depth * 0.55 + 4.5), Vector3(0, 0.4, 0))

func _relic(w: int) -> void:
	for i in 2:
		var r: Node3D = LivingArt.relic(w, 11 + i * 17, "Ultra")
		r.position = Vector3((i - 0.5) * 15.0, 0, 0)
		stage.add_child(r)
	_look(Vector3(2, 9, 24), Vector3(0, 1.5, 0))

## A composed scene: ruin, plants from every biome and both animals.
func _vista(w: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r: Node3D = LivingArt.relic(w, 3, "Ultra")
	r.position = Vector3(-6, 0, -14)
	r.rotation.y = 0.5
	stage.add_child(r)
	for i in 260:
		var b := i % LivingArt.biome_count(w)
		var pos := Vector3(rng.randf_range(-26, 26), 0, rng.randf_range(-40, 6))
		var plant: Node3D = LivingArt.vegetation(w, b, i, "Ultra")
		plant.position = pos
		stage.add_child(plant)
	for s in 2:
		var info: Dictionary = LivingArt.info(w, s)
		var count: int = info.herd[0] + 1
		for i in count:
			var a = LivingArt.specimen(w, s, "High")
			stage.add_child(a)
			a.position = Vector3(rng.randf_range(-6, 8) + s * 4, 0, rng.randf_range(-12, -3))
			a.rotation.y = rng.randf() * TAU
			a.instant = true
			var st: String = ["walk", "graze", "rest"][i % 3]
			if a.flier:
				st = "fly"
				a.position.y = 2.5 + i * 0.6
			a.pose(rng.randf(), st, 0.0)
			if i % 2 == 1:
				LivingArt.tint(a, Color(0.92, 0.95, 1.0))
	var weather: Node3D = LivingArt.weather(w, 0, "High")
	stage.add_child(weather)
	weather.position = Vector3(0, 2, 0)
	_look(Vector3(2, 2.2, 7), Vector3(0, 1.0, -8))
	for f in 30:
		await process_frame

## Degradation strip: the same plants, animal and ruin fragment at 0, 0.5 and 1.
func _decay(w: int) -> void:
	for i in 3:
		var p := i * 0.5
		var x := (i - 1) * 7.0
		for k in 6:
			var plant: Node3D = LivingArt.vegetation(w, k % LivingArt.biome_count(w), 40 + k, "Ultra")
			plant.position = Vector3(x + (k % 3 - 1) * 1.6, 0, -1.5 - (k / 3) * 1.6)
			stage.add_child(plant)
			LivingArt.degrade(plant, p)
		var a = LivingArt.specimen(w, 0, "Ultra")
		a.position = Vector3(x, 0, 1.2)
		a.rotation.y = -PI * 0.5
		stage.add_child(a)
		LivingArt.degrade(a, p)
	_look(Vector3(0, 4.5, 15), Vector3(0, 0.6, -0.5))

## Terrain detail layers: a rock mound per biome (rows) at degradation 0, 0.5, 1 (columns).
func _terrain(w: int) -> void:
	var shader := load("res://solar/living/art/preview/terrain_detail_preview.gdshader")
	var biomes: int = LivingArt.biome_count(w)
	for b in biomes:
		for i in 3:
			var m := MeshInstance3D.new()
			var mound := SphereMesh.new()
			mound.radius = 2.2
			mound.height = 2.6
			mound.radial_segments = 48
			mound.rings = 24
			m.mesh = mound
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("base", GROUND[w])
			mat.set_shader_parameter("world_id", w)
			mat.set_shader_parameter("biome", b)
			mat.set_shader_parameter("progress", i * 0.5)
			m.material_override = mat
			m.position = Vector3((i - 1) * 5.0, 0.2, -b * 5.0)
			stage.add_child(m)
	_look(Vector3(0, 6 + biomes * 1.5, 9), Vector3(0, 0, -biomes * 2.0 + 1.5))

## Raw plate for a journal illustration: side profile, flat white ground, soft
## light, orthographic. tools/journal_plates.py turns it into the ink plate.
func _journal(w: int, s: int) -> void:
	for n in stage.get_children():
		if n is MeshInstance3D:
			n.visible = false
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.WHITE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	env.fog_enabled = false
	env.glow_enabled = false
	env.ssao_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	sun.light_color = Color.WHITE
	sun.light_energy = 1.1
	sun.shadow_enabled = false
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-20), 0)
	var a = LivingArt.specimen(w, s, "Ultra")
	stage.add_child(a)
	a.rotation.y = -PI * 0.5 + 0.12
	a.instant = true
	var st := "fly" if a.flier else "walk"
	a.pose(0.3 if not a.flier else 0.05, st, a.walk_speed)
	await process_frame
	var box := AABB()
	var first := true
	for m in a.meshes():
		if not m.visible or m.get_meta("coarse", false):
			continue
		var aabb: AABB = m.global_transform * m.get_aabb()
		box = aabb if first else box.merge(aabb)
		first = false
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(box.size.x * 0.62, box.size.y * 1.15) + 0.05
	var centre := box.get_center()
	cam.position = centre + Vector3(0, box.size.y * 0.15, 40)
	cam.look_at(centre, Vector3.UP)
	var meta := {"world": w, "species": s, "metres_per_pixel": cam.size / 720.0}
	var f := FileAccess.open(output.path_join("journal-%d-%d.json" % [w, s]), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))

## One animal close up at three-quarter view, mid-stride.
func _hero(w: int, s: int) -> void:
	var a = LivingArt.specimen(w, s, "Ultra")
	stage.add_child(a)
	a.rotation.y = -2.1
	a.instant = true
	var st := "fly" if a.flier else "walk"
	if a.flier:
		a.position.y = a.height * 0.6
	a.pose(0.3, st, a.walk_speed)
	var size: float = maxf(a.length, a.height)
	_look(Vector3(size * 0.9, a.height * 0.9 + a.position.y * 0.5, size * 1.5), Vector3(0, a.height * 0.5 + a.position.y, 0))

## The same animal near, at the detail swap and in the distance.
func _lod(w: int, s: int) -> void:
	for i in 4:
		var a = LivingArt.specimen(w, s, ["Low", "Medium", "High", "Ultra"][i])
		a.position = Vector3((i - 1.5) * 2.6, 0, 0)
		a.rotation.y = -PI * 0.5
		stage.add_child(a)
	var d := MeshInstance3D.new()
	d.mesh = LivingArt.distant_mesh(w, s)
	d.position = Vector3(0, 0, 3)
	d.rotation.y = -PI * 0.5
	stage.add_child(d)
	_look(Vector3(0, 2.2, 10), Vector3(0, 0.6, 1))

func _snap(name: String) -> void:
	for i in 4:
		await process_frame
	var img := root.get_texture().get_image()
	var path := output.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path)
