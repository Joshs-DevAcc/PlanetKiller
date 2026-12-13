extends Node3D
## Deployed bores cut the same finite density field as hand tools. Their hoppers
## are part of the expedition save; starting the game never simulates missed time.
signal spoil_ejected(body: int, outlet: Vector3, ore: Dictionary)
const Catalog = preload("res://solar/economy/catalog.gd")
const Body = preload("res://solar/world/body.gd")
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
# A new cutter or a cold reload can need tens of thousands of candidate checks.
# Limit work per physics tick to complete X planes or complete radial bands.
const PLAN_SCAN_BUDGET := 5200
const PLAN_SORT_BUDGET := 540
const PIT_BLOCKED := "Pit blocked by a structure"
const SHAFT_BLOCKED := "Bore path obstructed"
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

# The preview and the click use the same ground probe and discharge frame.
func deployment(pos: Vector3, body: int, route: int, front := Vector3.ZERO, attached: StaticBody3D = null) -> Dictionary:
	if _world == null or not pos.is_finite() or body < 0 or body >= _world.body_count() or _world.is_fractured(body) or not _world.can_land(body):
		return {}
	if _sites.size() >= max_rigs(): return {}
	var center: Vector3 = _world.center_of(body)
	var up := pos.direction_to(center)*-1.0
	var hit := _ray(pos+up*1.8,pos-up*2.4)
	if hit.is_empty() or hit.collider.get_meta("solar_body",-1) != body or hit.normal.dot(up) < .35: return {}
	var foot: Vector3 = hit.position
	if absf(foot.distance_to(center)-_world.radius_of(body)) > 3.5: return {}
	var frame := _frame(foot,body,front)
	var planned := _pit_center_for(foot,body,pit_width(),front)
	for site in _sites:
		if site.body != body: continue
		if site.pos.distance_to(foot) < SEPARATION: return {}
		if site.route == PIT and _pit_center(site).distance_to(foot) < float(site.width)+2.0: return {}
		if route == PIT and site.pos.distance_to(planned) < pit_width()+2.0: return {}
	if outposts and not outposts.BeltSnap.footprint_free(outposts.pieces,"extractor",frame,body,0,0,attached): return {}
	return {"kind":"extractor","pose":frame,"body":body,"route":route,"front":front,"pit_center":planned,"pit_width":pit_width()}

func deploy(pos: Vector3, body: int, route := 0, front := Vector3.ZERO, attached: StaticBody3D = null) -> bool:
	var plan := deployment(pos,body,route,front,attached)
	if plan.is_empty() or not _economy.consume("extractor"): return false
	_add_site(plan.pose.origin,body,.65,{},1.0,"",0,8.0,route,0,pit_width(),-1,front)
	return true

func _frame(pos: Vector3, body: int, front: Vector3) -> Transform3D:
	var up := (pos-Vector3(_world.center_of(body))).normalized()
	return Transform3D(_orientation(up, front),pos)

func _orientation(up: Vector3, front: Vector3) -> Basis:
	var axis := (Vector3.BACK if front.is_zero_approx() else front).slide(up)
	if axis.length_squared() < .01: axis = Vector3.RIGHT.slide(up)
	return Basis.looking_at(axis.normalized(),up)

func pit_width() -> float:
	return maxf(3.0, _economy.stat("bore_width"))

func max_rigs() -> int:
	return MAX_RIGS + (6 if _economy.installed("freight_network") else 0) + (12 if _economy.installed("sortation") else 0)

