extends RefCounted
const Geo = preload("res://solar/industry/factory_geometry.gd")
const Feed = preload("res://solar/industry/bore_feed.gd")
static var _housing: ArrayMesh
static var _head: ArrayMesh

static func install(builder, rig: StaticBody3D) -> Dictionary:
	if not _housing:
		var shell := Node3D.new()
		var dark: Material = builder._dark
		var metal: Material = builder._metal
		var ochre: Material = builder._ochre
		var enamel := StandardMaterial3D.new()
		enamel.albedo_color = Color("#ddcfad")
		enamel.metallic = .27
		enamel.roughness = .54
		for side in [-1,1]:
			for end in [-1,1]:
				var foot := Vector3(side*1.86,.08,end*.70)
				builder._box(shell,Vector3(1.43,.11,.125),Vector3(side*1.18,.18,end*.70),metal)
				Geo.plate(shell,foot,Vector3(.38,.13,.4),.075,dark)
				Geo.drum(shell,foot+Vector3.UP*.11,.082,.12,Vector3.UP,ochre)
			Geo.plate(shell,Vector3(side*.53,.12,0),Vector3(.23,.19,1.66),.045,dark)
			Geo.plate(shell,Vector3(side*.51,.91,.08),Vector3(.185,1.55,.23),.037,ochre)
			Geo.drum(shell,Vector3(side*.48,.84,-.092),.041,1.45,Vector3.UP,metal)
			for y in [.4,1.21]:
				Geo.plate(shell,Vector3(side*.51,y,.08),Vector3(.226,.11,.265),.035,dark)
			Geo.drum(shell,Vector3(side*.46,1.55,.025),.144,.19,Vector3.RIGHT,metal)
		Geo.plate(shell,Vector3(0,1.68,.04),Vector3(1.27,.23,.47),.103,enamel)
		Geo.plate(shell,Vector3(0,1.81,.04),Vector3(.71,.05,.37),.063,dark)
		# The open sampling tray lines up with the material's visible departure.
		Geo.plate(shell,Vector3(0,.48,.61),Vector3(.85,.32,.58),.08,ochre)
		Geo.plate(shell,Vector3(0,.65,.61),Vector3(.85,.08,.59),.07,dark)
		for side in [-1,1]:
			Geo.plate(shell,Vector3(side*.39,.72,.61),Vector3(.067,.18,.58),.023,enamel)
		Geo.plate(shell,Vector3(0,.72,.86),Vector3(.77,.17,.07),.028,enamel)
		_housing = _bake(shell)
		var spindle := Node3D.new()
		Geo.drum(spindle,Vector3(0,.09,0),.215,.31,Vector3.UP,dark)
		Geo.drum(spindle,Vector3(0,-.115,0),.19,.102,Vector3.UP,enamel)
		builder._cylinder(spindle,.14,.045,.66,Vector3(0,-.46,0),metal)
		for i in 6:
			var cutter: MeshInstance3D = Geo.plate(spindle,Vector3(0,-.20-i*.075,0),Vector3(.32-i*.020,.06,.13),.035,ochre)
			cutter.rotation.y = i*.71
		_head = _bake(spindle)
	Geo.mesh_part(rig,_housing)
	var rotor := Geo.mesh_part(rig,_head,Vector3(0,.96,0))
	var lamp: MeshInstance3D = builder._box(rig,Vector3(.45,.06,.047),Vector3(0,1.68,-.208),builder._running)
	var feed := Feed.new()
	rig.add_child(feed)
	return {"rotor":rotor,"lamp":lamp,"feed":feed}

static func _bake(template: Node3D) -> ArrayMesh:
	var surfaces := {}
	for part: MeshInstance3D in template.get_children():
		var mat := part.mesh.surface_get_material(0)
		if not surfaces.has(mat):
			var s := SurfaceTool.new()
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
			s.set_material(mat)
			surfaces[mat] = s
		surfaces[mat].append_from(part.mesh,0,part.transform)
	var result := ArrayMesh.new()
	for s: SurfaceTool in surfaces.values(): s.commit(result)
	for part: MeshInstance3D in template.get_children(): part.mesh = null
	template.free()
	return result
