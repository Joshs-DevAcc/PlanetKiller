extends Node3D
## Peaceful, non-colliding wildlife. All positions are relative to the planet.
## Distant herds follow an analytical migration loop. Only nearby members get
## individual ground probes, fear responses and articulated models.
signal observed(body: int, species_id: int, local_point: Vector3)

const Animal := preload("res://solar/living/wildlife_model.gd")
const LIMITS := {"low": 8, "medium": 12, "high": 24, "ultra": 24, "custom": 18}
# Preferred biome per species. Roaming across a boundary is allowed.
const HABITATS := [[2,0], [0,2], [2,1], [0,1], [0,2], [2,1], [0,1], [1,0], [4,2]]
const OBSERVE_RANGE := 8.0
const HERDS := 12
const START := Vector3(0.0, 0.92, 0.38)

var _world
var _pilot
var _rigs
var _terrain
var _body := -1
var _time := 0.0
var _survey := 0.0
var _limit := 0
var _quality := ""
var _seen := {}
var _rng := RandomNumberGenerator.new()
var _herds: Array[Dictionary] = []
var _members: Array[Dictionary] = []
var _pool: Array[Node3D] = []
var _models := {}

func setup(world, pilot, extractors) -> void:
	clear_all()
	_world = world
	_pilot = pilot
	_rigs = extractors

func active_count() -> int:
	return _members.size()

func state_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for m in _members:
		if m.gone:
			continue
		result.append({"body":_body, "species_id":m.herd.species, "group":m.herd.id, "heading":m.heading,
			"local_point":m.at, "behavior":m.action, "habitat":m.herd.biome})
	return result

func clear_all() -> void:
	if is_instance_valid(_terrain) and _terrain.excavated.is_connected(_on_cut):
		_terrain.excavated.disconnect(_on_cut)
	_terrain = null
	_body = -1
	_herds.clear()
	_members.clear()
	_seen.clear()
	_models.clear()
	_time = 0.0
	_survey = 0.0
	for model in _pool:
		model.hide()

func tick(delta: float, quality: String) -> void:
	if not is_instance_valid(_pilot) or not is_instance_valid(_world):
		return
	var id: int = _pilot.body_id
	if _world.layout_version < 3 or _pilot.at_station() or _pilot.mode == "shuttle" or id < 0 or id >= _world.body_count() or _world.is_fractured(id):
		if _body >= 0:
			clear_all()
		return
	if _body != id or not is_instance_valid(_terrain) or _terrain != _world.bodies[id]:
		clear_all()
		_body = id
		_terrain = _world.bodies[id]
		_terrain.excavated.connect(_on_cut)
		_seed_herds()
	global_position = _world.center_of(id)
	var player: Vector3 = _pilot.global_position - global_position
	var limit: int = LIMITS.get(quality.to_lower(), 18)
	var quality_changed := quality != _quality
	_quality = quality
	_time += delta
	_survey -= delta
	if _survey <= 0.0 or _limit != limit:
		_limit = limit
		_repopulate(player)
		_survey = 0.7
	# High and Ultra share a population cap but use different artwork.
	if _body == 0 and quality_changed:
		for member in _members:
			if member.model != null and not member.gone:
				member.model.set_rig_quality(member.style,quality)
	for m in _members:
		m.next -= delta
		if m.next <= 0.0:
			var distance := player.distance_to(m.at)
			m.period = 0.09 if distance < 13.0 else 0.28
			_move(m, player)
			m.next = m.period
		if m.model != null:
			_pose(m, delta)

func _seed_herds() -> void:
	_rng.seed = _world.expedition_seed * 419 + _body * 3907 + 719
	# A Fibonacci spiral avoids clustering all homes on one hemisphere.
	var yaw := _rng.randf() * TAU
	for i in HERDS:
		var species := i % 2
		var h := 1.0 - 2.0 * (i + 0.5) / HERDS
		var bearing := yaw + 2.399963 * i
		var base := Vector3(sqrt(1.0-h*h)*cos(bearing), h, sqrt(1.0-h*h)*sin(bearing))
		if i < 2:
			base = (START.normalized() + Vector3.RIGHT * (0.44 if i == 0 else -0.48)).normalized()
		var axes := _tangents(base)
		var best := -INF
		var home := Vector3.ZERO
		for attempt in 7:
			var extent := 0.20 if i < 2 else 0.49
			var dir := (base + axes.x * _rng.randf_range(-extent,extent) + axes.z * _rng.randf_range(-extent,extent)).normalized()
			var frame: Transform3D = _terrain.surface_frame(dir,0.0,0.0)
			var up := dir.dot(frame.basis.y)
			if up < 0.66 or not _habitable(frame.origin):
				continue
			var score := up + (1.5 if _terrain.biome_at(frame.origin) == HABITATS[_body][species] else 0.0)
			for other in _herds:
				if frame.origin.distance_squared_to(other.home) < 16.0:
					score -= 3.0
			if score > best:
				home = frame.origin
				best = score
		if i == 0 and _body == 0 and not _terrain.changed:
			var meadow := _landing_meadow()
			if not meadow.is_zero_approx():
				home = meadow
		if home == Vector3.ZERO:
			continue
		_herds.append({"id":i, "species":species, "home":home, "basis":_tangents(home.normalized()),
			"biome":_terrain.biome_at(home), "phase":_rng.randf()*TAU, "active":true,
			"goal":home, "distance":0.0, "members":0, "cooldown":0.0})

