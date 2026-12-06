extends Node3D
## The last seconds of a world. Purely visual: the frontier has already called
## `system.fracture(id)` before this plays, so skipping or freeing the effect at
## any moment leaves the saved state untouched. While it plays, the fractured
## world's own terrain is shown again so the seams split the planet the pilot dug.
##
## Timeline at the default 7 s: seams spread (0–2 s), the core flares (2–3 s),
## the planet bursts into molten chunks and dust (3 s) and they drift out
## (3–7 s) into the debris field the system keeps afterwards.

signal finished

const System = preload("res://solar/world/system.gd")

const SEAM := Color(1.0, 0.52, 0.16)
const CORE := Color(1.0, 0.82, 0.52)
const BASALT := Color("#4d4744")
const CRACK_AT := 2.0 / 7.0
const BURST_AT := 3.0 / 7.0

var system
var body_id := -1
var camera: Camera3D
var duration := 7.0
var age := 0.0
var radius := 20.0
var burst := false
var done := false
var playing := false
var _start_view := Transform3D()
var _view_dir := Vector3.BACK
var _distance := 3.4
var _rng := RandomNumberGenerator.new()
var _seam_material: ShaderMaterial
var _seams: MeshInstance3D
var _core: MeshInstance3D
var _core_material: ShaderMaterial
var _flash: OmniLight3D
var _ring: MeshInstance3D
var _ring_material: ShaderMaterial
var _chunk_material: StandardMaterial3D
var _chunks: Array[MeshInstance3D] = []
var _dust: CPUParticles3D
var _sparks: CPUParticles3D

const SEAM_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0, 0.52, 0.16, 1.0);
uniform float grow = 0.0;
uniform float glow = 1.0;
void fragment() {
	if (UV.x > grow) { discard; }
	float core = 1.0 - abs(UV.y * 2.0 - 1.0);
	float tip = clamp((grow - UV.x) * 14.0, 0.0, 1.0);
	ALBEDO = tint.rgb * glow * (0.35 + core * core * 1.6) * tip;
}
"""

const CORE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0, 0.82, 0.52, 1.0);
uniform float strength = 0.0;
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float heart = pow(facing, 2.2);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.97, 0.9), heart) * strength * (0.15 + heart * 1.4);
}
"""