func _add_site(pos: Vector3, body: int, depth: float, hopper: Dictionary, timer: float, stopped: String, skips: int, power := 8.0, route := 0, step := 0, width := 8.0, deferred := -1, front := Vector3.ZERO) -> void:
	var rig := StaticBody3D.new()
	rig.name = "AutomaticBore"
	rig.set_meta("solar_bore", true)
	rig.collision_layer = 1
	rig.collision_mask = 0
	add_child(rig)
	rig.global_transform = _frame(pos,body,front)
	var collider := CollisionShape3D.new()
	var hull := CylinderShape3D.new()
	hull.radius = 0.70
	hull.height = 1.60
	collider.shape = hull
	collider.position.y = 0.80
	rig.add_child(collider)
	var assembly := preload("res://solar/industry/bore_model.gd").install(self,rig)
	Beacon.attach_strobe(rig,Vector3(.42,1.89,.04))
	Beacon.attach(rig,Vector3(0,1.68,-.208))
	var site := {"rig":rig, "rotor":assembly.rotor, "lamp":assembly.lamp, "feed":assembly.feed, "body":body, "pos":pos, "depth":depth,
		"hopper":hopper, "timer":timer, "stop":stopped, "skips":skips,"power":power,"base_mass":-1,"front":front, "route":clampi(route,0,PIT),
		"step":maxi(0,step), "width":clampf(width,3.0,18.0), "deferred":maxi(-1,deferred), "passes":0}
	site.anchor = pos - _world.center_of(body)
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

func _hopper_blocked(site: Dictionary) -> bool:
	return _count(site.hopper) >= _capacity() and not _economy.installed("spoil_ejector")

func _store_cut(site: Dictionary, obtained: Dictionary) -> void:
	site.feed.cut(obtained)
	var room := maxi(0, _capacity() - _count(site.hopper))
	var excess := {}
	for ore in Catalog.ASSAY_PRIORITY:
		var amount := int(obtained.get(ore,0))
		if amount <= 0: continue
		var stored := mini(room,amount)
		if stored > 0:
			site.hopper[ore] = int(site.hopper.get(ore,0)) + stored
			room -= stored
		if amount > stored:
			excess[ore] = amount - stored
	if not excess.is_empty():
		spoil_ejected.emit(site.body,site.rig.to_global(Vector3(-1.25,1.2,.8)),excess)

const Beacon = preload("res://solar/industry/status_beacon.gd")

