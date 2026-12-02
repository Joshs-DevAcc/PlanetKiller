extends Node3D
## Pieces use a radial frame. A floor supplies the common grid for its walls and neighbours.
const KITS := ["floor", "wall", "door", "window"]
const BAY := 2.8
const HEIGHT := 2.45
var pieces: Array[StaticBody3D] = []
var world
var preview: MeshInstance3D
var steel: StandardMaterial3D
var trim: StandardMaterial3D
var signal_paint: StandardMaterial3D
var glass: StandardMaterial3D

func _ready() -> void:
	steel = _material(Color("#405866"), 0.63)
	trim = _material(Color("#182735"), 0.55)
	signal_paint = _material(Color("#efa25c"), 0.35)
	glass = _material(Color(0.28, 0.78, 0.87, 0.45), 0.32)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview = MeshInstance3D.new()
	var ghost := _material(Color(0.35, 0.92, 0.78, 0.38), 0.1)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ghost_mesh := BoxMesh.new()
	ghost_mesh.material = ghost
	preview.mesh = ghost_mesh
	preview.visible = false
	add_child(preview)

func _material(tint: Color, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = metal
	material.roughness = 0.48
	return material

func layout(kind: String, hit: Dictionary, center: Vector3, heading: Vector3, turns: int, deck_up := Vector3.ZERO) -> Dictionary:
	if kind not in KITS or hit.is_empty():
		return {}
	var point: Vector3 = hit.position
	var normal := (point - center).normalized() if deck_up.is_zero_approx() else deck_up
	var direction := heading.slide(normal)
	if direction.length_squared() < 0.005:
		direction = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP)
	var axes := Basis.looking_at(direction.normalized(), normal).rotated(normal, turns * PI / 2)
	var footing := hit.get("collider") as StaticBody3D
	if is_instance_valid(footing) and footing.has_meta("kit"):
		var base := footing.global_transform
		var relative: Vector3 = base.affine_inverse() * point
		if footing.get_meta("kit") == "floor":
			if absf(relative.x) > absf(relative.z):
				var side := signf(relative.x)
				axes = base.basis.rotated(base.basis.y, PI / 2)
				point = base * Vector3(side * (BAY if kind == "floor" else BAY / 2), 0, 0)
			else:
				var side := -1.0 if relative.z <= 0 else 1.0
				axes = base.basis
				point = base * Vector3(0, 0, side * (BAY if kind == "floor" else BAY / 2))
			if kind == "floor":
				axes = base.basis
		else:
			axes = base.basis
			point = base * Vector3(0, HEIGHT, 0)
			if kind == "floor":
				point += axes.z * (BAY * 0.5 if relative.z >= 0 else -BAY * 0.5)
	elif hit.normal.dot(normal) < 0.4:
		return {}
	var placement := Transform3D(axes.orthonormalized(), point)
	for piece in pieces:
		if piece.global_position.distance_squared_to(point) < 0.35:
			return {}
	var body_id: int = footing.get_meta("home_body", world.nearest_body(point)) if is_instance_valid(footing) else world.nearest_body(point)
	return {"kind": kind, "pose": placement, "body":body_id}

func show_preview(plan: Dictionary) -> void:
	preview.visible = not plan.is_empty()
	if not preview.visible:
		return
	var floor_piece: bool = plan.kind == "floor"
	var size := Vector3(BAY, 0.2, BAY) if floor_piece else Vector3(BAY, HEIGHT, 0.2)
	(preview.mesh as BoxMesh).size = size
	preview.global_transform = plan.pose.translated_local(Vector3.UP * size.y * 0.5)

