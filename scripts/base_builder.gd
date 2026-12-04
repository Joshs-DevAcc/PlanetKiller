class_name BaseBuilder
extends Node3D
## Build mode: press B, pick a piece with 1-9, 0 or the mouse wheel, Q to rotate,
## left click to place (costs planks, bricks and so on), right click to remove
## (materials back in full, half the money back). Outside build mode, E opens and closes doors.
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
var _ghost_up := Vector3.UP


func _ready() -> void:
	_ghost_ok_mat = _ghost_material(Color(0.35, 0.85, 1.0, 0.5))
	_ghost_bad_mat = _ghost_material(Color(1.0, 0.25, 0.2, 0.35))
	_rebuild_ghost()


func selected_piece() -> Dictionary:
	return Buildables.PIECES[selected]


func set_building(on: bool) -> void:
	Game.building = on
	_ghost.visible = on
	Game.show_toast("Build mode on" if on else "Build mode off")


func select(index: int) -> void:
	selected = posmod(index, Buildables.PIECES.size())
	_rebuild_ghost()
	selection_changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open or Game.driving:
		return
	if event.is_action_pressed("build_mode"):
		set_building(not Game.building)
		get_viewport().set_input_as_handled()
	elif Game.building and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_building(false)
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed("beacon"):
		teleport_to_beacon()
	elif event.is_action_pressed("interact") and not Game.building and try_toggle_door():
		get_viewport().set_input_as_handled()
	if not Game.building:
		return
	if event is InputEventKey and event.pressed and event.keycode >= KEY_0 and event.keycode <= KEY_9:
		var i: int = 9 if event.keycode == KEY_0 else event.keycode - KEY_1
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
		if not can_afford(piece):
			Game.show_toast("Need %s for a %s. Craft in your inventory (I)" % [cost_text(piece), piece["name"]])
			Sfx.play("deny")
		return false
	if not can_afford(piece):
		return false
	Game.spend(piece["cost"])
	Game.take_materials(piece.get("materials", {}))
	Game.stats["built"] += 1
	place(piece["id"], _ghost_pos, _ghost_yaw, _ghost_up)
	Sfx.play("place")
	return true


func can_afford(piece: Dictionary) -> bool:
	return Game.money >= piece["cost"] and Game.has_materials(piece.get("materials", {}))


## "4 Planks + $10" style text for a piece's price.
static func cost_text(piece: Dictionary) -> String:
	var parts := []
	var mats: Dictionary = piece.get("materials", {})
	for id in mats:
		parts.append("%d %s" % [mats[id], Blocks.block_name(id)])
	if piece["cost"] > 0:
		parts.append("$%d" % piece["cost"])
	return " + ".join(parts) if parts.size() > 0 else "free"


## Opens or closes the door you're looking at. Returns true if there was one.
func try_toggle_door() -> bool:
	if player == null:
		return false
	var hit := _ray(3.5)
	if hit.is_empty():
		return false
	var n := hit["collider"] as Node
	while n != null and n != self:
		if n.has_meta("door"):
			var pivot := n.get_parent() as Node3D
			var open: bool = not n.get_meta("open", false)
			n.set_meta("open", open)
			pivot.create_tween().tween_property(pivot, "rotation:y", -PI / 2 if open else 0.0, 0.25)
			Sfx.play("door")
			return true
		n = n.get_parent()
	return false


