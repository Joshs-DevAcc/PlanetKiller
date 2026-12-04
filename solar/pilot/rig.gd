extends Node3D
## Flight hardware is built in local coordinates with the nose facing -Z.

var tool: Node3D
var hovercraft: Node3D
var shuttle: Node3D
var pick: Node3D
var drill: Node3D
var drill_bit: Node3D
var _heads := {}
var _active_head: Node3D
var impellers: Array[Node3D] = []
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
var swing_time := 10.0
var swing_heavy := false
var walking_phase := 0.0
var lean := Vector2.ZERO ## pitch (x) and roll (y) the vehicle hull should lean towards
var _lean_now := Vector3.ZERO
var _hover_time := 0.0
var _charge := 0.0
var wash: CPUParticles3D
var equipment := "pick"
const ObservatoryTools := preload("res://solar/pilot/observatory/tool_models.gd")
var _observatory_kit: ObservatoryTools
var _observatory := {} ## tool id -> Night Observatory model, built on first equip
var _original_parts: Array[Node3D] = []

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
	hovercraft = Node3D.new()
	hovercraft.name = "Skimrunner"
	add_child(hovercraft)
	_make_hovercraft()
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
	_heads["bore_drill"] = drill_bit
	# The original meshes stay in place as the fallback for any tool id without a model.
	for holder: Node3D in [pick, drill]:
		for part in holder.get_children():
			_original_parts.append(part)
	_observatory_kit = ObservatoryTools.new()
	equip("pick")

## The Night Observatory model for a tool id, parented to the pick or drill holder so
## the rig's visibility and spin rules apply unchanged. Null keeps the original mesh.
func _observatory_model(id: String) -> Node3D:
	if _observatory.has(id):
		return _observatory[id]
	var holder: Node3D = drill if "drill" in id else pick
	var model: Node3D = _observatory_kit.build(id, holder) if _observatory_kit else null
	if model == null:
		return null
	var spin := model.get_node_or_null("Spinner") as Node3D
	if spin == null:
		spin = Node3D.new()
		spin.name = "Spinner"
		model.add_child(spin)
	_observatory[id] = model
	return model

func _tool_head(id: String) -> Node3D:
	if _heads.has(id):
		return _heads[id]
	var head := Node3D.new()
	drill.add_child(head)
	match id:
		"auger_drill":
			_strut(head, Vector3(0, 0, -.20), Vector3(0, 0, -.50), .023, .005, steel)
			for j in 16:
				var a := TAU * j / 8.0
				var b := TAU * (j + 1) / 8.0
				var r := lerpf(.068, .018, j / 16.0)
				_strut(head, Vector3(cos(a)*r, sin(a)*r, -.22 - j*.015), Vector3(cos(b)*r, sin(b)*r, -.235 - j*.015), .014, .011, bronze, 5)
		"industrial_drill":
			_strut(head, Vector3(0, 0, -.18), Vector3(0, 0, -.33), .082, .098, graphite, 12)
			for j in 3:
				var rail := Vector3(cos(j*TAU/3.0), sin(j*TAU/3.0), 0) * .05
				_strut(head, rail + Vector3(0, 0, -.30), rail + Vector3(0, 0, -.46), .049, .007, steel, 6)
		"prism_drill":
			_strut(head, Vector3(0, 0, -.21), Vector3(0, 0, -.35), .075, .046, steel, 8)
			_strut(head, Vector3(0, 0, -.34), Vector3(0, 0, -.47), .046, .001, turquoise, 5)
		_:
			var plasma := id == "plasma_drill"
			var coils := 4 if id == "resonance_drill" else (3 if plasma else 2)
			_strut(head, Vector3(0, 0, -.20), Vector3(0, 0, -.44), .057, .032, graphite, 12)
			for j in coils:
				var z := -.26 - j*.047
				var r := (.082 if plasma else .062) + j*.004
				_strut(head, Vector3(0, 0, z), Vector3(0, 0, z-.020), r, r, bronze if plasma else steel, 12)
			_strut(head, Vector3(0, 0, -.438), Vector3(0, 0, -.452), .034, .030, warm if plasma else turquoise, 12)
	_heads[id] = head
	return head

