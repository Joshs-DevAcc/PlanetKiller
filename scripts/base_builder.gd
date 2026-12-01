class_name BaseBuilder
extends Node3D
## Build mode: press B, pick a piece with 1-6 or the mouse wheel, Q to rotate,
## left click to place (costs money), right click to remove (half refund).
## Pieces are listed in scripts/data/buildables.gd.

const LADDER_LAYER := 16 # physics layer 5: ladders you can climb
const SOFT_LAYER := 32 # physics layer 6: pieces you can't bump into (ladders) but can still remove

signal selection_changed

var player: Player
var selected := 0
var rotation_steps := 0
## Every placed piece: {"id": String, "pos": Vector3, "yaw": float, "node": Node3D}
var pieces: Array[Dictionary] = []

var _ghost: Node3D
var _ghost_ok_mat: StandardMaterial3D
var _ghost_bad_mat: StandardMaterial3D
var _ghost_valid := false
var _ghost_pos := Vector3.ZERO
var _ghost_yaw := 0.0


func _ready() -> void:
	_ghost_ok_mat = _ghost_material(Color(0.35, 0.85, 1.0, 0.5))
	_ghost_bad_mat = _ghost_material(Color(1.0, 0.25, 0.2, 0.35))
	_rebuild_ghost()


func selected_piece() -> Dictionary:
	return Buildables.PIECES[selected]


func set_building(on: bool) -> void:
	Game.building = on
	_ghost.visible = on
	Game.show_toast("Build mode: 1-6 pick, Q rotate, left click place, right click remove, B to exit" if on else "Build mode off")


func select(index: int) -> void:
	selected = posmod(index, Buildables.PIECES.size())
	_rebuild_ghost()
	selection_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open:
		return
	if event.is_action_pressed("build_mode"):
		set_building(not Game.building)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("beacon"):
		teleport_to_beacon()
	if not Game.building:
		return
	if event is InputEventKey and event.pressed and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var i: int = event.keycode - KEY_1
		if i < Buildables.PIECES.size():
			select(i)
	elif event.is_action_pressed("rotate"):
		rotation_steps = (rotation_steps + 1) % 4
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: select(selected - 1)
			MOUSE_BUTTON_WHEEL_DOWN: select(selected + 1)
			MOUSE_BUTTON_LEFT: try_place()
			MOUSE_BUTTON_RIGHT: try_remove()


func _process(_delta: float) -> void:
	if not Game.building or player == null:
		return
	_update_ghost()


# --- Placing and removing -----------------------------------------------------------

## Places the selected piece where the ghost is. Returns true on success.
func try_place() -> bool:
	_update_ghost()
	var piece := selected_piece()
	if not _ghost_valid:
		return false
	if not Game.spend(piece["cost"]):
		Game.show_toast("Not enough money for a %s ($%d)" % [piece["name"], piece["cost"]])
		return false
	place(piece["id"], _ghost_pos, _ghost_yaw)
	return true


## Puts a piece in the world (no cost). Also used when loading a save.
func place(id: String, pos: Vector3, yaw: float) -> Node3D:
	var def: Dictionary = Buildables.PIECES[Buildables.index_of(id)]
	if id == "beacon":
		# Only one beacon: the old one moves.
		for p in pieces.duplicate():
			if p["id"] == "beacon":
				_remove_record(p)
	var node := _make_piece(def)
	add_child(node)
	node.global_position = pos
	node.rotation.y = yaw
	pieces.append({"id": id, "pos": pos, "yaw": yaw, "node": node})
	if id == "beacon":
		Game.beacon_position = pos
		Game.show_toast("Beacon placed. Press T anywhere to come back here")
	return node


func try_remove() -> bool:
	var hit := _ray()
	if hit.is_empty():
		return false
	var node := _piece_of(hit["collider"])
	if node == null:
		return false
	for p in pieces:
		if p["node"] == node:
			var def: Dictionary = Buildables.PIECES[Buildables.index_of(p["id"])]
			var refund := int(def["cost"] * Buildables.REFUND)
			Game.add_money(refund)
			_remove_record(p)
			return true
	return false


