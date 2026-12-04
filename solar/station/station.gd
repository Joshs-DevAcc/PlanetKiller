extends Node3D
## A fixed orbit keeps player-built pieces in the same reference frame as the deck.
## Local -Z faces the home world, +Y is the station's magnetic up.
const ORBIT := Vector3(-13, 49, 25)
const SPAWN := Vector3(0, 0.98, 0.85)
const DOCK := Vector3(0, 1.6, 22.0)
const PANEL := preload("res://solar/station/panel_finish.gdshader")
const WIDTH := 16.0
const LENGTH := 15.0
const DECK_Z := 0.8
const CONSOLES := {"deploy": Vector3(0,0,-2.15), "research": Vector3(-5.3,0,-2.8), "build": Vector3(5.3,0,-2.8)}

# Each repeated hull finish is one instanced draw, including the array cells and floor plates.
var _parts: Dictionary = {}
var _finishes: Dictionary = {}


func _ready() -> void:
	name = "OrbitalStation"
	var view := Basis.looking_at(-ORBIT.normalized(),Vector3.UP)
	# Put the home world just off the console centerline to keep its silhouette visible.
	transform = Transform3D(view.rotated(view.y,0.20), ORBIT)
	_add_collision()
	if DisplayServer.get_name() != "headless":
		_materials()
		_hull()
		_gallery()
		_workshops()
		_docking_bay()
		_arrays()
		_survey_antenna()
		_commit_parts()

func spawn_transform() -> Transform3D:
	return Transform3D(global_basis, spawn_point())

func spawn_point() -> Vector3:
	return to_global(SPAWN)

func docking_point() -> Vector3:
	return to_global(DOCK)

func deck_up() -> Vector3:
	return global_basis.y

func up_axis() -> Vector3:
	return deck_up()

func contains(point: Vector3) -> bool:
	var p := to_local(point)
	if p.y < -4.0 or p.y > 45.0:
		return false
	return (absf(p.x) < WIDTH * 0.5 + 1.0 and absf(p.z - DECK_Z) < LENGTH * 0.5 + 1.0) or (absf(p.x) < 2.7 and p.z >= 7.0 and p.z <= 14.8)

func terminal_kind(collider: Object) -> String:
	if not is_instance_valid(collider):
		return ""
	return str(collider.get_meta("station_terminal", ""))

func buildable_hit(hit: Dictionary) -> bool:
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider")
	if not is_instance_valid(collider) or not collider.get_meta("station_deck", false):
		return false
	return hit.normal.dot(deck_up()) >= 0.7 and can_build_at(hit.position)

func can_build_at(point: Vector3) -> bool:
	var p := to_local(point)
	# A rotated deck panel can extend nearly 2 m from its anchor.
	# Preserve a walkable center aisle all the way from the dock to the flight console.
	if absf(p.x) < 2.65 or absf(p.x) > 7.6 or p.z < -4.75 or p.z > 7.8 or p.y < -0.3 or p.y > 40.0:
		return false
	for at: Vector3 in CONSOLES.values():
		if Vector2(p.x-at.x,p.z-at.z).length_squared() < 2.05*2.05:
			return false
	return true

