extends RefCounted
## Night Observatory tool motion. Three families move differently:
##   hand   - picks: a raised wind-up, an accelerating chop, a rebound on contact and a
##            springy settle.
##   drill  - mechanical drills: brace against the body, thrust into the face, chatter
##            while cutting and back out. The bit spins up with the charge.
##   energy - laser, plasma and resonator: held level, recoil and muzzle climb on
##            release, and a glow that breathes with the charge and flashes on a shot.
## The helper only returns a pose. rig.gd applies it to the tool holder, so it works
## with the original meshes and with any model. Decorative parts are optional: glow
## meshes are found through a "glow" meta and a "Trigger" node, and both may be absent.

const ENERGY := ["laser_drill", "plasma_drill", "resonance_drill"]
const EQUIP_TIME := 0.42

var _equipped := ""
var _equip_age := 10.0
var _spin := 0.0
var _time := 0.0

static func family(id: String) -> String:
	if id in ENERGY:
		return "energy"
	if "drill" in id:
		return "drill"
	return "hand"

## Returns {"position", "rotation", "spin" (rad/s for the cutting head), "glow" (0..2+)}.
## rest/raised/struck are the rig's hand poses, as [position, rotation] pairs.
func pose(delta: float, id: String, charge: float, swing_age: float, heavy: bool, rest: Array, raised: Array, struck: Array) -> Dictionary:
	_time += delta
	if id != _equipped:
		_equipped = id
		_equip_age = 0.0
		_spin = 0.0
	_equip_age += delta
	var result: Dictionary
	match family(id):
		"energy": result = _energy(charge, swing_age, heavy, rest)
		"drill": result = _drill(charge, swing_age, heavy, rest)
		_: result = _hand(charge, swing_age, heavy, rest, raised, struck)
	# Every family draws the tool up from below the frame when it is equipped.
	var e := clampf(_equip_age/EQUIP_TIME, 0.0, 1.0)
	var lift := 1.0 - _back_out(e)
	result.position += Vector3(0.06, -0.30, 0.10)*lift
	result.rotation += Vector3(-0.85, 0.35, 0.45)*lift if family(id) == "hand" else Vector3(-0.35, 0.10, -0.55)*lift
	# The cutting head eases toward its target speed instead of jumping.
	_spin = lerpf(_spin, float(result.spin)*smoothstep(0.15, 1.0, e), 1.0 - exp(-delta*6.0))
	result.spin = _spin
	if family(id) == "energy":
		result.glow = float(result.glow)*smoothstep(0.35, 1.0, _equip_age/(EQUIP_TIME*1.9))
	return result

func _hand(charge: float, t: float, heavy: bool, rest: Array, raised: Array, struck: Array) -> Dictionary:
	var weight := 1.18 if heavy else 1.0
	# Holding the button draws the pick up and back; at full draw it trembles a little.
	var draw := ease(charge, 0.6)
	var pos: Vector3 = rest[0].lerp(raised[0], draw*0.85)
	var rot: Vector3 = rest[1].lerp(raised[1], draw*0.85)
	rot += Vector3(sin(_time*31.0), 0, cos(_time*27.0))*0.006*smoothstep(0.8, 1.0, charge)
	var hit_pos: Vector3 = struck[0]
	var hit_rot: Vector3 = struck[1]*weight + Vector3(-0.10, 0, 0)
	const CHOP := 0.07
	const BITE := 0.06
	const SETTLE := 0.42
	if t < CHOP:
		# Accelerates into the rock: slow at the top, fastest at contact.
		var k := pow(t/CHOP, 2.2)
		pos = pos.lerp(hit_pos, k)
		rot = rot.lerp(hit_rot, k)
	elif t < CHOP + BITE:
		# The head bites and rebounds once.
		var k := (t - CHOP)/BITE
		var bounce := sin(k*PI)*0.35*(1.0 - k)
		pos = hit_pos + Vector3(0.0, 0.02, 0.03)*bounce*weight
		rot = hit_rot + Vector3(0.22, 0.0, -0.05)*bounce*weight
	elif t < CHOP + BITE + SETTLE:
		var k := (t - CHOP - BITE)/SETTLE
		var spring := _spring(k, 2.6, 3.4)
		pos = hit_pos.lerp(pos, spring)
		rot = hit_rot.lerp(rot, spring)
	return {"position": pos, "rotation": rot, "spin": 0.0, "glow": 0.0}

