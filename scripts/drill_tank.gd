class_name DrillTank
extends CharacterBody3D
## The Drill Tank. Buy it at the shop, walk up to it and press F to drive.
## W/S drive, A/D turn, mouse aims the drill up and down (and looks around),
## hold left click to bore a tunnel wide enough for the tank. What it digs goes in
## its hopper; drive onto the sell pad to sell it. C toggles "clear passage" mode,
## which throws spoil away so you can keep boring with a full hopper.
## Stats per level are in Upgrades.TANKS.

const GRAVITY := 20.0
const TURN_SPEED := 1.6 # radians per second
const ENTER_DISTANCE := 3.2
const WIDTH := 2.0
const LENGTH := 3.0
const HEIGHT := 1.5
const PITCH_MIN := deg_to_rad(-60.0)
const PITCH_MAX := deg_to_rad(30.0)

var world: VoxelWorld
var player: Player
## Where it parks when bought or recalled (R while driving).
var garage := Vector3.ZERO

## Drill aim, relative to the tank's facing (radians, negative = down).
var drill_pitch := 0.0
var drill_progress := 0.0
var drilling := false
## Tests set this to drill without a captured mouse.
var auto_drill := false
## How fast the tank can creep forward while the drill is cutting (m/s).
const DRILL_SPEED := 2.2

var _camera: Camera3D
var _cam_yaw := 0.0
var _drill: Node3D
var _drill_bit: MeshInstance3D
var _body_mat: StandardMaterial3D
var _lights: Array[SpotLight3D] = []
var _hint: Label3D
var _toast_cooldown := 0.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.6
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, HEIGHT, LENGTH)
	shape.shape = box
	shape.position = Vector3(0, HEIGHT / 2.0 + 0.05, 0)
	add_child(shape)
	_build_model()
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.1
	_camera.top_level = true
	add_child(_camera)
	Game.upgraded.connect(func(kind: String) -> void:
		if kind == "tank":
			_on_upgraded())
	sync_from_game()


## Shows or hides the tank to match Game.tank_level, and moves it to its saved spot.
func sync_from_game() -> void:
	var owned := Game.tank_level > 0
	visible = owned
	process_mode = Node.PROCESS_MODE_INHERIT if owned else Node.PROCESS_MODE_DISABLED
	collision_layer = 1 if owned else 0
	if not owned:
		return
	if Game.tank_position == Vector3.INF:
		global_position = garage
		global_basis = Basis.IDENTITY
	else:
		global_position = Game.tank_position
		up_direction = world.up_at(global_position)
		global_basis = PlanetFrame.align(Basis.IDENTITY, up_direction) * Basis(Vector3.UP, Game.tank_yaw)
	_refresh_look()


func _on_upgraded() -> void:
	if Game.tank_level == 1 or not visible:
		Game.tank_position = Vector3.INF
		sync_from_game()
		Game.show_toast("Your Drill Tank is parked at the base. Walk up and press F")
	else:
		_refresh_look()
		Game.show_toast("%s ready" % Game.tank()["name"])


func is_player_near() -> bool:
	return visible and player != null and not Game.driving \
		and player.global_position.distance_to(global_position + global_basis.y * 0.8) < ENTER_DISTANCE


func enter() -> void:
	if Game.tank_level <= 0 or Game.driving:
		return
	Game.driving = true
	player.set_driving(true)
	_cam_yaw = 0.0
	drill_pitch = 0.0
	_camera.current = true
	Sfx.play_loop("engine", -12.0)
	Game.show_toast("Driving. Hold left click to drill, C clears passage, F to get out")


func exit() -> void:
	if not Game.driving:
		return
	Game.driving = false
	drilling = false
	Sfx.stop_loop("engine")
	Sfx.stop_loop("drill")
	# Step out behind the tank: in a tunnel that's the open side.
	var back := global_basis.z
	player.set_driving(false)
	player.global_position = global_position + back * (LENGTH * 0.5 + 0.9) + global_basis.y * 0.6
	player.velocity = Vector3.ZERO
	player.global_basis = global_basis
	player.camera.current = true
	_save_spot()


func recall() -> void:
	global_position = garage
	global_basis = Basis.IDENTITY
	up_direction = world.up_at(global_position)
	velocity = Vector3.ZERO
	Sfx.play("teleport", -6.0)
	Game.show_toast("Tank back at the base")
	_save_spot()


