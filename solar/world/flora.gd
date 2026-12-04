extends RefCounted
## Shared opaque meshes keep a grove inexpensive. Each plant's existing rock anchor
## determines whether the whole plant is still standing after a cut or a reload.

static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		tool.set_normal(n)
		tool.set_color(color)
		tool.add_vertex(p)

static func _branch(tool: SurfaceTool, start: Vector3, end: Vector3, width: float, tip: float) -> void:
	var axis := start.direction_to(end)
	var east := axis.cross(Vector3.BACK if absf(axis.z)<.9 else Vector3.RIGHT).normalized()
	var south := east.cross(axis)
	for i in 6:
		var a := east*cos(TAU*i/6.0) + south*sin(TAU*i/6.0)
		var b := east*cos(TAU*(i+1)/6.0) + south*sin(TAU*(i+1)/6.0)
		var bark := Color("#54483c").lerp(Color("#907858"),float(i%3)*.25)
		_triangle(tool,start+a*width,start+b*width,end+b*tip,bark)
		_triangle(tool,start+a*width,end+b*tip,end+a*tip,bark)

static func _crown(tool: SurfaceTool, center: Vector3, extent: Vector3, tint: Color, rng: RandomNumberGenerator) -> void:
	var rim := PackedVector3Array()
	var top := PackedVector3Array()
	var sides := 13
	for i in sides:
		var angle := TAU*i/sides
		var offset := Vector3(cos(angle)*extent.x,0,sin(angle)*extent.z)*rng.randf_range(.78,1.15)
		rim.append(center+offset+Vector3.UP*rng.randf_range(-.09,.09))
		top.append(center+offset*.68+Vector3.UP*extent.y*rng.randf_range(.55,.87))
	var dome := center+Vector3(.09,extent.y,-.10)
	for i in sides:
		var j := (i+1)%sides
		var leaf := tint.lerp(Color("#c6c984"),rng.randf_range(.03,.25))
		_triangle(tool,rim[i],rim[j],top[j],leaf.darkened(.10))
		_triangle(tool,rim[i],top[j],top[i],leaf)
		_triangle(tool,top[i],top[j],dome,leaf.lightened(.08))
		_triangle(tool,rim[j],rim[i],center-Vector3.UP*extent.y*.55,tint.darkened(.24))
		# Small outer sprays break the broad canopy outline and catch the rim light.
		for spray in 3:
			var root := top[i].lerp(rim[j],rng.randf_range(.15,.91))
			var dir := Vector3(root.x-center.x,0,root.z-center.z).normalized()
			var length := rng.randf_range(.12,.29)
			var side := dir.cross(Vector3.UP)*length*.36
			var mid := root+dir*length*.54+Vector3.UP*.035
			var tip := root+dir*length+Vector3.DOWN*rng.randf_range(.02,.12)
			_triangle(tool,root,mid+side,tip,leaf)
			_triangle(tool,root,tip,mid-side,leaf.lightened(.09))

static func mesh(canopy: bool, seed_value: int, forest := true) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if canopy:
		var bend := Vector3(.18,.95,.08)
		var fork := Vector3(-.09,1.65,.13)
		_branch(tool, Vector3(0,-.20,0),bend,.19,.13)
		_branch(tool,bend,fork,.13,.09)
		var leaf := Color("#527961") if forest else Color("#637a53")
		for i in 5:
			var angle := i*2.39996+rng.randf_range(-.2,.2)
			var arm := Vector3(cos(angle),0,sin(angle))
			var start := bend.lerp(fork,.17*i)
			var elbow := start + arm*rng.randf_range(.32,.57) + Vector3.UP*.35
			var twig := elbow + arm*rng.randf_range(.29,.57) + Vector3.UP*rng.randf_range(.16,.42)
			_branch(tool,start,elbow,.088,.062)
			_branch(tool,elbow,twig,.062,.025)
			_crown(tool,twig,Vector3(.74,.34,.65)*rng.randf_range(.82,1.22),leaf,rng)
		_crown(tool,fork+Vector3(-.12,1.02,.15),Vector3(.85,.44,.8),leaf.lightened(.15),rng)
	# Blade fans have a fold down the midrib and a windward bend at their tips.
	for tuft in 7:
		var anchor := Vector3(rng.randf_range(-.65,.65),-.08,rng.randf_range(-.65,.65))
		for blade in 5:
			var angle := rng.randf()*TAU
			var dir := Vector3(cos(angle),0,sin(angle))
			var height := rng.randf_range(.20,.55)
			var root := anchor+dir*rng.randf_range(.0,.18)
			var side := dir.cross(Vector3.UP)*rng.randf_range(.022,.055)
			var middle := root+Vector3.UP*height*.60+dir*.09
			var end := root+Vector3.UP*height+dir*rng.randf_range(.12,.27)
			var leaf := Color("#60774d").lerp(Color("#bfbc72"),rng.randf()*.65)
			_triangle(tool,root-side,middle,end,leaf)
			_triangle(tool,root+side,end,middle,leaf.darkened(.22))
	var result := tool.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .89
	result.surface_set_material(0,mat)
	return result

static func populate(terrain: Node3D, seed_value: int, forest: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var grass := mesh(false,seed_value,forest)
	var trees := [mesh(true,seed_value+1,forest),mesh(true,seed_value+7,forest)]
	for i in (150 if forest else 68):
		var up := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		var at: Vector3 = terrain.surface(up)
		var anchor := at-up*.35
		if not terrain.solid_at(anchor): continue
		var east := up.cross(Vector3.RIGHT if absf(up.y)>.9 else Vector3.UP).normalized()
		var obj := MeshInstance3D.new()
		obj.mesh = trees[i%2] if i%(3 if forest else 5)==0 else grass
		obj.transform = Transform3D(Basis(east,up,east.cross(up)).rotated(up,rng.randf()*TAU),at-up*.12)
		obj.scale *= rng.randf_range(.74,1.24)
		obj.visibility_range_end = 130.0
		obj.set_meta("root",anchor)
		terrain.add_child(obj)
		terrain.formations.append(obj)