## Puts a piece in the world (no cost). Also used when loading a save.
func place(id: String, pos: Vector3, yaw: float, up := Vector3.ZERO) -> Node3D:
	var def: Dictionary = Buildables.PIECES[Buildables.index_of(id)]
	if id == "beacon":
		# Only one beacon: the old one moves.
		for p in pieces.duplicate():
			if p["id"] == "beacon":
				_remove_record(p)
	var node := _make_piece(def)
	add_child(node)
	node.global_position = pos
	if up.is_zero_approx():
		up = player.world.up_at(pos) if player and player.world else Vector3.UP
	node.global_basis = PlanetFrame.align(Basis.IDENTITY, up) * Basis(Vector3.UP, yaw)
	pieces.append({"id": id, "pos": pos, "yaw": yaw, "up": up, "node": node})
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
			if refund > 0:
				Game.add_money(refund)
			Game.give_materials(def.get("materials", {}))
			_remove_record(p)
			Sfx.play("remove")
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
	var frame := PlanetFrame.align(Basis.IDENTITY, player.world.up_at(Game.beacon_position))
	player.global_position = Game.beacon_position + frame * Vector3(1.0, 1.0, 0.0)
	player.velocity = Vector3.ZERO
	Game.show_toast("Teleported to your beacon")


func to_save() -> Array:
	var out := []
	for p in pieces:
		var up: Vector3 = p["up"]
		out.append({"id": p["id"], "pos": [p["pos"].x, p["pos"].y, p["pos"].z], "yaw": p["yaw"], "up": [up.x, up.y, up.z]})
	return out


func from_save(list: Array) -> void:
	clear_all()
	for p in list:
		var id: String = p.get("id", "")
		if id == "ramp":
			id = "roof" # renamed
		if Buildables.index_of(id) < 0:
			continue
		var a: Array = p["pos"]
		var u: Array = p.get("up", [0.0, 1.0, 0.0])
		place(id, Vector3(a[0], a[1], a[2]), float(p.get("yaw", 0.0)), Vector3(u[0], u[1], u[2]).normalized())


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
	var up := player.world.up_at(pos)
	var frame := PlanetFrame.align(Basis.IDENTITY, up)
	var yaw := snappedf(PlanetFrame.heading(player.global_basis, up), PI / 2) + rotation_steps * PI / 2
	var g := Buildables.GRID
	var target := _record_of(_piece_of(hit["collider"]))
	var snap := {}
	if not target.is_empty():
		var target_up: Vector3 = target["up"]
		var target_frame := PlanetFrame.align(Basis.IDENTITY, target_up)
		var origin: Vector3 = target["pos"]
		var local_target := {"id": target["id"], "pos": Vector3.ZERO, "yaw": target["yaw"]}
		snap = snap_to_piece(piece, local_target, target_frame.inverse() * (pos - origin),
				target_frame.inverse() * normal, target_frame.inverse() * (player.camera.global_position - origin), rotation_steps)
		if not snap.is_empty():
			snap["pos"] = origin + target_frame * Vector3(snap["pos"])
			up = target_up
			frame = target_frame
	if not snap.is_empty():
		pos = snap["pos"]
		yaw = snap["yaw"]
	elif piece["id"] == "ladder" and absf(normal.dot(up)) < 0.7:
		# Ladders hang on the wall you're looking at, facing you.
		var flat := normal.slide(up).normalized()
		var local := frame.inverse() * flat
		yaw = atan2(local.x, local.z)
		pos = pos + flat * 0.12 - up * 1.5
	else:
		pos = Vector3(snappedf(pos.x, g), snappedf(pos.y, 0.25), snappedf(pos.z, g))
	_ghost_pos = pos
	_ghost_yaw = yaw
	_ghost_up = up
	_ghost.global_position = pos
	_ghost.global_basis = frame * Basis(Vector3.UP, yaw)
	_ghost_valid = can_afford(piece) and not _overlaps_player(piece, pos, yaw) and not is_taken(piece["id"], pos, yaw)
	_set_ghost_material(_ghost_ok_mat if _ghost_valid else _ghost_bad_mat)


# --- Snapping ---------------------------------------------------------------------------

## What shape a piece is, for snapping: floor, wall, roof, or "" (no snapping).
static func snap_kind(id: String) -> String:
	match id:
		"floor", "wood_floor": return "floor"
		"wall", "window", "door", "brick_wall": return "wall"
		"roof", "ramp": return "roof"
	return ""


