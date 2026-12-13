extends RefCounted
## Camera-local motion consumes the rig's existing strike clock and mount.
const PICK_TIP := preload("res://solar/pilot/fieldworks/tool_model.gd").PICK_TIP
const READY_TIP := Vector3(.135,-.205,-.95)
const LIFT_TIP := Vector3(.105,.115,-.66)
const CONTACT_TIP := Vector3(0,0,-1.10)
const PICK_ANGLE := Vector3(.27,.52,-.025)
const LIFT_ANGLE := Vector3(.91,.52,-.025)
const CONTACT_ANGLE := Vector3(-.21,.52,-.025)
const MACHINE_REST := Vector3(.295,-.201,-.53)
const MACHINE_ANGLE := Vector3(.11,.40,-.07)
## The beak lands on the targeted rock when it is within arm's length and on
## the sight line at full extension when the face is further away.
const NEAREST_CONTACT := .62
const FURTHEST_CONTACT := 1.36
## How far the point sinks past the surface before the rock resists it.
const BITE := .022

static func contact_time(id: String) -> float:
	return .145 if id == "alloy_pick" else .129

var last_tool := ""
var last_swing := 10.0
var equip_age := 1.0
var phase := 0.0
var feed := 0.0
var spindle_speed := 0.0
var spindle_angle := 0.0
var from_tip := READY_TIP
var from_angle := PICK_ANGLE
## Distance along the sight to the struck face, set when a stroke begins.
var contact_depth := -CONTACT_TIP.z
## Rises from 0 to 1 when the pilot is sprinting, lowering the tool to the hip.
var run_pose := 0.0
## Cutter temperature, 0 cold to 1 glowing; rises under load and cools at rest.
var heat := 0.0

static func depth_for(distance: float) -> float:
	return clampf(distance-.015,NEAREST_CONTACT,FURTHEST_CONTACT)

func contact_tip() -> Vector3:
	return Vector3(0,0,-contact_depth)