func _make_hovercraft() -> void:
	# A low split-nose skiff with four horizontal, powered ducted fans.
	_shell(hovercraft,Vector3.ZERO,[Vector3(.18,.11,-1.43),Vector3(.52,.23,-.60),Vector3(.60,.28,.80),Vector3(.51,.19,1.29)],bronze)
	_shell(hovercraft,Vector3(0,.18,-.06),[Vector3(.23,.04,-.74),Vector3(.40,.29,-.04),Vector3(.40,.30,.49),Vector3(.31,.09,.82)],glass)
	_box(hovercraft,Vector3(0,.45,.31),Vector3(.47,.055,.46),enamel)
	for side in [-1.0,1.0]:
		for z in [-.78,.79]:
			var hub := Vector3(side*.91,-.08,z)
			_strut(hovercraft,Vector3(side*.36,-.05,z*.63),hub,.073,.095,steel)
			var duct := TorusMesh.new()
			duct.inner_radius = .29
			duct.outer_radius = .46
			duct.rings = 24
			duct.ring_segments = 8
			_part(hovercraft,duct,hub,graphite)
			var lip := TorusMesh.new()
			lip.inner_radius = .345
			lip.outer_radius = .37
			lip.rings = 24
			lip.ring_segments = 6
			_part(hovercraft,lip,hub+Vector3.UP*.07,turquoise)
			var rotor := Node3D.new()
			hovercraft.add_child(rotor)
			rotor.position = hub
			impellers.append(rotor)
			for blade_index in 4:
				var angle := blade_index * TAU/4.0
				var blade := _box(rotor,Vector3(.17,0,0).rotated(Vector3.UP,angle),Vector3(.27,.025,.09),steel)
				blade.rotation.y = angle
			_strut(hovercraft,hub-Vector3.UP*.055,hub+Vector3.UP*.078,.082,.094,bronze,12)
			_strut(hovercraft,hub-Vector3.UP*.09,hub-Vector3.UP*.38,.20,.08,exhaust_material,12)
		_strut(hovercraft,Vector3(side*.46,-.04,-1.10),Vector3(side*.33,-.06,-1.54),.10,.025,steel,7)
		_box(hovercraft,Vector3(side*.32,.01,1.27),Vector3(.17,.045,.052),warm)
		var fin := _shell(hovercraft,Vector3(side*.48,.14,.88),[Vector3(.045,.08,-.22),Vector3(.05,.27,.30),Vector3(.045,.17,.41)],enamel)
		fin.rotation.z = -side*.33
	_make_wash()
	_box(hovercraft,Vector3(0,.12,1.12),Vector3(.64,.10,.26),graphite)
	for strip in 4:
		_box(hovercraft,Vector3(-.22+.145*strip,.18,1.12),Vector3(.045,.03,.25),steel)

func _make_wash() -> void:
	# Fan wash kicks a skirt of grit off the ground while the Skimrunner moves.
	wash = CPUParticles3D.new()
	wash.name = "FanWash"
	wash.amount = 36
	wash.lifetime = .9
	wash.local_coords = false
	wash.emitting = false
	wash.position = Vector3(0,-1.25,.5)
	wash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	wash.emission_box_extents = Vector3(.9,.05,1.0)
	wash.direction = Vector3(0,1,.6)
	wash.spread = 55.0
	wash.gravity = Vector3(0,-1.5,0)
	wash.initial_velocity_min = .6
	wash.initial_velocity_max = 2.2
	wash.damping_min = 1.0
	wash.damping_max = 2.0
	wash.scale_amount_min = .5
	wash.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0,Color(.85,.66,.52,.5))
	ramp.set_color(1,Color(.85,.66,.52,0))
	wash.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(.35,.35)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	var falloff := Gradient.new()
	falloff.set_color(0,Color.WHITE)
	falloff.set_color(1,Color(1,1,1,0))
	dot.gradient = falloff
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(.5,.5)
	dot.fill_to = Vector2(.5,0)
	mat.albedo_texture = dot
	quad.material = mat
	wash.mesh = quad
	hovercraft.add_child(wash)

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
	hovercraft.visible = value == "hovercraft"
	shuttle.visible = value == "shuttle"
	if wash:
		wash.emitting = false
	suit_thrusters.visible = false

