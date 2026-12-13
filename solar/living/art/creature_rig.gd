extends Node3D
## A Living Worlds animal: rigid faceted parts on pivot nodes, animated in code.
##
## The root sits at the feet (+Y up, -Z forward, metres). Gameplay moves the root
## and calls pose() every frame. Nothing here collides, moves the root or reads
## the simulation.
##
##     rig.phase = rig.advance(rig.phase, delta, speed)
##     rig.pose(rig.phase, "walk", speed)
##
## States: walk, rest, graze, fly, flee. idle is rest and run is flee. Changing
## state blends over roughly a third of a second at 60 fps (blend_rate per call).
## Set instant = true for repeatable poses in tests and journal renders.

const Kit := preload("res://solar/living/art/mesh_kit.gd")

const STATES := ["walk", "rest", "graze", "fly", "flee"]
const ALIASES := {"idle": "rest", "run": "flee", "sleep": "rest", "eat": "graze", "glide": "fly", "swim": "fly"}

# Identity and movement hints for gameplay.
var world_id := 0
var species := 0
var species_key := ""
var display_name := ""
var plan := "quad"            ## quad, sprawl, biped, hexapod, flier, insect_flier, serpent, swimmer
var flier := false            ## true if fly is its normal travel state
var stride := 1.0             ## metres travelled per gait cycle at walk
var walk_speed := 1.2         ## m/s
var run_speed := 4.0          ## m/s
var cruise_height := 0.0      ## suggested height above ground while flying
var height := 1.0             ## standing height, metres
var length := 1.0             ## nose to tail, metres
var radius := 0.5             ## spacing radius for herds
var quality := "Medium"

## Blend weight added per pose() call when changing state (1 = instant).
var blend_rate := 0.09
var instant := false

# Pivots filled in by the bestiary.
var body: Node3D
var neck: Node3D
var head: Node3D
var jaw: Node3D
var tail: Array[Node3D] = []
var spine: Array[Node3D] = []
var legs: Array[Dictionary] = []
var wings: Array[Dictionary] = []
var feelers: Array[Node3D] = []
var fins: Array[Dictionary] = []

# Tuning per animal.
var swing := 0.42             ## hip swing amplitude at walk (radians)
var lift := 0.55              ## knee lift in the swing phase
var bob := 0.03               ## body bob at walk (metres)
var rest_drop := 0.25         ## how far the body sinks when resting
var graze_pitch := 0.9        ## neck pitch toward the ground when grazing
var flap_rate := 1.0          ## wing cycles per gait cycle while flying
var flap_amp := 0.9
var glide_share := 0.0        ## 0 flaps constantly, 1 mostly glides
var wave := 0.5               ## serpent/swimmer body wave amplitude

var _body_rest := Vector3.ZERO
var _neck_rest := Vector3.ZERO
var _head_rest := Vector3.ZERO
var _w := {"walk": 0.0, "rest": 1.0, "graze": 0.0, "fly": 0.0, "flee": 0.0}

## Lengthen phase by the distance covered. Standing still keeps time moving
## slowly so breathing, grazing and hovering still animate.
func advance(phase: float, delta: float, speed: float) -> float:
	var cycles := absf(speed) / maxf(stride, 0.05)
	return phase + delta * maxf(cycles, 0.6)

func state_weights() -> Dictionary:
	return _w.duplicate()

