extends SubViewport
## An isolated survey camera. Terrain geometry is shared with the playable map.
## Its material uses host strata; gameplay lights, props and ore flecks stay out of this view.

var camera := Camera3D.new()
var terrain: Dictionary = {}
var cutaway := false
var orbit_yaw := 0.38
var orbit_pitch := 0.28
var zoom := 1.0
var active := false
var _world: VoxelWorld
var _center := Vector3.ZERO
var _radius := 1.0
var _stone := ShaderMaterial.new()
var _plane := MeshInstance3D.new()
var _plane_material := ShaderMaterial.new()
var _marker := MeshInstance3D.new()
var _slice := -1
var _slice_texture: Texture2D
var _dirty := true


func setup(world: VoxelWorld) -> void:
	_world = world
	size = Vector2i(160, 124)
	world_3d = World3D.new()
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#142329")
	world_3d.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	add_child(camera)
	camera.current = true
	_center = world.world_size() * 0.5 if world.legacy_quarry else world.planet_center()
	_radius = world.world_size().length() * 0.48 if world.legacy_quarry else WorldConfig.PLANET_RADIUS * 1.18
	camera.far = _radius * 9.0
	_prepare_materials()
	var quad := QuadMesh.new()
	quad.size = Vector2(world.size.x, world.size.y) * world.voxel_size
	_plane.mesh = quad
	_plane.material_override = _plane_material
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plane.visible = false
	add_child(_plane)
	_make_marker()
	world.survey_chunk_changed.connect(_replace_chunk)
	for key: Vector3i in world._chunks:
		var source: MeshInstance3D = world._chunks[key]["mesh"]
		_replace_chunk(key, source.mesh)
	_position_camera()


func _prepare_materials() -> void:
	_stone.shader = Shader.new()
	_stone.shader.code = """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 center;
uniform bool round_world = true;
uniform bool cut = false;
uniform float cut_z;
uniform vec4 grass : source_color;
uniform vec4 soil : source_color;
uniform vec4 stone : source_color;
uniform vec4 basalt : source_color;
uniform vec4 magma : source_color;
uniform vec4 protected_rock : source_color;
varying vec3 point;
varying vec3 label_color;
varying vec3 face_normal;
void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face_normal = MODEL_NORMAL_MATRIX * NORMAL;
	int id = int(round(UV.x));
	label_color = stone.rgb;
	if (id == 1 || id == 3 || id == 4) { label_color = grass.rgb; }
	else if (id == 2) {
		// Rounded turf interleaves shallow soil and grass samples at the shared edge.
		vec3 up = round_world ? normalize(point - center) : vec3(0.0, 1.0, 0.0);
		label_color = mix(soil.rgb, grass.rgb, 0.68 * smoothstep(0.3, 0.88, dot(normalize(face_normal), up)));
	}
	else if (id == 6) { label_color = basalt.rgb; }
	else if (id == 14) { label_color = magma.rgb; }
	else if (id == 12 || id == 13) { label_color = protected_rock.rgb; }
}
float grid_line(float coord) {
	float dist = abs(fract(coord + 0.5) - 0.5);
	float aa = max(fwidth(coord), 0.0001);
	return 1.0 - smoothstep(0.0, aa * 1.05, dist);
}
void fragment() {
	if (cut && point.z > cut_z) { discard; }
	vec3 n = normalize(face_normal);
	float light = 0.48 + 0.48 * max(dot(n, normalize(vec3(-0.65, 0.85, 0.65))), 0.0);
	vec3 shaded = label_color * light;
	if (round_world && length(point - center) > 0.01) {
		vec3 dir = normalize(point - center);
		float latitude = asin(clamp(dir.y, -1.0, 1.0));
		float longitude = atan(dir.z, dir.x);
		float parallels = grid_line(latitude * 6.0 / PI);
		float meridians = grid_line(longitude * 6.0 / PI) * smoothstep(0.0, 0.25, 1.0 - abs(dir.y));
		shaded = mix(shaded, vec3(0.78, 0.85, 0.70), 0.16 * max(parallels, meridians));
	}
	ALBEDO = shaded;
}
"""
	_stone.set_shader_parameter("center", _center)
	_stone.set_shader_parameter("round_world", not _world.legacy_quarry)
	_stone.set_shader_parameter("grass", VoxelWorld.SURVEY_VEGETATION)
	_stone.set_shader_parameter("soil", VoxelWorld.SURVEY_SOIL)
	_stone.set_shader_parameter("stone", VoxelWorld.SURVEY_STONE)
	_stone.set_shader_parameter("basalt", VoxelWorld.SURVEY_BASALT)
	_stone.set_shader_parameter("magma", VoxelWorld.SURVEY_MAGMA)
	_stone.set_shader_parameter("protected_rock", VoxelWorld.SURVEY_PROTECTED)
	_plane_material.shader = Shader.new()
	_plane_material.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D section : source_color, filter_nearest, repeat_disable;
