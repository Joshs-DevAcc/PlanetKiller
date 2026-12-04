extends RefCounted
const Ports = preload("res://solar/industry/belt_ports.gd")
const Plans = preload("res://solar/industry/blueprints.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const SNAP_RADIUS := 1.9
const TILE := Ports.HALF_TILE * 2
const MAX_GRADE_COS := 0.79
# Steeper ground is followed at this limit (about 44 degrees) instead of being
# refused. The fitting stands on trestle legs where the slope falls away.
const CLAMP_GRADE_COS := 0.72
# A fitting may span a dip or a pit edge on legs up to this height.
const MAX_LIFT := 8.0
const LEG_MIN := 0.22
# Ground may rise this far into the base of a fitting before it is refused.
const MAX_SINK := 0.45

# Return null for ordinary free placement. An empty Dictionary means the player
# aimed at a socket but its footprint, orientation or foundation is unsuitable.
static func layout(builder, kind: String, hit: Dictionary, center: Vector3, turns: int, deck_up: Vector3) -> Variant:
	var aim: Vector3 = hit.get("aim_position", hit.position)
	var host := hit.get("collider") as StaticBody3D
	var direct: bool = is_instance_valid(host) and host.get_meta("kit", "") in Plans.LINKS
	var bore := is_instance_valid(host) and host.has_meta("solar_bore")
	var station := not deck_up.is_zero_approx()
	var body_id := -1 if station else int(builder.world.nearest_body(aim))
	if bore:
		if kind != "inlet" or station: return {}
		# The bore's assay bin is on its local +Z face.
		var spout := host.global_transform * Vector3(0, Ports.DECK_HEIGHT, 0.66)
		return _join(builder, kind, host, true, host.global_basis.z, spout, body_id, center, deck_up, turns, true)
	if host and host.has_meta("kit") and not direct and host.get_meta("kit") not in Plans.PANELS:
		return null
	if direct: body_id = host.get_meta("home_body")
	var best := {}
	var nearest := INF
	var anchors: Array = [host] if direct else builder.pieces
	for anchor: StaticBody3D in anchors:
		var anchor_kind: String = anchor.get_meta("kit")
		if anchor_kind not in Plans.LINKS or anchor.get_meta("home_body") != body_id: continue
		var pose := anchor.global_transform
		if not direct and pose.origin.distance_squared_to(aim) > 20: continue
		for output: bool in [true, false]:
			if Ports.sides(kind, not output).is_empty(): continue
			for side: int in Ports.sides(anchor_kind, output, anchor.get_meta("bend", 0)):
				var along: Vector3 = pose.basis * Ports.DIRECTIONS[side]
				var end := Ports.socket(pose, side)
				var ground_end := end - pose.basis.y * Ports.DECK_HEIGHT
				# Compare in the socket's own deck plane. Aiming at uneven ground
				# below or above an elevated socket still finds it.
				var up_axis := pose.basis.y
				var score := minf(_plane_distance(aim, ground_end, up_axis), _plane_distance(aim, ground_end + along*Ports.HALF_TILE, up_axis))
				if not direct and score > SNAP_RADIUS*SNAP_RADIUS: continue
				# At the center of a machine, extend an output before an input.
				if not output: score += 0.035
				if score >= nearest: continue
				if not direct and _occupied(builder.pieces, anchor, side): continue
				nearest = score
				best = {"anchor":anchor,"side":side,"output":output,"along":along,"end":end}
	if best.is_empty(): return {} if direct else null
	if _occupied(builder.pieces, best.anchor, best.side): return {}
	return _join(builder, kind, best.anchor, best.output, best.along, best.end, body_id, center, deck_up, turns, false)

static func _plane_distance(a: Vector3, b: Vector3, up: Vector3) -> float:
	var delta := a - b
	var rise := delta.dot(up)
	return (delta - up*rise).length_squared() + 0.12*rise*rise

static func _occupied(pieces: Array, host: StaticBody3D, side: int) -> bool:
	var location := host.global_position
	for piece: StaticBody3D in pieces:
		if piece == host or location.distance_squared_to(piece.global_position) > Ports.SEARCH_REACH*Ports.SEARCH_REACH: continue
		if piece.get_meta("kit") not in Plans.LINKS: continue
		if Ports.port_pair(host, piece).x == side or Ports.port_pair(piece, host).y == side: return true
	return false

static func _join(builder, kind: String, anchor: StaticBody3D, downstream: bool, direction: Vector3, socket: Vector3, body_id: int, center: Vector3, deck_up: Vector3, turns: int, bore: bool) -> Dictionary:
	var guess := socket + direction*Ports.HALF_TILE - anchor.global_basis.y*Ports.DECK_HEIGHT
	var radial := guess.direction_to(center) * -1.0 if body_id >= 0 else deck_up
	var query := PhysicsRayQueryParameters3D.create(guess + radial*2.0, guess - radial*2.8, 1, [anchor.get_rid()])
	var space: PhysicsDirectSpaceState3D = builder.get_world_3d().direct_space_state
	var floor_hit: Dictionary = space.intersect_ray(query)
	var floor_body: StaticBody3D = null
	if not floor_hit.is_empty(): floor_body = floor_hit.collider as StaticBody3D
	var parent_id := 0
	var on_ground := false
	var suspended := false
	if floor_body and floor_body.get_meta("kit", "") in Plans.PANELS and floor_body.get_meta("home_body") == body_id:
		parent_id = floor_body.get_meta("site")
		radial = floor_body.global_basis.y
	elif floor_body and floor_body.get_meta("solar_body", -2) == body_id and floor_hit.normal.dot(radial) >= 0.2:
		on_ground = true
	elif floor_body and body_id < 0 and floor_body.has_meta("station_deck"):
		pass
	elif body_id >= 0:
		# No usable ground right under the next bay (a dip, a pit edge, an
		# overhang or a cliff face). Continue level from the socket on legs.
		suspended = true
	else:
		return {}
	# Pivot the new fitting about the shared edge. The two ends coincide even on
	# a curved planet or when the next segment rises onto a raised floor.
	var along: Vector3 = direction.slide(radial).normalized()
	if not suspended:
		along = socket.direction_to(floor_hit.position + radial*Ports.DECK_HEIGHT)
	if on_ground:
		# Sample the far end too. A single height sample at the midpoint can
		# amplify little ridges into an alternating uphill/downhill line.
		var far: Vector3 = floor_hit.position + direction.slide(radial).normalized()*Ports.HALF_TILE
		var far_up := (far-center).normalized()
		query.from = far + far_up*2.0
		query.to = far - far_up*2.8
		var far_hit: Dictionary = space.intersect_ray(query)
		if not far_hit.is_empty() and far_hit.collider.get_meta("solar_body", -2) == body_id:
			var grade: Vector3 = socket.direction_to(far_hit.position + far_up*Ports.DECK_HEIGHT)
			var middle: Vector3 = socket + grade*Ports.HALF_TILE - radial.slide(grade).normalized()*Ports.DECK_HEIGHT
			var clearance: float = (middle-floor_hit.position).dot(radial)
			if clearance >= -0.12 and clearance <= .48:
				along = grade
	if along.dot(direction) < MAX_GRADE_COS:
		if not (on_ground or suspended): return {}
		along = _clamp_grade(along, direction, radial)
		if along.is_zero_approx(): return {}
	var up := radial.slide(along).normalized()
	if up.is_zero_approx(): return {}
	var bend := 0
	if kind == "belt":
		var mode := posmod(turns, 4)
		bend = [0, 1, -1, 0][mode]
		if mode == 0:
			bend = _bridge_bend(builder.pieces, anchor, downstream, body_id, along, up, socket)
	var choices: Array = [2] if bore else Ports.sides(kind, not downstream, bend)
	if choices.is_empty(): return {}
	var side: int = choices[posmod(turns, choices.size())]
	var pose := _joined_pose(along, up, socket, side)
	if not footprint_free(builder.pieces, kind, pose, body_id, parent_id, bend, anchor): return {}
	var lift := 0.0
	if on_ground or suspended:
		lift = ground_gap(space, pose, body_id, [anchor.get_rid()])
		if lift < -MAX_SINK or lift > MAX_LIFT: return {}
		lift = maxf(lift, 0.0)
	var hint := "Snapped to bore discharge" if bore else "Ports connected"
	if kind == "belt":
		var shape := "Right bend" if bend > 0 else ("Left bend" if bend < 0 else "Straight belt")
		hint = "%s · R to change" % shape
	if lift >= LEG_MIN: hint += " · on %.1f m legs" % lift
	var plan := {"kind":kind,"pose":pose,"body":body_id,"parent":parent_id,"anchored":on_ground and lift < LEG_MIN,
		"port_version":1,"bend":bend,"snap_hint":hint}
	if lift >= LEG_MIN: plan.lift = snappedf(lift, 0.01)
	return plan

# Tilt a too-steep grade back to the steepest the fitting accepts, keeping its
# uphill or downhill sense.
static func _clamp_grade(along: Vector3, direction: Vector3, radial: Vector3) -> Vector3:
	var level := direction.slide(radial).normalized()
	if level.is_zero_approx(): return Vector3.ZERO
	var rise := signf(along.dot(radial))
	var sine := sqrt(maxf(0.0, 1.0 - CLAMP_GRADE_COS*CLAMP_GRADE_COS))
	var result := (level*CLAMP_GRADE_COS + radial*rise*sine).normalized()
	# The clamp is measured from local level. Socket direction may already tilt.
	return result if result.dot(direction) > 0.3 else level

# Height of a fitting's deck base above the ground under its center: negative
# where the ground rises into it, INF when no ground lies within reach.
static func ground_gap(space: PhysicsDirectSpaceState3D, pose: Transform3D, body_id: int, exclude: Array[RID] = []) -> float:
	var up := pose.basis.y
	var query := PhysicsRayQueryParameters3D.create(pose.origin + up*(MAX_SINK+0.6), pose.origin - up*(MAX_LIFT+0.5), 1, exclude)
	var hit := space.intersect_ray(query)
	if hit.is_empty() or hit.collider.get_meta("solar_body", -2) != body_id: return INF
	return (pose.origin - hit.position).dot(up)

static func _joined_pose(along: Vector3, up: Vector3, socket: Vector3, side: int) -> Transform3D:
	var forward := (-along).rotated(up, side * PI / 2.0)
	return Transform3D(Basis.looking_at(forward, up), socket + along*Ports.HALF_TILE - up*Ports.DECK_HEIGHT)

# In a one-tile gap, prefer a shape that mates the far end as well. When no
# second socket is in reach, the automatic shape is a straight.
static func _bridge_bend(pieces: Array, anchor: StaticBody3D, downstream: bool, body_id: int, along: Vector3, up: Vector3, socket: Vector3) -> int:
	var best := 0
	var best_gap := INF
	for bend: int in [0, 1, -1]:
		var fixed_side: int = Ports.sides("belt", not downstream, bend)[0]
		var open_side: int = Ports.sides("belt", downstream, bend)[0]
		var pose := _joined_pose(along, up, socket, fixed_side)
		var far_end := Ports.socket(pose, open_side)
		var face: Vector3 = pose.basis * Ports.DIRECTIONS[open_side]
		for other: StaticBody3D in pieces:
			if other == anchor or other.get_meta("home_body") != body_id: continue
			var other_pose := other.global_transform
			if far_end.distance_squared_to(other_pose.origin) > 3.4: continue
			for side: int in Ports.sides(other.get_meta("kit"), not downstream, other.get_meta("bend", 0)):
				if face.dot(other_pose.basis * Ports.DIRECTIONS[side]) > -MAX_GRADE_COS: continue
				var gap := far_end.distance_squared_to(Ports.socket(other_pose, side))
				if gap > Ports.SOCKET_GAP * Ports.SOCKET_GAP or gap >= best_gap: continue
				if _occupied(pieces, other, side): continue
				best = bend
				best_gap = gap
	return best

static func _extent(kind: String, bend: int) -> Vector3:
	var size := Fittings.dimensions(kind)
	if bend != 0 or kind in ["splitter","junction","merger","outlet"]:
		size.x = TILE
	return size

# Separating axes for two horizontal footprints. A little clearance at the
# ends allows the housings on either side of a sloped socket to touch.
static func footprint_free(pieces: Array, kind: String, pose: Transform3D, body_id: int, parent_id: int, bend := 0, attached: StaticBody3D = null) -> bool:
	var first := _extent(kind, bend) * 0.5
	for other: StaticBody3D in pieces:
		if other == attached or other.get_meta("site") == parent_id or other.get_meta("home_body") != body_id: continue
		var other_pose := other.global_transform
		if pose.origin.distance_squared_to(other_pose.origin) > 17.0: continue
		var second := _extent(other.get_meta("kit"), other.get_meta("bend", 0)) * 0.5
		var delta := (other_pose.origin + other_pose.basis.y * second.y) - (pose.origin + pose.basis.y * first.y)
		if absf(delta.dot(pose.basis.y)) >= first.y + second.y - 0.04: continue
		var separated := false
		for axis: Vector3 in [pose.basis.x,pose.basis.z,other_pose.basis.x,other_pose.basis.z]:
			var width_a := absf(axis.dot(pose.basis.x))*first.x + absf(axis.dot(pose.basis.z))*first.z
			var width_b := absf(axis.dot(other_pose.basis.x))*second.x + absf(axis.dot(other_pose.basis.z))*second.z
			if absf(delta.dot(axis)) >= width_a + width_b - 0.12:
				separated = true
				break
		if not separated: return false
	return true
