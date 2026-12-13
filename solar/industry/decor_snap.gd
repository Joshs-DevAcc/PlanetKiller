extends RefCounted
## Free placement for base fixtures and decor (called from outposts.layout).
##  - On a deck: anywhere on the deck top, on a 0.35 m grid, kept inside the
##    deck edge so pieces can stand in corners and against walls.
##  - Wall mounts (Kits.WALL_MOUNTS): on either face of a wall, bulkhead,
##    support or railing at the aimed height, or on steep bare rock.
##  - Small pieces (Kits.TABLETOP): on top of a table, bench, shelf, locker
##    or crate stack.
## Returns null when the default layout rules should decide, {} to refuse.
const Plans = preload("res://solar/industry/blueprints.gd")
const Kits = preload("res://solar/industry/base_kits.gd")
const Fittings = preload("res://solar/industry/fittings.gd")

const GRID := 0.35
const EDGE_INSET := 0.13
## Steeper than this (dot of the hit normal with local up) counts as a wall.
const ROCK_WALL := 0.55


static func handles(kind: String) -> bool:
	return kind in Plans.FIXTURES


static func layout(builder, kind: String, hit: Dictionary, center: Vector3, turns: int, deck_up := Vector3.ZERO) -> Variant:
	if not handles(kind):
		return null
	var wall_mount := kind in Kits.WALL_MOUNTS
	var point: Vector3 = hit.position
	var footing := hit.get("collider") as StaticBody3D
	var up := (point - center).normalized() if deck_up.is_zero_approx() else deck_up
	var home: int = builder.world.nearest_body(point) if deck_up.is_zero_approx() else -1
	var plan := {}
	if is_instance_valid(footing) and footing.has_meta("kit"):
		var host: String = footing.get_meta("kit")
		if host in Plans.PANELS:
			if wall_mount: return {}
			plan = _on_deck(footing, kind, point, turns, host)
		elif wall_mount and host in Kits.MOUNT_HOSTS:
			plan = _on_wall(footing, kind, point, host)
		elif kind in Kits.TABLETOP and Kits.SURFACES.has(host):
			plan = _on_top(footing, kind, point, turns, host)
		elif wall_mount:
			return {}
		else:
			return null
		if plan.is_empty(): return {}
		plan.parent = footing.get_meta("site")
		plan.body = footing.get_meta("home_body", home)
		plan.anchored = false
	elif wall_mount:
		var normal: Vector3 = hit.get("normal", up)
		if normal.dot(up) > ROCK_WALL: return {}
		var hang := up.slide(normal)
		if hang.length_squared() < 0.01: return {}
		plan = {"pose": Transform3D(Basis.looking_at(-normal, hang.normalized()), point + normal * 0.02),
			"parent": 0, "body": home, "anchored": home >= 0}
	else:
		return null
	plan.kind = kind
	if not _clear(builder, plan.pose, kind, plan.body, footing):
		return {}
	plan.snap_hint = _hint(kind, footing)
	return plan


static func _footprint(kind: String, turns: int) -> Vector2:
	var size: Vector3 = Fittings.dimensions(kind)
	return Vector2(size.z, size.x) * 0.5 if turns % 2 else Vector2(size.x, size.z) * 0.5


static func _place(value: float, limit: float) -> float:
	if limit <= 0.0: return 0.0
	return clampf(snappedf(value, GRID), -limit, limit)


static func _on_deck(deck: StaticBody3D, kind: String, point: Vector3, turns: int, host: String) -> Dictionary:
	var base := deck.global_transform
	var local := base.affine_inverse() * point
	var half := _footprint(kind, turns)
	var edge := Fittings.dimensions(host).x * 0.5 - EDGE_INSET
	var at := Vector3(_place(local.x, edge - half.x), 0.24 if host == "mount" else 0.18, _place(local.z, edge - half.y))
	return {"pose": Transform3D(base.basis.rotated(base.basis.y.normalized(), turns * PI / 2).orthonormalized(), base * at)}


static func _on_wall(wall: StaticBody3D, kind: String, point: Vector3, host: String) -> Dictionary:
	var base := wall.global_transform
	var local := base.affine_inverse() * point
	var size: Vector3 = Fittings.dimensions(kind)
	var span: Vector3 = Fittings.dimensions(host)
	var low := size.y * 0.5 + 0.1
	var high := span.y - size.y * 0.5 - 0.08
	if high < low: return {}
	var side := 1.0 if local.z >= 0.0 else -1.0
	var at := Vector3(_place(local.x, span.x * 0.5 - size.x * 0.5), clampf(snappedf(local.y, 0.1), low, high), side * span.z * 0.5)
	var out := base.basis.z.normalized() * side
	return {"pose": Transform3D(Basis.looking_at(-out, base.basis.y.normalized()), base * at)}


static func _on_top(host_body: StaticBody3D, kind: String, point: Vector3, turns: int, host: String) -> Dictionary:
	var base := host_body.global_transform
	var local := base.affine_inverse() * point
	var top: Array = Kits.SURFACES[host]
	var half := _footprint(kind, turns)
	var room := Vector2(float(top[3]) - half.x, float(top[4]) - half.y)
	if room.x < -0.05 or room.y < -0.05: return {}
	var at := Vector3(float(top[1]) + clampf(local.x - float(top[1]), -maxf(room.x, 0.0), maxf(room.x, 0.0)), float(top[0]),
		float(top[2]) + clampf(local.z - float(top[2]), -maxf(room.y, 0.0), maxf(room.y, 0.0)))
	return {"pose": Transform3D(base.basis.rotated(base.basis.y.normalized(), turns * PI / 2).orthonormalized(), base * at)}


## Fixtures may stand beside walls and decks but not inside each other:
## their boxes, measured in the new piece's frame, must not overlap.
## Mounts on the two faces of one wall hang back to back.
static func _clear(builder, pose: Transform3D, kind: String, body: int, footing: Object) -> bool:
	var mine := _box(kind)
	var into := pose.affine_inverse()
	for piece in builder.pieces:
		if piece == footing or piece.get_meta("home_body") != body: continue
		var other: String = piece.get_meta("kit")
		if not (other in Plans.FIXTURES or other in Plans.MACHINES): continue
		if piece.global_position.distance_to(pose.origin) > 6.0: continue
		var theirs := _box(other)
		var corners := AABB()
		for i in 8:
			var corner: Vector3 = into * (piece.global_transform * theirs.get_endpoint(i))
			corners = AABB(corner, Vector3.ZERO) if i == 0 else corners.expand(corner)
		if mine.grow(-0.02).intersects(corners.grow(-0.02)): return false
	return true


## A kit's box in its own frame: floor pieces stand on y = 0, wall mounts hang
## from their back plate at z = 0 with y centred.
static func _box(kind: String) -> AABB:
	var size: Vector3 = Fittings.dimensions(kind)
	if kind in Kits.WALL_MOUNTS:
		return AABB(Vector3(-size.x * 0.5, -size.y * 0.5, 0.0), size)
	return AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)


static func _hint(kind: String, footing: Object) -> String:
	if kind in Kits.WALL_MOUNTS:
		return "Wall mount · aim higher or lower to move it"
	if is_instance_valid(footing) and footing.has_meta("kit") and Kits.SURFACES.has(footing.get_meta("kit")):
		return "On top · R to rotate"
	return "Free placement · R to rotate"


## A rock-mounted piece needs rock behind it, not under it.
static func supported(terrain, anchor: Vector3, basis: Basis) -> bool:
	var back := basis.z.normalized()
	return terrain.solid_at(anchor - back * 0.3) or terrain.solid_at(anchor - back * 0.8)
