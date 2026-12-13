class_name Monster
extends Area3D
## An underground creature. It drifts through caves toward the player and can
## burrow (slowly) through rock. It bites when close. Shoot it to get a reward.

const HITBOX_LAYER := 8 # physics layer 4, which the player's shots look for

var kind: Dictionary
var player: Player
var world: VoxelWorld
var health := 1.0

var _bite_cooldown := 0.0
var _flash := 0.0
var _time := 0.0
var _body_mat: StandardMaterial3D
var _visual: Node3D
var _wings: Array[Node3D] = []
var _knockback := Vector3.ZERO
var _dying := false


func setup(p_kind: Dictionary, p_player: Player, p_world: VoxelWorld) -> void:
	kind = p_kind
	player = p_player
	world = p_world
	health = kind["health"]


func _ready() -> void:
	collision_layer = HITBOX_LAYER
	collision_mask = 0
	monitoring = false
	var size: float = kind["size"]
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = size * 1.1
	shape.shape = sphere
	add_child(shape)
	_visual = _build_visual(size)
	add_child(_visual)
	_time = randf() * 10.0


func _physics_process(delta: float) -> void:
	if _dying or player == null:
		return
	_time += delta
	_bite_cooldown = maxf(_bite_cooldown - delta, 0.0)
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_body_mat.emission_energy_multiplier = _base_glow() + _flash * 3.0

	var target := player.global_position + player.global_basis.y * 0.3
	var to_player := target - global_position
	var dist := to_player.length()
	var size: float = kind["size"]
	var speed: float = kind["speed"]
	# Slower while tunnelling through rock.
	if not world.is_air(global_position):
		speed *= 0.4
	if dist > size + 0.6:
		var dir := to_player / dist
		# Wobble a little so they don't fly in perfectly straight lines.
		dir += Vector3(sin(_time * 1.7), sin(_time * 2.3) * 0.5, cos(_time * 1.3)) * 0.25
		global_position += dir.normalized() * speed * delta
	elif _bite_cooldown <= 0.0:
		Game.damage_player(kind["damage"])
		_bite_cooldown = 1.0 / kind["bite_rate"]
		_visual.scale = Vector3.ONE * 1.25
	global_position += _knockback * delta
	_knockback = _knockback.lerp(Vector3.ZERO, minf(delta * 6.0, 1.0))

	if dist > 0.1:
		var up := world.up_at(global_position)
		if absf(up.dot(to_player.normalized())) < 0.999:
			look_at(target, up)
	# Breathing / bobbing.
	_visual.scale = _visual.scale.lerp(Vector3.ONE * (1.0 + sin(_time * 4.0) * 0.05), minf(delta * 8.0, 1.0))
	_visual.position.y = sin(_time * 2.5) * 0.08
	if not _wings.is_empty():
		var flap := 0.22 + sin(_time * 9.0) * 0.25
		_wings[0].rotation.z = -flap
		_wings[1].rotation.z = flap


func take_damage(amount: float, from: Vector3) -> void:
	if _dying:
		return
	health -= amount
	_flash = 1.0
	Sfx.play("monster_hurt", -8.0)
	_knockback = (global_position - from).normalized() * 4.0
	if health <= 0.0:
		_die()


func _die() -> void:
	_dying = true
	Game.kills += 1
	Game.contract_event("kill", 0, 1.0)
	Game.add_money(kind["reward"])
	Sfx.play("monster_die", -4.0)
	Game.show_toast("%s defeated  +$%d" % [kind["name"], kind["reward"]])
	var p := CPUParticles3D.new()
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = kind["color"]
	mat.emission_enabled = true
	mat.emission = kind["eye"]
	mat.emission_energy_multiplier = 0.6
	cube.material = mat
	p.mesh = cube
	p.amount = 30
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.9
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = -world.up_at(global_position) * 9.0
	get_parent().add_child(p)
	p.global_position = global_position
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
	queue_free()


## Removes the monster with a puff, without a reward.
func vanish() -> void:
	_dying = true
	var tween := create_tween()
	tween.tween_property(_visual, "scale", Vector3.ZERO, 0.4)
	tween.tween_callback(queue_free)


func _base_glow() -> float:
	return 0.38 if kind["name"] == "Magma Crawler" else 0.0