## Where a new piece goes when you aim at an existing piece (target is its record).
## Floors join floors edge to edge, walls stand on floor edges and line up with or
## stack on other walls, and roofs sit on wall tops and pair up into a peak.
## Returns {"pos", "yaw"}, or {} to fall back to plain grid placement.
## Q (steps) turns walls into corners and flips roofs.
static func snap_to_piece(piece: Dictionary, target: Dictionary, hit: Vector3, normal: Vector3, eye: Vector3, steps := 0) -> Dictionary:
	var kind := snap_kind(piece["id"])
	var tkind := snap_kind(target["id"])
	if kind == "" or tkind == "":
		return {}
	var tdef: Dictionary = Buildables.PIECES[Buildables.index_of(target["id"])]
	var tsize: Vector3 = tdef["size"]
	var tpos: Vector3 = target["pos"]
	var tyaw: float = target["yaw"]
	var right := Vector3.RIGHT.rotated(Vector3.UP, tyaw) # target's local x
	var back := Vector3.BACK.rotated(Vector3.UP, tyaw) # target's local z
	var local := (hit - tpos).rotated(Vector3.UP, -tyaw)
	var local_eye := (eye - tpos).rotated(Vector3.UP, -tyaw)
	var top := tpos.y + tsize.y
	var odd := steps % 2 == 1
	match [kind, tkind]:
		["floor", "floor"]:
			# Next tile over, toward the edge you aimed nearest. Aiming at the middle of
			# the top face, the tile goes on the side away from you.
			var dir := _edge_dir(local, local_eye, tsize)
			return {"pos": tpos + (right * dir.x + back * dir.y) * tsize.x, "yaw": tyaw}
		["floor", "wall"]:
			# An upper floor on top of the wall, reaching away from you.
			var side := -signf(local_eye.z) if local_eye.z != 0.0 else 1.0
			return {"pos": Vector3(tpos.x, top, tpos.z) + back * side * 1.0, "yaw": tyaw}
		["floor", "roof"]:
			return {}
		["wall", "floor"]:
			# Stand on the floor edge nearest where you aimed.
			var dir := _edge_dir(local, local_eye, tsize)
			var edge := tpos + (right * dir.x + back * dir.y) * tsize.x * 0.5
			var along_x := dir.y != 0.0 # edge runs along local x
			return {"pos": Vector3(edge.x, top, edge.z), "yaw": tyaw + (0.0 if along_x else PI / 2)}
		["wall", "wall"]:
			if normal.y > 0.7 or local.y > tsize.y - 0.15:
				# Stack on top.
				return {"pos": Vector3(tpos.x, top, tpos.z), "yaw": tyaw}
			var side := signf(local.x) if local.x != 0.0 else 1.0
			var end := tpos + right * side * tsize.x * 0.5
			if odd:
				# Corner: turn 90 degrees at the end you aimed at, toward you.
				var toward := signf(local_eye.z) if local_eye.z != 0.0 else 1.0
				return {"pos": end + back * toward * tsize.x * 0.5, "yaw": tyaw + PI / 2}
			# Continue the wall in a straight line.
			return {"pos": tpos + right * side * tsize.x, "yaw": tyaw}
		["roof", "wall"]:
			# Sits on the wall top and rises away from you (Q flips it).
			var away := -signf(local_eye.z) if local_eye.z != 0.0 else 1.0
			if odd:
				away = -away
			var d := back * away
			return {"pos": Vector3(tpos.x, top, tpos.z) + d * tsize.x * 0.5, "yaw": atan2(-d.x, -d.z)}
		["roof", "roof"]:
			# The rising direction of a roof is its local -z.
			if local.z < -0.5 or odd:
				# Aimed at the high edge: the matching slope on the other side makes a peak.
				return {"pos": tpos - back * tsize.z, "yaw": tyaw + PI}
			var side := signf(local.x) if local.x != 0.0 else 1.0
			return {"pos": tpos + right * side * tsize.x, "yaw": tyaw}
		["roof", "floor"]:
			# A ramp leading off the floor edge you aimed at, going down from it.
			var dir := _edge_dir(local, local_eye, tsize)
			var out := right * dir.x + back * dir.y
			return {"pos": Vector3(tpos.x, top - 1.0, tpos.z) + out * tsize.x, "yaw": atan2(out.x, out.z)}
	return {}


