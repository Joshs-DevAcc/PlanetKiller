extends RefCounted
## Each instanced clump shares one mesh and one terrain anchor. Mining, restoring
## density and fracturing a world therefore affect plants through the rock's own lifecycle.

static func _triangle(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		tool.set_normal(n)
		tool.set_color(color)
		tool.add_vertex(p)

static func mesh(canopy: bool, seed_value: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if canopy:
		var wood := Color("#76614a")
		for i in 6:
			var a := Vector3(cos(i*TAU/6),0,sin(i*TAU/6)) * 0.16
			var b := a.rotated(Vector3.UP,-TAU/6)
			_triangle(tool,a,b,Vector3(0.13,2.2,0),wood)
		for layer in 3:
			var center := Vector3(0.13*layer,1.15+layer*0.49,0)
			var radius := 1.10-layer*0.2
			for i in 9:
				var angle := TAU*i/9.0 + layer*0.45
				var a := center + Vector3(cos(angle)*radius,0,sin(angle)*radius*0.8)
				var b := center + Vector3(cos(angle+TAU/9)*radius,0,sin(angle+TAU/9)*radius*0.8)
				var leaf := Color("#417a56").lerp(Color("#98b954"),(layer+rng.randf())/3.0)
				_triangle(tool,a,center+Vector3(0.14,0.85,0),b,leaf)
				_triangle(tool,a,b,center-Vector3.UP*0.19,leaf.darkened(0.23))
	for i in 24:
		var root := Vector3(rng.randf_range(-0.82,0.82),-0.08,rng.randf_range(-0.82,0.82))
		var lean := Vector3(rng.randf_range(-0.2,0.2),rng.randf_range(0.21,0.53),rng.randf_range(-0.22,0.22))
		var width := Vector3.RIGHT.rotated(Vector3.UP,rng.randf()*TAU)*0.045
		_triangle(tool,root-width,root+lean,root+width,Color("#83a956"))
	var result := tool.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.91
	result.surface_set_material(0,mat)
	return result

static func populate(terrain: Node3D, seed_value: int, forest: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var grass := mesh(false,seed_value)
	var tree := mesh(true,seed_value+1)
	for i in (105 if forest else 55):
		var up := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		var at: Vector3 = terrain.surface(up)
		var anchor := at-up*0.35
		if not terrain.solid_at(anchor): continue
		var east := up.cross(Vector3.RIGHT if absf(up.y)>0.9 else Vector3.UP).normalized()
		var obj := MeshInstance3D.new()
		obj.mesh = tree if i % (3 if forest else 5) == 0 else grass
		obj.transform = Transform3D(Basis(east,up,east.cross(up)).rotated(up,rng.randf()*TAU),at-up*0.12)
		obj.scale *= rng.randf_range(0.75,1.24)
		obj.visibility_range_end = 130.0
		obj.set_meta("root",anchor)
		terrain.add_child(obj)
		terrain.formations.append(obj)