func _drill(charge: float, t: float, heavy: bool, rest: Array) -> Dictionary:
	var pos: Vector3 = rest[0] + Vector3(-0.035, -0.005, 0.0)
	var rot: Vector3 = rest[1]*Vector3(0.4, 0.6, 0.4)
	# Bracing: the drill comes in under the arm and starts to hum.
	pos += Vector3(-0.02, 0.012, 0.045)*charge
	rot += Vector3(0.05, -0.03, 0.0)*charge
	var hum := 0.0025*charge
	var spin := 1.2 + 24.0*charge
	const THRUST := 0.06
	const CUT := 0.2
	const BACK := 0.34
	var push := Vector3(-0.01, -0.012, -0.095)*(1.25 if heavy else 1.0)
	if t < THRUST:
		var k := ease(t/THRUST, 0.4)
		pos += push*k
		spin = 34.0
	elif t < THRUST + CUT:
		# Chatter while the cutter is in the face, fading as it breaks through.
		var k := (t - THRUST)/CUT
		pos += push*(1.0 - 0.15*k)
		hum = 0.007*(1.0 - k) + 0.002
		rot += Vector3(0, 0, sin(_time*70.0)*0.03*(1.0 - k))
		spin = 34.0
	elif t < THRUST + CUT + BACK:
		var k := (t - THRUST - CUT)/BACK
		pos += push*0.85*(1.0 - _spring(k, 3.0, 2.0))
		spin = lerpf(34.0, spin, k)
	pos += Vector3(sin(_time*93.0), cos(_time*77.0), 0.0)*hum
	return {"position": pos, "rotation": rot, "spin": spin, "glow": 0.4 + 0.6*charge}

func _energy(charge: float, t: float, heavy: bool, rest: Array) -> Dictionary:
	# Energy tools are held level and nearer the line of sight.
	var pos: Vector3 = rest[0] + Vector3(-0.055, 0.025, 0.02)
	var rot: Vector3 = rest[1]*Vector3(0.15, 0.45, 0.3)
	pos += Vector3(-0.03, 0.02, -0.015)*charge
	var breathe := 0.5 + 0.5*sin(_time*(2.0 + 7.0*charge))
	var glow := 0.65 + 0.55*charge + 0.25*breathe*charge
	var spin := 0.6 + 7.0*charge
	const RECOIL := 0.05
	const SETTLE := 0.5
	var kick := 1.3 if heavy else 1.0
	if t < RECOIL:
		var k := ease(t/RECOIL, 0.3)
		pos += Vector3(0.0, 0.018, 0.075)*k*kick
		rot += Vector3(0.20, 0.0, 0.03)*k*kick
		glow = lerpf(glow, 2.6, k)
		spin = 16.0
	elif t < RECOIL + SETTLE:
		var k := (t - RECOIL)/SETTLE
		var back := 1.0 - _spring(k, 2.2, 4.0)
		pos += Vector3(0.0, 0.018, 0.075)*back*kick
		rot += Vector3(0.20, 0.0, 0.03)*back*kick
		glow = lerpf(2.6, glow, smoothstep(0.0, 0.6, k))
		spin = lerpf(16.0, spin, k)
	return {"position": pos, "rotation": rot, "spin": spin, "glow": glow}

## Applies a glow level to emissive parts that models list under the "glow" meta.
## Unknown or freed parts are skipped, so the original meshes are unaffected.
func apply_glow(holder: Node, level: float) -> void:
	for model in holder.get_children():
		for sub in model.get_children():
			_glow_model(sub, level)

func _glow_model(model: Node, level: float) -> void:
	if not model.has_meta("glow") or not (model is Node3D and model.visible):
		return
	for part in model.get_meta("glow"):
		if not is_instance_valid(part) or not part is MeshInstance3D or part.mesh == null:
			continue
		var mat := part.mesh.surface_get_material(0) as StandardMaterial3D
		if mat == null or not mat.emission_enabled:
			continue
		if not mat.has_meta("base_glow"):
			mat.set_meta("base_glow", mat.emission_energy_multiplier)
		mat.emission_energy_multiplier = float(mat.get_meta("base_glow"))*clampf(level, 0.0, 3.0)
	var trigger := model.find_child("Trigger", true, false) as Node3D
	if trigger:
		if not trigger.has_meta("rest"):
			trigger.set_meta("rest", trigger.position)
		trigger.position = Vector3(trigger.get_meta("rest")) + Vector3(0, 0, 0.008)*clampf(level - 0.4, 0.0, 1.0)

static func _back_out(x: float) -> float:
	var c := 1.6
	return 1.0 + (c + 1.0)*pow(x - 1.0, 3) + c*pow(x - 1.0, 2)

## A damped spring from 0 to 1 with a visible overshoot.
static func _spring(x: float, stiffness: float, damping: float) -> float:
	return 1.0 - exp(-damping*x)*cos(stiffness*PI*x)*(1.0 - x)