## Which edge of a square piece the aim is nearest, as (x, z) with one of them +-1.
## Aiming at the middle picks the edge away from the eye.
static func _edge_dir(local: Vector3, local_eye: Vector3, size: Vector3, middle_goes_away := true) -> Vector2:
	var p := Vector2(local.x, local.z)
	if p.length() < size.x * 0.2 and middle_goes_away:
		p = -Vector2(local_eye.x, local_eye.z)
	if absf(p.x) > absf(p.y):
		return Vector2(signf(p.x), 0)
	return Vector2(0, signf(p.y) if p.y != 0.0 else 1.0)


## True when a piece of the same shape already sits at pos with the same facing.
func is_taken(id: String, pos: Vector3, yaw: float) -> bool:
	var kind := snap_kind(id)
	for p in pieces:
		var same: bool = p["id"] == id or (kind != "" and snap_kind(p["id"]) == kind)
		if not same or p["pos"].distance_to(pos) > 0.2:
			continue
		var turn := absf(wrapf(p["yaw"] - yaw, -PI, PI))
		if kind == "floor" or kind == "" or turn < 0.1 or (kind == "wall" and absf(turn - PI) < 0.1):
			return true
	return false


func _record_of(node: Node3D) -> Dictionary:
	if node == null:
		return {}
	for p in pieces:
		if p["node"] == node:
			return p
	return {}


func _overlaps_player(piece: Dictionary, pos: Vector3, yaw: float) -> bool:
	if piece["id"] == "ladder":
		return false
	var local := (PlanetFrame.align(Basis.IDENTITY, _ghost_up) * Basis(Vector3.UP, yaw)).inverse() * (player.global_position - pos)
	var half: Vector3 = piece["size"] * 0.5
	return absf(local.x) < half.x + 0.35 and absf(local.z) < half.z + 0.35 \
		and local.y > -0.9 and local.y < piece["size"].y + 0.9


