extends Node3D
## Deployed bores cut the same finite density field as hand tools. Their hoppers
## are part of the expedition save; starting the game never simulates missed time.
const Catalog = preload("res://solar/economy/catalog.gd")
const MAX_RIGS := 6
const SEPARATION := 5.0
const ROUTES := ["Straight", "Zigzag", "Spiral", "Open pit"]
const PIT := 3
# R cycles the bore path in this order, so a new bore starts as an open pit.
const ROUTE_CYCLE := [3, 0, 1, 2]
# Open pit geometry. The pit narrows toward the planet's center, so its walls
# lean inward like a funnel, and it is dug layer by layer down to the core
# boundary. A ramp RAMP_WIDTH wide is cut into the wall and spirals all the
# way down, dropping RAMP_PITCH per turn (a grade of roughly 10 percent),
# with RAMP_HEADROOM of clearance above it.
const RAMP_WIDTH := 2.2
const RAMP_PITCH := 4.0
const RAMP_HEADROOM := 2.6
# The pit is centered behind the rig, clear of its outriggers and its intake.
const PIT_SETBACK := 2.4
const PIT_SAMPLES := 7
const PIT_SCAN := 220
const PIT_BLOCKED := "Pit blocked by a structure"
const STROKE := 1.08
const CORE_CLEARANCE := 4.0

var _world: Node3D
var _economy: RefCounted
var _active := false
var outposts
var _freight_timer := 0.0
var _sites: Array[Dictionary] = []
var _metal: StandardMaterial3D
var _dark: StandardMaterial3D
var _ochre: StandardMaterial3D
var _running: StandardMaterial3D
var _full: StandardMaterial3D
var _stopped: StandardMaterial3D
var _nose := SphereShape3D.new()

func setup(world: Node3D, economy: RefCounted) -> void:
	_world = world
	_economy = economy
	_freight_timer = 0
	if outposts: outposts.network.economy = economy
	_nose.radius = 0.64
	_metal = _material(Color("#758996"), 0.74)
	_dark = _material(Color("#2e3e49"), 0.63)
	_ochre = _material(Color("#d48f43"), 0.42)
	_running = _material(Color("#73ead0"), 0.10, true)
	_full = _material(Color("#ffd073"), 0.10, true)
	_stopped = _material(Color("#ed786a"), 0.10, true)

func set_active(value: bool) -> void:
	_active = value
	set_physics_process(value)

static func route_for(turns: int) -> int:
	return ROUTE_CYCLE[posmod(turns, ROUTE_CYCLE.size())]

func deploy(pos: Vector3, body: int, route := 0) -> bool:
	if _world == null or not pos.is_finite() or body < 0 or body >= _world.body_count() or _world.is_fractured(body) or not _world.can_land(body):
		return false
	if _sites.size() >= max_rigs() or _economy.items.get("extractor", 0) < 1:
		return false
	var from_center: Vector3 = pos - _world.center_of(body)
	if absf(from_center.length() - _world.radius_of(body)) > 3.5:
		return false
	for site in _sites:
		if site.pos.distance_squared_to(pos) < SEPARATION * SEPARATION:
			return false
		# A rig never stands in another bore's pit, and a new pit never
		# undercuts an existing rig.
		if site.route == PIT and _pit_center(site).distance_to(pos) < float(site.width) + 2.0:
			return false
	var up := from_center.normalized()
	if route == PIT:
		var planned := _pit_center_for(pos, body, pit_width())
		for site in _sites:
			if site.pos.distance_to(planned) < pit_width() + 2.0:
				return false
	var hit := _ray(pos + up*0.9, pos - up*0.8)
	if hit.is_empty() or hit.collider.get_meta("solar_body", -1) != body or hit.normal.dot(up) < 0.48:
		return false
	if not _economy.consume("extractor"):
		return false
	_add_site(hit.position, body, 0.65, {}, 1.0, "", 0, 8.0, route, 0, pit_width())
	return true

func pit_width() -> float:
	return maxf(3.0, _economy.stat("bore_width"))

func max_rigs() -> int:
	return MAX_RIGS + (6 if _economy.installed("freight_network") else 0) + (12 if _economy.installed("sortation") else 0)

