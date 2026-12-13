extends Node3D
## Flight hardware is built in local coordinates with the nose facing -Z.

const ToolModel = preload("res://solar/pilot/fieldworks/tool_model.gd")
const PistolModel = preload("res://solar/pilot/fieldworks/pistol_model.gd")
const PISTOL_REST := Vector3(.17,-.16,-.36)
## Toe the pistol in a little so its muzzle points at the crosshair.
const PISTOL_YAW := .1
var sleeve: Node3D
var tool: Node3D
var hovercraft: Node3D
var shuttle: Node3D
var pick: Node3D
var drill: Node3D
var _models := {}
var _current_model: Node3D
var _active_head: Node3D
var _housing: MeshInstance3D
var impellers: Array[Node3D] = []
var fan_jets: Array[Node3D] = []
var ground_clearance := INF
var hull_meshes: Array[Node]
var hull_fade := -1.0
var held_charge: MeshInstance3D
var exhaust: Array[Node3D] = []
var elevons: Array[Node3D] = []
var pack_jets: Array[Node3D] = []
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
var _flight_clock := 0.0
var _throttle := 0.0
var _charge_draw := 0.0
var _charge := 0.0
var wash: CPUParticles3D
var dust: GPUParticles3D
var equipment := "pick"
## The arc pistol, shown in place of the mining tool while it is drawn.
var pistol: Node3D
var _kick := 0.0
var _on_foot := true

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
	held_charge = preload("res://solar/pilot/fieldworks/flux_charge.tscn").instantiate()
	camera.add_child(held_charge)
	held_charge.position = Vector3(.24,-.21,-.54)
	held_charge.rotation = Vector3(-.30,.12,-.22)
	pistol = PistolModel.assemble(bronze, steel, graphite, turquoise)
	camera.add_child(pistol)
	pistol.position = PISTOL_REST
	pistol.hide()
	held_charge.hide()
	_make_suit_thrusters(camera)
	_make_dust(camera)
	_make_headlamp(camera)
	_make_weather(camera)
	hovercraft = Node3D.new()
	hovercraft.name = "Skimrunner"
	add_child(hovercraft)
	_make_hovercraft()
	hull_meshes = hovercraft.find_children("*","MeshInstance3D",true,false)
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
	drill = Node3D.new()
	tool.add_child(pick)
	tool.add_child(drill)
	equip("pick")

# The length changes around the nozzle lip, so the base of a spooling jet
# always touches its engine, including during ignition and shutdown.
func _jet(parent: Node3D, nozzle: Vector3, direction: Vector3, length: float, radius: float) -> Node3D:
	var axis := Node3D.new()
	parent.add_child(axis)
	axis.position = nozzle
	axis.quaternion = Quaternion(Vector3.UP,direction)
	_strut(axis,Vector3.ZERO,Vector3.UP*length,radius,radius*.035,exhaust_material,12)
	return axis

func _make_hovercraft() -> void:
	# A low split-nose skiff with four horizontal, powered ducted fans.
	_shell(hovercraft,Vector3.ZERO,[Vector3(.18,.11,-1.43),Vector3(.52,.23,-.60),Vector3(.60,.28,.80),Vector3(.51,.19,1.29)],bronze)
	_shell(hovercraft,Vector3(0,.18,-.06),[Vector3(.23,.04,-.74),Vector3(.40,.29,-.04),Vector3(.40,.30,.49),Vector3(.31,.09,.82)],glass)
	_box(hovercraft,Vector3(0,.45,.31),Vector3(.47,.055,.46),enamel)
	for side in [-1.0,1.0]:
		for z in [-.78,.79]:
			var hub := Vector3(side*.91,-.08,z)
			_strut(hovercraft,Vector3(side*.36,-.05,z*.63),hub,.073,.095,steel)
			var swivel := Node3D.new()
			hovercraft.add_child(swivel)
			swivel.position = hub
			_strut(hovercraft,hub-Vector3.RIGHT*.16,hub+Vector3.RIGHT*.16,.068,.068,bronze,8)
			var duct := TorusMesh.new()
			duct.inner_radius = .29
			duct.outer_radius = .46
			duct.rings = 24
			duct.ring_segments = 8
			_part(swivel,duct,Vector3.ZERO,graphite)
			var lip := TorusMesh.new()
			lip.inner_radius = .345
			lip.outer_radius = .37
			lip.rings = 24
			lip.ring_segments = 6
			_part(swivel,lip,Vector3.UP*.07,turquoise)
			var rotor := Node3D.new()
			swivel.add_child(rotor)
			impellers.append(rotor)
			for blade_index in 4:
				var angle := blade_index * TAU/4.0
				var blade := _box(rotor,Vector3(.17,0,0).rotated(Vector3.UP,angle),Vector3(.27,.025,.09),steel)
				blade.rotation.y = angle
			_strut(swivel,Vector3.DOWN*.055,Vector3.UP*.078,.082,.094,bronze,12)
			fan_jets.append(_jet(swivel,Vector3.DOWN*.09,Vector3.DOWN,.65,.18))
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