func pose(phase: float, state: String, speed := 0.0) -> void:
	state = ALIASES.get(state, state)
	if not STATES.has(state):
		state = "rest"
	for k in _w:
		var target := 1.0 if k == state else 0.0
		_w[k] = target if instant else move_toward(_w[k], target, blend_rate)
	var total := 0.0
	for k in _w:
		total += _w[k]
	if total > 0.0:
		for k in _w:
			_w[k] /= total
	var walk: float = _w.walk
	var rest: float = _w.rest
	var graze: float = _w.graze
	var fly: float = _w.fly
	var flee: float = _w.flee
	var pace := clampf(absf(speed) / maxf(walk_speed, 0.1), 0.35, 1.6) if speed != 0.0 else 1.0
	var run_pace := clampf(absf(speed) / maxf(run_speed, 0.1), 0.6, 1.3) if speed != 0.0 else 1.0
	var gait := walk * pace + flee * run_pace * 1.5
	if flier:
		gait *= 1.0 - fly
	var t := TAU * phase
	var breath := sin(t * 0.25)
	_pose_body(t, gait, rest, graze, fly, flee, breath)
	_pose_legs(phase, gait, rest, fly, flee)
	_pose_wings(phase, rest, fly, flee, gait, graze)
	_pose_tail(t, gait, rest, flee, fly)
	_pose_spine(t, walk, rest, graze, fly, flee)
	for i in feelers.size():
		var f := feelers[i]
		f.rotation.x = f.get_meta("rest_x", 0.0) + sin(t * 1.7 + i) * 0.12 - flee * 0.5 + graze * 0.4
		f.rotation.z = f.get_meta("rest_z", 0.0) + cos(t * 1.3 + i * 2.0) * 0.08

func _pose_body(t: float, gait: float, rest: float, graze: float, fly: float, flee: float, breath: float) -> void:
	if body == null:
		return
	var p := _body_rest
	p.y += absf(sin(t)) * bob * gait - rest * rest_drop + breath * 0.008 * (1.0 + rest)
	if flier:
		p.y += fly * sin(t * flap_rate) * 0.05
	body.position = p
	body.rotation.x = -flee * 0.08 + graze * 0.05 + sin(t * 2.0) * 0.02 * gait
	body.rotation.z = sin(t) * 0.025 * gait
	if neck:
		neck.rotation = _neck_rest + Vector3(-graze_pitch * graze + rest * 0.25 + flee * 0.25 + sin(t * 2.0) * 0.04 * gait, sin(t * 0.37) * 0.15 * rest, 0)
	if head:
		head.rotation = _head_rest + Vector3(-graze * 0.35 + sin(t * 3.0) * 0.08 * graze - flee * 0.15, sin(t * 0.21) * 0.25 * (1.0 - gait * 0.6) * (1.0 - fly), 0)
	if jaw:
		jaw.rotation.x = maxf(0.0, sin(t * 4.0)) * 0.25 * graze

func _pose_legs(phase: float, gait: float, rest: float, fly: float, flee: float) -> void:
	for leg in legs:
		var hip: Node3D = leg.hip
		var knee: Node3D = leg.knee
		var off: float = lerpf(leg.walk, leg.run, clampf(flee * 1.5, 0.0, 1.0))
		var t := TAU * (phase + off)
		var s := sin(t) * swing * gait
		var up := maxf(0.0, cos(t)) * lift * gait
		var side: float = leg.side
		var hip0: Vector3 = leg.hip0
		var knee0: Vector3 = leg.knee0
		var tuck := fly if flier else 0.0
		if leg.mode == 0:
			hip.rotation = hip0 + Vector3(s + rest * float(leg.fold_hip) + tuck * 0.9, 0, 0)
			knee.rotation = knee0 + Vector3((up + rest * float(leg.fold_knee) + tuck * 1.2) * float(leg.knee_dir), 0, 0)
		else:
			hip.rotation = hip0 + Vector3(0, s * side, side * (up * 0.45 - rest * 0.35 + tuck * 0.6))
			knee.rotation = knee0 + Vector3(0, 0, -side * (up * 0.25 + rest * 0.45 + tuck * 0.5))