const RING_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.4, 1.0);
uniform float spread = 0.0;
uniform float fade = 1.0;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float band = smoothstep(spread - 0.16, spread, d) * (1.0 - smoothstep(spread, spread + 0.03, d));
	ALBEDO = tint.rgb * band * fade * 1.3;
}
"""


func play(world, id: int, view: Camera3D, length := 7.0) -> void:
	system = world
	body_id = id
	camera = view
	duration = maxf(0.0, length)
	age = 0.0
	playing = true
	if system == null or DisplayServer.get_name() == "headless" or duration <= 0.0:
		return
	radius = float(system.radius_of(id))
	_rng.seed = int(system.expedition_seed) * 31 + id
	_follow()
	if is_instance_valid(camera):
		_start_view = camera.global_transform
		var offset: Vector3 = camera.global_position - global_position
		if offset.length() > radius * 1.2:
			_view_dir = offset.normalized()
			_distance = clampf(offset.length() / radius * 1.3, 4.2, 7.0)
	_show_world(true)
	_build_seams()
	_build_core()
	_build_chunks()
	_build_dust()
	_sound("breakup", -2.0)


## Finish at once: the debris field takes over from wherever the effect stood.
func skip() -> void:
	if playing and not done:
		var audio := get_node_or_null("/root/Sfx")
		if audio:
			audio.stop("breakup")
	_finish()


func _process(delta: float) -> void:
	if not playing or done:
		return
	if system == null or DisplayServer.get_name() == "headless" or duration <= 0.0:
		_finish()
		return
	if not _valid_world():
		_finish()
		return
	age += delta
	_follow()
	var t := age / duration
	var seconds := t * 7.0
	# Seams race across the surface and brighten as the core heats.
	if is_instance_valid(_seams):
		_seam_material.set_shader_parameter("grow", smoothstep(0.0, CRACK_AT * 0.95, t) * 1.02)
		_seam_material.set_shader_parameter("glow", lerpf(1.6, 9.0, smoothstep(CRACK_AT * 0.5, BURST_AT, t)))
	# The core swells behind the cracks, then flares white through the planet.
	var flare := smoothstep(CRACK_AT, BURST_AT, t) * (1.0 - smoothstep(BURST_AT, BURST_AT + 0.16, t))
	_core.visible = t > CRACK_AT and t < BURST_AT + 0.2
	_core.scale = Vector3.ONE * lerpf(0.3, 1.4, smoothstep(CRACK_AT, BURST_AT + 0.08, t))
	_core_material.set_shader_parameter("strength", flare * 3.2)
	_flash.light_energy = flare * 18.0 + (1.0 - smoothstep(BURST_AT, BURST_AT + 0.35, t)) * float(burst) * 10.0
	if not burst and t >= BURST_AT:
		_burst()
	if burst:
		var since := maxf(0.0, (t - BURST_AT) * duration)
		var left := 1.0 - smoothstep(0.82, 1.0, t)
		for chunk in _chunks:
			var drag: float = chunk.get_meta("drag")
			var travel: float = (1.0 - exp(-since * drag)) / drag
			chunk.position = Vector3(chunk.get_meta("start")) + Vector3(chunk.get_meta("velocity")) * travel
			chunk.rotate(Vector3(chunk.get_meta("axis")), float(chunk.get_meta("spin")) * delta)
			chunk.scale = Vector3(chunk.get_meta("size")) * maxf(0.001, left)
		_chunk_material.emission_energy_multiplier = 1.6 * exp(-since * 1.5)
		_ring.visible = since < 1.6
		_ring_material.set_shader_parameter("spread", clampf(since / 1.3, 0.0, 1.1))
		_ring_material.set_shader_parameter("fade", clampf(1.0 - since / 1.6, 0.0, 1.0))
		_ring.look_at(camera.global_position if is_instance_valid(camera) else global_position + Vector3.BACK, Vector3.UP)
	_frame_camera(seconds)
	if age >= duration:
		_finish()


func _burst() -> void:
	burst = true
	_show_world(false)
	if is_instance_valid(_seams):
		_seams.queue_free()
	_seams = null
	var field: Node3D = _debris()
	if field:
		field.set_meta("age", 0.0)
		field.show()
	for chunk in _chunks:
		chunk.show()
	_dust.emitting = true
	_sparks.emitting = true
	_sound("split", 0.0)


## Keep every part of the effect on the world as it orbits.
func _follow() -> void:
	global_position = system.global_transform * Vector3(system.center_of(body_id))


func _frame_camera(seconds: float) -> void:
	if not is_instance_valid(camera):
		return
	var pull := lerpf(_distance, _distance * 1.65, smoothstep(3.0, 7.0, seconds))
	var eye := global_position + _view_dir * radius * pull
	var aim := Transform3D(Basis.looking_at(global_position - eye, Vector3.UP), eye)
	var view := _start_view.interpolate_with(aim, smoothstep(0.0, 0.9, seconds))
	# Rumble builds with the seams, peaks at the burst and dies away.
	var shake := smoothstep(0.0, 3.0, seconds) * (1.0 - smoothstep(3.1, 6.5, seconds)) * 0.012 + (1.0 - smoothstep(3.0, 4.4, seconds)) * float(seconds >= 3.0) * 0.03
	var amount := shake * radius
	var jitter := Vector3(sin(seconds * 61.0) + sin(seconds * 37.0) * 0.6, sin(seconds * 53.0 + 1.3) + sin(seconds * 29.0) * 0.5, 0.0) * amount
	view.origin += view.basis * jitter
	camera.global_transform = view
	camera.fov = 46.0


func _finish() -> void:
	if done:
		return
	done = true
	playing = false
	_settle()
	finished.emit()
	queue_free()


func _exit_tree() -> void:
	_settle()


## Hand over to the saved state: the world stays hidden and its debris shows.
func _settle() -> void:
	if not _valid_world() or not system.is_fractured(body_id):
		return
	_show_world(false)
	var field: Node3D = _debris()
	if field:
		if not burst:
			field.set_meta("age", 0.0)
		field.show()
	burst = true


func _valid_world() -> bool:
	return system != null and is_instance_valid(system) and body_id >= 0 and body_id < system.bodies.size() and is_instance_valid(system.bodies[body_id])


func _debris() -> Node3D:
	if body_id < system.debris.size() and is_instance_valid(system.debris[body_id]):
		return system.debris[body_id]
	return null


func _show_world(on: bool) -> void:
	if not _valid_world():
		return
	system.bodies[body_id].visible = on
	if body_id < system.decorations.size() and is_instance_valid(system.decorations[body_id]):
		system.decorations[body_id].visible = on
	var field: Node3D = _debris()
	if field and on:
		field.hide()


func _sound(id: String, volume := 0.0) -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio:
		audio.play(id, volume)


func _stone() -> Color:
	return Color(System.STONE_TINTS[body_id]).darkened(0.25) if body_id < System.STONE_TINTS.size() else BASALT


# --- Construction -------------------------------------------------------------

func _build_seams() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var terrain = system.bodies[body_id]
	var width := radius * 0.016
	var step := radius * 0.075
	var strokes: Array = []
	for k in 9:
		var start := (_view_dir + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.75).normalized()
		strokes.append([start, _tangent(start), 0.0, _rng.randi_range(18, 30)])
	var index := 0
	while index < strokes.size():
		var stroke: Array = strokes[index]
		index += 1
		var dir: Vector3 = stroke[0]
		var heading: Vector3 = stroke[1]
		var travelled: float = stroke[2]
		var steps: int = stroke[3]
		var previous := _seam_point(terrain, dir)
		for s in steps:
			heading = heading.rotated(dir, _rng.randf_range(-0.5, 0.5))
			var next := (dir + heading * (step / radius)).normalized()
			heading = (heading - next * heading.dot(next)).normalized()
			var point := _seam_point(terrain, next)
			var across: Vector3 = (point - previous).cross(next).normalized() * width * lerpf(1.25, 0.45, float(s) / steps)
			var u0 := travelled / 40.0
			travelled += 1.0
			var u1 := travelled / 40.0
			for corner in [[previous - across, u0, 0.0], [previous + across, u0, 1.0], [point + across, u1, 1.0],
					[previous - across, u0, 0.0], [point + across, u1, 1.0], [point - across, u1, 0.0]]:
				st.set_uv(Vector2(corner[1], corner[2]))
				st.add_vertex(corner[0])
			previous = point
			dir = next
			if strokes.size() < 34 and _rng.randf() < 0.09:
				strokes.append([dir, heading.rotated(dir, _rng.randf_range(0.6, 1.2) * (1.0 if _rng.randf() < 0.5 else -1.0)), travelled, _rng.randi_range(6, 14)])
	_seam_material = ShaderMaterial.new()
	_seam_material.shader = Shader.new()
	_seam_material.shader.code = SEAM_SHADER
	_seam_material.set_shader_parameter("tint", SEAM)
	_seams = MeshInstance3D.new()
	_seams.mesh = st.commit()
	_seams.material_override = _seam_material
	_seams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_seams)


func _seam_point(terrain, dir: Vector3) -> Vector3:
	var ground: Vector3 = terrain.surface(dir)
	var lift := maxf(ground.length(), radius * 0.82)
	return dir * (lift + radius * 0.012)


func _tangent(dir: Vector3) -> Vector3:
	var side := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
	return side.rotated(dir, _rng.randf() * TAU)


func _build_core() -> void:
	var ball := SphereMesh.new()
	ball.radius = radius * 0.9
	ball.height = radius * 1.8
	_core_material = ShaderMaterial.new()
	_core_material.shader = Shader.new()
	_core_material.shader.code = CORE_SHADER
	_core_material.set_shader_parameter("tint", CORE)
	_core = MeshInstance3D.new()
	_core.mesh = ball
	_core.material_override = _core_material
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.hide()
	add_child(_core)
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.72, 0.42)
	_flash.omni_range = radius * 9.0
	_flash.omni_attenuation = 0.6
	_flash.light_energy = 0.0
	add_child(_flash)
	var plate := QuadMesh.new()
	plate.size = Vector2.ONE * radius * 7.0
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = Shader.new()
	_ring_material.shader.code = RING_SHADER
	_ring = MeshInstance3D.new()
	_ring.mesh = plate
	_ring.material_override = _ring_material
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.hide()
	add_child(_ring)


func _build_chunks() -> void:
	_chunk_material = StandardMaterial3D.new()
	_chunk_material.albedo_color = _stone()
	_chunk_material.roughness = 0.92
	_chunk_material.emission_enabled = true
	_chunk_material.emission = SEAM
	_chunk_material.emission_energy_multiplier = 1.6
	var shapes: Array[ArrayMesh] = []
	for v in 3:
		shapes.append(_lump(v))
	var count := _rng.randi_range(10, 16)
	for j in count:
		var chunk := MeshInstance3D.new()
		chunk.mesh = shapes[j % shapes.size()]
		chunk.material_override = _chunk_material
		var direction := Vector3(_rng.randfn(), _rng.randfn() * 0.7, _rng.randfn()).normalized()
		var size := radius * _rng.randf_range(0.09, 0.21)
		chunk.set_meta("size", Vector3(size, size * _rng.randf_range(0.6, 1.1), size * _rng.randf_range(0.7, 1.2)))
		chunk.set_meta("start", direction * radius * _rng.randf_range(0.25, 0.6))
		chunk.set_meta("velocity", direction * radius * _rng.randf_range(0.9, 1.8))
		chunk.set_meta("drag", _rng.randf_range(0.55, 0.9))
		chunk.set_meta("axis", Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized())
		chunk.set_meta("spin", _rng.randf_range(0.4, 1.6))
		chunk.rotation = Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
		chunk.position = Vector3(chunk.get_meta("start"))
		chunk.scale = Vector3(chunk.get_meta("size"))
		chunk.hide()
		add_child(chunk)
		_chunks.append(chunk)


## An irregular rock lump: a coarse sphere pushed in and out by noise.
func _lump(variant: int) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 8
	var arrays := ball.get_mesh_arrays()
	var noise := FastNoiseLite.new()
	noise.seed = _rng.randi() + variant
	noise.frequency = 0.9
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for p in points.size():
		var v := points[p]
		points[p] = v * (1.0 + noise.get_noise_3dv(v * 1.7) * 0.55)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Flat faces read as broken rock and avoid the sphere's seam normals.
	for f in range(0, order.size() - 2, 3):
		var a := points[order[f]]
		var b := points[order[f + 1]]
		var c := points[order[f + 2]]
		# Pole rows of a sphere hold zero-area triangles; their normals would be NaN.
		if (b - a).cross(c - a).length_squared() < 0.000001:
			continue
		for corner in [a, b, c]:
			st.add_vertex(corner)
	st.generate_normals()
	return st.commit()


func _build_dust() -> void:
	_dust = _particles(220, 4.2, radius * 0.45, Vector2(radius * 0.35, radius * 1.1), radius * 0.2,
			Color(0.5, 0.42, 0.36, 0.32), false)
	_sparks = _particles(140, 2.6, radius * 0.6, Vector2(radius * 1.0, radius * 2.4), radius * 0.06,
			Color(1.0, 0.62, 0.26, 1.0), true)


func _particles(amount: int, life: float, sphere: float, speed: Vector2, size: float, tint: Color, hot: bool) -> CPUParticles3D:
	var puff := CPUParticles3D.new()
	puff.amount = amount
	puff.lifetime = life
	puff.one_shot = true
	puff.explosiveness = 0.92
	puff.emitting = false
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = sphere
	puff.direction = Vector3.UP
	puff.spread = 180.0
	puff.gravity = Vector3.ZERO
	puff.initial_velocity_min = speed.x
	puff.initial_velocity_max = speed.y
	puff.damping_min = speed.x * 0.4
	puff.damping_max = speed.x * 0.7
	puff.scale_amount_min = 0.6
	puff.scale_amount_max = 1.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.78, 0.5, tint.a) if not hot else tint)
	ramp.set_color(1, Color(tint, 0.0))
	ramp.add_point(0.25, tint)
	puff.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var look := StandardMaterial3D.new()
	look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = _soft_dot()
	if hot:
		look.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		look.albedo_color = Color(2.4, 2.0, 1.6)
	quad.material = look
	puff.mesh = quad
	puff.local_coords = true
	add_child(puff)
	return puff


func _soft_dot() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	return tex