## A few motes hang in the air around the pilot underground. They drift in
## world space, so walking through them shows the cave's depth.
func _make_dust(camera: Camera3D) -> void:
	dust = GPUParticles3D.new()
	dust.name = "CaveDust"
	dust.amount = 48
	dust.lifetime = 7.0
	dust.preprocess = 3.0
	dust.local_coords = false
	dust.emitting = false
	dust.visible = false
	dust.position = Vector3(0,0,-1.8)
	dust.visibility_aabb = AABB(Vector3(-4,-4,-4),Vector3(8,8,8))
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(2.6,1.6,2.2)
	motion.direction = Vector3(0,1,0)
	motion.spread = 180.0
	motion.gravity = Vector3.ZERO
	motion.initial_velocity_min = .02
	motion.initial_velocity_max = .09
	motion.damping_min = .0
	motion.damping_max = .02
	motion.scale_min = .6
	motion.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0,Color(1.0,.86,.7,0.0))
	ramp.set_color(1,Color(1.0,.86,.7,0.0))
	ramp.add_point(.2,Color(1.0,.88,.74,.55))
	ramp.add_point(.75,Color(1.0,.88,.74,.4))
	var fade := GradientTexture1D.new()
	fade.gradient = ramp
	motion.color_ramp = fade
	dust.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2(.022,.022)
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
	dust.draw_pass_1 = quad
	camera.add_child(dust)

var headlamp: SpotLight3D
var _lamp_level := 0.0
var _lamp_target := 0.0
var weather: GPUParticles3D
var _weather_motion: ParticleProcessMaterial
var _weather_mat: StandardMaterial3D

## A helmet lamp that wakes up under rock. It lights the cut, throws shadows
## from the tool on High and Ultra, and draws beams through cave haze.
func _make_headlamp(camera: Camera3D) -> void:
	headlamp = SpotLight3D.new()
	headlamp.name = "Headlamp"
	headlamp.position = Vector3(.12,.10,.05)
	headlamp.light_color = Color("#fff0d8")
	headlamp.spot_range = 17.0
	headlamp.spot_angle = 33.0
	headlamp.spot_angle_attenuation = 1.6
	headlamp.spot_attenuation = .9
	headlamp.light_energy = 0.0
	headlamp.light_volumetric_fog_energy = 1.4
	headlamp.light_specular = .45
	headlamp.shadow_enabled = true
	headlamp.shadow_bias = .06
	headlamp.visible = false
	camera.add_child(headlamp)

## level 0..1 fades the lamp; shadows follow the graphics setting.
func set_headlamp(level: float, shadows: bool) -> void:
	if headlamp == null: return
	_lamp_target = clampf(level,0.0,1.0)
	headlamp.shadow_enabled = shadows

func _update_headlamp(delta: float) -> void:
	if headlamp == null: return
	_lamp_level = move_toward(_lamp_level,_lamp_target,delta*(1.6 if _lamp_target > _lamp_level else .9))
	headlamp.visible = _lamp_level > .01
	headlamp.light_energy = 2.4*_lamp_level*_lamp_level*(3.0-2.0*_lamp_level)