func _ray(reach := Buildables.REACH) -> Dictionary:
	var from := player.camera.global_position
	var to := from - player.camera.global_basis.z * reach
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
		"floor", "wall", "wood_floor", "brick_wall":
			_add_box(root, size, Vector3(0, size.y / 2, 0), Vector3.ZERO, mat, not ghost)
			if id == "wall" or id == "wood_floor":
				_add_planks(root, def, size)
			elif id == "brick_wall":
				_add_mortar(root, size)
		"window":
			var side := 0.55
			var sill := 0.9
			var top := 0.5
			_add_box(root, Vector3(size.x, sill, size.z), Vector3(0, sill / 2, 0), Vector3.ZERO, mat, not ghost)
			_add_box(root, Vector3(size.x, top, size.z), Vector3(0, size.y - top / 2, 0), Vector3.ZERO, mat, not ghost)
			var mid := size.y - sill - top
			for sgn in [-1.0, 1.0]:
				_add_box(root, Vector3(side, mid, size.z), Vector3(sgn * (size.x - side) / 2, sill + mid / 2, 0), Vector3.ZERO, mat, not ghost)
			var glass := StandardMaterial3D.new()
			glass.albedo_color = Color(0.7, 0.85, 1.0, 0.25)
			glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.roughness = 0.05
			glass.metallic_specular = 1.0
			_add_box(root, Vector3(size.x - side * 2, mid, 0.04), Vector3(0, sill + mid / 2, 0), Vector3.ZERO, glass, not ghost)
		"door":
			var side := 0.6
			var top := 0.4
			var mid := size.y - top
			_add_box(root, Vector3(size.x, top, size.z), Vector3(0, size.y - top / 2, 0), Vector3.ZERO, mat, not ghost)
			for sgn in [-1.0, 1.0]:
				_add_box(root, Vector3(side, mid, size.z), Vector3(sgn * (size.x - side) / 2, mid / 2, 0), Vector3.ZERO, mat, not ghost)
			# The door itself swings on a hinge at its left edge.
			var width := size.x - side * 2
			var pivot := Node3D.new()
			pivot.position = Vector3(-width / 2, 0, 0)
			root.add_child(pivot)
			var panel_mat := StandardMaterial3D.new()
			panel_mat.albedo_color = def["color"].darkened(0.15)
			var panel: Node3D = pivot
			if not ghost:
				var body := StaticBody3D.new()
				body.set_meta("door", true)
				pivot.add_child(body)
				panel = body
			_add_box(panel, Vector3(width - 0.04, mid - 0.04, 0.08), Vector3(width / 2, mid / 2, 0), Vector3.ZERO, panel_mat, not ghost)
			var knob := StandardMaterial3D.new()
			knob.albedo_color = Color(0.85, 0.7, 0.3)
			knob.metallic = 0.8
			_add_box(panel, Vector3(0.06, 0.06, 0.16), Vector3(width - 0.15, 1.0, 0), Vector3.ZERO, knob, false)
		"roof", "ramp":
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
			bulb_mat.emission_energy_multiplier = 0.85 if id == "lamp" else 3.0
			_add_box(root, Vector3(size.x, size.x, size.x), Vector3(0, size.y, 0), Vector3(0, PI / 4, 0), bulb_mat, false)
			if id == "lamp":
				var rim := StandardMaterial3D.new()
				rim.albedo_color = Color("#866548")
				rim.metallic = 0.45
				rim.roughness = 0.62
				_add_box(root, Vector3(0.38, 0.13, 0.38), Vector3.UP * 0.065, Vector3.ZERO, post, false)
				_add_box(root, Vector3(0.44, 0.07, 0.44), Vector3.UP * (size.y + 0.18), Vector3.ZERO, rim, false)
				_add_box(root, Vector3(0.37, 0.07, 0.37), Vector3.UP * (size.y - 0.17), Vector3.ZERO, post, false)
				for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
					_add_box(root, Vector3(0.027, 0.30, 0.027), Vector3(corner.x * 0.145, size.y, corner.y * 0.145), Vector3.ZERO, post, false)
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


## Thin dark lines so wood pieces read as boards.
func _add_planks(root: Node3D, def: Dictionary, size: Vector3) -> void:
	var line := StandardMaterial3D.new()
	line.albedo_color = def["color"].darkened(0.35)
	if size.y > size.z: # wall: horizontal boards on both faces
		for i in range(1, int(size.y / 0.42) + 1):
			for face in [-1.0, 1.0]:
				_add_box(root, Vector3(size.x, 0.03, 0.01), Vector3(0, i * 0.42, face * (size.z / 2 + 0.005)), Vector3.ZERO, line, false)
	else: # floor: boards on top
		for i in range(1, 5):
			_add_box(root, Vector3(0.03, 0.01, size.z), Vector3(-size.x / 2 + i * size.x / 5, size.y + 0.005, 0), Vector3.ZERO, line, false)


func _add_mortar(root: Node3D, size: Vector3) -> void:
	var line := StandardMaterial3D.new()
	line.albedo_color = Color(0.42, 0.4, 0.38)
	for i in range(1, int(size.y / 0.35) + 1):
		for face in [-1.0, 1.0]:
			_add_box(root, Vector3(size.x, 0.035, 0.01), Vector3(0, i * 0.35, face * (size.z / 2 + 0.005)), Vector3.ZERO, line, false)
			var offset := 0.25 if i % 2 == 0 else -0.25
			for k in [-0.5, 0.5]:
				_add_box(root, Vector3(0.035, 0.35, 0.01), Vector3(k + offset, i * 0.35 - 0.175, face * (size.z / 2 + 0.005)), Vector3.ZERO, line, false)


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