func apply(tool: Node3D, head: Node3D, id: String, delta: float, strike_time: float, heavy: bool,
		charge: float, walk: float, speed: float, grounded: bool, thrust: float) -> void:
	var powered := "drill" in id
	var rest := MACHINE_REST if powered else READY_TIP - Basis.from_euler(PICK_ANGLE)*PICK_TIP
	var angle := MACHINE_ANGLE if powered else PICK_ANGLE
	if id != last_tool:
		heat = 0.0
		equip_age = 0.0
		feed = 0.0
		spindle_speed = 0.0
		spindle_angle = 0.0
		last_tool = id
	if strike_time < last_swing:
		from_tip = tool.transform * PICK_TIP
		from_angle = tool.rotation
	last_swing = strike_time
	equip_age += delta
	phase = fmod(phase + delta,3600.0)
	var pos := rest
	var rot := angle
	var sway := 1.0
	if powered:
		# The bearing assembly takes the blow axially. Heavy cutters have
		# a stronger reaction at the handle than the precision laser.
		var impulse := exp(-strike_time*12.0)
		var weight := 1.4 if id in ["industrial_drill","resonance_drill"] else 1.0
		var demand := clampf(maxf(charge*1.7,exp(-strike_time*3.5)),0.0,1.0)
		feed = lerpf(feed,demand,1.0-exp(-delta*(19.0 if demand>feed else 7.0)))
		# Advance the stock in line with the spindle, drawing the bit towards
		# the sight under sustained load. Only the chuck spins in the bearing.
		rot = rot.lerp(Vector3(.19,.48,-.07),feed)
		pos = pos.lerp(Vector3(.220,-.116,-.70),feed)
		# Counter-torque winds the housing against the pilot's grip as
		# the bit bites. The wrist springs back before the next contact.
		var torque := exp(-strike_time*16.0)*sin(strike_time*34.0)
		rot.z += signf(spindle_speed)*(.026*feed+.080*weight*torque)
		var recoil := impulse*sin(minf(strike_time*39.0,PI*2.0))
		pos += Vector3(0,.002,.028)*recoil*weight
		rot.x += .022*recoil*weight
		pos.y += sin(spindle_angle*4.0)*.002*feed
		var rate := .55 if feed > heat else .30
		heat = clampf(heat + (feed*.95-heat)*delta*rate,0.0,1.0)
		if head:
			_spindle(head,id,delta,strike_time,charge)
		if heavy:
			pos.z += impulse*.022
	else:
		# Animate the beak in camera space. Pitch is the wrist hinge; yaw stays
		# fixed through the stroke. Solving the handle around the beak also keeps
		# the contact on the sight when the grip and model proportions change.
		var impact := contact_time(id)
		var lift_end := impact*.42
		var alloy := id == "alloy_pick"
		var contact := contact_tip()
		# A nearer face shortens the stroke, so the lift and drive arcs are
		# scaled with the reach rather than ending in front of the rock.
		var reach := contact_depth/-CONTACT_TIP.z
		# Pin the contact to the sight even when jetting, walking or
		# starting a swing before an equipment change has settled.
		sway = smoothstep(.038,.114,absf(strike_time-impact))
		var lift := LIFT_TIP*Vector3(1,1,lerpf(1.0,reach,.55)) + Vector3.UP*(.019 if heavy else 0.0)
		var tip := READY_TIP.lerp(lift,charge*.42)
		rot = PICK_ANGLE.lerp(LIFT_ANGLE,charge*.42)
		if strike_time < lift_end:
			# Anticipation: the wrist cocks back and up before the drive.
			var pull := smoothstep(0.0,lift_end,strike_time)
			tip = from_tip.lerp(lift,pull) + Vector3(0,.012,.018)*sin(pull*PI)
			rot = from_angle.lerp(LIFT_ANGLE,pull)
		elif strike_time < impact:
			# Acceleration: slow off the top, fastest just before contact.
			var t := (strike_time-lift_end)/(impact-lift_end)
			var drive := t*t*(1.15-.15*t)
			tip = lift.lerp(contact,drive) + Vector3.UP*(.025*sin(t*PI))
			rot = LIFT_ANGLE.lerp(CONTACT_ANGLE,drive)
		else:
			# Contact: the point bites a little past the surface and the rock
			# holds it with a short tremor. Then it breaks free before the
			# wrist falls back. The heavier alloy head settles a little later.
			var since := strike_time-impact
			var seat := .046 if alloy else .036
			var bite := BITE*(1.0+(.35 if heavy else 0.0))*smoothstep(.006,.018,since)*(1.0-smoothstep(seat,seat+.05,since))
			var tremor := exp(-since*34.0)*sin(since*96.0)
			var age := maxf(0.0,since-seat)
			var speed_factor := 11.8 if alloy else 13.6
			var release := 1.0-exp(-age*speed_factor)*(1.0+age*speed_factor)
			var tug := sin(PI*release)
			tip = (contact+Vector3.FORWARD*bite).lerp(tip,release) + Vector3(0,.062,.103)*tug
			rot = CONTACT_ANGLE.lerp(rot,release)
			rot.x += .128*tug + .056*exp(-age*25.0)*sin(age*76.0)
			rot.z += (.073 if alloy else .05)*tug + .012*tremor*(1.0-release)
		pos = tip - Basis.from_euler(rot)*PICK_TIP
	# The incoming tool rises from below the grip and settles into its latch.
	var draw_t := clampf(equip_age/.32,0.0,1.0)
	var draw := (1.0-smoothstep(0.0,1.0,draw_t))*sway
	var click := sin(draw_t*PI*2.0)*sin(draw_t*PI)*.014
	pos += Vector3(.072,-.19,.075)*draw + Vector3.UP*click*sway
	rot += Vector3(-.28,.19,.32)*draw
	# Sprinting carries the tool low and across the body, clear of the view.
	var running := 1.0 if grounded and speed > 6.4 and strike_time > .5 else 0.0
	run_pose = lerpf(run_pose,running,1.0-exp(-delta*(7.0 if running > run_pose else 11.0)))
	pos += Vector3(.035,-.075,.07)*run_pose*sway
	rot += Vector3(-.30,.16,.22)*run_pose*sway
	var step_size := minf(speed*.0021,.014)*sway if grounded else 0.0
	var breath := sin(phase*1.65)*.0025*sway
	pos += Vector3(cos(walk)*step_size,sin(walk*2.0)*step_size*.66+breath,0.0)
	if not grounded:
		pos += Vector3(.018,-.020,.024)*thrust*sway
		rot.z += .070*thrust*sway
	tool.position = pos
	tool.rotation = rot+Vector3(0,0,sin(walk)*step_size*1.2)

func _spindle(head: Node3D,id: String,delta: float,age: float,charge: float) -> void:
	# Tool families can mount their cutter at different depths along the barrel.
	if not head.has_meta(&"fieldworks_spindle_rest_z"):
		head.set_meta(&"fieldworks_spindle_rest_z",head.position.z)
	var drive := maxf(charge,exp(-age*8.5))
	# Radians per second. The bit idles under power and accelerates under load.
	var target_speed := 3.7 + drive*17.5
	match id:
		"bore_drill": target_speed = 4.8 + drive*22.0
		"industrial_drill": target_speed = 2.7 + drive*13.0
		"prism_drill": target_speed = 2.2 + drive*6.5
		"laser_drill": target_speed = 2.0 + drive*8.0
		"plasma_drill": target_speed = 2.4 + drive*9.0
		"resonance_drill": target_speed = -(2.5 + drive*7.5)
	spindle_speed = lerpf(spindle_speed,target_speed,1.0-exp(-delta*(10.0 if drive>.15 else 4.4)))
	spindle_angle = fmod(spindle_angle+spindle_speed*delta,TAU)
	head.rotation.z = spindle_angle
	var travel := -.013*drive
	if id in ["laser_drill","plasma_drill"]:
		travel = -.027*exp(-age*10.0)*sin(minf(age*36.0,PI))
	elif id == "industrial_drill":
		travel += sin(spindle_angle*3.0)*drive*.005
	head.position.z = float(head.get_meta(&"fieldworks_spindle_rest_z")) + travel

