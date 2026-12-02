extends Node3D
## Flight hardware is built in local coordinates with the nose facing -Z.

var tool: Node3D
var rover: Node3D
var shuttle: Node3D
var pick: Node3D
var drill: Node3D
var drill_bit: Node3D
var wheels: Array[Node3D] = []
var exhaust: Array[MeshInstance3D] = []
var suit_thrusters: Node3D
var bronze: StandardMaterial3D
var steel: StandardMaterial3D
var graphite: StandardMaterial3D
var enamel: StandardMaterial3D
var glass: StandardMaterial3D
var turquoise: StandardMaterial3D
var warm: StandardMaterial3D
var exhaust_material := ShaderMaterial.new()
var impact := 0.0
var walking_phase := 0.0
var equipment := "pick"

func build(camera: Camera3D) -> void:
	bronze = _mat(Color("cd8050"), 0.48, 0.32)
	steel = _mat(Color("b7c9c6"), 0.76, 0.3)
	graphite = _mat(Color("202c36"), 0.54, 0.49)
	enamel = _mat(Color("ddd9ad"), 0.38, 0.38)
	glass = _mat(Color("26576c"), 0.64, 0.18)
	turquoise = _mat(Color("63dfda"), 0.32, 0.32, 1.35)
	warm = _mat(Color("ffc470"), 0.28, 0.36, 1.65)
	exhaust_material.shader = preload("res://solar/pilot/exhaust.gdshader")
	tool = Node3D.new()
	camera.add_child(tool)
	_make_tools()
	_make_suit_thrusters(camera)
	rover = Node3D.new()
	rover.name = "AxleSurveyRover"
	add_child(rover)
	_make_rover()
	shuttle = Node3D.new()
	shuttle.name = "KestrelShuttle"
	add_child(shuttle)
	_make_shuttle()
	set_mode("foot")