func _tangents(up: Vector3) -> Basis:
	var across := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.UP).normalized()
	return Basis(across,up,across.cross(up))

func _landing_meadow() -> Vector3:
	# Give the first herd a patch of sunlit ground visible from the landing
	# shelf. Search downhill and to both sides before falling back to a ridge.
	var pilot_at: Vector3 = _pilot.global_position - _world.center_of(0)
	var up := pilot_at.normalized()
	var eye := pilot_at + up * .59
	var forward: Vector3 = (-_pilot.global_basis.z).slide(up).normalized()
	if forward.is_zero_approx():
		return Vector3.ZERO
	var best := -INF
	var meadow := Vector3.ZERO
	for angle in [0.0,-.28,.28,-.56,.56,-.84,.84]:
		for distance in [3.8,4.5,5.4]:
			var dir: Vector3 = (pilot_at + forward.rotated(up,angle) * distance).normalized()
			var frame: Transform3D = _terrain.surface_frame(dir,0.0,0.0)
			var grade := frame.basis.y.dot(dir)
			if grade < .7 or not _habitable(frame.origin):
				continue
			var chest := frame.origin + dir*.5
			if frame.origin.distance_to(pilot_at) < 3.55 or not _visible_ground(eye,chest):
				continue
			var pitch := asin(clampf((chest-eye).normalized().dot(up),-1.0,1.0))
			var score := grade - absf(pitch+.56)*2.2 - absf(angle)*.48
			if score > best:
				meadow = frame.origin
				best = score
	return meadow

func _visible_ground(a: Vector3, b: Vector3) -> bool:
	var steps := ceili(a.distance_to(b) / (_terrain.spacing * 0.6))
	for i in range(1,steps):
		if _terrain._sample(a.lerp(b,float(i)/steps)) >= _terrain.ISO:
			return false
	return true

func _habitable(point: Vector3) -> bool:
	# Newly exposed mine walls and the opposite lip of a deep pit are not habitat.
	return point.length() >= _terrain.radius - 4.1 and point.length() >= _terrain.shell(point.normalized()) - maxf(0.75,_terrain.spacing)

func _repopulate(player: Vector3) -> void:
	for herd in _herds:
		if not herd.active:
			continue
		var phase: float = herd.phase + _time * 0.18
		var axes: Basis = herd.basis
		var travel := smoothstep(4.0,11.0,_time) if _body == 0 and herd.id == 0 else 1.0
		herd.goal = herd.home + travel * (2.2 * axes.x * sin(phase) + 1.5 * axes.z * cos(phase * 0.83))
		herd.distance = player.distance_squared_to(herd.goal)
		herd.members = 0
	_herds.sort_custom(func(a,b): return a.distance < b.distance)
	var budget := _limit
	for herd in _herds:
		if herd.active and herd.distance < 34.0 * 34.0 and herd.cooldown <= _time:
			herd.members = mini(budget, 2 if _body == 8 else 3)
			budget -= herd.members
	for i in range(_members.size()-1,-1,-1):
		var m := _members[i]
		if m.gone or not m.herd.active or m.slot >= m.herd.members:
			if m.model != null:
				m.model.hide()
			_members.remove_at(i)
	for herd in _herds:
		if not herd.active:
			continue
		for slot in herd.members:
			if not _members.any(func(m): return m.herd.id == herd.id and m.slot == slot):
				_spawn(herd, slot)