func _save_spot() -> void:
	Game.tank_position = global_position
	Game.tank_yaw = PlanetFrame.heading(global_basis, world.up_at(global_position))


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open or not visible:
		return
	if event.is_action_pressed("vehicle"):
		if Game.driving:
			exit()
			get_viewport().set_input_as_handled()
		elif is_player_near() and not Game.building:
			enter()
			get_viewport().set_input_as_handled()
		return
	if not Game.driving:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = 0.0025 * Game.settings["mouse_sensitivity"]
		_cam_yaw = clampf(_cam_yaw - event.relative.x * sens, -1.2, 1.2)
		drill_pitch = clampf(drill_pitch - event.relative.y * sens, PITCH_MIN, PITCH_MAX)
	elif event.is_action_pressed("clear_mode"):
		Game.tank_discard = not Game.tank_discard
		Game.show_toast("Clear passage ON: spoil is thrown away, nothing is collected" if Game.tank_discard else "Clear passage OFF: spoil goes in the hopper")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("recall"):
		recall()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_toast_cooldown = maxf(_toast_cooldown - delta, 0.0)
	var stats := Game.tank()
	var throttle := 0.0
	var steer := 0.0
	if Game.driving and not Game.ui_open:
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left")
	up_direction = world.up_at(global_position)
	global_basis = PlanetFrame.align(global_basis, up_direction)
	rotate_object_local(Vector3.UP, steer * TURN_SPEED * delta * (1.0 if throttle >= 0.0 else -1.0) * (1.0 if absf(throttle) > 0.0 else 0.7))
	var forward := -global_basis.z
	var top_speed: float = stats["speed"]
	if drilling:
		top_speed = minf(top_speed, DRILL_SPEED + float(stats["power"]) * 0.15)
	var target := forward * throttle * top_speed
	var rise := velocity.dot(up_direction)
	if not is_on_floor():
		rise -= GRAVITY * delta
	velocity = velocity.slide(up_direction).move_toward(target, 20.0 * delta) + up_direction * rise
	move_and_slide()
	if world.legacy_quarry and global_position.y < -10.0:
		recall()

	drilling = Game.driving and not Game.ui_open and (auto_drill or (Input.is_action_pressed("mine") \
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED))
	if drilling:
		drill(delta)
	elif drill_progress > 0.0:
		drill_progress = maxf(drill_progress - delta, 0.0)
	if drilling != Sfx.is_looping("drill") and Game.driving:
		if drilling:
			Sfx.play_loop("drill", -6.0)
		else:
			Sfx.stop_loop("drill")

	if Game.driving:
		player.global_position = global_position + up_direction
		player.global_basis = global_basis
		_save_spot()
		var depth := floori(world.depth_at(global_position))
		if depth > Game.stats["max_depth"]:
			Game.stats["max_depth"] = depth