uniform vec4 air : source_color;
void fragment() {
	vec3 material_color = texture(section, UV).rgb;
	if (distance(material_color, air.rgb) < 0.008) { discard; }
	ALBEDO = material_color;
}
"""
	_plane_material.set_shader_parameter("air", VoxelWorld.SURVEY_AIR)


func _make_marker() -> void:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var dist := Vector2(x - 15.5, y - 15.5).length()
			var color := Color.TRANSPARENT
			if dist <= 12.5:
				color = Color("#12252a")
			if (dist >= 7.4 and dist <= 10.8) or dist < 3.6:
				color = Color("#fff0be")
			image.set_pixel(x, y, color)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = ImageTexture.create_from_image(image)
	mat.render_priority = 1
	var sprite := QuadMesh.new()
	sprite.material = mat
	_marker.mesh = sprite
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)


func _replace_chunk(key: Vector3i, mesh: Mesh) -> void:
	var mirror: MeshInstance3D = terrain.get(key)
	if mesh == null:
		if mirror != null:
			mirror.queue_free()
			terrain.erase(key)
	elif mirror == null:
		mirror = MeshInstance3D.new()
		mirror.material_override = _stone
		mirror.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mirror.mesh = mesh
		add_child(mirror)
		terrain[key] = mirror
	else:
		mirror.mesh = mesh
	_dirty = true


func set_cut(section_enabled: bool, index: int, texture: Texture2D) -> void:
	if cutaway == section_enabled and index == _slice and texture == _slice_texture:
		return
	cutaway = section_enabled
	_slice = index
	_slice_texture = texture
	var plane_z := index * _world.voxel_size
	_stone.set_shader_parameter("cut", section_enabled)
	_stone.set_shader_parameter("cut_z", plane_z)
	_plane.visible = section_enabled and texture != null
	_plane.position = Vector3((_world.size.x - 1) * _world.voxel_size * 0.5,
			(_world.size.y - 1) * _world.voxel_size * 0.5, plane_z + 0.005)
	_plane_material.set_shader_parameter("section", texture)
	_dirty = true


func set_marker(world_position: Vector3) -> void:
	if _marker.position.distance_squared_to(world_position) > 0.012:
		_marker.position = world_position
		_dirty = true


func set_resolution(target: Vector2i) -> void:
	target = target.max(Vector2i(16, 16))
	if size != target:
		size = target
		_position_camera()


func orbit(delta: Vector2) -> void:
	orbit_yaw -= delta.x * 0.009
	orbit_pitch = clampf(orbit_pitch + delta.y * 0.009, -1.52, 1.52)
	_position_camera()


func change_zoom(factor: float) -> void:
	zoom = clampf(zoom * factor, 0.65, 3.2)
	_position_camera()


func face_position(pos: Vector3) -> void:
	var direction := (pos - _center).normalized()
	if direction.length_squared() < 0.01:
		return
	orbit_yaw = atan2(direction.x, direction.z)
	orbit_pitch = clampf(asin(clampf(direction.y, -1.0, 1.0)) - 0.16, -1.48, 1.48)
	_position_camera()


func keep_near_side(pos: Vector3) -> void:
	# Keep the compact view steady until the miner approaches the far hemisphere.
	# Near the core a tiny movement can flip this direction, so hold the last view.
	var radial := pos - _center
	if not _world.legacy_quarry and radial.length() > _radius * 0.15:
		var toward_camera := (camera.position - _center).normalized()
		if toward_camera.dot(radial.normalized()) < 0.12:
			face_position(pos)


func cut_angle() -> void:
	orbit_yaw = 0.79
	orbit_pitch = 0.28
	_position_camera()


func _position_camera() -> void:
	var direction := Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch))
	camera.position = _center + direction * (_radius * 3.5)
	camera.look_at(_center, Vector3.UP)
	camera.size = 2.18 * _radius * maxf(1.0, float(size.y) / size.x) / zoom
	var pin_size := camera.size * 17.0 / maxf(size.y, 16.0)
	_marker.scale = Vector3.ONE * pin_size
	_dirty = true


func request_redraw(force := false) -> void:
	if active and (_dirty or force):
		render_target_update_mode = SubViewport.UPDATE_ONCE
		_dirty = false
