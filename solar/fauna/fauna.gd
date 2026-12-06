extends Node3D
## Cave fauna: creatures that live only underground on planets. They spawn in open
## cave air near a pilot who is on foot under at least SPAWN_DEPTH metres of rock,
## steer toward the pilot and slide along the terrain. Creatures sit on collision
## layer 8, so mining and aim rays (mask 1) pass through them; the arc pistol
## rays against rock and creatures, and rock in between blocks a shot.

const Creature = preload("res://solar/fauna/creature.gd")

signal pilot_hurt(amount: float)
signal creature_killed(kind: String, bounty: int)

const LAYER := 1 << 7
const KINDS := {
	"mite": {"name": "Burrow mite", "hp": 20.0, "speed": 5.5, "bite": 6.0, "bounty": 6, "tint": Color("#8a6a4e")},
	"lurker": {"name": "Shale lurker", "hp": 70.0, "speed": 3.2, "lunge": 18.0, "bounty": 22, "tint": Color("#6b6660")},
	"wisp": {"name": "Ember wisp", "hp": 35.0, "speed": 4.0, "spit": 9.0, "range": 10.0, "bounty": 40, "tint": Color("#ffa060")},
}
const SPAWN_DEPTH := 3.0
const SPAWN_COOLDOWN := 6.0
const SPAWN_NEAR := 5.0
const SPAWN_FAR := 10.0
const DESPAWN_DISTANCE := 30.0
## Seconds at depth 0 before every creature leaves. Creatures never attack at depth 0.
const SURFACE_GRACE := 2.0
## How far an arc pistol chain can jump from the creature it first struck.
const CHAIN_REACH := 6.0
const DEPTH_PROBE := 40.0
const SPIT_SPEED := 7.0
const SPIT_SOUND := "door"
const SPIT_PITCH := 1.8

## Lifetime creatures killed. Saved by the frontier as "fauna_kills".
var kills := 0
## Test hook: when >= 0 it replaces the measured rock depth.
var force_depth := -1.0
var creatures: Array = []
## The last sound id this node asked Sfx for (tests read it).
var last_sound := ""

var _system
var _pilot
var _active := false
var _cooldown := SPAWN_COOLDOWN * 0.5
var _shallow := 0.0
var _shots: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _probe := SphereShape3D.new()
## underground_depth() casts many rays; it is measured once per physics frame.
var _depth_frame := -1
var _depth_cached := 0.0

func setup(system, pilot) -> void:
	_system = system
	_pilot = pilot
	_rng.randomize()
	_probe.radius = 0.6

func set_active(on: bool) -> void:
	_active = on

## Metres of rock above the pilot's head, measured along the outward axis up to
## DEPTH_PROBE m. Cave air between the head and the ceiling does not count: only
## the stretches inside rock are summed (see rock_above). 0 under open sky (or in a chamber open to the sky)
## and whenever the pilot is not on foot on an intact planet.
func underground_depth() -> float:
	if _pilot == null or _system == null or not is_inside_tree():
		return 0.0
	if _pilot.mode != "foot" or not _pilot.active or _pilot.at_station() or _system.is_fractured(_pilot.body_id):
		return 0.0
	if force_depth >= 0.0:
		return force_depth
	var frame := Engine.get_physics_frames()
	if frame == _depth_frame:
		return _depth_cached
	var head: Vector3 = _pilot.camera.global_position
	var radial := head - Vector3(_system.center_of(_pilot.body_id))
	var depth := 0.0
	if radial.length_squared() >= 0.0001:
		depth = rock_above(head, radial.normalized())
	_depth_frame = frame
	_depth_cached = depth
	return depth