func _process(delta: float) -> void:
	_drill.rotation.x = drill_pitch
	_drill_bit.rotate_object_local(Vector3.UP, delta * (30.0 if drilling else 3.0))
	_hint.visible = is_player_near()
	if Game.driving:
		# Chase camera behind and above, looking along the drill.
		var look_dir := global_basis * Vector3.FORWARD.rotated(Vector3.RIGHT, drill_pitch * 0.6 - 0.12).rotated(Vector3.UP, _cam_yaw)
		var pivot := global_position + global_basis.y * 2.1
		var want := pivot - look_dir * 6.0 + global_basis.y * 0.6
		# Pull the camera in if rock is in the way.
		var q := PhysicsRayQueryParameters3D.create(pivot, want)
		q.exclude = [get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			want = pivot.lerp(hit["position"], 0.85)
		_camera.global_position = _camera.global_position.lerp(want, minf(delta * 10.0, 1.0))
		_camera.look_at(pivot + look_dir * 8.0, global_basis.y)


## Where the next bore is centered. Placed so the tunnel floor stays level with the
## tank's tracks when the drill points straight ahead.
func drill_center() -> Vector3:
	var r: float = Game.tank()["bore"]
	var rise := r - sqrt(maxf(r * r - (WIDTH * 0.5) * (WIDTH * 0.5), 0.0))
	var dir := (-global_basis.z).rotated(global_basis.x, drill_pitch)
	return global_position + global_basis.y * (r - rise + 0.05) + dir * (LENGTH * 0.5 + r * 0.55)


## One tick of drilling. Public so tests can drive it.
func drill(delta: float) -> void:
	var stats := Game.tank()
	var center := drill_center()
	var id := world.material_at(center + (-global_basis.z).rotated(global_basis.x, drill_pitch) * stats["bore"] * 0.5)
	var hardness := Blocks.hardness(id) if id != Blocks.AIR else 0.3
	if hardness < 0.0:
		_toast_once("%s is too hard even for the tank" % Blocks.block_name(id))
		return
	if not Game.tank_discard and Game.tank_cargo_amount() >= stats["hopper"] - 0.01:
		_toast_once("Hopper full! Drive onto the sell pad (R to go home), or press C to clear passage")
		return
	drill_progress += delta * Upgrades.MINING_RATE * stats["power"] / maxf(hardness, 0.1) * 0.5
	if drill_progress < 1.0:
		return
	drill_progress = 0.0
	var removed := world.dig(center, stats["bore"])
	if not Game.tank_discard:
		Game.add_tank_cargo(removed)
	Sfx.play("dig", -4.0, 0.8)


func _toast_once(text: String) -> void:
	if _toast_cooldown <= 0.0:
		Game.show_toast(text)
		_toast_cooldown = 2.5


# --- Model ---------------------------------------------------------------------------

func _build_model() -> void:
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.85, 0.62, 0.16)
	_body_mat.roughness = 0.6
	_body_mat.metallic = 0.3
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.12, 0.13)
	dark.roughness = 0.9
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.25, 0.4, 0.5)
	glass.metallic = 0.6
	glass.roughness = 0.15
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.7, 0.72, 0.76)
	steel.metallic = 0.85
	steel.roughness = 0.35

	# Tracks.
	for side in [-1.0, 1.0]:
		_box(Vector3(0.45, 0.7, LENGTH), Vector3(side * (WIDTH * 0.5 - 0.22), 0.4, 0), dark)
		for i in 5:
			_box(Vector3(0.5, 0.08, 0.12), Vector3(side * (WIDTH * 0.5 - 0.22), 0.77, -1.2 + i * 0.6), steel)
	# Hull and cab.
	_box(Vector3(WIDTH - 0.9, 0.55, LENGTH - 0.2), Vector3(0, 0.75, 0.05), _body_mat)
	_box(Vector3(WIDTH - 0.3, 0.12, LENGTH - 0.3), Vector3(0, 1.05, 0.1), _body_mat)
	_box(Vector3(1.1, 0.55, 1.0), Vector3(0, 1.38, 0.55), _body_mat)
	_box(Vector3(1.0, 0.36, 0.05), Vector3(0, 1.42, 0.03), glass)
	# Hopper at the back.
	_box(Vector3(1.5, 0.35, 0.7), Vector3(0, 1.28, 1.2), dark)
	# Exhaust stack.
	_box(Vector3(0.12, 0.6, 0.12), Vector3(0.45, 1.6, 1.0), dark)

	# Drill arm, which pitches with the aim.
	_drill = Node3D.new()
	_drill.position = Vector3(0, 0.85, -LENGTH * 0.5 + 0.1)
	add_child(_drill)
	var housing := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.42
	hm.bottom_radius = 0.48
	hm.height = 0.4
	hm.material = _body_mat
	housing.mesh = hm
	housing.rotation.x = -PI / 2
	housing.position = Vector3(0, 0, -0.1)
	_drill.add_child(housing)
	_drill_bit = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.45
	cone.height = 1.2
	cone.radial_segments = 6
	cone.material = steel
	_drill_bit.mesh = cone
	var bit_holder := Node3D.new()
	bit_holder.rotation.x = -PI / 2
	bit_holder.position = Vector3(0, 0, -0.85)
	_drill.add_child(bit_holder)
	bit_holder.add_child(_drill_bit)

	# Headlights.
	for side in [-0.6, 0.6]:
		var l := SpotLight3D.new()
		l.position = Vector3(side, 1.1, -LENGTH * 0.5)
		l.spot_range = 22.0
		l.spot_angle = 35.0
		l.light_energy = 2.0
		l.light_color = Color(1.0, 0.92, 0.75)
		add_child(l)
		_lights.append(l)
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(1, 0.95, 0.8)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(1, 0.9, 0.7)
		lamp_mat.emission_energy_multiplier = 2.0
		_box(Vector3(0.2, 0.14, 0.05), Vector3(side, 1.1, -LENGTH * 0.5 + 0.12), lamp_mat)

	_hint = Label3D.new()
	_hint.text = "press F to drive"
	_hint.font_size = 40
	_hint.pixel_size = 0.005
	_hint.outline_size = 10
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.position = Vector3(0, 2.3, 0)
	_hint.visible = false
	add_child(_hint)


## Each Mk gets a different paint job.
func _refresh_look() -> void:
	match Game.tank_level:
		2: _body_mat.albedo_color = Color(0.25, 0.55, 0.75)
		3: _body_mat.albedo_color = Color(0.75, 0.2, 0.18)
		_: _body_mat.albedo_color = Color(0.85, 0.62, 0.16)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	mi.mesh = m
	mi.position = pos
	add_child(mi)
