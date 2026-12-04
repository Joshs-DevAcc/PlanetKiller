extends RefCounted
## Visual grass sampled directly from the latest accepted chunk mesh. All scene
## and rendering resources in this file are created on the main thread.

var _tuft: ArrayMesh
var _oats: ArrayMesh
var _finish: StandardMaterial3D


func update(entry: Dictionary, data: Dictionary, chunk_height: float, legacy: bool, planet_center: Vector3) -> void:
	# A deep cave never contains grass. Avoid walking its triangle array.
	var chunk: Vector3i = data["chunk"]
	if legacy:
		var lowest := WorldConfig.LEGACY_SURFACE_Y - WorldConfig.HILL_HEIGHT - WorldConfig.BUMP_HEIGHT - WorldConfig.GRASS_DEPTH
		if (chunk.y + 1) * chunk_height < lowest - WorldConfig.VOXEL_SIZE:
			return
	else:
		var mid := (Vector3(chunk) + Vector3.ONE * 0.5) * chunk_height
		if mid.distance_to(planet_center) + chunk_height < WorldConfig.PLANET_RADIUS - 3.0:
			return
	var tufts: Array[Transform3D] = []
	var oats: Array[Transform3D] = []
	var indices: PackedInt32Array = data["indices"]
	if not indices.is_empty():
		var verts: PackedVector3Array = data["verts"]
		var ids: PackedVector2Array = data["material_ids"]
		for i in range(0, indices.size(), 3):
			var ia := indices[i]
			var ib := indices[i + 1]
			var ic := indices[i + 2]
			if ids[ia].x != Blocks.GRASS or ids[ib].x != Blocks.GRASS or ids[ic].x != Blocks.GRASS:
				continue
			var a := verts[ia]
			var b := verts[ib]
			var c := verts[ic]
			# Godot uses clockwise front faces. This rejects underside and cliff faces.
			var up := (c - a).cross(b - a).normalized()
			var center := (a + b + c) / 3.0
			var outward := Vector3.UP if legacy else (center - planet_center).normalized()
			if up.dot(outward) < 0.83:
				continue
			var key := hash(Vector3i((center * 16.0).round()))
			var chance := float(key & 255) / 255.0
			var drift := sin(center.x * 0.44 + center.z * 0.22 + sin(center.z * 0.67))
			if chance > 0.22 + 0.13 * drift:
				continue
			var u := 0.21 + float((key >> 8) & 15) * 0.013
			var v := 0.20 + float((key >> 12) & 15) * 0.013
			var point := a + u * (b - a) + v * (c - a)
			var heading := 0.85 + drift * 0.45 + float((key >> 16) & 31) * 0.036
			var sideways := Vector3(cos(heading), 0, sin(heading))
			if absf(sideways.dot(up)) > 0.95:
				sideways = Vector3.UP
			var forward := sideways.cross(up).normalized()
			var size_factor := 0.73 + float((key >> 21) & 31) * 0.019
			var basis := Basis(up.cross(forward), up, forward).scaled(Vector3.ONE * size_factor)
			var pose := Transform3D(basis, point - up * 0.023)
			if ((key >> 26) & 7) == 0:
				oats.append(pose)
			else:
				tufts.append(pose)
	_set_batch(entry, "tufts", tufts)
	_set_batch(entry, "oats", oats)


func _set_batch(entry: Dictionary, kind: String, poses: Array[Transform3D]) -> void:
	var batch: MultiMeshInstance3D = entry.get(kind)
	if poses.is_empty():
		if batch != null:
			batch.multimesh = null
		return
	if _tuft == null:
		_finish = StandardMaterial3D.new()
		_finish.cull_mode = BaseMaterial3D.CULL_DISABLED
		_finish.vertex_color_use_as_albedo = true
		_finish.vertex_color_is_srgb = true
		_finish.roughness = 0.94
		_tuft = _make_tuft(false)
		_oats = _make_tuft(true)
	if batch == null:
		batch = MultiMeshInstance3D.new()
		batch.name = "GrassTufts" if kind == "tufts" else "OatHeads"
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var chunk_mesh: MeshInstance3D = entry["mesh"]
		chunk_mesh.add_child(batch)
		entry[kind] = batch
	var plants := MultiMesh.new()
	plants.transform_format = MultiMesh.TRANSFORM_3D
	plants.mesh = _tuft if kind == "tufts" else _oats
	plants.instance_count = poses.size()
	for i in poses.size():
		plants.set_instance_transform(i, poses[i])
	batch.multimesh = plants


func _make_tuft(with_oats: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_finish)
	var dark := Color("49513c")
	var green := Color("88905c")
	var straw := Color("b7a66c")
	for i in 7:
		var angle := i * 2.40
		var lean := Vector3(cos(angle), 0.0, sin(angle))
		var width := Vector3(-lean.z, 0, lean.x) * (0.015 + 0.002 * (i % 4))
		var height := 0.18 + 0.043 * ((i * 3) % 5)
		var origin := lean * (0.014 + 0.008 * (i % 3))
		var middle := origin + lean * 0.044 + Vector3(0.036, height * 0.62, 0)
		var tip := middle + lean * 0.069 + Vector3(0.067, height * 0.38, 0)
		var mid_color := green.lerp(straw, float(i % 3) * 0.15)
		surface.set_normal((lean * 0.46 + Vector3.UP).normalized())
		_vertex(surface, origin - width, dark)
		_vertex(surface, middle - width * 0.72, mid_color)
		_vertex(surface, origin + width, dark)
		_vertex(surface, origin + width, dark)
		_vertex(surface, middle - width * 0.72, mid_color)
		_vertex(surface, middle + width * 0.72, mid_color)
		_vertex(surface, middle - width * 0.72, mid_color)
		_vertex(surface, tip, mid_color.lerp(straw, 0.64))
		_vertex(surface, middle + width * 0.72, mid_color)
	if with_oats:
		var neck := Vector3(0.10, 0.41, 0.02)
		surface.set_normal(Vector3.UP)
		_vertex(surface, Vector3(-0.01, 0, 0), dark)
		_vertex(surface, neck, straw)
		_vertex(surface, Vector3(0.012, 0, 0), green)
		for i in 4:
			var bud := neck + Vector3(i * 0.017, i * 0.012, 0)
			var side := 1.0 if i % 2 == 0 else -1.0
			_vertex(surface, bud, straw)
			_vertex(surface, bud + Vector3(0.030, 0.022, side * 0.018), Color("d4bd84"))
			_vertex(surface, bud + Vector3(0.059, 0.009, side * 0.036), straw)
	return surface.commit()


func _vertex(surface: SurfaceTool, point: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(point)