func _body(label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.set_meta("solar_station", true)
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	return body

func _collider(parent: Node3D, pos: Vector3, dimensions: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collision := CollisionShape3D.new()
	collision.shape = shape
	parent.add_child(collision)
	collision.position = pos

func _add_collision() -> void:
	var deck := _body("Deck")
	deck.set_meta("station_deck", true)
	_collider(deck, Vector3(0,-0.28,DECK_Z), Vector3(WIDTH,0.56,LENGTH))
	var hull := _body("Hull")
	_collider(hull, Vector3(0,-0.28,10.85), Vector3(3.65,0.56,5.1))
	# The gallery panes and handrails stop a pilot from walking into space.
	_collider(hull, Vector3(0,1.9,-6.66), Vector3(WIDTH,3.8,0.12))
	for side in [-1.0, 1.0]:
		_collider(hull,Vector3(side*7.98,1.15,DECK_Z),Vector3(0.14,2.3,LENGTH))
		_collider(hull,Vector3(side*4.95,1.0,8.27),Vector3(6.1,2.0,0.14))
		_collider(hull,Vector3(side*1.81,0.70,10.85),Vector3(0.12,1.4,5.1))
	_collider(hull,Vector3(0,0.70,13.36),Vector3(3.65,1.4,0.12))
	for kind: String in CONSOLES:
		var panel := _body(kind.capitalize() + "Console")
		panel.set_meta("station_terminal",kind)
		panel.position = CONSOLES[kind]
		_collider(panel,Vector3(0,0.71,0),Vector3(1.58,1.42,0.64))

func _finish(key: String, tint: Color, metal: float, roughness: float, emission := 0.0) -> void:
	if emission == 0 and key != "glass":
		var coated := ShaderMaterial.new()
		coated.shader = PANEL
		coated.set_shader_parameter("paint", tint)
		coated.set_shader_parameter("metalness",metal)
		coated.set_shader_parameter("base_roughness",roughness)
		coated.set_shader_parameter("deck_plate",key == "deck" or key == "plate")
		coated.set_shader_parameter("photovoltaic",key == "solar")
		_finishes[key] = coated
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metal
	if emission > 0:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = emission
	_finishes[key] = mat

func _materials() -> void:
	_finish("hull", Color("#28434b"), 0.53, 0.52)
	_finish("seal", Color("#14232a"), 0.39, 0.66)
	_finish("plate", Color("#627b7d"), 0.42, 0.54)
	_finish("deck", Color("#405761"), 0.32, 0.65)
	_finish("white", Color("#dad3b7"), 0.44, 0.48)
	_finish("bronze", Color("#c6753f"), 0.60, 0.43)
	_finish("solar", Color("#28465c"), 0.49, 0.32)
	_finish("circuit", Color("#9aabac"), 0.49, 0.42)
	_finish("cyan", Color("#b8eafe"), 0.19, 0.29, 1.65)
	_finish("amber", Color("#ffad60"), 0.15, 0.30, 1.34)
	_finish("display", Color("#16454c"), 0.15, 0.37, 0.42)
	_finish("glass", Color(0.39,0.76,0.83,0.055), 0.02, 0.46)
	var glass: StandardMaterial3D = _finishes.glass
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED

func _box(at: Vector3, size: Vector3, finish: String, rotation := Vector3.ZERO) -> void:
	if not _parts.has(finish):
		_parts[finish] = []
	var axes := Basis.from_euler(rotation) * Basis.from_scale(size)
	_parts[finish].append(Transform3D(axes,at))

func _beam(a: Vector3, b: Vector3, width: float, depth: float, finish: String) -> void:
	if not _parts.has(finish):
		_parts[finish] = []
	var line := b-a
	var up := Vector3.RIGHT if absf(line.normalized().y) > 0.92 else Vector3.UP
	var axes := Basis.looking_at(line, up) * Basis.from_scale(Vector3(width,depth,line.length()))
	_parts[finish].append(Transform3D(axes, (a+b)*0.5))

func _commit_parts() -> void:
	var profile := _beveled_panel()
	for finish: String in _parts:
		var mesh: ArrayMesh = profile.duplicate()
		mesh.surface_set_material(0, _finishes[finish])
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		var placements: Array = _parts[finish]
		batch.instance_count = placements.size()
		for i in placements.size():
			batch.set_instance_transform(i, placements[i])
		var instances := MultiMeshInstance3D.new()
		instances.multimesh = batch
		instances.name = finish.capitalize() + "Fittings"
		# At this expedition scale the station sits inside the sun’s planetary shadow atlas.
		# Its cabin has local lighting; the clear panorama stays readable down to the ground.
		instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instances)
	_parts.clear()

func _beveled_panel() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.5
	var a := 0.465
	for axis in 3:
		var a1 := (axis+1)%3
		var a2 := (axis+2)%3
		for side in [-1,1]:
			var vertices := PackedVector3Array()
			for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
				var p := Vector3.ZERO
				p[axis] = side*h
				p[a1] = corner.x*a
				p[a2] = corner.y*a
				vertices.append(p)
			_facet(surface,vertices)
		for s1 in [-1,1]:
			for s2 in [-1,1]:
				var vertices := PackedVector3Array()
				for edge in [Vector2(-1,0),Vector2(1,0),Vector2(1,1),Vector2(-1,1)]:
					var p := Vector3.ZERO
					p[axis] = edge.x*a
					p[a1] = s1*(h if edge.y == 0 else a)
					p[a2] = s2*(a if edge.y == 0 else h)
					vertices.append(p)
				_facet(surface,vertices)
	for x in [-1.0,1.0]:
		for y in [-1.0,1.0]:
			for z in [-1.0,1.0]:
				_facet(surface,PackedVector3Array([Vector3(x*h,y*a,z*a),Vector3(x*a,y*h,z*a),Vector3(x*a,y*a,z*h)]))
	return surface.commit()

func _facet(surface: SurfaceTool, vertices: PackedVector3Array) -> void:
	var normal := (vertices[1]-vertices[0]).cross(vertices[2]-vertices[0]).normalized()
	# Godot's front faces wind clockwise.
	if normal.dot(vertices[0]) > 0:
		vertices.reverse()
	else:
		normal = -normal
	for i in range(1,vertices.size()-1):
		for vertex: Vector3 in [vertices[0],vertices[i],vertices[i+1]]:
			surface.set_normal(normal)
			surface.add_vertex(vertex)

func _hull() -> void:
	_box(Vector3(0,-0.36,DECK_Z),Vector3(WIDTH,0.70,LENGTH),"seal")
	# Staggered armor plates surround a load-bearing keel visible on shuttle approach.
	_box(Vector3(0,-1.14,DECK_Z),Vector3(12.4,1.12,13.5),"hull")
	_box(Vector3(0,-1.83,DECK_Z),Vector3(8.1,0.42,11.8),"seal")
	for side in [-1.0,1.0]:
		_box(Vector3(side*7.82,-0.35,DECK_Z),Vector3(0.4,0.9,LENGTH),"white")
		_box(Vector3(side*7.83,-0.61,DECK_Z),Vector3(0.42,0.14,LENGTH),"bronze")
		for z in [-5.45,-3.02,-0.59,1.84,4.27,6.7]:
			_box(Vector3(side*7.44,-0.94,z),Vector3(1.04,0.49,2.15),"hull",Vector3(0,0,side*-0.22))
			_box(Vector3(side*8.04,-0.32,z),Vector3(0.08,0.10,0.65),"cyan")
	# Pressure vessels and diagonal supports give the underside a recognizable service spine.
	for side in [-1.0,1.0]:
		for z in [-3.5,1.05,5.6]:
			var module := Vector3(side*4.75,-1.82,z)
			_box(module,Vector3(2.55,1.25,4.1),"white")
			for band in [-1.42,1.42]:
				_box(module+Vector3(0,0,band),Vector3(2.65,1.35,0.18),"bronze")
			_beam(Vector3(side*6.3,-0.48,z-1.6),Vector3(side*5.2,-2.1,z+1.6),0.18,0.19,"plate")
	# A discrete grid and amber corner brackets indicate the two construction bays.
	for col in 8:
		for row in 8:
			var x := -7.0+col*2.0
			var z := -5.755+row*1.873
			_box(Vector3(x,-0.014,z),Vector3(1.973,0.035,1.843),"deck" if (col+row)%3 else "plate")
	for side in [-1.0,1.0]:
		_box(Vector3(side*1.68,0.015,1.25),Vector3(0.045,0.012,11.0),"bronze")
		for z in [-3.8,6.85]:
			for x in [2.22,7.24]:
				var dx := 0.24 if x < 4 else -0.24
				var dz := 0.24 if z < 0 else -0.24
				_box(Vector3(side*(x+dx),0.021,z),Vector3(0.53,0.014,0.075),"bronze")
				_box(Vector3(side*x,0.021,z+dz),Vector3(0.075,0.014,0.53),"bronze")

func _gallery() -> void:
	# A panoramic forward window frames the home planet, with a thin pressure rail.
	_box(Vector3(0,1.92,-6.65),Vector3(15.8,3.7,0.035),"glass")
	_box(Vector3(0,0.46,-6.59),Vector3(16.0,0.15,0.18),"plate")
	_box(Vector3(0,3.81,-6.59),Vector3(16.1,0.26,0.28),"hull")
	_box(Vector3(0,3.68,-6.44),Vector3(14.5,0.045,0.044),"cyan")
	for side in [-1.0,1.0]:
		_beam(Vector3(side*6.25,0,-6.62),Vector3(side*4.75,3.78,-6.62),0.15,0.24,"white")
		_beam(Vector3(side*7.86,0,-6.51),Vector3(side*7.56,3.8,-6.51),0.31,0.29,"hull")
		for z in [-4.7,-1.2,2.3,5.8]:
			_box(Vector3(side*7.86,0.56,z),Vector3(0.12,1.08,0.18),"white")
			_box(Vector3(side*7.86,1.17,z),Vector3(0.18,0.1,3.65),"bronze")
			_box(Vector3(side*7.86,0.58,z),Vector3(0.07,0.07,3.65),"plate")
		_beam(Vector3(side*7.89,3.8,-6.5),Vector3(side*7.89,3.8,6.75),0.22,0.21,"hull")
		# Roof spar and soft linear cabin lights above the habitation bay.
		for z in [1.8,6.7]:
			_beam(Vector3(side*7.86,0.04,z),Vector3(side*7.86,2.8,z),0.20,0.26,"hull")
			_beam(Vector3(side*7.86,2.8,z),Vector3(side*6.65,3.8,z),0.22,0.23,"white")
			_box(Vector3(side*5.5,3.8,z),Vector3(2.35,0.23,0.24),"hull")
			_box(Vector3(side*5.5,3.66,z),Vector3(1.8,0.035,0.13),"cyan")
		_box(Vector3(side*5.5,3.91,4.35),Vector3(2.7,0.10,5.4),"plate")
		_light(Vector3(side*5.45,3.46,2.3),Color("#b8dedc"),1.2,8.0)
	# A raised canopy frames the bridge. The clear roof strip carries the view overhead.
	for side in [-1.0,1.0]:
		_beam(Vector3(side*7.86,3.8,-6.6),Vector3(side*6.0,4.75,-3.6),0.3,0.35,"white")
		_beam(Vector3(side*6.0,4.75,-3.6),Vector3(side*6.0,4.75,0.15),0.23,0.22,"hull")
		_box(Vector3(side*5.0,4.80,-1.25),Vector3(2.25,0.23,3.95),"plate")
		_box(Vector3(side*4.42,4.66,-1.25),Vector3(0.06,0.035,2.95),"cyan")
	_box(Vector3(0,4.72,-3.26),Vector3(12.0,0.21,0.24),"white")
	_box(Vector3(0,4.82,-1.24),Vector3(8,0.035,4.0),"glass")
	_light(Vector3(0,2.65,-0.15),Color("#ffe0b5"),2.1,7.9)
	# A shallow service coaming exposes the copper bus and inspection strip
	# from inside the bridge without covering the planet in the front window.
	for side in [-1.0,1.0]:
		var end_x: float = side*5.9
		_box(Vector3(end_x,4.37,-1.25),Vector3(.34,.27,3.45),"seal")
		_box(Vector3(end_x-side*.2,4.35,-1.25),Vector3(.085,.09,3.25),"bronze")
		for bay in 6:
			var z := -2.65+.55*bay
			_box(Vector3(end_x,4.22,z),Vector3(.42,.09,.08),"white")
		for mark in 6:
			var z := -2.2+mark*1.55
			_box(Vector3(side*1.56,.024,z),Vector3(.17,.012,.045),"white")
		_box(Vector3(side*5.45,3.61,4.0),Vector3(1.25,.05,.35),"white")
		_box(Vector3(side*5.45,3.57,4.0),Vector3(.89,.035,.19),"cyan")

func _label(text: String, size: float, at: Vector3, tint: Color, ry := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 52
	label.pixel_size = size/52.0
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.position = at
	label.rotation.y = ry
	add_child(label)

func _light(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.7
	lamp.shadow_enabled = false
	add_child(lamp)

func _workshops() -> void:
	for kind: String in CONSOLES:
		var p: Vector3 = CONSOLES[kind]
		var accent := "amber" if kind == "deploy" else "cyan"
		_box(p+Vector3(0,0.105,0.015),Vector3(1.55,0.21,0.88),"seal")
		_box(p+Vector3(0,0.62,0),Vector3(0.98,0.95,0.50),"white")
		for side in [-1.0,1.0]:
			_box(p+Vector3(side*0.61,0.66,0.02),Vector3(0.18,0.97,0.48),"hull",Vector3(0,0,side*-0.09))
			_box(p+Vector3(side*0.61,0.77,0.275),Vector3(0.095,0.30,0.022),accent)
		_box(p+Vector3(0,1.22,0.04),Vector3(1.69,0.58,0.47),"seal",Vector3(-0.19,0,0))
		_box(p+Vector3(0,1.23,0.281),Vector3(1.46,0.40,0.032),"display",Vector3(-0.19,0,0))
		_box(p+Vector3(0,1.48,0.22),Vector3(1.43,0.036,0.065),accent)
		_box(p+Vector3(0,0.56,0.261),Vector3(0.65,0.48,0.043),"plate")
		for vent in 5:
			_box(p+Vector3(0,0.43+vent*0.067,0.292),Vector3(0.48,0.023,0.026),"seal")
		for s in [-1.0,1.0]:
			_box(p+Vector3(s*0.65,1.25,0.323),Vector3(0.035,0.19,0.022),accent)
			_box(p+Vector3(s*0.53,0.18,0.37),Vector3(0.18,0.045,0.08),"bronze")
		var caption := {"deploy":"DEPLOY", "research":"RESEARCH", "build":"WORKSHOP"}
		_label(caption[kind],0.19,p+Vector3(0,1.245,0.335),Color("#f1f5e8"))
	# Station identification on the rear dock bulkhead, clear of the forward view.
	_box(Vector3(0,3.53,7.6),Vector3(6.55,0.83,0.22),"hull")
	_label("ORBITAL STATION",0.34,Vector3(0,3.53,7.47),Color("#e5f4ed"),PI)

func _docking_bay() -> void:
	_box(Vector3(0,-0.20,10.85),Vector3(3.65,0.4,5.1),"plate")
	for side in [-1.0,1.0]:
		_box(Vector3(side*1.70,0.025,10.82),Vector3(0.13,0.02,4.96),"amber")
		for z in [8.55,10.83,13.06]:
			_box(Vector3(side*1.74,0.59,z),Vector3(0.11,1.18,0.14),"hull")
		_box(Vector3(side*1.74,1.20,10.8),Vector3(0.14,0.09,4.82),"bronze")
		_box(Vector3(side*4.9,0.60,8.23),Vector3(6.05,1.20,0.23),"hull")
		_box(Vector3(side*4.9,1.24,8.23),Vector3(6.0,0.09,0.28),"bronze")
	_box(Vector3(0,0.64,13.33),Vector3(3.65,0.14,0.14),"plate")
	# Two octagonal pressure rings and a connecting truss identify the shuttle berth from space.
	for z in [9.22,12.85]:
		for j in 8:
			var a := PI/8.0 + j*TAU/8.0
			var b := a+TAU/8.0
			var p := Vector3(cos(a)*2.66,1.35+sin(a)*2.66,z)
			var q := Vector3(cos(b)*2.66,1.35+sin(b)*2.66,z)
			_beam(p,q,0.27,0.25,"white")
			_beam(p-Vector3.FORWARD*0.16,q-Vector3.FORWARD*0.16,0.08,0.07,"amber")
			if z < 10.0:
				_beam(p,p+Vector3(0,0,3.63),0.13,0.11,"hull")
	_box(Vector3(0,3.5,13.05),Vector3(2.3,0.43,0.10),"seal")
	_label("SHUTTLE",0.22,Vector3(0,3.50,13.12),Color("#f9dba4"))

func _survey_antenna() -> void:
	# The parabolic ribs, enamel reflector and feed share a rigid frame above the
	# exterior array. The dish is open behind the rim from an approaching shuttle.
	var foot := Vector3(-9.20,0.15,2.4)
	var pivot := foot+Vector3(0,2.30,0)
	var boresight := Vector3(-.47,.69,-.55).normalized()
	var right := boresight.cross(Vector3.UP).normalized()
	var across := boresight.cross(right).normalized()
	_box(foot-Vector3.UP*.36,Vector3(1.1,.75,1.15),"hull")
	for side in [-1.0,1.0]:
		_beam(foot+right*side*.46,pivot+right*side*.18,.16,.19,"bronze")
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var radius := 2.14
	for i in 16:
		var a := TAU*i/16.0
		var b := TAU*(i+1)/16.0
		var da := right*cos(a)+across*sin(a)
		var db := right*cos(b)+across*sin(b)
		var outer_a := pivot+da*radius+boresight*.64
		var outer_b := pivot+db*radius+boresight*.64
		var inner_a := pivot+da*radius*.48+boresight*.15
		var inner_b := pivot+db*radius*.48+boresight*.15
		for tri in [[pivot,inner_b,inner_a], [inner_a,inner_b,outer_b], [inner_a,outer_b,outer_a]]:
			var normal: Vector3 = (tri[2]-tri[0]).cross(tri[1]-tri[0]).normalized()
			for vertex: Vector3 in tri:
				surface.set_normal(normal)
				surface.add_vertex(vertex)
		_beam(outer_a,outer_b,.085,.08,"seal")
		if i%2 == 0:
			_beam(pivot-boresight*.11,outer_a-boresight*.09,.09,.11,"bronze")
		if i%4 == 0:
			_beam(outer_a,pivot+boresight*1.83,.046,.052,"plate")
	var dish := MeshInstance3D.new()
	dish.mesh = surface.commit()
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = Color("#dbd4b9")
	enamel.metallic = .29
	enamel.roughness = .51
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	dish.material_override = enamel
	add_child(dish)
	_beam(pivot+boresight*1.62,pivot+boresight*1.95,.28,.25,"hull")
	_beam(pivot+boresight*1.97,pivot+boresight*2.03,.16,.15,"amber")

func _arrays() -> void:
	# Two photovoltaic wings flank the hull. The seams follow each panel's cell layout.
	for side in [-1.0,1.0]:
		_box(Vector3(side*13.0,-1.13,1.05),Vector3(11.0,0.25,0.34),"white")
		for end in [-1.0,1.0]:
			var z: float = 1.05 + end*2.52
			_beam(Vector3(side*8.0,-0.98,1.05),Vector3(side*10.25,-1.06,z),0.13,0.15,"bronze")
			_box(Vector3(side*13.9,-1.13,z),Vector3(7.96,0.22,4.5),"seal")
			for c in 8:
				for row in 4:
					var x: float = side*(10.48+c*0.985)
					_box(Vector3(x,-0.985,z-1.65+row*1.10),Vector3(0.942,0.055,1.045),"solar")
			for c in 9:
				_box(Vector3(side*(9.99+c*0.985),-0.949,z),Vector3(0.025,0.016,4.4),"circuit")
		_box(Vector3(side*17.9,-1.12,1.05),Vector3(0.18,0.26,9.59),"bronze")