func _shell(parent: Node3D, material: StandardMaterial3D, center: Vector3, radii: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 1.0
	shape.height = 2.0
	shape.radial_segments = 12
	shape.rings = 6
	shape.material = material
	part.mesh = shape
	part.scale = radii
	part.position = center
	parent.add_child(part)
	return part


func _spur(parent: Node3D, material: StandardMaterial3D, start: Vector3, end: Vector3, radius: float) -> void:
	var part := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.bottom_radius = radius
	cone.top_radius = 0.0
	cone.height = start.distance_to(end)
	cone.radial_segments = 6
	cone.rings = 0
	cone.material = material
	part.mesh = cone
	part.position = (start + end) * 0.5
	part.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	parent.add_child(part)


func _build_visual(size: float) -> Node3D:
	var root := Node3D.new()
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = kind["color"]
	_body_mat.roughness = 0.8
	_body_mat.emission_enabled = true
	_body_mat.emission = Color(1, 1, 1) if kind["name"] != "Magma Crawler" else Color(1.0, 0.35, 0.05)
	_body_mat.emission_energy_multiplier = _base_glow()

	# Model the animal in body-length units. Its root remains free to pulse on a bite.
	var animal := Node3D.new()
	animal.scale = Vector3.ONE * size
	root.add_child(animal)
	var carapace := StandardMaterial3D.new()
	carapace.albedo_color = Color("#5d6060")
	carapace.roughness = 0.68
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = kind["eye"]
	eye_mat.emission_enabled = true
	eye_mat.emission = kind["eye"]
	eye_mat.emission_energy_multiplier = 1.8
	_shell(animal, _body_mat, Vector3.ZERO, Vector3(0.58, 0.50, 0.85))
	match kind["name"]:
		"Gloomling":
			carapace.albedo_color = Color("#64736d")
			for side: float in [-1.0, 1.0]:
				var wing := Node3D.new()
				wing.position.x = side * 0.28
				animal.add_child(wing)
				_wings.append(wing)
				var lobe := _shell(wing, carapace, Vector3(side * 0.37, 0.10, 0.13), Vector3(0.56, 0.075, 0.47))
				lobe.rotation.y = -side * 0.45
				_spur(wing, carapace, Vector3(side * 0.38, 0.11, 0.18), Vector3(side * 0.79, 0.03, 0.81), 0.19)
				_spur(animal, eye_mat, Vector3(side * 0.23, 0.27, -0.55), Vector3(side * 0.58, 0.66, -0.68), 0.055)
		"Rock Gnasher":
			carapace.albedo_color = Color("#797267")
			_shell(animal, carapace, Vector3(0, 0.20, 0.12), Vector3(0.83, 0.49, 0.76))
			for side: float in [-1.0, 1.0]:
				_shell(animal, carapace, Vector3(side * 0.62, -0.13, -0.38), Vector3(0.25, 0.24, 0.35))
				_spur(animal, carapace, Vector3(side * 0.65, -0.15, -0.57), Vector3(side * 0.27, -0.06, -1.04), 0.21)
			for i in 3:
				var z := -0.35 + i * 0.38
				_spur(animal, carapace, Vector3(0, 0.50, z), Vector3(0, 0.84 - i * 0.075, z + 0.17), 0.20)
		"Magma Crawler":
			carapace.albedo_color = Color("#433c3d")
			for i in 3:
				var z := -0.44 + i * 0.43
				_shell(animal, carapace, Vector3(0, 0.10, z), Vector3(0.58 - i * 0.06, 0.45 - i * 0.04, 0.19))
				for side: float in [-1.0, 1.0]:
					_spur(animal, carapace, Vector3(side * 0.4, -0.07, z), Vector3(side * (0.94 - i * 0.08), -0.43, z + 0.23), 0.13)
	for side in [-1.0, 1.0]:
		_shell(animal, eye_mat, Vector3(side * 0.26, 0.14, -0.72), Vector3(0.12, 0.085, 0.095))

	var glow := OmniLight3D.new()
	glow.light_color = kind["eye"]
	glow.light_energy = 0.32
	glow.omni_range = 3.0
	glow.position = Vector3(0, 0, -size)
	root.add_child(glow)
	return root