func _add_site(pos: Vector3, body: int, depth: float, hopper: Dictionary, timer: float, stopped: String, skips: int, power := 8.0, route := 0, step := 0, width := 8.0, deferred := -1) -> void:
	var rig := StaticBody3D.new()
	rig.name = "AutomaticBore"
	rig.set_meta("solar_bore", true)
	rig.collision_layer = 1
	rig.collision_mask = 0
	add_child(rig)
	var up := (pos - Vector3(_world.center_of(body))).normalized()
	var front := Vector3.BACK.slide(up)
	if front.length_squared() < 0.01:
		front = Vector3.RIGHT.slide(up)
	rig.global_transform = Transform3D(Basis.looking_at(front.normalized(), up), pos)
	var collider := CollisionShape3D.new()
	var hull := CylinderShape3D.new()
	hull.radius = 0.70
	hull.height = 1.60
	collider.shape = hull
	collider.position.y = 0.80
	rig.add_child(collider)
	var assembly := preload("res://solar/industry/bore_model.gd").install(self,rig)
	var site := {"rig":rig, "rotor":assembly.rotor, "lamp":assembly.lamp, "feed":assembly.feed, "body":body, "pos":pos, "depth":depth,
		"hopper":hopper, "timer":timer, "stop":stopped, "skips":skips,"power":power,"base_mass":-1, "route":clampi(route,0,PIT),
		"step":maxi(0,step), "width":clampf(width,3.0,18.0), "deferred":maxi(-1,deferred)}
	if site.route == PIT:
		_add_cutter(site)
	_sites.append(site)
	_status(site)