func clear_all() -> void:
	for p in pieces.duplicate():
		_remove_record(p)


func _remove_record(p: Dictionary) -> void:
	pieces.erase(p)
	if is_instance_valid(p["node"]):
		p["node"].queue_free()
	if p["id"] == "beacon":
		Game.beacon_position = Vector3.INF


func teleport_to_beacon() -> void:
	if Game.beacon_position == Vector3.INF:
		Game.show_toast("No Mine Beacon yet. Place one in build mode (B)")
		return
	player.global_position = Game.beacon_position + Vector3(1.0, 1.0, 0.0)
	player.velocity = Vector3.ZERO
	Game.show_toast("Teleported to your beacon")


func to_save() -> Array:
	var out := []
	for p in pieces:
		out.append({"id": p["id"], "pos": [p["pos"].x, p["pos"].y, p["pos"].z], "yaw": p["yaw"]})
	return out


func from_save(list: Array) -> void:
	clear_all()
	for p in list:
		if Buildables.index_of(p.get("id", "")) < 0:
			continue
		var a: Array = p["pos"]
		place(p["id"], Vector3(a[0], a[1], a[2]), float(p.get("yaw", 0.0)))


# --- Ghost preview ------------------------------------------------------------------

func _update_ghost() -> void:
	var hit := _ray()
	if hit.is_empty():
		_ghost.visible = false
		_ghost_valid = false
		return
	_ghost.visible = true
	var piece := selected_piece()
	var pos: Vector3 = hit["position"]
	var normal: Vector3 = hit["normal"]
	var yaw := snappedf(player.rotation.y, PI / 2) + rotation_steps * PI / 2
	var g := Buildables.GRID
	if piece["id"] == "ladder" and absf(normal.y) < 0.7:
		# Ladders hang on the wall you're looking at, facing you.
		var flat := Vector3(normal.x, 0, normal.z).normalized()
		yaw = atan2(flat.x, flat.z)
		pos = pos + flat * 0.12 - Vector3(0, 1.5, 0)
	else:
		pos = Vector3(snappedf(pos.x, g), snappedf(pos.y, 0.25), snappedf(pos.z, g))
	_ghost_pos = pos
	_ghost_yaw = yaw
	_ghost.global_position = pos
	_ghost.rotation.y = yaw
	_ghost_valid = Game.money >= piece["cost"] and not _overlaps_player(piece, pos, yaw)
	_set_ghost_material(_ghost_ok_mat if _ghost_valid else _ghost_bad_mat)


func _overlaps_player(piece: Dictionary, pos: Vector3, yaw: float) -> bool:
	if piece["id"] == "ladder":
		return false
	var local := (player.global_position - pos).rotated(Vector3.UP, -yaw)
	var half: Vector3 = piece["size"] * 0.5
	return absf(local.x) < half.x + 0.35 and absf(local.z) < half.z + 0.35 \
		and local.y > -0.9 and local.y < piece["size"].y + 0.9


func _ray() -> Dictionary:
	var from := player.camera.global_position
	var to := from - player.camera.global_basis.z * Buildables.REACH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1 | SOFT_LAYER
	query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _piece_of(collider: Object) -> Node3D:
	var n := collider as Node
	while n != null and n != self:
		if n.has_meta("piece"):
			return n as Node3D
		n = n.get_parent()
	return null


func _rebuild_ghost() -> void:
	if _ghost:
		_ghost.queue_free()
	_ghost = _make_piece(selected_piece(), true)
	_ghost.visible = Game.building
	add_child(_ghost)


func _set_ghost_material(mat: Material) -> void:
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


func _ghost_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	return m


# --- Piece models -------------------------------------------------------------------

