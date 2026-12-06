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
## Seconds at depth 0 before every creature leaves.
const SURFACE_GRACE := 8.0
const DEPTH_PROBE := 40.0
const SPIT_SPEED := 7.0

## Lifetime creatures killed. Saved by the frontier as "fauna_kills".
var kills := 0
## Test hook: when >= 0 it replaces the measured rock depth.
var force_depth := -1.0
var creatures: Array = []

var _system
var _pilot
var _active := false
var _cooldown := SPAWN_COOLDOWN * 0.5
var _shallow := 0.0
var _shots: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _probe := SphereShape3D.new()

func setup(system, pilot) -> void:
	_system = system
	_pilot = pilot
	_rng.randomize()
	_probe.radius = 0.6

func set_active(on: bool) -> void:
	_active = on

## Metres of rock above the pilot's head: an outward ray up to DEPTH_PROBE m.
## 0 under open sky and whenever the pilot is not on foot on an intact planet.
func underground_depth() -> float:
	if _pilot == null or _system == null or not is_inside_tree():
		return 0.0
	if _pilot.mode != "foot" or not _pilot.active or _pilot.at_station() or _system.is_fractured(_pilot.body_id):
		return 0.0
	if force_depth >= 0.0:
		return force_depth
	var head: Vector3 = _pilot.camera.global_position
	var up := (head - Vector3(_system.center_of(_pilot.body_id))).normalized()
	var query := PhysicsRayQueryParameters3D.create(head, head + up * DEPTH_PROBE, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 0.0
	# Rock above: measure how far it goes before open sky again.
	var through := PhysicsRayQueryParameters3D.create(head + up * DEPTH_PROBE, head, 1)
	var top := get_world_3d().direct_space_state.intersect_ray(through)
	var finish: Vector3 = top.position if not top.is_empty() else head + up * DEPTH_PROBE
	return maxf(0.0, (finish - head).dot(up))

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
## creature as the first thing hit takes damage.
func fire(origin: Vector3, direction: Vector3, damage: float, reach: float) -> Dictionary:
	var aim := direction.normalized()
	var result := {"hit": false, "killed": false, "kind": "", "position": origin + aim * reach}
	if not is_inside_tree() or aim == Vector3.ZERO:
		return result
	var query := PhysicsRayQueryParameters3D.create(origin, origin + aim * reach, 1 | LAYER)
	if _pilot != null:
		query.exclude = [_pilot.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return result
	result.position = hit.position
	var target: Object = hit.collider
	if target is Creature and creatures.has(target):
		var c: Creature = target
		result.hit = true
		result.kind = c.kind
		if c.damage(damage):
			result.killed = true
			_kill(c)
		else:
			_sound("monster_hurt")
	return result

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
	if _pilot.mode == "shuttle" or _pilot.at_station():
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
		if c.wants_spit:
			_spit(c, chest)
	dealt += _advance_shots(delta, chest)
	if dealt > 0.0:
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
	_sound("shoot")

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

func _sound(id: String) -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio:
		audio.play(id, -8.0)
