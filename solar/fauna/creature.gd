extends CharacterBody3D
## One cave creature. Its shape is built from primitive meshes in setup(), so the
## three kinds read apart in the dark: a flat many-legged mite, a bulky segmented
## lurker with a copper seam, and a glowing ember wisp trailing sparks.
##
## fauna.gd drives every creature through step(). A creature only steers toward
## the pilot and slides along the terrain; there is no pathfinding.

const LAYER := 1 << 7
## Seconds a lurker needs after a lunge that missed before it winds up again.
const LUNGE_RECOVERY := 1.3

var kind := "mite"
var health := 20.0
var body_id := 0
## Seconds this creature has existed, for animation.
var age := 0.0
## Set by step() when a wisp wants to spit; fauna.gd launches the projectile.
var wants_spit := false
## Seconds left frozen by an arc pistol's stun coils. A stunned creature neither moves nor attacks.
var stunned := 0.0

var _system
var _stats: Dictionary = {}
var _attack_left := 0.0
var _windup := 0.0
var _lunge := 0.0
var _lunge_dir := Vector3.ZERO
var _flash := 0.0
var _hide := Node3D.new()
var _skin: StandardMaterial3D
var _glow: StandardMaterial3D
var _legs: Array[Node3D] = []
var _light: OmniLight3D

func setup(creature_kind: String, body: int, system) -> void:
	# Loaded at run time: fauna.gd preloads this script.
	var kinds: Dictionary = load("res://solar/fauna/fauna.gd").KINDS
	kind = creature_kind if kinds.has(creature_kind) else "mite"
	_stats = kinds[kind]
	health = float(_stats.hp)
	body_id = body
	_system = system
	name = "%s%d" % [kind.capitalize(), get_instance_id() % 10000]
	collision_layer = LAYER
	collision_mask = 1
	floor_max_angle = deg_to_rad(70.0)
	floor_snap_length = 0.3
	wall_min_slide_angle = deg_to_rad(10.0)
	_attack_left = 0.8
	if kind == "wisp":
		motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = {"mite": 0.32, "lurker": 0.58, "wisp": 0.34}[kind]
	shape.shape = sphere
	add_child(shape)
	add_child(_hide)
	match kind:
		"mite": _build_mite()
		"lurker": _build_lurker()
		"wisp": _build_wisp()