func _status(site: Dictionary) -> void:
	var indicator: BoxMesh = site.lamp.mesh
	var tint := _running
	if not site.stop.is_empty():
		tint = _stopped
	elif _hopper_blocked(site):
		tint = _full
	if indicator.material != tint:
		indicator.material = tint
	# The beacon repeats the lamp by symbol. Finished work reads as idle.
	var state := Beacon.OPERATING
	if site.stop in ["Core boundary reached","Open pit complete","Open cavity reached"]:
		state = Beacon.IDLE
	elif not site.stop.is_empty():
		state = Beacon.OBSTRUCTED
	elif _hopper_blocked(site):
		state = Beacon.FULL
	elif float(site.power) < 1.0:
		state = Beacon.UNPOWERED
	Beacon.show_state(site.rig,state)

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
			# A blocked tool retries the same spot, without spending power
			# or losing the option to reclaim it while the obstruction remains.
			if site.stop == PIT_BLOCKED:
				site.stop = ""
			elif site.stop == SHAFT_BLOCKED:
				var up: Vector3 = site.rig.global_basis.y
				if not _cut_blocked(site,_cut_position(site,up),1): site.stop = ""
		if outposts:
			outposts.validate_supports()
	if outposts:
		outposts.network.step(delta,outposts.pieces,_sites)
	# A synchronized fleet can otherwise rebuild terrain for 96 shaft cuts
	# in one frame. The fastest motor cycle is 1.6 s, so 60 cuts per second
	# cover 24 quad-head rigs. Keep each rig's unfinished stroke across frames.
	var shaft_cuts := maxi(1,ceili(delta*60.0))
	var planned_pit := false
	for site in _sites:
		site.power = minf(8.0, float(site.power) + delta * _economy.stat("bore_recharge") * maxf(1.0,_economy.stat("bore_efficiency")))
		if site.route != PIT and site.stop == "Open cavity reached" and site.skips < int(_economy.stat("bore_void_limit")):
			site.stop = ""
		_status(site)
		if site.route == PIT:
			# Restored plans are generated lazily. Rebuilding an entire fleet
			# on the first active frame can stall it for half a second.
			if not site.has("cells") and site.stop.is_empty() and not _hopper_blocked(site):
				if planned_pit: continue
				planned_pit = true
				_pit_cells(site, _world.bodies[site.body].layout >= 3)
				if not site.has("cells"): continue
			# Coalesce adjacent contacts on a fast cutter into one remesh per tick.
			var terrain = _world.bodies[site.body]
			terrain.begin_batch()
			_advance_pit(site, delta)
			terrain.end_batch()
			_pose_cutter(site)
			continue
		if not site.stop.is_empty() or _hopper_blocked(site):
			continue
		var interval: float = _economy.stat("bore_interval")
		site.rotor.rotate_y(delta * 13.0 / interval)
		site.rotor.position.y = 0.96 + 0.11*sin(float(site.timer)*TAU/interval)
		site.timer = maxf(0.0,site.timer-delta)
		if site.passes == 0 and site.timer <= 0.0 and site.power >= 1.0 and shaft_cuts > 0:
			site.timer = interval
			site.passes = mini(int(site.power),maxi(1,int(_economy.stat("bore_output"))))
		while site.passes > 0 and shaft_cuts > 0:
			shaft_cuts -= 1
			site.passes -= 1
			_stroke(site)
			if site.power < 1.0 or not site.stop.is_empty() or _hopper_blocked(site):
				site.passes = 0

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
	if _cut_blocked(site,point,1):
		site.stop = SHAFT_BLOCKED
		_status(site)
		return
	site.power -= 1.0
	var room := _capacity() - _count(site.hopper)
	var eject: bool = _economy.installed("spoil_ejector")
	var report := {}
	var obtained: Dictionary
	if _world.bodies[body].layout >= 3:
		# A packed bin pauses a partially finished pass at the same depth.
		# Editing only the rock we can store keeps a future pass recoverable.
		report.max_units = PIT_SAMPLES if eject else mini(room, PIT_SAMPLES)
		obtained = _world.mine_stroke(body, PackedVector3Array([point]), 1.13, report)
	else:
		# The legacy 1 m grid removes seven samples or one near capacity.
		point = center + (point - center).round()
		obtained = _world.mine(body, point, 1.13 if room >= 7 or eject else 0.76)
	if not report.get("blocked",false):
		site.depth += STROKE
	if obtained.is_empty() and report.get("removed_samples",0) == 0:
		site.skips += 1
		if site.skips >= int(_economy.stat("bore_void_limit")):
			site.stop = "Open cavity reached"
	else:
		site.skips = 0
		_economy.record_excavation(body, _world.progress(body))
		if not obtained.is_empty(): _store_cut(site,obtained)
	_status(site)

# --- Open pit -------------------------------------------------------------

func _pit_center_for(pos: Vector3, body: int, width: float, heading := Vector3.ZERO) -> Vector3:
	var center: Vector3 = _world.center_of(body)
	var frame := _frame(pos,body,heading)
	var up := frame.basis.y
	var front := -frame.basis.z
	# The rig faces the pit along its -Z axis. Its assay bin and intake are on
	# +Z, so belts lead away from the excavation.
	var behind := front.normalized()
	var reach := pos.distance_to(center)
	var arc := (width + PIT_SETBACK) / maxf(1.0, reach)
	var axis := up.cross(behind).normalized()
	return center + up.rotated(axis, arc) * reach

func _pit_center(site: Dictionary) -> Vector3:
	return _pit_center_for(site.pos, site.body, site.width, site.front)

