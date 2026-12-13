extends Node3D
## Pieces use a radial frame. A floor supplies the common grid for its walls and neighbours.
const Plans = preload("res://solar/industry/blueprints.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const BeltSnap = preload("res://solar/industry/belt_snap.gd")
const BeltPreview = preload("res://solar/industry/belt_preview.gd")
const Freight = preload("res://solar/industry/freight.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Kits = preload("res://solar/industry/base_kits.gd")
const DecorSnap = preload("res://solar/industry/decor_snap.gd")
const KITS := Plans.KITS
const BAY := 2.8
const HEIGHT := 2.45
var pieces: Array[StaticBody3D] = []
var world
var bores
var preview_socket := {}
var network := Freight.new()
var sites := {}
var next_site := 1
var fitting_models := {}
var checked_mass := {}
var online: StandardMaterial3D
var standby: StandardMaterial3D
var warning: StandardMaterial3D
var belt_preview := BeltPreview.new()
var bore_preview := MeshInstance3D.new()
var pit_rim := MeshInstance3D.new()
var rim_shape := Vector2.ZERO
var guide_arrow: MeshInstance3D
var preview: MeshInstance3D
var ghost: StandardMaterial3D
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
	online = _material(Color("#57efc6"),.12)
	standby = _material(Color("#dce8ea"),.18)
	warning = _material(Color("#ee916a"),.20)
	for mat in [online,standby,warning]:
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
	network.online = online
	network.standby = standby
	network.busy = warning
	var services := preload("res://solar/industry/base_services.gd").new()
	services.name = "Services"
	add_child(services)
	var freight_display := preload("res://solar/industry/freight_display.gd").new()
	freight_display.name = "FreightLoads"
	freight_display.network = network
	add_child(freight_display)
	preview = MeshInstance3D.new()
	ghost = _material(Color(0.35, 0.92, 0.78, 0.38), 0.1)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ghost_box := BoxMesh.new()
	ghost_box.material = ghost
	preview.mesh = ghost_box
	preview.visible = false
	add_child(preview)
	var arrow_mesh := PrismMesh.new()
	arrow_mesh.size = Vector3(.42,.55,.10)
	arrow_mesh.material = online
	guide_arrow = MeshInstance3D.new()
	guide_arrow.mesh = arrow_mesh
	preview.add_child(guide_arrow)
	guide_arrow.rotation.x = -PI/2
	add_child(belt_preview)
	belt_preview.setup()
	bore_preview.material_override = ghost
	bore_preview.hide()
	add_child(bore_preview)
	bore_preview.add_child(pit_rim)
	pit_rim.material_override = belt_preview.discharge

func _material(tint: Color, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.metallic = metal
	material.roughness = 0.48
	return material

func layout(kind: String, hit: Dictionary, center: Vector3, heading: Vector3, turns: int, deck_up := Vector3.ZERO) -> Dictionary:
	if kind not in KITS or hit.is_empty():
		return {}
	if kind in Plans.LINKS:
		var snap: Variant = BeltSnap.layout(self, kind, hit, center, turns, deck_up)
		if snap is Dictionary: return snap
	if DecorSnap.handles(kind):
		var decor: Variant = DecorSnap.layout(self, kind, hit, center, turns, deck_up)
		if decor is Dictionary: return decor
	var point: Vector3 = hit.position
	var normal := (point - center).normalized() if deck_up.is_zero_approx() else deck_up
	var direction := heading.slide(normal)
	if direction.length_squared() < 0.005:
		direction = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP)
	var axes := Basis.looking_at(direction.normalized(), normal).rotated(normal, turns * PI / 2)
	var footing := hit.get("collider") as StaticBody3D
	var parent_id := 0
	var ground_socket := false
	var grid := axes
	if is_instance_valid(footing) and footing.has_meta("kit"):
		parent_id = footing.get_meta("site")
		var host: String = footing.get_meta("kit")
		var base := footing.global_transform
		var relative: Vector3 = base.affine_inverse() * point
		var edge := Vector3(signf(relative.x),0,0) if absf(relative.x) > absf(relative.z) else Vector3(0,0,-1 if relative.z <= 0 else 1)
		if host == "stairs":
			if kind not in Plans.PANELS: return {}
			point = base * Vector3(0,HEIGHT,-BAY)
		elif host in Plans.WALLS:
			if Plans.free_standing(kind) or kind == "stairs" or host == "railing": return {}
			point = base * Vector3(0,HEIGHT,0)
			if kind in Plans.PANELS:
				point += base.basis.z*(BAY/2 if relative.z >= 0 else -BAY/2)
		elif host in Plans.PANELS:
			if Plans.free_standing(kind) or kind == "stairs":
				point = base.origin + base.basis.y*(.24 if host == "mount" else .18)
			elif kind in Plans.WALLS:
				point = base*(edge*BAY/2)
				if edge.x != 0:
					base.basis = base.basis.rotated(base.basis.y,PI/2)
			else:
				point = base*(edge*BAY)
		else:
			if not Plans.free_standing(kind): return {}
			point = base*(edge*BAY)
			parent_id = 0
			ground_socket = deck_up.is_zero_approx()
			for deck in pieces:
				if deck.get_meta("kit") in Plans.PANELS and deck.global_position.distance_squared_to(point) < .18:
					parent_id = deck.get_meta("site")
					break
		grid = base.basis
		axes = grid.rotated(grid.y,turns*PI/2)
		if kind in Plans.WALLS: axes = grid.rotated(grid.y,(turns%2)*PI)
	elif hit.normal.dot(normal) < (.12 if kind in Plans.LINKS else .4):
		return {}
	elif kind in Plans.LINKS and deck_up.is_zero_approx():
		axes = _align_to_neighbours(point, normal, direction.normalized(), turns, axes)
		var ground_normal: Vector3 = hit.normal.normalized()
		var tilt := normal.angle_to(ground_normal)
		if tilt > .01:
			var ground_up := normal.slerp(ground_normal,minf(1.0,acos(BeltSnap.CLAMP_GRADE_COS)/tilt))
			axes = Basis.looking_at((-axes.z).slide(ground_up).normalized(),ground_up)
	var home := world.nearest_body(point) as int if deck_up.is_zero_approx() else -1
	var body_id: int = footing.get_meta("home_body",home) if is_instance_valid(footing) else home
	for piece in pieces:
		if piece == footing or piece.get_meta("site") == parent_id: continue
		if piece.get_meta("home_body") == body_id and piece.global_position.distance_squared_to(point) < .13:
			return {}
	if ground_socket and parent_id == 0:
		# The next segment follows a round or excavated surface. A long line
		# built out from a bore must not keep climbing its original tangent.
		var radial := (point-center).normalized()
		var query := PhysicsRayQueryParameters3D.create(point+radial*1.2,point-radial*1.6,1)
		var ground := get_world_3d().direct_space_state.intersect_ray(query)
		if ground.is_empty() or ground.collider.get_meta("solar_body",-1) != body_id: return {}
		point = ground.position
		radial = (point-center).normalized()
		var forward := (-axes.z).slide(radial)
		if forward.length_squared() < .01: return {}
		axes = Basis.looking_at(forward.normalized(),radial)
	if kind == "teleporter" and body_id < 0: return {}
	var pose := Transform3D(axes.orthonormalized(), point)
	var plan := {"kind":kind,"pose":pose,"body":body_id,"parent":parent_id,"anchored":parent_id == 0 and body_id >= 0}
	if kind in Plans.LINKS:
		if not BeltSnap.footprint_free(pieces, kind, pose, body_id, parent_id): return {}
		plan.port_version = 1
		plan.snap_hint = "Free placement · R to rotate"
	return plan

# A free-standing fitting near other fittings joins their grid. Its heading
# turns to the closest of their four sides, then R still rotates it.
func _align_to_neighbours(point: Vector3, normal: Vector3, heading: Vector3, turns: int, fallback: Basis) -> Basis:
	var nearest: StaticBody3D = null
	var best := 36.0
	for piece in pieces:
		if piece.get_meta("kit") not in Plans.LINKS: continue
		var gap := piece.global_position.distance_squared_to(point)
		if gap < best:
			best = gap
			nearest = piece
	if nearest == null: return fallback
	var forward := (-nearest.global_basis.z).slide(normal)
	if forward.length_squared() < 0.01: return fallback
	forward = forward.normalized()
	var best_dot := -2.0
	var chosen := forward
	for quarter in 4:
		var candidate := forward.rotated(normal, quarter*PI/2)
		if candidate.dot(heading) > best_dot:
			best_dot = candidate.dot(heading)
			chosen = candidate
	return Basis.looking_at(chosen, normal).rotated(normal, turns*PI/2)

func show_preview(plan: Dictionary) -> void:
	preview_socket = plan.get("preview_socket",{})
	var belt: bool = not plan.is_empty() and plan.get("kind", "") in Plans.LINKS
	belt_preview.visible = belt
	bore_preview.visible = plan.get("kind","") == "extractor"
	preview.visible = not plan.is_empty() and not belt and not bore_preview.visible
	if bore_preview.visible: _show_bore(plan)
	if belt: belt_preview.update_shape(self, plan)
	if not preview.visible: return
	var size := Fittings.dimensions(plan.kind)
	var shape := ghost_mesh(plan.kind)
	preview.mesh = shape
	preview.material_override = ghost
	# Real models sit on their base; the fallback box is centred.
	preview.global_transform = plan.pose if not shape is BoxMesh else plan.pose.translated_local(Vector3.UP*size.y*.5)
	guide_arrow.visible = plan.kind in Plans.MACHINES or plan.kind == "stairs"
	guide_arrow.position = Vector3(0,size.y*.5+.10,-size.z*.25)

var _ghost_box := BoxMesh.new()

## The real merged model of a kit for the placement ghost. Pieces drawn the
## old way (floor, wall, door, window) fall back to their bounding box.
func ghost_mesh(kind: String) -> Mesh:
	if not fitting_models.has(kind) and (Plans.RECIPES.has(kind) or Kits.RECIPES.has(kind)):
		var sample := StaticBody3D.new()
		Fittings.install(self,sample,kind)
		sample.free()
	if fitting_models.has(kind): return fitting_models[kind].mesh
	_ghost_box.size = Fittings.dimensions(kind)
	return _ghost_box

func _show_bore(plan: Dictionary) -> void:
	var art = preload("res://solar/industry/bore_model.gd")
	if not art._housing:
		var sample := StaticBody3D.new()
		art.install(bores,sample)
		sample.free()
	bore_preview.mesh = art._housing
	bore_preview.global_transform = plan.pose
	pit_rim.visible = plan.route == bores.PIT
	if not pit_rim.visible: return
	var center: Vector3 = world.center_of(plan.body)
	var radius: float = plan.pose.origin.distance_to(center)
	var width: float = plan.pit_width
	# In the rig's radial frame the pit always opens forward. Reuse a ring
	# while crossing short, level patches rather than rebuilding every tick.
	var key := Vector2(snappedf(radius,.05),width)
	if key == rim_shape: return
	rim_shape = key
	var axis := Vector3.UP.rotated(Vector3.LEFT,(width+bores.PIT_SETBACK)/radius)
	var entry := Vector3.UP.slide(axis).normalized()
	var edge := axis.rotated(entry.cross(axis).normalized(),-width/radius)
	var vertices := PackedVector3Array()
	for i in 65:
		vertices.append(edge.rotated(axis,TAU*i/64.0)*(radius+.18)-Vector3.UP*radius)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP,arrays)
	pit_rim.mesh = ring

func place(plan: Dictionary, opened := false) -> StaticBody3D:
	var kind := str(plan.kind)
	var body := StaticBody3D.new()
	var id := int(plan.get("site",next_site))
	if id <= 0 or sites.has(id): id = next_site
	next_site = maxi(next_site,id+1)
	sites[id] = body
	network.dirty = true
	body.set_meta("kit", kind)
	if kind == "belt" and (plan.get("fit_intake",false) or plan.get("coupled",false)): body.set_meta("coupled",true)
	if kind in Plans.LINKS and plan.get("port_version", 0) == 1:
		body.set_meta("port_version", 1)
	if kind == "belt" and int(plan.get("bend", 0)) in [-1, 1]:
		body.set_meta("bend", int(plan.bend))
	body.set_meta("site",id)
	body.set_meta("parent",int(plan.get("parent",0)))
	body.set_meta("anchored",bool(plan.get("anchored",false)))
	if kind == "depot":
		body.set_meta("freight",_stock(plan.get("freight",{})))
		body.set_meta("deposited",_stock(plan.get("deposited",{})))
	if kind == "locker":
		body.set_meta("locker",_stock(plan.get("locker",{})))
	if kind == "filter":
		var filter := str(plan.get("filter",""))
		body.set_meta("filter",filter if Catalog.ORES.has(filter) else "")
	body.set_meta("home_body", int(plan.get("body",world.nearest_body(plan.pose.origin))))
	body.set_meta("open", opened)
	add_child(body)
	body.global_transform = plan.pose
	pieces.append(body)
	if Plans.RECIPES.has(kind) or Kits.RECIPES.has(kind):
		Fittings.install(self,body,kind)
		Kits.decorate(self,body,kind)
		if kind == "shutter" and opened: Kits.roll(body,true)
		var lift := float(plan.get("lift", 0.0))
		if kind in Plans.LINKS and lift >= BeltSnap.LEG_MIN and lift <= BeltSnap.MAX_LIFT:
			body.set_meta("lift", lift)
			_trestle(body, kind, lift)
	elif kind == "floor":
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

# Fittings that bridge a dip or a slope stand on braced legs down to the ground.
func _trestle(body: StaticBody3D, kind: String, lift: float) -> void:
	var size := Fittings.dimensions(kind)
	var half_x := minf(size.x*0.5 - 0.12, 1.2)
	var ends := [-0.85, 0.85] if lift > 1.6 or size.x > 2.0 else [0.0]
	for end: float in ends:
		for side in [-1.0, 1.0]:
			var foot := Vector3(side*half_x, -lift*0.5, end)
			_box(body, Vector3(0.12, lift, 0.12), foot, trim, false)
			_box(body, Vector3(0.30, 0.06, 0.30), Vector3(side*half_x, -lift+0.03, end), steel, false)
		if lift > 0.9:
			var brace := _box(body, Vector3(half_x*2.0, 0.07, 0.07), Vector3(0, -lift*0.55, end), signal_paint, false)
			brace.rotation.z = atan2(lift*0.5, half_x*2.0)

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
	if collider is StaticBody3D and collider in pieces and collider.get_meta("kit", "") == "shutter":
		Kits.roll(collider, not collider.get_meta("open"))
		return true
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

func _stock(raw: Variant) -> Dictionary:
	var result := {}
	if raw is Dictionary:
		for ore in Catalog.ORES:
			var amount: Variant = raw.get(ore,0)
			if amount is int and amount > 0: result[ore] = amount
	return result

func _remove_piece(part: StaticBody3D) -> void:
	if part.get_meta("kit") == "depot": network.salvage_depot(part)
	if part.get_meta("kit") == "locker":
		# A collapsed locker spills into the base's loose-freight bin.
		var stock: Dictionary = part.get_meta("locker",{})
		for ore in stock: network._salvage(part.get_meta("home_body"),"assayed",ore,int(stock[ore]))
		stock.clear()
	sites.erase(part.get_meta("site"))
	pieces.erase(part)
	part.collision_layer = 0
	part.queue_free()
	network.dirty = true

func reclaim_hint(part: Object) -> String:
	if part not in pieces: return ""
	if part.get_meta("kit") == "depot" and (not part.get_meta("freight").is_empty() or not part.get_meta("deposited").is_empty()):
		return "Empty this stockpile before reclaiming it."
	if part.get_meta("kit") == "locker" and not part.get_meta("locker",{}).is_empty():
		return "Empty this locker before reclaiming it."
	for piece in pieces:
		if piece.get_meta("parent") == part.get_meta("site"):
			return "Reclaim the attached construction first."
	return ""

func reclaim(collider: Object) -> String:
	if collider not in pieces or not reclaim_hint(collider).is_empty(): return ""
	var kind := str(collider.get_meta("kit"))
	_remove_piece(collider)
	return kind

func retire_body(body_id: int) -> void:
	for i in range(pieces.size()-1,-1,-1):
		if pieces[i].get_meta("home_body") == body_id: _remove_piece(pieces[i])

func follow_worlds(previous: Array[Vector3]) -> void:
	for part in pieces:
		var body: int = part.get_meta("home_body")
		if body <= 0: continue
		if not part.has_meta("surface_anchor"):
			part.set_meta("surface_anchor",part.global_position-previous[body])
		part.global_position = world.center_of(body) + Vector3(part.get_meta("surface_anchor"))


func validate_supports() -> void:
	if pieces.is_empty(): return
	var changed := {}
	for id in world.body_count():
		var mass: int = world.bodies[id].remaining
		if checked_mass.get(id,-1) != mass:
			changed[id] = true
			checked_mass[id] = mass
	for part in pieces.duplicate():
		var id: int = part.get_meta("home_body")
		if id < 0: continue
		if not changed.has(id) and not network.dirty: continue
		if world.is_fractured(id):
			_remove_piece(part)
			continue
		if not part.get_meta("anchored"): continue
		var anchor: Vector3 = part.global_position - world.center_of(id)
		var up: Vector3 = part.global_basis.y
		if part.get_meta("kit") in Kits.WALL_MOUNTS:
			if not DecorSnap.supported(world.bodies[id], anchor, part.global_basis): _remove_piece(part)
			continue
		if not world.bodies[id].solid_at(anchor-up*.65) and not world.bodies[id].solid_at(anchor-up*1.40):
			_remove_piece(part)
	# Parents precede their children in the construction/save order.
	for part in pieces.duplicate():
		var parent_id: int = part.get_meta("parent")
		if parent_id != 0 and not sites.has(parent_id): _remove_piece(part)

func serialize() -> Array:
	var data := []
	for p in pieces:
		var record := {"kind":p.get_meta("kit"), "pose":p.global_transform, "open":p.get_meta("open"),
			"body":p.get_meta("home_body"),"site":p.get_meta("site"),"parent":p.get_meta("parent"),"anchored":p.get_meta("anchored")}
		for key in ["freight","deposited","filter","port_version","bend","lift","coupled","locker"]:
			if p.has_meta(key):
				var value: Variant = p.get_meta(key)
				record[key] = value.duplicate() if value is Dictionary else value
		data.append(record)
	return data

func restore(data: Array) -> void:
	for piece in pieces:
		piece.collision_layer = 0
		piece.queue_free()
	pieces.clear()
	sites.clear()
	checked_mass.clear()
	next_site = 1
	network.dirty = true
	for record in data:
		if not record is Dictionary: continue
		var p: Dictionary = record
		if p.get("kind") == "pipe":
			p = p.duplicate()
			p.kind = "belt"
		if p.get("kind") in KITS and p.get("pose") is Transform3D and p.pose.is_finite():
			var home := int(p.get("body",world.nearest_body(p.pose.origin)))
			if home >= -1 and home < world.body_count() and (home < 0 or not world.is_fractured(home)):
				place(p,bool(p.get("open",false)))

func storage_transfer(part: StaticBody3D, economy, deposit: bool) -> String:
	if part not in pieces or part.get_meta("kit") != "depot": return "Stockpile unavailable"
	var stored: Dictionary = part.get_meta("deposited")
	var moved := 0
	if deposit:
		var room := network.free_space(part)
		for ore in economy.cargo.keys():
			var count := mini(int(economy.cargo[ore]),room)
			if count == 0: continue
			stored[ore] = int(stored.get(ore,0))+count
			economy.cargo[ore] -= count
			if economy.cargo[ore] == 0: economy.cargo.erase(ore)
			moved += count
			room -= count
		return "Deposited %d units" % moved
	# Previously assayed cargo earns no second collection reward.
	for ore in stored.keys():
		var count := mini(int(stored[ore]),maxi(0,int(economy.stat("cargo_capacity"))-economy.cargo_used()))
		if count == 0: continue
		economy.cargo[ore] = int(economy.cargo.get(ore,0))+count
		stored[ore] -= count
		if stored[ore] == 0: stored.erase(ore)
		moved += count
	var fresh: Dictionary = part.get_meta("freight")
	var accepted: Dictionary = economy.collect(fresh,part.get_meta("home_body"))
	for ore in accepted:
		fresh[ore] -= int(accepted[ore])
		moved += int(accepted[ore])
		if fresh[ore] == 0: fresh.erase(ore)
	return "Withdrew %d units" % moved

func destinations(source: StaticBody3D) -> Array:
	var result := []
	if source not in pieces or source.get_meta("kit") != "teleporter": return result
	for p in pieces:
		var home: int = p.get_meta("home_body")
		if p.get_meta("kit") == "teleporter" and home >= 0 and home != source.get_meta("home_body") and world.can_land(home) and not world.is_fractured(home):
			result.append({"id":p.get_meta("site"),"name":"%s · pad %d" % [world.body_name(home),p.get_meta("site")]})
	return result

func arrival(source: StaticBody3D, target: int) -> Dictionary:
	validate_supports()
	var allowed := false
	for dest in destinations(source):
		if dest.id == target: allowed = true
	if not allowed: return {}
	var pad: StaticBody3D = sites[target]
	var pose := pad.global_transform.translated_local(Vector3.UP*.28)
	# Check the seated boots-to-helmet space. A wall built on the landing can block travel.
	var hull := CapsuleShape3D.new()
	hull.radius = .38
	hull.height = 1.82
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = hull
	probe.transform = pose.translated_local(Vector3.UP*1.02)
	probe.collision_mask = 1
	if not get_world_3d().direct_space_state.intersect_shape(probe,1).is_empty(): return {}
	return {"body":pad.get_meta("home_body"),"pose":pose}
