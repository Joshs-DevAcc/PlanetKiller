extends RefCounted
## Camera-local motion consumes the rig's existing strike clock and mount.
const PICK_REST := Vector3(.33,-.245,-.55)
const PICK_ANGLE := Vector3(-.10,-.65,-.10)
const MACHINE_REST := Vector3(.335,-.218,-.55)
const MACHINE_ANGLE := Vector3(.065,.23,-.09)
# Camera-local end of the tapered forging in tool_model._pick().
const PICK_TIP := Vector3(-.337,.083,-.215)
const CONTACT_ANGLE := Vector3(.36,-.87,-.12)

static func contact_time(id: String) -> float:
	return .083 if id == "alloy_pick" else .075
var last_tool := ""
var last_swing := 10.0
var equip_age := 1.0
var phase := 0.0
var spindle_speed := 0.0
var spindle_angle := 0.0
var from_pos := PICK_REST
var from_angle := PICK_ANGLE

func apply(tool: Node3D, head: Node3D, id: String, delta: float, strike_time: float, heavy: bool,
		charge: float, walk: float, speed: float, grounded: bool, thrust: float) -> void:
	var powered := "drill" in id
	var rest := MACHINE_REST if powered else PICK_REST
	var angle := MACHINE_ANGLE if powered else PICK_ANGLE
	if id != last_tool:
		equip_age = 0.0
		spindle_speed = 0.0
		spindle_angle = 0.0
		last_tool = id
	if strike_time < last_swing:
		from_pos = tool.position
		from_angle = tool.rotation
	last_swing = strike_time
	equip_age += delta
	phase = fmod(phase + delta,3600.0)
	var pos := rest
	var rot := angle
	if powered:
		# The bearing assembly takes the blow axially. Heavy cutters have
		# a stronger reaction at the handle than the precision laser.
		var impulse := exp(-strike_time*12.0)
		var weight := 1.4 if id in ["industrial_drill","resonance_drill"] else 1.0
		var recoil := impulse*sin(minf(strike_time*39.0,PI*2.0))
		pos += Vector3(.007,.008,.046)*recoil*weight
		rot += Vector3(.11,-.026,.046)*recoil*weight
		pos += Vector3(-.012,.003,-.075)*maxf(charge,impulse)
		pos.y += sin(spindle_angle*4.0)*.003*impulse
		if head:
			_spindle(head,id,delta,strike_time,charge)
		if heavy:
			pos.z += impulse*.022
	else:
		# An interrupted recovery starts the next strike from the last
		# visible hand position, even on rapidly upgraded picks.
		pos += Vector3(.037,.078,.055)*charge
		rot += Vector3(.48,.19,-.17)*charge
		var impact := contact_time(id)
		var contact := CONTACT_ANGLE + (Vector3(-.12,.035,.035) if heavy else Vector3.ZERO)
		var contact_pos := Vector3(0,0,-.88) - Basis.from_euler(contact) * PICK_TIP
		if strike_time < impact:
			var t := clampf(strike_time/impact,0.0,1.0)
			var drive := t*t*(3.0-2.0*t)
			pos = from_pos.lerp(contact_pos,drive) + Vector3.UP*.045*sin(t*PI)
			rot = from_angle.lerp(contact,drive)
		else:
			var age := maxf(0.0,strike_time-impact-.034)
			var settle := exp(-age*13.0)*cos(age*13.8)
			pos += (contact_pos-pos)*settle
			rot += (contact-rot)*settle
	# The incoming tool rises from below the grip and settles into its latch.
	var draw_t := clampf(equip_age/.32,0.0,1.0)
	var draw := 1.0-smoothstep(0.0,1.0,draw_t)
	var click := sin(draw_t*PI*2.0)*sin(draw_t*PI)*.014
	pos += Vector3(.072,-.19,.075)*draw + Vector3.UP*click
	rot += Vector3(-.28,.19,.32)*draw
	var step_size := minf(speed*.0021,.014) if grounded else 0.0
	var breath := sin(phase*1.65)*.0025
	pos += Vector3(cos(walk)*step_size,sin(walk*2.0)*step_size*.66+breath,0.0)
	if not grounded:
		pos += Vector3(.018,-.020,.024)*thrust
		rot.z += .070*thrust
	tool.position = pos
	tool.rotation = rot+Vector3(0,0,sin(walk)*step_size*1.2)

func _spindle(head: Node3D,id: String,delta: float,age: float,charge: float) -> void:
	# Tool families can mount their cutter at different depths along the barrel.
	if not head.has_meta(&"fieldworks_spindle_rest_z"):
		head.set_meta(&"fieldworks_spindle_rest_z",head.position.z)
	var drive := maxf(charge,exp(-age*8.5))
	var target_speed := 0.0
	match id:
		"auger_drill": target_speed = drive*17.5
		"bore_drill": target_speed = drive*29.0
		"industrial_drill": target_speed = drive*13.0
		"prism_drill": target_speed = drive*5.5
		"resonance_drill": target_speed = -drive*7.5
	spindle_speed = lerpf(spindle_speed,target_speed,1.0-exp(-delta*(10.0 if drive>.15 else 4.4)))
	spindle_angle = fmod(spindle_angle+spindle_speed*delta,TAU)
	head.rotation.z = spindle_angle
	var travel := -.013*drive
	if id in ["laser_drill","plasma_drill"]:
		travel = -.027*exp(-age*10.0)*sin(minf(age*36.0,PI))
	elif id == "industrial_drill":
		travel += sin(spindle_angle*3.0)*drive*.005
	head.position.z = float(head.get_meta(&"fieldworks_spindle_rest_z")) + travel