## Wind-borne particles use world-space acceleration, tangent to the globe
## for gusts and along the local vertical for snowfall and rising spores.
func _make_weather(camera: Camera3D) -> void:
	weather = GPUParticles3D.new()
	weather.name = "SurfaceWeather"
	weather.amount = 140
	weather.lifetime = 4.0
	weather.preprocess = 2.0
	weather.local_coords = false
	weather.emitting = false
	weather.visible = false
	weather.position = Vector3(0,.2,-3.0)
	weather.visibility_aabb = AABB(Vector3(-12,-8,-12),Vector3(24,16,24))
	weather.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_weather_motion = ParticleProcessMaterial.new()
	_weather_motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_weather_motion.emission_box_extents = Vector3(7.0,2.6,5.0)
	_weather_motion.direction = Vector3(1,0,0)
	_weather_motion.spread = 25.0
	_weather_motion.initial_velocity_min = .2
	_weather_motion.initial_velocity_max = .6
	_weather_motion.scale_min = .5
	_weather_motion.scale_max = 1.5
	_weather_motion.turbulence_enabled = true
	_weather_motion.turbulence_noise_strength = .6
	_weather_motion.turbulence_noise_scale = 3.0
	var ramp := Gradient.new()
	ramp.set_color(0,Color(1,1,1,0))
	ramp.add_point(.15,Color(1,1,1,.6))
	ramp.add_point(.8,Color(1,1,1,.45))
	ramp.set_color(ramp.get_point_count()-1,Color(1,1,1,0))
	var fade := GradientTexture1D.new()
	fade.gradient = ramp
	_weather_motion.color_ramp = fade
	weather.process_material = _weather_motion
	var quad := QuadMesh.new()
	quad.size = Vector2(.05,.022)
	_weather_mat = StandardMaterial3D.new()
	_weather_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_weather_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_weather_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_weather_mat.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	var falloff := Gradient.new()
	falloff.set_color(0,Color.WHITE)
	falloff.set_color(1,Color(1,1,1,0))
	dot.gradient = falloff
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(.5,.5)
	dot.fill_to = Vector2(.5,0)
	_weather_mat.albedo_texture = dot
	quad.material = _weather_mat
	weather.draw_pass_1 = quad
	camera.add_child(weather)

# Reduce the actual emitter pool, not just the visible fraction, on
# low-power settings. Only a preset change should restart particles.
const WEATHER_BUDGET := [32,76,140,196,110]
const DUST_BUDGET := [14,26,48,64,36]


func set_weather_quality(value: int) -> void:
	var quality := clampi(value,0,4)
	if weather != null and weather.amount != WEATHER_BUDGET[quality]:
		weather.amount = WEATHER_BUDGET[quality]
		weather.preprocess = .5 if quality == 0 else 2.0
		_weather_motion.turbulence_enabled = quality >= 2
	if dust != null and dust.amount != DUST_BUDGET[quality]:
		dust.amount = DUST_BUDGET[quality]
		dust.preprocess = .5 if quality == 0 else 3.0


func set_weather(tint: Color, density: float, wind: Vector3) -> void:
	if weather == null: return
	var on := density > .01
	if weather.emitting != on:
		weather.emitting = on
		weather.visible = on
	if not on: return
	weather.amount_ratio = clampf(density,0.0,1.0)
	_weather_mat.albedo_color = tint
	_weather_motion.gravity = wind

## Shows the drifting cave motes while the pilot is under rock.
func set_dust(underground: bool, density := 1.0) -> void:
	if dust == null: return
	dust.amount_ratio = clampf(.79*density,0.0,1.0)
	if dust.emitting == underground:
		return
	dust.emitting = underground
	dust.visible = underground