# Every lattice sample of the finished pit in planet-local coordinates, in
# digging order: top layer first, each layer swept along the ramp. Only the
# saved step index is persistent; the plan is rebuilt on demand.
func _pit_cells(site: Dictionary, incremental := false) -> PackedVector3Array:
	if site.has("cells"): return site.cells
	var center: Vector3 = _world.center_of(site.body)
	var spacing: float = _world.bodies[site.body].spacing
	var rig_local: Vector3 = site.pos - center if spacing == 1.0 else site.anchor
	var reference := rig_local.length()
	var axis := (_pit_center(site) - center).normalized()
	if spacing != 1.0:
		# Rebuild solely from the saved local frame. Small drift from subtracting
		# moving world positions can otherwise reorder cells around the cursor.
		var up := rig_local.normalized()
		var forward := -_orientation(up,site.front).z
		axis = up.rotated(up.cross(forward).normalized(), (site.width + PIT_SETBACK) / reference)
	var toward := rig_local.normalized().slide(axis)
	var e1 := toward.normalized() if toward.length_squared() > 1e-6 else axis.cross(Vector3.UP).normalized()
	var e2 := axis.cross(e1)
	var width: float = site.width
	var core := CORE_CLEARANCE + 1.2
	var deepest := reference - core
	var middle := axis * (reference - deepest*0.5)
	var extent := ceili(maxf(width + 2.0, deepest*0.5 + 5.0) / spacing)
	var hub := (middle / spacing).round()
	if not site.has("plan"):
		site.plan = {"x":-extent, "bands":{}, "sorted":PackedVector3Array()}
	var plan: Dictionary = site.plan
	var bands: Dictionary = plan.bands
	var stop := extent + 1
	if incremental:
		var side := 2*extent + 1
		var planes := maxi(1,floori(float(PLAN_SCAN_BUDGET)/(side*side)))
		stop = mini(stop,plan.x + planes)
	var edge_cosine := cos(minf(PI*.5,width/reference))
	for x in range(plan.x, stop):
		for y in range(-extent, extent + 1):
			for z in range(-extent, extent + 1):
				var cell := (hub + Vector3(x, y, z)) * spacing
				var radius := cell.length()
				if radius < core or radius > reference + 4.0: continue
				var direction := cell / radius
				var cosine := clampf(direction.dot(axis), -1.0, 1.0)
				if cosine <= 0.0 or cosine < edge_cosine: continue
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
				# Sweep concentric benches, then start the next layer at the
				# same edge. The angular seam is beside the previous lap.
				var layer := floori(depth / spacing)
				var ring := floori(rho / (1.25 * spacing))
				var band := ring if posmod(layer,2) == 0 else -ring
				var key := Vector2i(layer,band)
				if not bands.has(key): bands[key] = []
				bands[key].append([turn,cell])
	plan.x = stop
	if stop <= extent: return PackedVector3Array()
	# Vector2i sorts by layer, then signed band. Sorting each band separately
	# preserves the original (layer, band, angle, position) cursor exactly.
	if not plan.has("order"):
		plan.order = bands.keys()
		plan.order.sort()
		plan.order.reverse()
	var emitted := 0
	while not plan.order.is_empty():
		var key: Vector2i = plan.order.pop_back()
		var rows: Array = bands[key]
		rows.sort_custom(func(a,b):
			if a[0] != b[0]: return a[0] < b[0]
			return a[1] < b[1])
		for row in rows:
			plan.sorted.append(row[1])
		bands.erase(key)
		emitted += rows.size()
		if incremental and emitted >= PLAN_SORT_BUDGET and not plan.order.is_empty():
			return PackedVector3Array()
	site.cells = plan.sorted
	site.erase("plan")
	return site.cells