## Builds a piece. Its origin is the middle of its bottom face.
## A ghost has no collision, lights or effects.
func _make_piece(def: Dictionary, ghost := false) -> Node3D:
	var id: String = def["id"]
	var size: Vector3 = def["size"]
	var root: Node3D
	if ghost:
		root = Node3D.new()
	else:
		var body := StaticBody3D.new()
		body.set_meta("piece", true)
		root = body
	var mat := StandardMaterial3D.new()
	mat.albedo_color = def["color"]
	mat.roughness = 0.85
	match id:
		"floor", "wall":
			_add_box(root, size, Vector3(0, size.y / 2, 0), Vector3.ZERO, mat, not ghost)
		"ramp":
			var length := Vector2(size.z, size.y).length()
			var tilt := atan2(size.y, size.z)
			_add_box(root, Vector3(size.x, 0.2, length), Vector3(0, size.y / 2, 0), Vector3(tilt, 0, 0), mat, not ghost)
		"ladder":
			for side in [-1.0, 1.0]:
				_add_box(root, Vector3(0.08, size.y, 0.08), Vector3(side * size.x / 2, size.y / 2, 0), Vector3.ZERO, mat, false)
			for i in 8:
				_add_box(root, Vector3(size.x, 0.06, 0.06), Vector3(0, 0.2 + i * 0.38, 0), Vector3.ZERO, mat, false)
			if not ghost:
				(root as StaticBody3D).collision_layer = SOFT_LAYER
				var thin := CollisionShape3D.new()
				var tb := BoxShape3D.new()
				tb.size = Vector3(size.x, size.y, 0.1)
				thin.shape = tb
				thin.position = Vector3(0, size.y / 2, 0)
				root.add_child(thin)
				var climb := Area3D.new()
				climb.collision_layer = LADDER_LAYER
				climb.collision_mask = 0
				climb.monitoring = false
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(size.x + 0.3, size.y + 0.6, 0.9)
				cs.shape = box
				cs.position = Vector3(0, size.y / 2 + 0.3, 0.3)
				climb.add_child(cs)
				root.add_child(climb)
		"lamp", "beacon":
			var post := StandardMaterial3D.new()
			post.albedo_color = Color(0.2, 0.2, 0.22)
			_add_box(root, Vector3(size.x * 0.5, size.y, size.z * 0.5), Vector3(0, size.y / 2, 0), Vector3.ZERO, post, not ghost)
			var bulb_mat := StandardMaterial3D.new()
			bulb_mat.albedo_color = def["color"]
			bulb_mat.emission_enabled = true
			bulb_mat.emission = def["color"]
			bulb_mat.emission_energy_multiplier = 3.0
			_add_box(root, Vector3(size.x, size.x, size.x), Vector3(0, size.y, 0), Vector3(0, PI / 4, 0), bulb_mat, false)
			if not ghost:
				var light := OmniLight3D.new()
				light.light_color = def["color"]
				light.light_energy = 1.4
				light.omni_range = 9.0 if id == "lamp" else 6.0
				light.position = Vector3(0, size.y, 0)
				root.add_child(light)
				if id == "beacon":
					# A tall beam so you can spot it from far away.
					var beam := MeshInstance3D.new()
					var cyl := CylinderMesh.new()
					cyl.top_radius = 0.12
					cyl.bottom_radius = 0.12
					cyl.height = 30.0
					var beam_mat := StandardMaterial3D.new()
					beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					beam_mat.albedo_color = Color(def["color"], 0.35)
					cyl.material = beam_mat
					beam.mesh = cyl
					beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					beam.position = Vector3(0, size.y + 15.0, 0)
					root.add_child(beam)
	return root


func _add_box(root: Node3D, size: Vector3, pos: Vector3, rot: Vector3, mat: Material, collide: bool) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	mi.mesh = m
	mi.position = pos
	mi.rotation = rot
	root.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		cs.shape = box
		cs.position = pos
		cs.rotation = rot
		root.add_child(cs)
