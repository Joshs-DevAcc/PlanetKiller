extends RefCounted
## Cardinal sockets seen from above. Every fitting uses the same tile pitch.
const DIRECTIONS := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
const HALF_TILE := 1.4
const DECK_HEIGHT := 0.38
const SEARCH_REACH := 3.5
const SOCKET_GAP := 0.34
const ALL := [0, 1, 2, 3]
const SIDES_AND_FRONT := [0, 1, 3]
const SIDES_AND_REAR := [2, 1, 3]

static func sides(kind: String, output: bool, bend := 0) -> Array:
	match kind:
		"junction", "collector":
			return ALL
		"depot":
			return [] if output else ALL
		"inlet":
			return [0] if output else []
		"splitter", "outlet":
			return SIDES_AND_FRONT if output else [2]
		"merger":
			return [0] if output else SIDES_AND_REAR
		"belt":
			if not output: return [2]
			if bend < 0: return [3]
			return [1] if bend > 0 else [0]
		"filter":
			return [0] if output else [2]
	return []

static func accepts(kind: String, local_dir: Vector3, output: bool, bend := 0) -> bool:
	if absf(local_dir.y) > 0.59: return false
	for side: int in sides(kind, output, bend):
		if local_dir.dot(DIRECTIONS[side]) > 0.73: return true
	return false

static func socket(pose: Transform3D, side: int) -> Vector3:
	return pose * (DIRECTIONS[side] * HALF_TILE + Vector3.UP * DECK_HEIGHT)

static func port_pair(source: StaticBody3D, target: StaticBody3D) -> Vector2i:
	var none := Vector2i(-1, -1)
	if source == target or source.get_meta("home_body") != target.get_meta("home_body"): return none
	var a := source.global_transform
	var b := target.global_transform
	var delta := b.origin - a.origin
	if delta.length_squared() < 0.16 or delta.length_squared() > SEARCH_REACH * SEARCH_REACH: return none
	var source_dirs := sides(source.get_meta("kit"), true, source.get_meta("bend", 0))
	var target_dirs := sides(target.get_meta("kit"), false, target.get_meta("bend", 0))
	var heading := delta.normalized()
	var a_local := a.basis.inverse() * heading
	var b_local := b.basis.inverse() * -heading
	var legacy := not source.has_meta("port_version") and not target.has_meta("port_version")
	# Old factories used 3.5 m proximity and angular sectors. Preserve installed
	# routes between two legacy pieces; new construction needs two touching ends.
	if legacy:
		if absf(a_local.y) > 0.59 or absf(b_local.y) > 0.59: return none
		var out_side := _legacy_side(source_dirs, a_local)
		var in_side := _legacy_side(target_dirs, b_local)
		return Vector2i(out_side, in_side) if out_side >= 0 and in_side >= 0 else none
	for out_side: int in source_dirs:
		if a_local.dot(DIRECTIONS[out_side]) < 0.73: continue
		for in_side: int in target_dirs:
			if b_local.dot(DIRECTIONS[in_side]) < 0.73: continue
			if socket(a, out_side).distance_squared_to(socket(b, in_side)) <= SOCKET_GAP * SOCKET_GAP:
				return Vector2i(out_side, in_side)
	return none

static func _legacy_side(directions: Array, heading: Vector3) -> int:
	# Collectors, junctions and stockpiles once accepted any horizontal
	# approach, including a diagonal between two cardinal sockets.
	var minimum := -1.0 if directions.size() == 4 else 0.73
	var best := -1
	for side: int in directions:
		var alignment: float = heading.dot(DIRECTIONS[side])
		if alignment > minimum:
			minimum = alignment
			best = side
	return best

static func connects(source: StaticBody3D, target: StaticBody3D) -> bool:
	return port_pair(source, target).x >= 0