## Rock thickness along `up` from `from`, within DEPTH_PROBE m. Rays ignore back
## faces, so a ray cast upward only meets the undersides of rock (entries) and a
## ray cast back down from the probe's end only meets the tops (exits). Pairing
## them gives each solid stretch; the air between layers is left out.
func rock_above(from: Vector3, up: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if _pilot is CollisionObject3D:
		exclude.append(_pilot.get_rid())
	var events: Array[Vector2] = []  # x: height above `from`, y: +1 entry, -1 exit
	for pass_up in [true, false]:
		var cursor: Vector3 = from if pass_up else from + up * DEPTH_PROBE
		var finish: Vector3 = from + up * DEPTH_PROBE if pass_up else from
		for i in 16:
			var query := PhysicsRayQueryParameters3D.create(cursor, finish, 1, exclude)
			query.hit_back_faces = false
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			var at: Vector3 = hit.position
			events.append(Vector2((at - from).dot(up), 1.0 if pass_up else -1.0))
			cursor = at + up * (0.02 if pass_up else -0.02)
	events.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y > b.y))
	var rock := 0.0
	var entered := -1.0
	for event in events:
		if event.y > 0.0 and entered < 0.0:
			entered = maxf(0.0, event.x)
		elif event.y < 0.0 and entered >= 0.0:
			rock += maxf(0.0, event.x - entered)
			entered = -1.0
	if entered >= 0.0:
		rock += maxf(0.0, DEPTH_PROBE - entered)
	return rock

func cap(depth: float) -> int:
	return mini(7, 4 + floori(depth / 4.0))

## 0..1: how close the nearest creature is, for music and HUD tension.
func threat() -> float:
	if _pilot == null:
		return 0.0
	var nearest := INF
	for c in creatures:
		if is_instance_valid(c):
			nearest = minf(nearest, c.global_position.distance_to(_pilot.global_position))
	if nearest == INF:
		return 0.0
	return clampf(1.0 - (nearest - 2.0) / 18.0, 0.0, 1.0)

func living() -> int:
	_prune()
	return creatures.size()

## Spawns a creature at a position with no checks. Used by try_spawn() and tests.
func spawn(kind: String, position_at: Vector3) -> Node:
	var body: int = _pilot.body_id if _pilot != null else int(_system.nearest_body(position_at))
	var c := Creature.new()
	c.setup(kind, body, _system)
	add_child(c)
	c.global_position = position_at
	creatures.append(c)
	return c

## One spawn attempt in open cave air 5–10 m from the pilot with a clear line
## to the pilot's head. Returns the creature, or null when none may spawn.
func try_spawn() -> Node:
	var depth := underground_depth()
	if depth < SPAWN_DEPTH or living() >= cap(depth):
		return null
	var head: Vector3 = _pilot.camera.global_position
	var space := get_world_3d().direct_space_state
	for attempt in 14:
		var dir := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())
		if dir.length_squared() < 0.0001:
			continue
		var point := head + dir.normalized() * _rng.randf_range(SPAWN_NEAR, SPAWN_FAR)
		var room := PhysicsShapeQueryParameters3D.new()
		room.shape = _probe
		room.transform = Transform3D(Basis.IDENTITY, point)
		room.collision_mask = 1
		if not space.intersect_shape(room, 1).is_empty():
			continue
		var sight := PhysicsRayQueryParameters3D.create(point, head, 1)
		if not space.intersect_ray(sight).is_empty():
			continue
		var back := PhysicsRayQueryParameters3D.create(head, point, 1)
		if not space.intersect_ray(back).is_empty():
			continue
		return spawn(_pick_kind(depth), point)
	return null

func _pick_kind(depth: float) -> String:
	var wisps: bool = int(_pilot.body_id) >= 3 or depth >= 8.0
	var lurker := 2.0 if depth < 6.0 else 3.0
	var roll := _rng.randf() * (6.0 + lurker + (2.0 if wisps else 0.0))
	if roll < 6.0: return "mite"
	if roll < 6.0 + lurker: return "lurker"
	return "wisp"