func _make_suit_thrusters(camera: Camera3D) -> void:
	suit_thrusters = Node3D.new()
	camera.add_child(suit_thrusters)
	suit_thrusters.visible = false
	for side in [-1.0,1.0]:
		var nozzle := Vector3(side*.39,-.28,-.46)
		var direction := Vector3(side*.25,-1.0,-.14).normalized()
		_strut(suit_thrusters,nozzle-direction*.055,nozzle,.033,.047,graphite)
		_strut(suit_thrusters,nozzle,nozzle+direction*.015,.047,.043,bronze)
		pack_jets.append(_jet(suit_thrusters,nozzle+direction*.015,direction,.29,.039))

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
		var bell := Node3D.new()
		shuttle.add_child(bell)
		bell.position = pod + Vector3.BACK*1.15
		_strut(bell,Vector3.ZERO,Vector3.BACK*.13,.205,.24,steel,12)
		_strut(bell,Vector3.BACK*.13,Vector3.BACK*.145,.188,.187,turquoise,12)
		exhaust.append(_jet(bell,Vector3.BACK*.147,Vector3.BACK,1.46,.173))
		var tab := Node3D.new()
		shuttle.add_child(tab)
		tab.position = Vector3(side*.99,.00,1.49)
		_shell(tab,Vector3.ZERO,[Vector3(.33,.045,-.035),Vector3(.38,.043,.080),Vector3(.31,.017,.35)],enamel)
		elevons.append(tab)
		var fin := _shell(shuttle,Vector3(side*.65,.39,1.28),[Vector3(.04,.07,-.56),Vector3(.078,.42,.30),Vector3(.055,.42,.58)],bronze)
		fin.rotation.z = -side*.39
		_box(shuttle,Vector3(side*.44,.458,.61),Vector3(.064,.028,.72),graphite)
		_box(shuttle,pod+Vector3(0,.17,-.93),Vector3(.088,.048,.22),warm)
		_box(shuttle,Vector3(side*.44,.33,1.87),Vector3(.105,.058,.285),bronze)
		_box(shuttle,Vector3(side*.39,-.18,2.102),Vector3(.073,.047,.052),turquoise)
		for k in range(3):
			_box(shuttle,pod+Vector3(0,.265,.49+k*.17),Vector3(.24,.036,.047),steel)

func set_mode(value: String) -> void:
	_throttle = 0.0
	_lean_now = Vector3.ZERO
	ground_clearance = INF
	held_charge.hide()
	_on_foot = value == "foot"
	tool.visible = _on_foot
	pistol.hide()
	hovercraft.visible = value == "hovercraft"
	shuttle.visible = value == "shuttle"
	if wash:
		wash.emitting = false
	suit_thrusters.visible = false

## Swaps the mining tool for the arc pistol (on foot only).
func show_pistol(on: bool) -> void:
	pistol.visible = _on_foot and on
	tool.visible = _on_foot and not on

## Recoil for one shot.
func kick() -> void:
	_kick = 1.0

func equip(value: String) -> void:
	equipment = value
	drill.visible = "drill" in value
	pick.visible = not drill.visible
	if _current_model:
		_current_model.visible = false
	if not _models.has(value):
		var builder := ToolModel.new()
		var model := builder.assemble(value)
		if sleeve == null:
			sleeve = builder.make_sleeve()
			tool.get_parent().add_child(sleeve)
		var mount := drill if drill.visible else pick
		mount.add_child(model)
		_models[value] = model
	_current_model = _models[value]
	_current_model.visible = true
	_active_head = _current_model.get_node("Spindle")
	_housing = _current_model.get_node_or_null("Housing")

func set_mining_view(downward: float) -> void:
	# Keep the overhead cutter sight clear as the camera crosses the roof.
	var fade := smoothstep(.68,.95,downward)
	if is_equal_approx(fade,hull_fade): return
	hull_fade = fade
	for part: MeshInstance3D in hull_meshes:
		part.visible = fade < .995
		part.transparency = fade

## distance is how far the struck face is along the sight; negative keeps
## the default arm extension.
func swing(heavy := false, distance := -1.0) -> void:
	swing_time = 0.0
	swing_heavy = heavy
	tool_motion.contact_depth = -tool_motion.CONTACT_TIP.z if distance < 0.0 else tool_motion.depth_for(distance)

var tool_motion := preload("res://solar/pilot/fieldworks/tool_motion.gd").new()