func _spawn(herd: Dictionary, slot: int) -> void:
	var axes: Basis = herd.basis
	var offset := axes.x * (slot-1) * 1.1 + axes.z * (0.0 if slot == 1 else -0.45)
	var at: Vector3 = _terrain.surface((herd.goal + offset).normalized())
	if not _habitable(at):
		return
	var style: int = _body*2 + herd.species
	var model: Node3D
	if DisplayServer.get_name() != "headless":
		for existing in _pool:
			if not existing.visible:
				model = existing
				break
		if model == null:
			model = Animal.new()
			add_child(model)
			_pool.append(model)
		if _body != 0 and not _models.has(style):
			_models[style] = Animal.build(style)
		model.configure(style, _models.get(style, []), _rng.randf_range(0.85,1.12),_quality)
		model.show()
	var heading := _tangents(at.normalized()).z
	_members.append({"herd":herd, "slot":slot, "offset":offset, "at":at, "prev":at,
		"action":"wander", "flight":Vector3.ZERO, "until":0.0, "gone":false,
		"phase":_rng.randf()*TAU, "period":0.1, "next":0.0, "heading":heading, "model":model,
		"air":Animal.altitude(style), "style":style})

func _on_cut(pockets: PackedVector3Array, brush: float) -> void:
	for center in pockets:
		for herd in _herds:
			if herd.active and center.distance_to(herd.home) <= brush + 1.0:
				var root: Vector3 = herd.home - herd.basis.y * 0.32
				if _terrain._sample(root) < _terrain.ISO:
					herd.active = false
		for m in _members:
			if center.distance_to(m.at) < brush + 6.0:
				_flee(m, center)

func _flee(m: Dictionary, disturbance: Vector3) -> void:
	m.action = "flee"
	m.flight = disturbance
	m.until = _time + 1.5

func _move(m: Dictionary, player: Vector3) -> void:
	if m.gone:
		return
	var at: Vector3 = m.at
	var up := at.normalized()
	var distance := at.distance_to(player)
	if distance < (5.5 if _pilot.mode == "hovercraft" else 3.0):
		_flee(m,player)
	if is_instance_valid(_rigs):
		for site in _rigs._sites:
			if site.body == _body and site.stop == "" and site.power >= 1.0 and at.distance_squared_to(site.anchor) < 20.25:
				_flee(m,site.anchor)
	var aim: Vector3 = m.herd.goal + m.offset - at
	if m.until <= _time:
		if aim.length_squared() > 2.25:
			m.action = "wander"
		else:
			m.action = "graze" if sin(_time*0.42 + m.phase) > -0.25 else "rest"
	var velocity := 0.0
	if m.action == "flee":
		aim = at - m.flight
		velocity = 2.65
	elif m.action == "wander":
		velocity = 0.72
	m.prev = at
	if velocity > 0.0:
		var forward := aim.slide(up).normalized()
		if not forward.is_zero_approx():
			var target: Vector3 = _terrain.surface((at + forward * velocity * m.period).normalized())
			# Turn away from steep ledges rather than crossing open shafts.
			if absf(target.length()-at.length()) < 0.45 and _habitable(target):
				m.at = target
				m.heading = forward
			else:
				m.offset = m.offset.rotated(up,1.7)
	if _terrain._sample(at-up*0.36) < _terrain.ISO:
		m.gone = true
		m.herd.cooldown = _time + 2.0
		if m.model != null:
			m.model.hide()
		return
	if _body == 0 and m.model != null and (m.prev != m.at or not m.has("footing")):
		var frame: Transform3D = _terrain.surface_frame(m.at.normalized(),0.0,0.0)
		m.footing = up.slerp(frame.basis.y,0.85).normalized()
	var species: int = m.herd.species
	if distance < OBSERVE_RANGE and not _seen.has(species):
		var eye: Vector3 = at + up*(m.air+0.4)
		if not _visible_ground(eye,player):
			return
		_seen[species] = true
		observed.emit(_body, species, at)

func _pose(m: Dictionary, delta: float) -> void:
	if m.gone:
		return
	var at: Vector3 = m.prev.lerp(m.at, 1.0 - clampf(m.next/m.period,0.0,1.0))
	var up: Vector3 = m.get("footing", at.normalized())
	var forward: Vector3 = m.heading.slide(up).normalized()
	if forward.is_zero_approx():
		return
	var model: Node3D = m.model
	var facing := Basis.looking_at(forward,up)
	model.basis = model.basis.slerp(facing, minf(delta*11.0,1.0)) if model.position != Vector3.ZERO else facing
	model.position = at + up * float(m.air)
	var speed: float = m.prev.distance_to(m.at) / m.period if _body == 0 else 0.0
	model.animate(delta, _time + m.phase, m.action, speed)