## Fires one arc pistol shot. Rock and creatures both stop the ray; only a
## creature as the first thing hit takes damage. With chain > 0 the arc jumps on
## to that many more creatures within CHAIN_REACH of the first, through open air;
## stun freezes every creature it hits for that many seconds. The result names
## the end point, whether rock stopped the shot (rock, normal) and the points the
## arc jumped to (chained).
func fire(origin: Vector3, direction: Vector3, damage: float, reach: float, chain := 0, stun := 0.0) -> Dictionary:
	var aim := direction.normalized()
	var result := {"hit": false, "killed": false, "kind": "", "position": origin + aim * reach, "rock": false, "normal": -aim, "chained": []}
	if not is_inside_tree() or aim == Vector3.ZERO:
		return result
	var hit := _ray(origin, aim, reach)
	if hit.is_empty():
		return result
	result.position = hit.position
	result.normal = hit.normal
	var target: Object = hit.collider
	if target is Creature and creatures.has(target):
		var c: Creature = target
		result.hit = true
		result.kind = c.kind
		var from: Vector3 = c.global_position
		var others: Array = []
		if chain > 0:
			for other in creatures:
				if other != c and is_instance_valid(other) and other.global_position.distance_to(from) <= CHAIN_REACH:
					others.append(other)
			others.sort_custom(func(a, b) -> bool: return a.global_position.distance_to(from) < b.global_position.distance_to(from))
		result.killed = _strike(c, damage, stun)
		var jumps := 0
		for other in others:
			if jumps >= chain: break
			if not _open_air(from, other.global_position): continue
			result.chained.append(other.global_position)
			_strike(other, damage, stun)
			jumps += 1
	else:
		result.rock = target != null and target.has_meta("solar_body")
	return result

## Damages one creature; true when it died.
func _strike(c: Creature, damage: float, stun: float) -> bool:
	if stun > 0.0:
		c.stunned = maxf(c.stunned, stun)
	if c.damage(damage):
		_kill(c)
		return true
	_sound("monster_hurt")
	return false