## charge (0..1) raises the tool while the mine button is held between strikes.
func animate(delta: float, speed: float, grounded: bool, engine: float, hovercraft_distance: float, charge := 0.0) -> void:
	if not is_zero_approx(engine) or not is_zero_approx(_throttle):
		_throttle = lerpf(_throttle,engine,1.0-exp(-delta*(9.0 if engine>_throttle else 5.0)))
	_flight_clock = fmod(_flight_clock+delta,3600.0)
	swing_time += delta
	_update_headlamp(delta)
	walking_phase += delta * minf(speed, 8.0) * (1.65 if grounded else 0.16)
	_charge = lerpf(_charge, charge, 1.0 - exp(-delta*9.0))
	if held_charge.visible:
		_charge_draw = minf(1.0,_charge_draw+delta*4.8)
		var lowered := 1.0-smoothstep(0.0,1.0,_charge_draw)
		var stride := minf(speed*.0018,.012) if grounded else 0.0
		held_charge.position = Vector3(.24,-.21,-.54)+Vector3(.04,-.14,.09)*lowered
		held_charge.position.y += sin(walking_phase*2.0)*stride
		held_charge.rotation = Vector3(-.30,.12,-.22)+Vector3(-.36,.12,.24)*lowered
	else:
		_charge_draw = 0.0
	sleeve.visible = tool.visible
	if pistol.visible:
		_kick = maxf(0.0, _kick - delta * 7.0)
		var sway := sin(walking_phase * 2.0) * minf(speed * .0016, .01) if grounded else 0.0
		pistol.position = PISTOL_REST + Vector3(0, sway + _kick * .015, _kick * .05)
		pistol.rotation = Vector3(_kick * .32, PISTOL_YAW, 0)
	if _on_foot:
		# The jetpack burns whatever is in hand: pick, charge or pistol.
		suit_thrusters.visible = _throttle > .025
		for plume in pack_jets:
			plume.scale.y = .16 + _throttle*(.88+.05*sin(_flight_clock*33.0))
	if tool.visible:
		tool_motion.apply(tool,_active_head,equipment,delta,swing_time,swing_heavy,_charge,
				walking_phase,speed,grounded,engine)
		if _housing:
			_housing.set_instance_shader_parameter(&"motor_load",tool_motion.feed)
			var cutter := _active_head.get_node_or_null("WorkingHead") as MeshInstance3D
			if cutter:
				cutter.set_instance_shader_parameter(&"heat",tool_motion.heat)
				cutter.set_instance_shader_parameter(&"motor_load",tool_motion.feed)
		var wrist := tool.transform * ToolModel.wrist(equipment)
		var arm := Vector3(.64,-.54,-.12) - wrist
		var sleeve_basis := Basis.looking_at(-arm,Vector3.UP) * Basis.from_scale(Vector3(1.0,1.0,arm.length()))
		sleeve.transform = Transform3D(sleeve_basis,wrist)
	if hovercraft.visible:
		_lean_now = _lean_now.lerp(Vector3(lean.x,0,lean.y),1.0-exp(-delta*6.0))
		hovercraft.rotation = _lean_now
		hovercraft.position.y = sin(_flight_clock*2.3)*.035 + sin(_flight_clock*3.7)*.012
		for i in impellers.size():
			var swivel := impellers[i].get_parent_node_3d()
			var side := signf(swivel.position.x)
			var end := signf(swivel.position.z)
			var balance := -side*_lean_now.z + end*_lean_now.x
			swivel.rotation = Vector3(_lean_now.x*1.15,0,_lean_now.z*.85)
			swivel.position.y = -.08 + clampf(balance*.19,-.055,.055)
			var fan_power := clampf(.28 + _throttle*.78 + balance*.68,.19,1.18)
			var direction := 1.0 if i in [0,3] else -1.0
			impellers[i].rotate_y(direction*(delta*(12.0+32.0*fan_power)+hovercraft_distance*1.5))
			fan_jets[i].scale.y = fan_power*(1.0+.045*sin(_flight_clock*23.0+i*1.7))
		# The suspension already probes the ground. Wash originates there and
		# disappears when the pilot flies over a deep shaft or climbs out of reach.
		wash.emitting = ground_clearance < 2.3 and _throttle > .29
		if wash.emitting:
			wash.global_position = global_position - global_basis.y*maxf(.1,ground_clearance-.12)
			wash.gravity = -global_basis.y*1.5
	if shuttle.visible:
		_lean_now = _lean_now.lerp(Vector3(lean.x,0,lean.y),1.0-exp(-delta*4.0))
		shuttle.rotation = _lean_now
		for i in exhaust.size():
			var plume := exhaust[i]
			var bell := plume.get_parent_node_3d()
			var side := signf(bell.position.x)
			bell.rotation = Vector3(-_lean_now.x*.9,-_lean_now.z*.43,0)
			elevons[i].rotation.x = clampf(-_lean_now.x*1.45 + side*_lean_now.z*.93,-.48,.48)
			plume.visible = _throttle > .028
			var beat := 1.0 + .05*sin(_flight_clock*26.0+i*1.7)
			plume.scale.y = maxf(.05,_throttle*(1.0-side*_lean_now.z*.25)*beat)