func _cut_blocked(site: Dictionary, point: Vector3, mask := 1 | 2) -> bool:
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = _nose
	probe.transform = Transform3D(Basis.IDENTITY, point)
	# Layer 2 is the pilot: the cutter never digs out from under the player.
	probe.collision_mask = mask
	probe.exclude = [site.rig.get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(probe, 12):
		# Generated ruins are supported by the terrain and collapse when the
		# foundations go. Only constructed equipment and the pilot block a cut.
		if hit.collider.has_meta("site_id"): continue
		if hit.collider.get_meta("solar_body", -1) != site.body: return true
	return false

# The head must physically reach a solid cell before the terrain or hopper
# changes. A motor stroke pays for seven cubic metres, spread across its interval.
func _advance_pit(site: Dictionary, delta: float) -> void:
	if not site.stop.is_empty() or _hopper_blocked(site): return
	if _world.is_fractured(site.body):
		site.stop = "Core boundary reached"
		return
	var cells := _pit_cells(site)
	var terrain = _world.bodies[site.body]
	var center: Vector3 = _world.center_of(site.body)
	# Store unspent motor credit in the same exact shares as the ore ledger.
	var share := Body.SAMPLE_SHARE if terrain.layout >= 3 else 1
	var budget := PIT_SAMPLES * (Body.WHOLE_UNIT if terrain.layout >= 3 else 1)
	var cadence: float = _economy.stat("bore_interval") * share / (budget * maxf(1.0,_economy.stat("bore_output")))
	var speed := maxf(4.0,1.5 * terrain.spacing / cadence)
	var head: MeshInstance3D = site.cutter
	var left := delta
	for scan in PIT_SCAN:
		if left <= 0 or _hopper_blocked(site): return
		if site.step >= cells.size():
			if site.deferred >= 0:
				site.step = site.deferred
				site.deferred = -1
				site.stop = PIT_BLOCKED
			else:
				site.stop = "Open pit complete"
			return
		var cell := cells[int(site.step)]
		if not terrain.solid_at(cell):
			site.step += 1
			continue
		if site.contacts < share and site.power < 1.0: return
		var point := center + cell
		var aim := point + cell.normalized() * 1.15
		var travel := head.global_position.distance_to(aim) / speed
		var duration := maxf(travel,site.timer)
		var elapsed := minf(left,duration)
		# Use the whole motor interval for short feeds instead of arriving
		# early and visibly stopping at every individual lattice sample.
		if duration > 0:
			head.global_position = head.global_position.lerp(aim,elapsed/duration)
		site.spin = fmod(float(site.spin)+elapsed*9.0,TAU)
		site.rotor.rotate_y(elapsed*4.0)
		site.timer = maxf(0,site.timer-elapsed)
		left -= elapsed
		if head.global_position.distance_squared_to(aim) > .0001 or site.timer > .0001: return
		site.step += 1
		if _cut_blocked(site,point):
			if site.deferred < 0: site.deferred = site.step-1
			continue
		# One contact crosses one sample. It can pay at most one whole unit,
		# so even a hopper with a single slot left can accept this contact.
		var obtained: Dictionary = _world.mine(site.body,point,.76 * terrain.spacing)
		if site.contacts < share:
			site.power -= 1.0
			site.contacts += budget
		site.contacts -= share
		site.timer = cadence
		_economy.record_excavation(site.body,_world.progress(site.body))
		if not obtained.is_empty(): _store_cut(site,obtained)
		site.dust.restart()
		site.dust.emitting = true

func pit_progress(site: Dictionary) -> float:
	if site.stop == "Open pit complete": return 1.0
	if not site.has("cells"): return 0.0
	return clampf(float(site.step) / maxf(1.0, site.cells.size()), 0.0, 1.0)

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
	# A telescoping jib follows the carriage above the lip. Its short drop
	# line hangs over the cutter instead of passing through the hillside.
	var boom := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.height = 1
	tube.top_radius = .10
	tube.bottom_radius = .14
	tube.radial_segments = 8
	tube.rings = 1
	tube.material = _ochre
	boom.mesh = tube
	add_child(boom)
	site.boom = boom
	_cylinder(head,.25,.26,.07,Vector3.UP*.16,_running)
	var dust := CPUParticles3D.new()
	dust.one_shot = true
	dust.emitting = false
	dust.amount = 8
	dust.lifetime = .36
	dust.explosiveness = .9
	dust.spread = 60
	dust.initial_velocity_min = .7
	dust.initial_velocity_max = 1.6
	dust.scale_amount_min = .5
	dust.gravity = Vector3.ZERO
	var chip := BoxMesh.new()
	chip.size = Vector3(.065,.055,.075)
	chip.material = _ochre
	dust.mesh = chip
	head.add_child(dust)
	dust.position.y = -.62
	site.dust = dust
	site.cutter = head
	site.tether = line
	site.contacts = 0
	site.spin = 0.0
	head.global_position = site.rig.global_transform * Vector3(0, 0.5, -2.0)
	_pose_cutter(site)

func _pose_cutter(site: Dictionary) -> void:
	var head: MeshInstance3D = site.cutter
	var up: Vector3 = (head.global_position - _world.center_of(site.body)).normalized()
	var spin := Basis(Vector3.UP,site.spin)
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	head.global_basis = Basis(side, up, side.cross(up)).orthonormalized() * spin * Basis.from_scale(Vector3.ONE * 1.6)
	var anchor: Vector3 = site.rig.global_transform * Vector3(0, 1.75, -0.3)
	var rig_up: Vector3 = site.rig.global_basis.y
	var lift := maxf(1.0,(anchor-head.global_position).dot(rig_up)+1.4)
	var pulley := head.global_position+rig_up*lift
	_span(site.boom,anchor,pulley)
	_span(site.tether,pulley,head.global_position)

func _span(part: MeshInstance3D, start: Vector3, finish: Vector3) -> void:
	var delta := finish-start
	var length := delta.length()
	part.visible = length > .1
	if not part.visible: return
	var y := delta/length
	var x := y.cross(Vector3.UP if absf(y.y)<.95 else Vector3.RIGHT).normalized()
	part.global_transform = Transform3D(Basis(x,y,x.cross(y)).orthonormalized() * Basis.from_scale(Vector3(1,length,1)),(start+finish)*.5)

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
		site.boom.queue_free()
	var rig: StaticBody3D = site.rig
	rig.collision_layer = 0
	rig.queue_free()
	_sites.erase(site)

func follow_worlds(previous: Array[Vector3]) -> void:
	for site in _sites:
		var body: int = site.body
		site.previous_pos = site.pos
		if body == 0: continue
		var center: Vector3 = _world.center_of(body)
		site.pos = center + Vector3(site.anchor)
		site.rig.global_position = site.pos
		if site.route == PIT:
			var head: MeshInstance3D = site.cutter
			# Re-capture only when the cutter has actually traversed the rock.
			if site.get("last_head") != head.global_position:
				site.local_head = head.global_position - previous[body]
			head.global_position = center + Vector3(site.local_head)
			site.last_head = head.global_position
			_pose_cutter(site)


func retire_body(body: int) -> void:
	for i in range(_sites.size() - 1, -1, -1):
		if _sites[i].body == body:
			_remove(_sites[i])

func serialize() -> Array:
	var data := []
	for site in _sites:
		data.append({"pos":site.pos, "body":site.body, "depth":site.depth, "hopper":site.hopper.duplicate(),
			"timer":site.timer, "stop":site.stop, "skips":site.skips,"power":site.power,"route":site.route,
			"step":site.step, "width":site.width, "deferred":site.deferred,"front":site.front})
		if site.passes > 0: data[-1]["passes"] = site.passes
		if site.route == PIT:
			var fine: bool = _world.bodies[site.body].layout >= 3
			data[-1].merge({"sweep_version":2 if fine else 1,"head":site.cutter.global_position,"contacts":site.contacts,"spin":site.spin})
			if fine: data[-1].anchor = site.anchor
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
			int(entry.get("step",0)), float(entry.get("width",pit_width())), int(entry.get("deferred",-1)), entry.get("front",Vector3.ZERO))
		var site := _sites.back() as Dictionary
		if site.route != PIT:
			var remaining := mini(int(site.power),int(_economy.stat("bore_output"))-1)
			site.passes = clampi(int(entry.get("passes",0)),0,maxi(0,remaining))
		else:
			var fine: bool = _world.bodies[body].layout >= 3
			var anchor: Variant = entry.get("anchor")
			if fine and anchor is Vector3 and anchor.is_finite() and anchor.distance_to(site.anchor) < 0.001:
				site.anchor = anchor
			if entry.get("sweep_version",0) != (2 if fine else 1):
				# The old cursor used a different cell order. Rescan the saved
				# density field: previously mined rock is skipped for free.
				site.step = 0
				site.deferred = -1
				if site.stop == "Open pit complete": site.step = _pit_cells(site).size()
			else:
				var head_pos: Variant = entry.get("head")
				if head_pos is Vector3 and head_pos.is_finite() and head_pos.distance_to(pos) <= site.width*3+16:
					site.cutter.global_position = head_pos
				site.contacts = clampi(int(entry.get("contacts",0)),0,PIT_SAMPLES * (Body.WHOLE_UNIT if fine else 1) - 1)
				site.spin = float(entry.get("spin",0))
				_pose_cutter(site)