func equip(value: String) -> void:
	equipment = value
	drill.visible = "drill" in value
	pick.visible = not drill.visible
	if _active_head:
		_active_head.visible = false
	for other: Node3D in _observatory.values():
		other.visible = false
	var model := _observatory_model(value)
	for part in _original_parts:
		part.visible = model == null
	drill_bit.visible = false
	if model:
		model.visible = true
		if drill.visible:
			_active_head = model.get_node("Spinner")
			_active_head.visible = true
	elif drill.visible:
		_active_head = _tool_head(value)
		_active_head.visible = true

func swing(heavy := false) -> void:
	swing_time = 0.0
	swing_heavy = heavy

# Rest, raised and struck poses for the hand tool, as (position, rotation) pairs.
const REST_POS := Vector3(.30,-.24,-.49)
const REST_ROT := Vector3(-.12,.13,-.07)
const RAISED_POS := Vector3(.34,-.13,-.40)
const RAISED_ROT := Vector3(.52,.26,-.20)
const STRUCK_POS := Vector3(.25,-.30,-.66)
const STRUCK_ROT := Vector3(-.98,-.10,.12)
const STRIKE_TIME := .065
const RECOVER_TIME := .30

## charge (0..1) raises the tool while the mine button is held between strikes.
func animate(delta: float, speed: float, grounded: bool, engine: float, hovercraft_distance: float, charge := 0.0) -> void:
	swing_time += delta
	walking_phase += delta * minf(speed, 8.0) * (1.65 if grounded else 0.16)
	_charge = lerpf(_charge, charge, 1.0 - exp(-delta*9.0))
	if tool.visible:
		suit_thrusters.visible = engine > .01
		var bob := minf(speed*.0026, .02) if grounded else 0.0
		# Idle sway keeps the hand alive when the pilot stands still.
		var breathe := sin(Time.get_ticks_msec()*.0017)*.004
		var pos := REST_POS.lerp(RAISED_POS, _charge*.55)
		var rot := REST_ROT.lerp(RAISED_ROT, _charge*.55)
		if swing_time < STRIKE_TIME:
			# A quick, eased slam from wherever the hand is.
			var k := ease(swing_time/STRIKE_TIME, .35)
			pos = pos.lerp(STRUCK_POS, k)
			rot = rot.lerp(STRUCK_ROT*(1.15 if swing_heavy else 1.0), k)
		elif swing_time < STRIKE_TIME + RECOVER_TIME:
			# The recoil settles back with a small overshoot.
			var k := (swing_time-STRIKE_TIME)/RECOVER_TIME
			var settle := 1.0 - (1.0-k)*(1.0-k)*(1.0+2.2*k)
			pos = STRUCK_POS.lerp(pos, settle)
			rot = (STRUCK_ROT*(1.15 if swing_heavy else 1.0)).lerp(rot, settle)
		tool.position = pos + Vector3(cos(walking_phase)*bob, sin(walking_phase*2.0)*bob + breathe, 0)
		tool.rotation = rot + Vector3(0, 0, sin(walking_phase)*bob*1.6)
		if drill.visible:
			var spinning := swing_time < STRIKE_TIME + RECOVER_TIME or _charge > .2
			_active_head.rotate_z(delta*(26.0 if spinning else 1.2))
	if hovercraft.visible:
		for rotor in impellers:
			rotor.rotate_y(delta*(16.0 + 30.0*engine) + hovercraft_distance*1.5)
		_hover_time += delta
		var target := Vector3(lean.x, 0, lean.y)
		_lean_now = _lean_now.lerp(target, 1.0 - exp(-delta*6.0))
		hovercraft.rotation = Vector3(_lean_now.x, 0, _lean_now.z)
		# Lift fans never hold perfectly still; the hull floats on its cushion.
		hovercraft.position.y = sin(_hover_time*2.3)*.035 + sin(_hover_time*3.7)*.012
		wash.emitting = engine > .4
	if shuttle.visible:
		var target := Vector3(lean.x, 0, lean.y)
		_lean_now = _lean_now.lerp(target, 1.0 - exp(-delta*4.0))
		shuttle.rotation = Vector3(_lean_now.x, 0, _lean_now.z)
		for plume in exhaust:
			plume.visible = engine > .035
			plume.scale.y = .26 + .74*engine*(1.0 + .08*sin(Time.get_ticks_msec()*.05))