func _mat(color: Color, metal: float, rough: float, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat

func _part(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	mesh.material = material
	instance.mesh = mesh
	instance.position = pos
	parent.add_child(instance)
	return instance

func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, mat)

func _strut(parent: Node3D, a: Vector3, b: Vector3, r1: float, r2: float, mat: Material, sides := 10) -> MeshInstance3D:
	var axis := (b - a).normalized()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r1
	mesh.top_radius = r2
	mesh.height = a.distance_to(b)
	mesh.radial_segments = sides
	mesh.rings = 1
	var part := _part(parent, mesh, (a + b) * 0.5, mat)
	part.quaternion = Quaternion(Vector3.UP, axis)
	return part

# An octagonal cross section at each (width, height, longitudinal position).
func _shell(parent: Node3D, pos: Vector3, rings: Array, mat: Material) -> MeshInstance3D:
	var sections: Array[PackedVector3Array] = []
	for r: Vector3 in rings:
		var ring := PackedVector3Array()
		for point in [Vector2(-0.56,1),Vector2(0.56,1),Vector2(1,0.35),Vector2(1,-0.38),Vector2(0.63,-1),Vector2(-0.63,-1),Vector2(-1,-0.38),Vector2(-1,0.35)]:
			ring.append(Vector3(point.x * r.x, point.y * r.y, r.z))
		sections.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for j in range(sections.size() - 1):
		for k in range(8):
			var next := (k + 1) % 8
			var a := sections[j][k]
			var b := sections[j][next]
			var c := sections[j+1][next]
			var d := sections[j+1][k]
			_face(st, a, b, c)
			_face(st, a, c, d)
	for k in range(1, 7):
		_face(st, sections.front()[0], sections.front()[k+1], sections.front()[k])
		_face(st, sections.back()[0], sections.back()[k], sections.back()[k+1])
	var instance := MeshInstance3D.new()
	instance.mesh = st.commit()
	instance.position = pos
	parent.add_child(instance)
	return instance

func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		st.set_normal(normal)
		st.add_vertex(p)

func _make_tools() -> void:
	pick = Node3D.new()
	tool.add_child(pick)
	var heel := Vector3(0.09,-0.17,0.12)
	var head := Vector3(-0.065,0.145,-0.18)
	_strut(pick, heel, head, 0.025, 0.029, bronze)
	for i in range(8):
		var a := heel.lerp(head, float(i) * 0.062)
		var b := heel.lerp(head, float(i) * 0.062 + 0.043)
		_strut(pick, a, b, 0.029, 0.029, graphite)
	_box(pick, head, Vector3(0.073,0.064,0.084), bronze)
	for side in [-1.0,1.0]:
		var tip := head + Vector3(side*0.135, -0.019, -0.03)
		_strut(pick, head, tip, 0.039, 0.024, steel, 5)
		_strut(pick, tip, tip+Vector3(side*0.095,-0.078,-0.014), 0.025, 0.003, steel, 5)
	drill = Node3D.new()
	tool.add_child(drill)
	_shell(drill, Vector3.ZERO, [Vector3(.065,.061,-.23),Vector3(.103,.084,-.14),Vector3(.095,.082,.09),Vector3(.073,.065,.15)], bronze)
	_box(drill, Vector3(.012,-.087,.035), Vector3(.062,.11,.077), graphite)
	_box(drill, Vector3(0,.087,-.016), Vector3(.037,.007,.095), turquoise)
	for i in range(4):
		_box(drill, Vector3(.097,.012,.06-i*.04), Vector3(.012,.051,.014), graphite)
	drill_bit = Node3D.new()
	drill.add_child(drill_bit)
	_strut(drill_bit, Vector3(0,0,-.22), Vector3(0,0,-.43), .064,.004,steel,7)
	for i in range(5):
		var radius := .064-i*.009
		_strut(drill_bit,Vector3(0,0,-.231-i*.036),Vector3(0,0,-.251-i*.036),radius,radius*.73,graphite,7)
	equip("pick")

func _make_rover() -> void:
	_shell(rover, Vector3(0,-.14,0), [Vector3(.41,.1,-1.57),Vector3(.78,.28,-1.03),Vector3(.79,.32,.96),Vector3(.58,.21,1.45)], bronze)
	_shell(rover, Vector3(0,.11,.03), [Vector3(.45,.04,-.9),Vector3(.59,.33,-.23),Vector3(.58,.36,.39),Vector3(.51,.13,.77)], glass)
	_box(rover, Vector3(0,.47,.13), Vector3(1.00,.083,.64), enamel)
	for side in [-1.0,1.0]:
		for z in [-.89,.9]:
			var wheel := Node3D.new()
			rover.add_child(wheel)
			wheel.position = Vector3(side*.81,-.46,z)
			wheels.append(wheel)
			var axle: Vector3 = Vector3.RIGHT*side
			_strut(wheel,-axle*.14,axle*.16,.4,.4,graphite,16)
			_strut(wheel,axle*.16,axle*.19,.255,.24,steel,10)
			_strut(wheel,axle*.19,axle*.2,.125,.125,bronze,8)
			for i in range(8):
				var theta := i*TAU/8.0
				var tire_tread := _box(wheel,Vector3(0,cos(theta)*.395,sin(theta)*.395), Vector3(.33,.033,.1),graphite)
				tire_tread.rotation.x = theta
			_strut(rover,Vector3(side*.39,-.13,z*.55),wheel.position,.058,.045,steel)
		_strut(rover,Vector3(side*.63,.04,-1.01),Vector3(side*.55,.46,-.21),.037,.037,enamel)
		_strut(rover,Vector3(side*.55,.46,.43),Vector3(side*.64,.03,.95),.037,.037,enamel)
		_box(rover,Vector3(side*.45,.00,-1.45),Vector3(.21,.095,.05),warm)
		_box(rover,Vector3(side*.52,-.03,1.39),Vector3(.14,.09,.038),turquoise)
		_strut(rover,Vector3(side*.29,-.19,-1.42),Vector3(side*.29,-.19,-1.95),.19,.01,steel,7)
	_box(rover, Vector3(0,.15,1.05), Vector3(.84,.19,.38), graphite)
	for side in [-1.0,1.0]:
		_box(rover,Vector3(side*.27,.24,1.05),Vector3(.057,.037,.4),steel)
		_strut(rover,Vector3(side*.4,-.25,1.38),Vector3(side*.4,-.34,1.50),.041,.041,steel)
	_strut(rover,Vector3(-.52,-.34,1.50),Vector3(.52,-.34,1.50),.049,.049,graphite)
	_box(rover,Vector3(0,-.115,1.455),Vector3(.58,.19,.027),graphite)
	for i in range(7):
		_box(rover,Vector3(-.225+i*.075,-.115,1.48),Vector3(.028,.137,.022),steel)
	var mast_base := Vector3(.51,.05,1.12)
	var mast_top := mast_base+Vector3(.05,.56,0)
	_strut(rover,mast_base,mast_top,.026,.014,graphite)
	_strut(rover,mast_top,mast_top+Vector3(0,.067,0),.025,.014,turquoise)

func _make_suit_thrusters(camera: Camera3D) -> void:
	suit_thrusters = Node3D.new()
	camera.add_child(suit_thrusters)
	suit_thrusters.visible = false
	for side in [-1.0,1.0]:
		var nozzle := Vector3(side*.39,-.28,-.46)
		var direction := Vector3(side*.25,-1.0,-.14).normalized()
		_strut(suit_thrusters,nozzle-direction*.055,nozzle,.033,.047,graphite)
		_strut(suit_thrusters,nozzle,nozzle+direction*.015,.047,.043,bronze)
		_strut(suit_thrusters,nozzle+direction*.015,nozzle+direction*.23,.039,.003,exhaust_material)

func _make_shuttle() -> void:
	_shell(shuttle,Vector3.ZERO,[Vector3(.17,.11,-2.7),Vector3(.64,.37,-1.7),Vector3(.85,.51,-.15),Vector3(.76,.46,1.6),Vector3(.54,.31,2.04)],enamel)
	_shell(shuttle,Vector3(0,.32,-.55),[Vector3(.22,.035,-1.25),Vector3(.48,.31,-.42),Vector3(.49,.39,.27),Vector3(.37,.17,.79)],glass)
	_strut(shuttle,Vector3(0,.385,-1.82),Vector3(0,.74,-.32),.019,.024,bronze)
	_shell(shuttle,Vector3(0,.0,2.06),[Vector3(.39,.255,-.04),Vector3(.34,.215,.075)],graphite)
	_box(shuttle,Vector3(0,0,2.141),Vector3(.53,.31,.016),steel)
	for i in range(5):
		_box(shuttle,Vector3(0,-.103+i*.05,2.159),Vector3(.415,.024,.023),graphite)
	_box(shuttle,Vector3(0,.16,2.106),Vector3(.22,.034,.065),warm)
	for side in [-1.0,1.0]:
		var wing := _shell(shuttle,Vector3(side*.99,-.1,.24),[Vector3(.065,.06,-1.08),Vector3(.49,.14,.32),Vector3(.63,.12,1.26),Vector3(.42,.1,1.46)],bronze)
		wing.rotation.y = side*.23
		var pod := Vector3(side*1.42,-.05,.6)
		_shell(shuttle,pod,[Vector3(.13,.12,-1.24),Vector3(.28,.25,-.84),Vector3(.27,.29,1.01),Vector3(.21,.22,1.21)],graphite)
		_strut(shuttle,pod+Vector3(0,0,1.15),pod+Vector3(0,0,1.28),.205,.24,steel,12)
		_strut(shuttle,pod+Vector3(0,0,1.28),pod+Vector3(0,0,1.295),.188,.187,turquoise,12)
		var plume := _strut(shuttle,pod+Vector3(0,0,1.30),pod+Vector3(0,0,2.01),.15,.004,exhaust_material,12)
		exhaust.append(plume)
		var fin := _shell(shuttle,Vector3(side*.65,.39,1.28),[Vector3(.04,.07,-.56),Vector3(.078,.42,.30),Vector3(.055,.42,.58)],bronze)
		fin.rotation.z = -side*.39
		_box(shuttle,Vector3(side*.44,.458,.61),Vector3(.064,.028,.72),graphite)
		_box(shuttle,pod+Vector3(0,.17,-.93),Vector3(.088,.048,.22),warm)
		_box(shuttle,Vector3(side*.44,.33,1.87),Vector3(.105,.058,.285),bronze)
		_box(shuttle,Vector3(side*.39,-.18,2.102),Vector3(.073,.047,.052),turquoise)
		for k in range(3):
			_box(shuttle,pod+Vector3(0,.265,.49+k*.17),Vector3(.24,.036,.047),steel)

func set_mode(value: String) -> void:
	tool.visible = value == "foot"
	rover.visible = value == "rover"
	shuttle.visible = value == "shuttle"
	suit_thrusters.visible = false

func equip(value: String) -> void:
	equipment = value
	drill.visible = "drill" in value
	pick.visible = not drill.visible

func swing() -> void:
	impact = 1.0

func animate(delta: float, speed: float, grounded: bool, engine: float, rover_distance: float) -> void:
	impact = maxf(0.0, impact - delta * 3.7)
	walking_phase += delta * minf(speed, 8.0) * (1.65 if grounded else 0.16)
	if tool.visible:
		suit_thrusters.visible = engine > .01
		var bob := minf(speed*.002, .015) if grounded else 0.0
		var swing_arc := sin(impact * PI)
		tool.position = Vector3(.30+cos(walking_phase)*bob, -.24+sin(walking_phase*2.0)*bob+.078*swing_arc, -.49-.14*swing_arc)
		tool.rotation = Vector3(-.12-.72*swing_arc,.13-.24*swing_arc,-.07+.16*swing_arc)
		if drill.visible:
			drill_bit.rotate_z(delta*(14.0 if impact > 0.0 else 1.0))
	if rover.visible:
		for wheel in wheels:
			wheel.rotate_x(-rover_distance/.40)
	if shuttle.visible:
		for plume in exhaust:
			plume.visible = engine > .035
			plume.scale.y = .26 + .74*engine