func place(plan: Dictionary, opened := false) -> StaticBody3D:
	var kind := str(plan.kind)
	var body := StaticBody3D.new()
	body.set_meta("kit", kind)
	body.set_meta("home_body", int(plan.get("body",world.nearest_body(plan.pose.origin))))
	body.set_meta("open", opened)
	add_child(body)
	body.global_transform = plan.pose
	pieces.append(body)
	if kind == "floor":
		_box(body, Vector3(BAY, 0.18, BAY), Vector3.UP * 0.09, steel)
		for side in [-1, 1]:
			_box(body, Vector3(0.08, 0.016, BAY - 0.1), Vector3(side * 1.24, 0.187, 0), signal_paint, false)
			for end in [-1, 1]:
				var foot := Vector3(side * 1.16, -0.23, end * 1.16)
				_box(body, Vector3(0.16, 0.60, 0.16), foot, trim, false)
				_box(body, Vector3(0.40, 0.08, 0.40), foot - Vector3.UP * 0.31, steel, false)
		for strip in [-0.75, 0.0, 0.75]:
			_box(body, Vector3(2.36,0.012,0.028),Vector3(0,0.187,strip),trim,false)
	else:
		for side in [-1, 1]:
			_box(body, Vector3(0.17, HEIGHT, 0.24), Vector3(side * 1.31, HEIGHT / 2, 0), trim)
		_box(body, Vector3(BAY, 0.18, 0.27), Vector3(0, HEIGHT - 0.09, 0), signal_paint)
		match kind:
			"wall":
				_box(body, Vector3(2.5, 2.29, 0.16), Vector3(0, 1.14, 0), steel)
				_box(body, Vector3(2.48, 0.055, 0.21), Vector3(0, 0.76, 0), signal_paint, false)
			"window":
				_box(body, Vector3(2.5, 0.75, 0.18), Vector3(0, 0.375, 0), steel)
				_box(body, Vector3(2.48, 1.54, 0.10), Vector3(0, 1.51, 0), glass)
				_box(body, Vector3(0.07, 1.54, 0.15), Vector3(0.53,1.51,0),trim,false)
				_box(body, Vector3(2.48, 0.07, 0.19), Vector3(0,0.78,0),signal_paint,false)
			"door":
				var leaf := _box(body, Vector3(2.4, 2.26, 0.12), Vector3(0, 1.13, 0), steel)
				body.set_meta("leaf", leaf)
				_box(leaf, Vector3(0.83,0.43,0.15),Vector3(0,0.51,0),trim,false)
				_box(leaf, Vector3(0.65,0.24,0.16),Vector3(0,0.51,0),glass,false)
				_box(leaf, Vector3(2.18,0.055,0.14),Vector3(0,-0.72,0),signal_paint,false)
				_box(leaf, Vector3(0.55, 0.09, 0.19), Vector3(0.66, 0.03, 0), signal_paint, false)
				if opened:
					_swing_door(1.0, leaf)
	return body

func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, solid := true) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	part.mesh = mesh
	parent.add_child(part)
	part.position = at
	if solid:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		parent.add_child(collider)
		collider.position = at
		part.set_meta("collision", collider)
	return part

func operate(collider: Object) -> bool:
	if not collider is StaticBody3D or collider.get_meta("kit", "") != "door":
		return false
	_door(collider, not collider.get_meta("open"))
	return true

func _door(body: StaticBody3D, opened: bool) -> void:
	body.set_meta("open", opened)
	var leaf: MeshInstance3D = body.get_meta("leaf")
	var old = body.get_meta("swing_tween", null) if body.has_meta("swing_tween") else null
	if old is Tween:
		old.kill()
	var tween := create_tween().bind_node(body)
	body.set_meta("swing_tween", tween)
	tween.tween_method(_swing_door.bind(leaf), clampf(-leaf.rotation.y / (PI * 0.5), 0, 1), 1.0 if opened else 0.0, 0.25)

func _swing_door(fraction: float, leaf: MeshInstance3D) -> void:
	var angle := -fraction * PI * 0.5
	leaf.rotation.y = angle
	leaf.position = Vector3(-1.2, 1.13, 0) + Vector3(1.2, 0, 0).rotated(Vector3.UP, angle)
	var collider: CollisionShape3D = leaf.get_meta("collision")
	collider.transform = leaf.transform

func reclaim(collider: Object) -> String:
	var i := pieces.find(collider)
	if i < 0:
		return ""
	var kind := str(collider.get_meta("kit"))
	pieces.remove_at(i)
	collider.queue_free()
	return kind

func retire_body(body_id: int) -> void:
	for i in range(pieces.size() - 1, -1, -1):
		if pieces[i].get_meta("home_body") == body_id:
			pieces[i].queue_free()
			pieces.remove_at(i)

func serialize() -> Array:
	var data := []
	for p in pieces:
		data.append({"kind": p.get_meta("kit"), "pose": p.global_transform, "open": p.get_meta("open"), "body":p.get_meta("home_body")})
	return data

func restore(data: Array) -> void:
	for piece in pieces:
		piece.queue_free()
	pieces.clear()
	for p in data:
		if p is Dictionary and p.get("kind") in KITS and p.get("pose") is Transform3D:
			place(p, bool(p.get("open", false)))
