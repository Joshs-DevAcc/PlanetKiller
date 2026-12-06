extends Node3D
## The grappling hook. G fires a claw along the view; if it bites rock or a
## structure within grapple_range, the winch reels the pilot in a straight line to
## the point, then holds them there with no gravity. G again (or Space) lets go.
##
## The anchor is stored relative to its world's centre, so it rides along as the
## worlds orbit, exactly like the pilot's own surface anchor. If something blocks
## the line of travel the pilot stops where they are and hangs.

## Arrival distance from the anchor, in metres.
const ARRIVE := 0.35
## Seconds without getting closer before a blocked reel turns into a hang.
const STALL_TIME := 0.35
## How far off the surface the pilot's centre ends up: about half the suit's
## height, so a hook on a ledge top leaves them standing on it.
const STANDOFF := 0.9
## Seconds the claw takes to fly out (visual only; the reel starts at once).
const THROW_TIME := 0.12

var attached := false
var hanging := false

var _pilot
var _body := -1
var _anchor_local := Vector3.ZERO
var _claw_local := Vector3.ZERO
var _claw_normal := Vector3.UP
var _best := INF
var _stall := 0.0
var _throw := 1.0
var _rope: MeshInstance3D
var _claw: Node3D

func setup(pilot) -> void:
	_pilot = pilot
	name = "Grapple"
	var cable := StandardMaterial3D.new()
	cable.albedo_color = Color("2b3a44")
	cable.metallic = .6
	cable.roughness = .45
	cable.emission_enabled = true
	cable.emission = Color("63dfda")
	cable.emission_energy_multiplier = .35
	_rope = MeshInstance3D.new()
	var line := CylinderMesh.new()
	line.top_radius = .008
	line.bottom_radius = .008
	line.height = 1.0
	line.radial_segments = 6
	line.rings = 1
	line.material = cable
	_rope.mesh = line
	_rope.top_level = true
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rope.hide()
	add_child(_rope)
	_claw = _build_claw(cable)
	_claw.top_level = true
	_claw.hide()
	add_child(_claw)

func _build_claw(cable: Material) -> Node3D:
	var claw := Node3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("cd8050")
	brass.metallic = .7
	brass.roughness = .35
	var hub := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = .07
	ball.height = .14
	ball.radial_segments = 8
	ball.rings = 4
	hub.mesh = ball
	hub.material_override = cable
	claw.add_child(hub)
	for i in 3:
		var prong := MeshInstance3D.new()
		var spike := CylinderMesh.new()
		spike.top_radius = 0.0
		spike.bottom_radius = .025
		spike.height = .2
		spike.radial_segments = 5
		spike.rings = 1
		prong.mesh = spike
		prong.material_override = brass
		var around := TAU * i / 3.0
		prong.position = Vector3(cos(around) * .06, -.06, sin(around) * .06)
		prong.rotation = Vector3(sin(around) * -.7, 0, cos(around) * .7) + Vector3(PI, 0, 0)
		claw.add_child(prong)
	return claw

func _center() -> Vector3:
	return Vector3(_pilot._system.call("center_of", _body))

## Where the pilot is being reeled to (or hangs from), in world space.
func anchor_point() -> Vector3:
	return _center() + _anchor_local

## Where the claw bit, in world space.
func claw_point() -> Vector3:
	return _center() + _claw_local

## Fires the hook. Returns "" when it bit, otherwise a notice for the player.
func fire() -> String:
	if attached:
		return ""
	if _pilot == null or _pilot._system == null:
		return "The grapple is not ready."
	var reach: float = _pilot._stat("grapple_range", 0.0)
	var economy = _pilot._economy
	if reach <= 0.0 or economy == null or not economy.has_equipment("grapple"):
		return "Fabricate a grapple launcher in the Workshop to use G."
	if _pilot.mode != "foot" or _pilot.at_station():
		return "The grapple works on foot on a world's surface."
	var hit: Dictionary = _pilot.target_hit(reach)
	if hit.is_empty():
		if not _pilot.target_hit(reach + 80.0).is_empty():
			return "Out of range: the line reaches %d m." % roundi(reach)
		return "Aim the grapple at rock or a structure."
	_body = _pilot.body_id
	var center := _center()
	var normal: Vector3 = Vector3(hit.normal).normalized()
	_claw_normal = normal
	_claw_local = Vector3(hit.position) - center
	_anchor_local = Vector3(hit.position) + normal * STANDOFF - center
	attached = true
	hanging = false
	_best = INF
	_stall = 0.0
	_throw = 0.0
	_pilot.velocity = Vector3.ZERO
	_update_visual(0.0)
	return ""

## Lets go. With hop the pilot kicks off upward, like a jump.
func release(hop := false) -> void:
	if not attached:
		return
	attached = false
	hanging = false
	_rope.hide()
	_claw.hide()
	if hop and _pilot != null and _pilot._system != null:
		var up: Vector3 = (_pilot.global_position - _center()).normalized()
		_pilot.velocity = up * (4.6 + _pilot._stat("jump_bonus", 0.0))

## One physics step while attached: reel in, or hold still once there.
func step(delta: float) -> void:
	if not attached:
		return
	if hanging:
		_pilot.velocity = Vector3.ZERO
		return
	var to: Vector3 = anchor_point() - _pilot.global_position
	var distance := to.length()
	if distance <= ARRIVE:
		hanging = true
		_pilot.velocity = Vector3.ZERO
		return
	var speed: float = maxf(4.0, _pilot._stat("grapple_speed", 15.0))
	_pilot.velocity = to / distance * minf(speed, distance / maxf(delta, 0.0001))
	_pilot.move_and_slide()
	var left: float = anchor_point().distance_to(_pilot.global_position)
	if left < _best - 0.02:
		_best = left
		_stall = 0.0
	else:
		_stall += delta
		if _stall >= STALL_TIME:
			hanging = true
			_pilot.velocity = Vector3.ZERO

func _process(delta: float) -> void:
	if attached:
		_update_visual(delta)

func _update_visual(delta: float) -> void:
	_throw = minf(1.0, _throw + delta / THROW_TIME)
	var hand: Vector3 = _pilot.camera.global_transform * Vector3(.22, -.2, -.45)
	var claw := claw_point()
	var tip := hand.lerp(claw, _throw)
	var span := hand.distance_to(tip)
	_claw.show()
	_claw.global_position = tip
	_claw.global_basis = Basis(Quaternion(Vector3.DOWN, -_claw_normal)) if _throw >= 1.0 else Basis(Quaternion(Vector3.DOWN, (tip - hand).normalized() if span > .01 else Vector3.DOWN))
	if span < .02:
		_rope.hide()
		return
	_rope.show()
	var along := (tip - hand) / span
	var side := along.cross(Vector3.UP if absf(along.y) < .95 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(Basis(side, along * span, side.cross(along)), (hand + tip) * .5)