func _material(tint: Color, metal: float, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metal
	mat.roughness = 0.46
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = 1.8
	return mat

func _box(parent: Node3D, dimensions: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var part := MeshInstance3D.new()
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part

func _cylinder(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	var part := MeshInstance3D.new()
	mesh.material = mat
	part.mesh = mesh
	part.position = at
	parent.add_child(part)

func _ray(from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclude)
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)

func _count(hopper: Dictionary) -> int:
	var total := 0
	for value in hopper.values():
		total += int(value)
	return total

func _capacity() -> int:
	return int(_economy.stat("bore_capacity"))

func _status(site: Dictionary) -> void:
	var indicator: BoxMesh = site.lamp.mesh
	var tint := _running
	if not site.stop.is_empty():
		tint = _stopped
	elif _count(site.hopper) >= _capacity():
		tint = _full
	if indicator.material != tint:
		indicator.material = tint

func _check_footing(site: Dictionary) -> void:
	var terrain = _world.bodies[site.body]
	var mass: int = terrain.remaining
	if site.base_mass == mass: return
	site.base_mass = mass
	var frame: Transform3D = site.rig.global_transform
	var center: Vector3 = _world.center_of(site.body)
	for side in [-1.0,1.0]:
		for end in [-1.0,1.0]:
			var foot := frame * Vector3(side*1.86,0,end*.70) - center
			for depth in [.65,1.45]:
				if terrain.solid_at(foot-frame.basis.y*float(depth)): return
	site.stop = "Foundation excavated"

func _physics_process(delta: float) -> void:
	if not _active or _world == null:
		return
	_freight_timer += delta
	if _freight_timer >= 1.0:
		_freight_timer = fmod(_freight_timer,1.0)
		for site in _sites:
			_check_footing(site)
			# A blocked pit checks again each second for its obstruction to move.
			if site.stop == PIT_BLOCKED: site.stop = ""
		if outposts:
			outposts.validate_supports()
	if outposts:
		outposts.network.step(delta,outposts.pieces,_sites)
	for site in _sites:
		if site.has("cutter"): _move_cutter(site, delta)
		site.power = minf(8.0, float(site.power) + delta * _economy.stat("bore_recharge") * maxf(1.0,_economy.stat("bore_efficiency")))
		if site.route != PIT and site.stop == "Open cavity reached" and site.skips < int(_economy.stat("bore_void_limit")):
			site.stop = ""
		_status(site)
		if not site.stop.is_empty() or _count(site.hopper) >= _capacity():
			continue
		var interval: float = _economy.stat("bore_interval")
		site.rotor.rotate_y(delta * 13.0 / interval)
		site.rotor.position.y = 0.96 + 0.11*sin(float(site.timer)*TAU/interval)
		site.timer -= delta
		if site.timer <= 0.0 and site.power >= 1.0:
			site.timer = interval
			for pass_index in maxi(1,int(_economy.stat("bore_output"))):
				if site.power < 1.0 or not site.stop.is_empty() or _count(site.hopper) >= _capacity(): break
				if site.route == PIT:
					if not _pit_stroke(site): break
					site.power -= 1.0
					continue
				site.power -= 1.0
				_stroke(site)

func _cut_position(site: Dictionary, outward: Vector3) -> Vector3:
	var origin: Vector3 = site.pos
	var point := origin - outward * float(site.depth)
	if site.route != 0:
		var travel := maxf(0.0, float(site.depth) - 1.73)
		var lateral := Vector3.ZERO
		if site.route == 1:
			lateral.x = 3.0 * asin(sin(travel / 3.0))
		else:
			lateral = Vector3(2.4*sin(travel/2.4),0,2.4*(1.0-cos(travel/2.4)))
		point += site.rig.global_basis * lateral + outward * travel * 0.66
	return point

func _stroke(site: Dictionary) -> void:
	var body: int = site.body
	var origin: Vector3 = site.pos
	var center: Vector3 = _world.center_of(body)
	var outward := (origin - center).normalized()
	var point := _cut_position(site,outward)
	if _world.is_fractured(body) or (point - center).dot(outward) < CORE_CLEARANCE + 1.2:
		site.stop = "Core boundary reached"
		_status(site)
		return
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = _nose
	probe.transform = Transform3D(Basis.IDENTITY, point)
	probe.collision_mask = 1
	probe.exclude = [site.rig.get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(probe, 12):
		if hit.collider.get_meta("solar_body", -1) != body:
			site.stop = "Bore path obstructed"
			_status(site)
			return
	# The 1 m density lattice is centered on each planet. A 1.13 m cut at a
	# lattice site removes at most seven solid samples; a 0.76 m cut at most one.
	# Using the narrower cut near capacity keeps every paid unit inside the hopper.
	point = center + (point - center).round()
	var room := _capacity() - _count(site.hopper)
	var obtained: Dictionary = _world.mine(body, point, 1.13 if room >= 7 else 0.76)
	site.depth += STROKE
	if obtained.is_empty():
		site.skips += 1
		if site.skips >= int(_economy.stat("bore_void_limit")):
			site.stop = "Open cavity reached"
	else:
		site.skips = 0
		_economy.record_excavation(body, _world.progress(body))
		site.feed.cut(obtained)
		for id in obtained:
			site.hopper[id] = int(site.hopper.get(id, 0)) + int(obtained[id])
	_status(site)

# --- Open pit -------------------------------------------------------------

func _pit_center_for(pos: Vector3, body: int, width: float) -> Vector3:
	var center: Vector3 = _world.center_of(body)
	var up := (pos - center).normalized()
	var front := Vector3.BACK.slide(up)
	if front.length_squared() < 0.01:
		front = Vector3.RIGHT.slide(up)
	# The rig faces the pit along its -Z axis. Its assay bin and intake are on
	# +Z, so belts lead away from the excavation.
	var behind := front.normalized()
	var reach := pos.distance_to(center)
	var arc := (width + PIT_SETBACK) / maxf(1.0, reach)
	var axis := up.cross(behind).normalized()
	return center + up.rotated(axis, arc) * reach

func _pit_center(site: Dictionary) -> Vector3:
	return _pit_center_for(site.pos, site.body, site.width)

# Every lattice sample of the finished pit in planet-local coordinates, in
# digging order: top layer first, each layer swept along the ramp. Only the
# saved step index is persistent; the plan is rebuilt on demand.
func _pit_cells(site: Dictionary) -> PackedVector3Array:
	if site.has("cells"): return site.cells
	var center: Vector3 = _world.center_of(site.body)
	var rig_local: Vector3 = site.pos - center
	var reference := rig_local.length()
	var axis := (_pit_center(site) - center).normalized()
	var toward := rig_local.normalized().slide(axis)
	var e1 := toward.normalized() if toward.length_squared() > 1e-6 else axis.cross(Vector3.UP).normalized()
	var e2 := axis.cross(e1)
	var width: float = site.width
	var core := CORE_CLEARANCE + 1.2
	var deepest := reference - core
	var middle := axis * (reference - deepest*0.5)
	var extent := ceili(maxf(width + 2.0, deepest*0.5 + 5.0))
	var hub := middle.round()
	var rows := []
	for x in range(-extent, extent + 1):
		for y in range(-extent, extent + 1):
			for z in range(-extent, extent + 1):
				var cell := hub + Vector3(x, y, z)
				var radius := cell.length()
				if radius < core or radius > reference + 4.0: continue
				var direction := cell / radius
				var cosine := clampf(direction.dot(axis), -1.0, 1.0)
				if cosine <= 0.0: continue
				var rho := acos(cosine) * reference
				if rho > width: continue
				var depth := reference - radius
				var flat := direction - axis*cosine
				var theta := atan2(flat.dot(e2), flat.dot(e1))
				if theta < 0.0: theta += TAU
				var turn := theta / TAU
				if rho > width - RAMP_WIDTH:
					# The ramp starts at the surface beside the rig and winds down.
					var lap := maxi(0, ceili(depth / RAMP_PITCH - turn))
					var floor_depth := (turn + lap) * RAMP_PITCH
					if lap > 0 and floor_depth - depth >= RAMP_HEADROOM: continue
				rows.append([floori(depth), turn, cell])
	rows.sort_custom(func(first, second): return first[0] < second[0] or (first[0] == second[0] and first[1] < second[1]))
	var cells := PackedVector3Array()
	for row in rows:
		cells.append(row[2])
	site.cells = cells
	return cells

func _cut_blocked(site: Dictionary, point: Vector3) -> bool:
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = _nose
	probe.transform = Transform3D(Basis.IDENTITY, point)
	# Layer 2 is the pilot: the cutter never digs out from under the player.
	probe.collision_mask = 1 | 2
	probe.exclude = [site.rig.get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(probe, 8):
		if hit.collider.get_meta("solar_body", -1) != site.body: return true
	return false

# Cut up to PIT_SAMPLES solid samples along the plan. Air (caves, the player's
# own digging, the pit's open side) is skipped without spending a charge, and
# samples next to buildings, belts, other rigs or the player are left in place.
func _pit_stroke(site: Dictionary) -> bool:
	var body: int = site.body
	if _world.is_fractured(body):
		site.stop = "Core boundary reached"
		return false
	var cells := _pit_cells(site)
	var terrain = _world.bodies[body]
	var center: Vector3 = _world.center_of(body)
	var room := _capacity() - _count(site.hopper)
	var points := PackedVector3Array()
	var scanned := 0
	while site.step < cells.size() and points.size() < mini(PIT_SAMPLES, room) and scanned < PIT_SCAN:
		var cell: Vector3 = cells[site.step]
		site.step += 1
		scanned += 1
		if not terrain.solid_at(cell): continue
		if _cut_blocked(site, center + cell):
			# Remember the earliest skipped sample and come back for it.
			if site.deferred < 0 or site.step - 1 < site.deferred: site.deferred = site.step - 1
			continue
		points.append(center + cell)
	if site.step >= cells.size() and points.is_empty():
		if site.deferred >= 0:
			# Something still stands in the pit. Retry from the first skipped
			# sample once it moves.
			site.step = site.deferred
			site.deferred = -1
			site.stop = PIT_BLOCKED
		else:
			site.stop = "Open pit complete"
		_status(site)
		return false
	if points.is_empty(): return false
	var obtained: Dictionary = _world.mine_stroke(body, points, 0.76, {})
	var focus := Vector3.ZERO
	for p in points: focus += p
	site.target = focus / points.size()
	if not obtained.is_empty():
		_economy.record_excavation(body, _world.progress(body))
		site.feed.cut(obtained)
		for id in obtained:
			site.hopper[id] = int(site.hopper.get(id, 0)) + int(obtained[id])
	_status(site)
	return true

func pit_progress(site: Dictionary) -> float:
	var cells := _pit_cells(site)
	return clampf(float(site.step) / maxf(1.0, cells.size()), 0.0, 1.0)

# A tethered cutter head works the pit face, so the rig visibly mines the
# spot where samples disappear.
func _add_cutter(site: Dictionary) -> void:
	var head := MeshInstance3D.new()
	head.name = "PitCutter"
	head.mesh = preload("res://solar/industry/bore_model.gd")._head
	head.scale = Vector3.ONE * 1.6
	add_child(head)
	var line := MeshInstance3D.new()
	line.name = "PitTether"
	var cable := CylinderMesh.new()
	cable.top_radius = 0.045
	cable.bottom_radius = 0.045
	cable.height = 1.0
	cable.radial_segments = 6
	cable.rings = 1
	cable.material = _dark
	line.mesh = cable
	add_child(line)
	site.cutter = head
	site.tether = line
	site.target = site.rig.global_transform * Vector3(0, 0.5, -2.0)
	head.global_position = site.target

func _move_cutter(site: Dictionary, delta: float) -> void:
	var head: MeshInstance3D = site.cutter
	var target: Vector3 = site.target
	var up: Vector3 = (target - _world.center_of(site.body)).normalized()
	var aim := target + up * 0.9
	head.global_position = head.global_position.lerp(aim, clampf(delta * 2.5, 0.0, 1.0))
	var running: bool = site.stop.is_empty() and _count(site.hopper) < _capacity()
	var spin := Basis(Vector3.UP, fmod(Time.get_ticks_msec() * 0.009, TAU)) if running else Basis.IDENTITY
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	head.global_basis = Basis(side, up, side.cross(up)).orthonormalized() * spin * Basis.from_scale(Vector3.ONE * 1.6)
	var anchor: Vector3 = site.rig.global_transform * Vector3(0, 1.75, -0.3)
	var span := head.global_position - anchor
	var length := span.length()
	var line: MeshInstance3D = site.tether
	line.visible = length > 0.3
	if not line.visible: return
	var y := span / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	line.global_transform = Transform3D(Basis(x, y, x.cross(y)).orthonormalized() * Basis.from_scale(Vector3(1, length, 1)), anchor + span * 0.5)

func interact(collider: Object) -> String:
	for site in _sites:
		if site.rig != collider:
			continue
		var before := _count(site.hopper)
		if before == 0:
			if site.stop.is_empty():
				return "Bore running · hopper empty"
			_economy.items["extractor"] = int(_economy.items.get("extractor", 0)) + 1
			var reason: String = site.stop
			_remove(site)
			return "%s · Recovered bore kit" % reason
		var accepted: Dictionary = _economy.collect(site.hopper, site.body)
		for id in accepted:
			site.hopper[id] -= int(accepted[id])
			if site.hopper[id] <= 0:
				site.hopper.erase(id)
		var left := _count(site.hopper)
		if left == before:
			return "Cargo full · %d units in hopper" % left
		_status(site)
		if not site.stop.is_empty() and left == 0:
			return "Collected %d · RMB again to recover bore kit" % (before - left)
		return "Collected %d · %d/%d in hopper" % [before - left, left, _capacity()]
	return ""

func _remove(site: Dictionary) -> void:
	if site.has("cutter"):
		site.cutter.queue_free()
		site.tether.queue_free()
	var rig: StaticBody3D = site.rig
	rig.collision_layer = 0
	rig.queue_free()
	_sites.erase(site)

func retire_body(body: int) -> void:
	for i in range(_sites.size() - 1, -1, -1):
		if _sites[i].body == body:
			_remove(_sites[i])

func serialize() -> Array:
	var data := []
	for site in _sites:
		data.append({"pos":site.pos, "body":site.body, "depth":site.depth, "hopper":site.hopper.duplicate(),
			"timer":site.timer, "stop":site.stop, "skips":site.skips,"power":site.power,"route":site.route,
			"step":site.step, "width":site.width, "deferred":site.deferred})
	return data

func restore(data: Array) -> void:
	while not _sites.is_empty():
		_remove(_sites.back())
	for entry in data:
		if not entry is Dictionary or not entry.get("pos") is Vector3 or _sites.size() >= max_rigs():
			continue
		var body := int(entry.get("body", -1))
		var pos: Vector3 = entry.pos
		if body < 0 or body >= _world.body_count() or not pos.is_finite() or _world.is_fractured(body):
			continue
		if absf(pos.distance_to(_world.center_of(body)) - _world.radius_of(body)) > 4.5:
			continue
		var hopper := {}
		var raw = entry.get("hopper", {})
		if raw is Dictionary:
			for id in Catalog.ORES:
				var quantity := maxi(0, int(raw.get(id, 0)))
				if quantity > 0:
					hopper[id] = quantity
		_add_site(pos, body, maxf(0.65, float(entry.get("depth",0.65))), hopper,
			clampf(float(entry.get("timer",1)), 0, _economy.stat("bore_interval")),
			str(entry.get("stop","")), clampi(int(entry.get("skips",0)),0,int(_economy.stat("bore_void_limit"))),clampf(float(entry.get("power",8)),0,8), int(entry.get("route",0)),
			int(entry.get("step",0)), float(entry.get("width",pit_width())), int(entry.get("deferred",-1)))