func _pose_wings(phase: float, rest: float, fly: float, flee: float, gait: float, graze: float) -> void:
	for w in wings:
		var root: Node3D = w.root
		var side: float = w.side
		var t := TAU * (phase * flap_rate * float(w.rate) + float(w.offset))
		var glide := 1.0 - glide_share * clampf(0.5 + 0.5 * sin(TAU * phase * 0.25), 0.0, 1.0)
		var flap := sin(t) * flap_amp * glide
		var airborne := fly + flee * (1.0 if flier else 0.0)
		var flutter := sin(t * 1.3) * 0.12 * (1.0 - airborne) * (gait + graze * 0.5)
		var fold: float = w.fold
		# Folded wings shorten along the span so a resting flier tucks them in.
		var membrane := root.get_child(0) as Node3D
		if membrane:
			membrane.scale = Vector3(side * lerpf(float(w.get("folded_span", 0.45)), 1.0, clampf(airborne + flutter, 0.0, 1.0)), 1, 1)
		root.rotation = Vector3(
			float(w.pitch) * airborne,
			-side * fold * (1.0 - airborne),
			side * (flap * airborne + float(w.dihedral) * airborne + flutter + float(w.rest_lift) * (1.0 - airborne)))

func _pose_tail(t: float, gait: float, rest: float, flee: float, fly: float) -> void:
	for i in tail.size():
		var seg := tail[i]
		var lag := float(i + 1) * 0.6
		seg.rotation = seg.get_meta("rest", Vector3.ZERO) + Vector3(
			-flee * 0.12 + rest * 0.12 + sin(t * 2.0 - lag) * 0.04 * gait,
			sin(t - lag) * (0.12 + 0.18 * gait) * (1.0 - fly * 0.7) + sin(t * 0.3 - lag) * 0.1 * rest,
			0)

func _pose_spine(t: float, walk: float, rest: float, graze: float, fly: float, flee: float) -> void:
	if spine.is_empty():
		return
	var speed_wave := walk + flee * 1.6 + fly
	for i in spine.size():
		var seg := spine[i]
		var k := float(i) * 0.9
		var amp := wave * (0.35 + 0.65 * float(i) / spine.size())
		var r: Vector3 = seg.get_meta("rest", Vector3.ZERO)
		if plan == "swimmer":
			seg.rotation = r + Vector3(sin(t - k) * amp * 0.5 * (0.3 + speed_wave), sin(t * 0.5 - k) * 0.05, 0)
		else:
			seg.rotation = r + Vector3(0, sin(t - k) * amp * (0.25 + speed_wave) + rest * 0.38 * signf(sin(float(i) * 1.3 + 0.4)), 0)
	var lead := spine[0]
	lead.rotation.x += -graze * 0.45 + flee * 0.3
	for f in fins:
		var root: Node3D = f.root
		root.rotation.z = float(f.side) * (sin(t * 1.0 + float(f.offset)) * 0.45 * (0.4 + speed_wave) + 0.2)

## Records the neutral pose. The bestiary calls this once after building.
func settle() -> void:
	if body:
		_body_rest = body.position
	if neck:
		_neck_rest = neck.rotation
	if head:
		_head_rest = head.rotation
	for seg in tail:
		seg.set_meta("rest", seg.rotation)
	for seg in spine:
		seg.set_meta("rest", seg.rotation)
	for f in feelers:
		f.set_meta("rest_x", f.rotation.x)
		f.set_meta("rest_z", f.rotation.z)
	for leg in legs:
		(leg.hip as Node3D).rotation = leg.hip0
		(leg.knee as Node3D).rotation = leg.knee0
	if body:
		body.position = _body_rest
		_body_rest.y -= _lowest_foot()
		body.position = _body_rest
	instant = true
	pose(0.0, "rest", 0.0)
	instant = false

func _lowest_foot() -> float:
	var low := INF
	for leg in legs:
		var foot: Node3D = leg.foot
		low = minf(low, (global_transform.affine_inverse() * foot.global_transform).origin.y if is_inside_tree() else _local_y(foot))
	return 0.0 if low == INF else low

func _local_y(n: Node3D) -> float:
	var x := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			x = (cur as Node3D).transform * x
		cur = cur.get_parent()
	return x.origin.y

## Every MeshInstance3D under this rig, for tinting or degradation.
func meshes() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is GeometryInstance3D:
			out.append(n)
		stack.append_array(n.get_children())
	return out
