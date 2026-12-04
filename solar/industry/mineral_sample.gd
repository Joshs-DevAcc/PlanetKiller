extends RefCounted
## Shared freight and bore specimens use the same assay hues as the terrain.
const Body = preload("res://solar/world/body.gd")
static var _samples := {}
static var _stone: StandardMaterial3D
static var _crystal: StandardMaterial3D

static func mesh_for(ore: String) -> Mesh:
	if _samples.has(ore): return _samples[ore]
	var index := Body.MATERIALS.find(ore)
	var mineral: Color = Body.ORE_COLORS[index] if index > 0 else Color("#777d78")
	var crystalline := ore in ["quartz","crystal","prism","amber","aether"]
	if not _stone:
		_stone = StandardMaterial3D.new()
		_stone.vertex_color_use_as_albedo = true
		_stone.vertex_color_is_srgb = true
		_stone.metallic = .23
		_stone.roughness = .72
		_crystal = _stone.duplicate()
		_crystal.metallic = .35
		_crystal.roughness = .28
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(_crystal if crystalline else _stone)
	if crystalline:
		_nodule(s,Vector3(-.045,-.10,.01),.102,.31,mineral,true,2)
		_nodule(s,Vector3(.084,-.10,.035),.070,.21,mineral.lightened(.13),true,5)
		_nodule(s,Vector3(-.10,-.09,-.052),.061,.16,mineral.darkened(.16),true,3)
	else:
		_nodule(s,Vector3(0,-.105,0),.158,.24,mineral,false,5)
		if ore != "stone":
			_nodule(s,Vector3(.060,.038,-.021),.092,.11,mineral.lightened(.19),false,3)
	var mesh := s.commit()
	_samples[ore] = mesh
	return mesh

static func _nodule(s: SurfaceTool, origin: Vector3, radius: float, height: float, tint: Color, crystal: bool, seed_index: int) -> void:
	var base := PackedVector3Array()
	var waist := PackedVector3Array()
	var crown := PackedVector3Array()
	var sides := 6 if crystal else 7
	for i in sides:
		var angle := TAU*(float(i)/sides + seed_index*.027)
		var normal := Vector3(cos(angle),0,sin(angle))
		var reach := radius if crystal else radius*(.81+.20*sin(i*4.81+seed_index))
		base.append(origin+normal*reach*.73)
		waist.append(origin+normal*reach+Vector3.UP*height*.37)
		crown.append(origin+normal*reach*(.78 if crystal else .69)+Vector3.UP*height*(.74+.10*sin(i*1.7+seed_index)))
	var tip := origin+Vector3(radius*.18,height,radius*.08)
	for i in sides:
		var j := (i+1)%sides
		var hue := tint.darkened(.09 + .055*(i%3))
		var outward := (waist[i]+waist[j])*.5-origin-Vector3.UP*height*.37
		_face(s,base[i],base[j],waist[i],outward,hue.darkened(.22))
		_face(s,base[j],waist[j],waist[i],outward,hue.darkened(.16))
		_face(s,waist[i],waist[j],crown[i],outward,hue)
		_face(s,crown[i],waist[j],crown[j],outward,hue.lightened(.045 if crystal else .02))
		_face(s,crown[i],crown[j],tip,Vector3.UP,tint.lightened(.12*(i%2)))
		_face(s,base[i],origin,base[j],Vector3.DOWN,hue)

static func _face(s: SurfaceTool, a: Vector3,b: Vector3,c: Vector3, outward: Vector3,tint: Color) -> void:
	var n := (b-a).cross(c-a).normalized()
	var order := [a,c,b]
	if n.dot(outward) < 0.0:
		n = -n
		order = [a,b,c]
	for p: Vector3 in order:
		s.set_normal(n)
		s.set_color(tint)
		s.add_vertex(p)