func _open_air(a: Vector3, b: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## The creature the pistol would hit along this ray (rock in between blocks it), or null.
func aimed_creature(origin: Vector3, direction: Vector3, reach: float) -> Creature:
	if creatures.is_empty() or not is_inside_tree() or direction == Vector3.ZERO:
		return null
	var hit := _ray(origin, direction.normalized(), reach)
	if hit.is_empty():
		return null
	var target: Object = hit.collider
	if target is Creature and creatures.has(target):
		return target as Creature
	return null

func _ray(origin: Vector3, aim: Vector3, reach: float) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(origin, origin + aim * reach, 1 | LAYER)
	if _pilot != null:
		query.exclude = [_pilot.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)

func _kill(c: Creature) -> void:
	kills += 1
	var info: Dictionary = KINDS[c.kind]
	_puff(c.global_position, info.tint)
	_sound("monster_die")
	_remove(c)
	creature_killed.emit(c.kind, int(info.bounty))

func _remove(c) -> void:
	creatures.erase(c)
	if is_instance_valid(c):
		c.collision_layer = 0
		c.queue_free()

func clear_body(body_id: int) -> void:
	for c in creatures.duplicate():
		if not is_instance_valid(c) or c.body_id == body_id:
			_remove(c)
	for shot in _shots.duplicate():
		if int(shot.body) == body_id:
			_drop_shot(shot)

func clear_all() -> void:
	for c in creatures.duplicate():
		_remove(c)
	for shot in _shots.duplicate():
		_drop_shot(shot)
	_shallow = 0.0
	_cooldown = SPAWN_COOLDOWN * 0.5

## Carries creatures and projectiles along with their planet's orbit.
func follow_worlds(previous: Array[Vector3]) -> void:
	if _system == null:
		return
	for c in creatures:
		if is_instance_valid(c) and c.body_id < previous.size():
			c.global_position += Vector3(_system.center_of(c.body_id)) - previous[c.body_id]
	for shot in _shots:
		var b := int(shot.body)
		if b < previous.size() and is_instance_valid(shot.node):
			shot.node.global_position += Vector3(_system.center_of(b)) - previous[b]

func _prune() -> void:
	creatures = creatures.filter(func(c): return is_instance_valid(c) and not c.is_queued_for_deletion())

func _physics_process(delta: float) -> void:
	_prune()
	if not _active or _pilot == null:
		return
	# Mounting the hovercraft or shuttle (or docking) sends every creature away at once.
	if _pilot.mode != "foot" or _pilot.at_station():
		if not creatures.is_empty() or not _shots.is_empty():
			clear_all()
		return
	var depth := underground_depth()
	_shallow = _shallow + delta if depth <= 0.0 else 0.0
	var pilot_at: Vector3 = _pilot.global_position
	for c in creatures.duplicate():
		if _shallow > SURFACE_GRACE or c.body_id != _pilot.body_id or c.global_position.distance_to(pilot_at) > DESPAWN_DISTANCE:
			_remove(c)
	if depth >= SPAWN_DEPTH:
		_cooldown -= delta
		if _cooldown <= 0.0:
			_cooldown = SPAWN_COOLDOWN
			try_spawn()
	var up := (pilot_at - Vector3(_system.center_of(_pilot.body_id))).normalized()
	var chest := pilot_at + up * 0.3
	var dealt := 0.0
	for c in creatures:
		dealt += c.step(delta, chest)
		if c.wants_spit and depth > 0.0:
			_spit(c, chest)
	dealt += _advance_shots(delta, chest)
	# Under open sky the creatures only retreat: nothing they do lands.
	if dealt > 0.0 and depth > 0.0:
		pilot_hurt.emit(dealt)

func _spit(c: Creature, target: Vector3) -> void:
	var orb := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.14
	mesh.height = 0.28
	mesh.radial_segments = 8
	mesh.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffd28a")
	m.emission_enabled = true
	m.emission = Color("#ff9a4a")
	m.emission_energy_multiplier = 4.0
	mesh.material = m
	orb.mesh = mesh
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color("#ff9a55")
	light.light_energy = 0.9
	light.omni_range = 2.5
	orb.add_child(light)
	add_child(orb)
	orb.global_position = c.global_position
	var heading := (target - c.global_position).normalized()
	_shots.append({"node": orb, "velocity": heading * SPIT_SPEED, "age": 0.0, "body": c.body_id, "damage": float(KINDS.wisp.spit)})
	# A high, wet hiss: distinct from the arc pistol's "shoot" zap.
	_sound(SPIT_SOUND, SPIT_PITCH)

## Moves spit projectiles; returns damage from any that reached the pilot.
func _advance_shots(delta: float, chest: Vector3) -> float:
	var dealt := 0.0
	var space := get_world_3d().direct_space_state
	for shot in _shots.duplicate():
		var node: Node3D = shot.node
		if not is_instance_valid(node):
			_shots.erase(shot)
			continue
		shot.age = float(shot.age) + delta
		var from := node.global_position
		var to: Vector3 = from + Vector3(shot.velocity) * delta
		node.global_position = to
		if to.distance_to(chest) < 0.75:
			dealt += float(shot.damage)
			_drop_shot(shot)
		elif float(shot.age) > 3.0 or not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty():
			_puff(to, Color("#ffa060"), 0.5)
			_drop_shot(shot)
	return dealt

func _drop_shot(shot: Dictionary) -> void:
	_shots.erase(shot)
	if is_instance_valid(shot.node):
		shot.node.queue_free()

func _puff(at: Vector3, tint: Color, size_scale := 1.0) -> void:
	if not is_inside_tree():
		return
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.amount = 16
	puff.lifetime = 0.8
	puff.explosiveness = 0.95
	puff.spread = 180.0
	puff.gravity = Vector3.ZERO
	puff.initial_velocity_min = 0.6 * size_scale
	puff.initial_velocity_max = 2.4 * size_scale
	puff.damping_min = 1.5
	puff.damping_max = 3.0
	puff.scale_amount_min = 0.6 * size_scale
	puff.scale_amount_max = 1.2 * size_scale
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	puff.scale_amount_curve = fade
	var mesh := SphereMesh.new()
	mesh.radius = 0.09
	mesh.height = 0.18
	mesh.radial_segments = 6
	mesh.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.emission_enabled = true
	m.emission = tint
	m.emission_energy_multiplier = 1.2
	mesh.material = m
	puff.mesh = mesh
	add_child(puff)
	puff.global_position = at
	puff.emitting = true
	puff.finished.connect(puff.queue_free)

func _sound(id: String, pitch := 1.0) -> void:
	last_sound = id
	var audio := get_node_or_null("/root/Sfx")
	if audio:
		audio.play(id, -8.0, pitch)