func _material(color: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _glowing(color: Color, energy: float) -> StandardMaterial3D:
	var m := _material(color, 0.3)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3, scale_by := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.scale = scale_by
	parent.add_child(part)
	return part

func _sphere(radius: float, rings := 8) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = rings * 2
	s.rings = rings
	return s

func _eyes(parent: Node3D, at: Vector3, apart: float, size: float, color: Color) -> void:
	var eye_mat := _glowing(color, 4.0)
	var eye := _sphere(size, 4)
	for side in [-1.0, 1.0]:
		_part(parent, eye, eye_mat, at + Vector3(apart * side, 0, 0))

## A low flat body on six thin legs with two amber eyes. Front is -Z.
func _build_mite() -> void:
	_skin = _glowing(Color("#5a4636"), 0.0)
	_skin.emission = Color.BLACK
	_skin.roughness = 0.65
	_part(_hide, _sphere(0.3), _skin, Vector3(0, 0.02, 0.05), Vector3(1.05, 0.42, 1.35))
	_part(_hide, _sphere(0.16), _skin, Vector3(0, 0.04, -0.36), Vector3(1.0, 0.7, 0.9))
	# Each leg is a thigh rising out from the body and a shin dropping to the
	# rock, so the mite reads as a crouched spider even from behind.
	var thigh := CylinderMesh.new()
	thigh.top_radius = 0.026
	thigh.bottom_radius = 0.02
	thigh.height = 0.24
	thigh.radial_segments = 4
	var shin := CylinderMesh.new()
	shin.top_radius = 0.02
	shin.bottom_radius = 0.008
	shin.height = 0.3
	shin.radial_segments = 4
	var leg_mat := _material(Color("#4a3a2c"))
	for i in 6:
		var side := -1.0 if i < 3 else 1.0
		var row := float(i % 3) - 1.0
		var hip := Node3D.new()
		hip.position = Vector3(side * 0.2, 0.03, row * 0.2)
		hip.rotation.y = -row * 0.5 * side
		_hide.add_child(hip)
		var upper := _part(hip, thigh, leg_mat, Vector3(side * 0.1, 0.06, 0))
		upper.rotation.z = -side * 1.1
		var lower := _part(hip, shin, leg_mat, Vector3(side * 0.24, -0.04, 0))
		lower.rotation.z = side * 0.35
		_legs.append(hip)
	_eyes(_hide, Vector3(0, 0.1, -0.47), 0.07, 0.04, Color("#ffb347"))
	_hide.position.y = -0.08

## A bulky segmented shell in dark stone with a copper glow seam along its back.
func _build_lurker() -> void:
	_skin = _glowing(Color("#5d5750"), 0.0)
	_skin.emission = Color.BLACK
	_skin.roughness = 0.9
	_glow = _glowing(Color("#b4552c"), 0.7)
	_glow.emission = Color("#f39968")
	for i in 3:
		var z := 0.42 - float(i) * 0.4
		var w := 1.0 - absf(float(i) - 1.0) * 0.18
		_part(_hide, _sphere(0.42, 6), _skin, Vector3(0, 0.05 + 0.05 * float(1 - absi(i - 1)), z), Vector3(w * 1.25, 0.8, 0.85))
	var seam := BoxMesh.new()
	seam.size = Vector3(0.06, 0.05, 1.25)
	_part(_hide, seam, _glow, Vector3(0, 0.38, 0.0))
	for i in 2:
		var rib := BoxMesh.new()
		rib.size = Vector3(0.62, 0.035, 0.045)
		_part(_hide, rib, _glow, Vector3(0, 0.33, 0.22 - float(i) * 0.42))
	var claw := PrismMesh.new()
	claw.size = Vector3(0.16, 0.36, 0.12)
	var claw_mat := _material(Color("#23201e"))
	for side in [-1.0, 1.0]:
		var c := _part(_hide, claw, claw_mat, Vector3(side * 0.32, -0.12, -0.6))
		c.rotation = Vector3(-1.2, 0, side * 0.3)
	_eyes(_hide, Vector3(0, 0.16, -0.75), 0.15, 0.036, Color("#ffcf6b"))

## An emissive orb with a hot core and a trail of drifting embers.
func _build_wisp() -> void:
	_skin = _glowing(Color("#ff8a4a"), 2.6)
	_skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_skin.albedo_color.a = 0.85
	_glow = _glowing(Color("#fff0c2"), 5.0)
	_part(_hide, _sphere(0.28), _skin, Vector3.ZERO)
	_part(_hide, _sphere(0.13, 6), _glow, Vector3.ZERO)
	_eyes(_hide, Vector3(0, 0.05, -0.26), 0.08, 0.035, Color("#2a0d05"))
	_light = OmniLight3D.new()
	_light.light_color = Color("#ff9a55")
	_light.light_energy = 1.4
	_light.omni_range = 4.5
	add_child(_light)
	var trail := CPUParticles3D.new()
	trail.amount = 26
	trail.lifetime = 0.9
	trail.local_coords = false
	trail.direction = Vector3(0, 0, 1)
	trail.spread = 18.0
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_min = 0.2
	trail.initial_velocity_max = 0.6
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 1.0
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	trail.scale_amount_curve = fade
	var ember := _sphere(0.07, 3)
	ember.material = _glowing(Color("#ffb070"), 3.0)
	trail.mesh = ember
	add_child(trail)

## Applies damage; true when this hit killed the creature.
func damage(amount: float) -> bool:
	if health <= 0.0:
		return false
	health = maxf(0.0, health - maxf(0.0, amount))
	_flash = 0.12
	_windup = 0.0
	return health <= 0.0

func flashing() -> bool:
	return _flash > 0.0

## Steers toward the pilot for one physics step. target is the pilot's chest.
## Returns melee damage dealt to the pilot this step (0 when none).
func step(delta: float, target: Vector3) -> float:
	age += delta
	wants_spit = false
	_flash = maxf(0.0, _flash - delta)
	if stunned > 0.0:
		stunned = maxf(0.0, stunned - delta)
		velocity = Vector3.ZERO
		_windup = 0.0
		_lunge = 0.0
		return 0.0
	_attack_left = maxf(0.0, _attack_left - delta)
	var center: Vector3 = _system.center_of(body_id) if _system != null else Vector3.ZERO
	var radial := global_position - center
	var up := radial.normalized() if radial.length_squared() > 0.0001 else Vector3.UP
	up_direction = up
	var to := target - global_position
	var dist := to.length()
	var speed: float = float(_stats.speed)
	var dealt := 0.0
	if kind == "wisp":
		# Hold 4.5–7 m off, bobbing in open air, and spit from range.
		var want := Vector3.ZERO
		if dist > 7.0: want = to / dist * speed
		elif dist < 4.5 and dist > 0.01: want = -to / dist * speed * 0.6
		want += up * sin(age * 2.3) * 0.6 + to.cross(up).normalized() * 0.8 * sin(age * 0.7)
		velocity = velocity.lerp(want, 1.0 - exp(-delta * 3.0))
		if dist <= float(_stats.range) and _attack_left <= 0.0 and _clear_line(target):
			wants_spit = true
			_attack_left = 2.4
	else:
		var gravity: Vector3 = _system.gravity_at(global_position) if _system != null else -up * 9.8
		var flat := to.slide(up)
		var want := Vector3.ZERO
		var reach := 1.1 if kind == "mite" else 1.6
		# A crawler reaches anything from the pilot's boots to the helmet, but never
		# through a wall, door or floor between them.
		var close := flat.length() < reach and absf(to.dot(up)) < 1.7 and _clear_line(target, up * 0.2)
		if kind == "lurker" and _windup > 0.0:
			# Rears back and glows before the lunge, which is the player's cue.
			_windup -= delta
			if _windup <= 0.0:
				_lunge = 0.42
				_lunge_dir = to.normalized()
		elif kind == "lurker" and _lunge > 0.0:
			_lunge -= delta
			want = _lunge_dir.slide(up).normalized() * speed * 3.6
			if close:
				dealt = float(_stats.lunge)
				_lunge = 0.0
				_attack_left = 2.2
			elif _lunge <= 0.0:
				# A missed lunge leaves the lurker off balance before it can rear again.
				_attack_left = LUNGE_RECOVERY
		elif flat.length() > reach * 0.7:
			want = flat.normalized() * speed
		if kind == "lurker" and _lunge <= 0.0 and _windup <= 0.0 and _attack_left <= 0.0 and dist < 4.5:
			_windup = 0.55
		if kind == "mite" and close and _attack_left <= 0.0:
			dealt = float(_stats.bite)
			_attack_left = 0.9
		var along := velocity.slide(up)
		var vertical := velocity - along
		along = along.lerp(want, 1.0 - exp(-delta * 8.0))
		vertical += gravity * delta
		if is_on_floor() and vertical.dot(up) < 0.0:
			vertical = Vector3.ZERO
		if is_on_wall() and want.length() > 0.1:
			# Scuttle up ledges and cave walls instead of pressing into them.
			vertical = up * speed * 0.6
		velocity = along + vertical
	move_and_slide()
	_pose(up, to, delta)
	return dealt

## True when no rock (collision layer 1) lies between this creature and target.
## `lift` raises the start so a crawler's own floor does not count as a wall.
func _clear_line(target: Vector3, lift := Vector3.ZERO) -> bool:
	if not is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position + lift, target, 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _pose(up: Vector3, to: Vector3, delta: float) -> void:
	var facing := to.slide(up)
	if kind == "wisp":
		facing = to
	if facing.length_squared() > 0.01 and absf(facing.normalized().dot(up)) < 0.98:
		var goal := Basis.looking_at(facing.normalized(), up)
		basis = basis.orthonormalized().slerp(goal, 1.0 - exp(-delta * 8.0))
	var stride := velocity.slide(up).length()
	for i in _legs.size():
		var phase := age * (6.0 + stride * 2.5) + float(i) * PI * 0.5
		_legs[i].rotation.x = sin(phase) * 0.35 * clampf(stride, 0.2, 1.0)
	if kind == "lurker":
		var rearing := 1.0 if _windup > 0.0 else 0.0
		_hide.rotation.x = lerpf(_hide.rotation.x, 0.35 * rearing, 1.0 - exp(-delta * 10.0))
		_glow.emission_energy_multiplier = 0.7 + rearing * 4.0 + _flash * 30.0
	if kind == "wisp" and _light:
		_light.light_energy = 1.4 + sin(age * 9.0) * 0.25
	if _skin:
		# Emission stays enabled so a hit flash never compiles a new shader variant.
		if _flash > 0.0:
			_skin.emission = Color.WHITE
			_skin.emission_energy_multiplier = 2.5
		elif kind == "wisp":
			_skin.emission = Color("#ff8a4a")
			_skin.emission_energy_multiplier = 2.6
		else:
			_skin.emission = Color.BLACK
			_skin.emission_energy_multiplier = 0.0
