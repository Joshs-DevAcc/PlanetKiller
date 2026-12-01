class_name Player
extends CharacterBody3D
## First-person miner. Hold left click to swing the tool at the terrain.
## Each hit adds progress; when it fills, a round chunk is dug out of the world.

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const JUMP_VELOCITY := 6.8
const GRAVITY := 20.0
const MOUSE_SENSITIVITY := 0.0025
const EYE_HEIGHT := 0.65 # above the body's center

## When in a swing the tool connects (0-1 through one swing).
const IMPACT_PHASE := 0.62
## Landing faster than this (m/s) hurts.
const FALL_DAMAGE_SPEED := 14.0
## Seconds without damage before health starts coming back (rates come from the Med Bay).
const REGEN_DELAY := 6.0

var world: VoxelWorld
var spawn_position := Vector3.ZERO

## What the crosshair is on. Read by the HUD.
## {"hit": bool, "pos": Vector3, "normal": Vector3, "id": int}
var target := {"hit": false}
var mine_progress := 0.0

var camera: Camera3D
var _pitch := 0.0
var _dig_preview: MeshInstance3D
var _preview_material: ShaderMaterial
var _chip_emitters: Array[CPUParticles3D] = []
var _dust_emitters: Array[CPUParticles3D] = []
var _next_chip := 0
var _next_dust := 0
var _tool: Node3D
var _drill_bit: Node3D
var _swing_phase := 0.0
var _swinging := false
var _bob_time := 0.0
var _shake := 0.0
var _progress_anchor := Vector3.INF
var _progress_id := -1
var _toast_cooldown := 0.0
var lamp: SpotLight3D
var _gun: Node3D
var _gun_cooldown := 0.0
var _recoil := 0.0
var _gun_raise := 0.0
var _gun_ready_time := 0.0
var _haft_grain: NoiseTexture2D
var _muzzle_light: OmniLight3D
var _since_hurt := 99.0
var _fall_speed := 0.0
## True while the jetpack is firing (read by the HUD and sounds).
var jetting := false
var _jet_armed := false
var _jet_flame: CPUParticles3D
var _step_time := 0.0
## True while sitting in the drill tank (the tank moves us and has the camera).
var driving := false
var _spike_cooldown := 0.0
var last_spike: ListeningSpike
var _split_cooldown := 0.0
var _cave_check := 0.0


## Climb into or out of the drill tank: hides the miner and turns off its collision.
func set_driving(on: bool) -> void:
	driving = on
	visible = not on
	collision_layer = 0 if on else 1
	collision_mask = 0 if on else 1
	velocity = Vector3.ZERO
	mine_progress = 0.0
	if _dig_preview:
		_dig_preview.visible = false
	if not on:
		camera.current = true


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	shape.shape = capsule
	add_child(shape)

	camera = Camera3D.new()
	camera.position = Vector3(0, EYE_HEIGHT, 0)
	camera.fov = Game.settings["fov"]
	camera.near = 0.05
	camera.current = true
	add_child(camera)

	# Headlamp so tunnels are not pitch black.
	lamp = SpotLight3D.new()
	lamp.spot_range = 18.0
	lamp.spot_angle = 40.0
	lamp.spot_attenuation = 0.6
	lamp.light_energy = 0.45
	lamp.light_cull_mask = 1 # don't light the tool (layer 2)
	lamp.shadow_enabled = true
	camera.add_child(lamp)
	# A little reflected light keeps the metal facets readable underground.
	var tool_fill := OmniLight3D.new()
	tool_fill.position = Vector3(-0.25, 0.4, -0.1)
	tool_fill.light_color = Color("#eee3d1")
	tool_fill.light_energy = 0.28
	tool_fill.omni_range = 2.0
	tool_fill.light_cull_mask = 2
	camera.add_child(tool_fill)

	_dig_preview = _make_dig_preview()
	_dig_preview.top_level = true
	add_child(_dig_preview)

	_build_tool()
	_build_gun()
	_build_jet_flame()
	_build_impact_effects()
	Game.upgraded.connect(func(kind: String) -> void:
		if kind == "tool":
			_build_tool()
		if kind == "weapon":
			_build_gun())
	Game.player_hurt.connect(func(_amount: float) -> void:
		_since_hurt = 0.0
		_shake = maxf(_shake, 0.15))
	Game.player_died.connect(_on_died)
	Game.health = Game.max_health()

	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(55)
	respawn()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func respawn() -> void:
	global_position = spawn_position
	up_direction = world.up_at(global_position)
	global_basis = PlanetFrame.align(global_basis, up_direction)
	velocity = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_open or driving:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = MOUSE_SENSITIVITY * Game.settings["mouse_sensitivity"]
		rotate_object_local(Vector3.UP, -event.relative.x * sens)
		_pitch = clampf(_pitch - event.relative.y * sens, -1.5, 1.5)
		camera.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("spike") and not Game.building:
		use_spike()
	elif event.is_action_pressed("split") and not Game.building:
		use_splitter()
	elif event.is_action_pressed("recall"):
		respawn()
		Sfx.play("teleport", -6.0)
		Game.show_toast("Back at base")


## True while touching a ladder.
var on_ladder := false
var _ladder_query: PhysicsShapeQueryParameters3D


func _check_ladder() -> bool:
	if _ladder_query == null:
		_ladder_query = PhysicsShapeQueryParameters3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.7
		_ladder_query.shape = cap
		_ladder_query.collide_with_areas = true
		_ladder_query.collide_with_bodies = false
		_ladder_query.collision_mask = BaseBuilder.LADDER_LAYER
	_ladder_query.transform = global_transform.translated(up_direction * 0.9)
	return not get_world_3d().direct_space_state.intersect_shape(_ladder_query, 1).is_empty()


func _physics_process(delta: float) -> void:
	if driving:
		return
	up_direction = world.up_at(global_position)
	global_basis = PlanetFrame.align(global_basis, up_direction)
	on_ladder = _check_ladder()
	var rise := velocity.dot(up_direction)
	if on_ladder:
		# Climb with W (or Space), go down with S, hang on otherwise.
		var climb := 0.0
		if not Game.ui_open:
			if Input.is_action_pressed("move_forward") or Input.is_action_pressed("jump"):
				climb = 1.0
			elif Input.is_action_pressed("move_back"):
				climb = -1.0
		rise = climb * 3.5
	elif not is_on_floor():
		rise -= GRAVITY * delta
	rise = _update_jetpack(delta, rise)
	var input := Vector2.ZERO
	var speed := WALK_SPEED
	if not Game.ui_open:
		if Input.is_action_just_pressed("jump") and is_on_floor() and not on_ladder:
			rise = JUMP_VELOCITY
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if Input.is_action_pressed("sprint"):
			speed = SPRINT_SPEED
		if on_ladder:
			speed *= 0.25 # hold on: W climbs instead of walking off the ladder
	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var tangent := dir * speed
	if dir == Vector3.ZERO:
		tangent = velocity.slide(up_direction).move_toward(Vector3.ZERO, speed * 10.0 * delta)
	velocity = tangent + up_direction * rise
	var was_on_floor := is_on_floor()
	var falling := -rise
	move_and_slide()
	# Fall damage for hard landings.
	if not was_on_floor and is_on_floor() and falling > FALL_DAMAGE_SPEED:
		Game.damage_player((falling - FALL_DAMAGE_SPEED) * 6.0)
		Game.show_toast("Ouch! Hard landing")

	if world.legacy_quarry and global_position.y < -10.0:
		respawn()
	var depth := floori(world.depth_at(global_position - up_direction * 0.85))
	if depth > Game.stats["max_depth"]:
		Game.stats["max_depth"] = depth
	_cave_check -= delta
	if _cave_check <= 0.0 and Game.contract.get("kind", "") == "cave":
		_cave_check = 0.5
		if in_natural_cave():
			Game.contract_event("cave", 0, depth)
	# Footsteps.
	if is_on_floor() and velocity.slide(up_direction).length() > 1.0:
		_step_time -= delta * (1.5 if Input.is_action_pressed("sprint") else 1.0)
		if _step_time <= 0.0:
			_step_time = 0.38
			Sfx.play("step", -14.0)


## Jetpack: jump, then press and hold Space in the air. Fuel refills when you let go.
func _update_jetpack(delta: float, rise: float) -> float:
	var jp := Game.jetpack()
	var max_fuel: float = jp["fuel"]
	var was_jetting := jetting
	jetting = false
	if is_on_floor() or on_ladder:
		_jet_armed = false
	elif max_fuel > 0.0 and not Game.ui_open:
		# The press that jumped doesn't count: you have to press Space again in the air.
		if Input.is_action_just_pressed("jump"):
			_jet_armed = true
		if _jet_armed and Input.is_action_pressed("jump") and Game.jet_fuel > 0.0:
			jetting = true
	if jetting:
		rise = minf(rise + jp["thrust"] * delta, 7.0)
		Game.jet_fuel = maxf(Game.jet_fuel - delta, 0.0)
		if Game.jet_fuel <= 0.0:
			Game.show_toast("Jetpack empty. It recharges when you let go")
	else:
		Game.jet_fuel = minf(Game.jet_fuel + Game.jet_recharge() * delta, max_fuel)
	_jet_flame.emitting = jetting
	if jetting and not was_jetting:
		Sfx.play_loop("jet")
	elif was_jetting and not jetting:
		Sfx.stop_loop("jet")
	return rise


func _build_jet_flame() -> void:
	_jet_flame = CPUParticles3D.new()
	_jet_flame.emitting = false
	_jet_flame.amount = 40
	_jet_flame.lifetime = 0.35
	_jet_flame.local_coords = false
	_jet_flame.position = Vector3(0, -0.2, 0.35)
	_jet_flame.direction = Vector3.DOWN
	_jet_flame.spread = 12.0
	_jet_flame.initial_velocity_min = 5.0
	_jet_flame.initial_velocity_max = 8.0
	_jet_flame.gravity = Vector3.ZERO
	_jet_flame.scale_amount_min = 0.6
	_jet_flame.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	_jet_flame.scale_amount_curve = curve
	var mesh := SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.6, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.15)
	mat.emission_energy_multiplier = 4.0
	mesh.material = mat
	_jet_flame.mesh = mesh
	add_child(_jet_flame)


func _process(delta: float) -> void:
	if driving:
		_dig_preview.visible = false
		target = {"hit": false}
		return
	_toast_cooldown = maxf(_toast_cooldown - delta, 0.0)
	_spike_cooldown = maxf(_spike_cooldown - delta, 0.0)
	_split_cooldown = maxf(_split_cooldown - delta, 0.0)
	_update_target()
	var active := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not Game.ui_open and not Game.building
	# Put the tools away while building.
	if _tool:
		_tool.visible = not Game.building
	if _gun:
		_gun.visible = not Game.building
	var wants_to_mine := Input.is_action_pressed("mine") and active
	_preview_material.set_shader_parameter("mining", 1.0 if wants_to_mine else 0.0)
	_animate(delta, wants_to_mine)

	_gun_cooldown = maxf(_gun_cooldown - delta, 0.0)
	if Input.is_action_pressed("attack") and active and _gun_cooldown <= 0.0:
		shoot()
	_recoil = maxf(_recoil - delta * 6.0, 0.0)
	_gun_ready_time = maxf(_gun_ready_time - delta, 0.0)
	_gun_raise = move_toward(_gun_raise, 1.0 if _gun_ready_time > 0.0 else 0.0, delta * 4.0)
	_pose_gun()
	_muzzle_light.light_energy = _recoil * 3.0

	# Healing: slowly after a while, quickly at the base.
	_since_hurt += delta
	if _at_base():
		Game.heal_player(Game.base_heal_rate() * delta)
	elif _since_hurt > REGEN_DELAY:
		Game.heal_player(Game.regen_rate() * delta)


## Hammers a listening spike into the rock you're aiming at. Returns it, or null.
func use_spike() -> ListeningSpike:
	if Game.spike_level <= 0:
		_toast_once("You need a Listening Spike from the shop")
		return null
	if _spike_cooldown > 0.0:
		_toast_once("The spike is still ringing (%.0fs)" % ceilf(_spike_cooldown))
		return null
	if not target["hit"]:
		_toast_once("Aim at rock to drive the spike in")
		return null
	_spike_cooldown = Upgrades.SPIKES[Game.spike_level]["cooldown"]
	if is_instance_valid(last_spike):
		last_spike.queue_free()
	last_spike = ListeningSpike.use(world, target["pos"], target["normal"])
	return last_spike


## Fires the weapon once. Returns the monster hit, if any. Public so tests can drive it.
## True when you're standing in open space underground that you didn't dig yourself.
func in_natural_cave() -> bool:
	var p := global_position
	var depth := world.surface_height(p.x, p.z) - p.y if world.legacy_quarry else world.depth_at(p)
	return depth > 4.0 and world.is_air(p) and not world.is_dug(p)


## Strikes the seam splitter into the ore you're aiming at: peels out a run of the
## connected vein into your backpack. Returns how much ore it took (0 if nothing).
func use_splitter() -> float:
	if Game.splitter_level <= 0:
		_toast_once("You need a Seam Splitter from the shop")
		return 0.0
	if _split_cooldown > 0.0:
		_toast_once("The splitter is resetting (%.0fs)" % ceilf(_split_cooldown))
		return 0.0
	if not target["hit"]:
		_toast_once("Aim at an ore seam to split it")
		return 0.0
	var room := Game.backpack_capacity() - Game.backpack_amount()
	if room < 0.1:
		_toast_once("Your backpack is full")
		Sfx.play("deny")
		return 0.0
	var stats: Dictionary = Upgrades.SPLITTERS[Game.splitter_level]
	var result := world.split_seam(target["pos"] - target["normal"] * 0.2, stats["cells"], room)
	var cells: Array[Vector3] = result["cells"]
	if cells.is_empty():
		_toast_once("No ore seam there. Aim right at the ore")
		Sfx.play("deny")
		return 0.0
	_split_cooldown = stats["cooldown"]
	var id: int = result["id"]
	var removed: Dictionary = result["removed"]
	Game.add_materials(removed)
	# Debris bursts along the run, from your strike back into the rock.
	var step := maxi(cells.size() / 6, 1)
	for i in range(0, cells.size(), step):
		_spawn_debris(cells[i], target["normal"], Blocks.color(id), i == 0)
	Sfx.play("split")
	Game.contract_event("split", id, float(removed[id]))
	Game.show_toast("Split %.1f blocks of %s from the seam" % [removed[id], Blocks.block_name(id)])
	return float(removed[id])


func shoot() -> Monster:
	var w := Game.weapon()
	_gun_cooldown = 1.0 / w["shots_per_second"]
	Sfx.play("shoot", -8.0)
	_recoil = 1.0
	_gun_ready_time = 0.72
	_gun_raise = maxf(_gun_raise, 0.65)
	_pose_gun()
	var from := camera.global_position
	var dir := -camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * w["range"])
	query.collide_with_areas = true
	query.collision_mask = 1 | Monster.HITBOX_LAYER
	query.exclude = [get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	var end: Vector3 = from + dir * w["range"]
	var hit_monster: Monster = null
	if not result.is_empty():
		end = result["position"]
		if result["collider"] is Monster:
			hit_monster = result["collider"]
			hit_monster.take_damage(w["damage"], global_position)
		else:
			_spawn_debris(end, result["normal"], Color("#b8aa92"), false)
	_spawn_tracer(_muzzle_light.global_position, end, w["color"])
	return hit_monster


## Close enough to the base to use storage and sell from the inventory.
func near_base() -> bool:
	var flat := Vector2(global_position.x - world.base_position.x, global_position.z - world.base_position.z)
	return flat.length() < WorldConfig.FLAT_RADIUS + 2.0 and absf(global_position.y - world.base_position.y) < 6.0


func _at_base() -> bool:
	var flat := Vector2(global_position.x - world.base_position.x, global_position.z - world.base_position.z)
	return flat.length() < WorldConfig.BASE_RADIUS and absf(global_position.y - world.base_position.y) < 3.0


func _on_died() -> void:
	Game.backpack.clear()
	Game.backpack_changed.emit()
	respawn()
	Game.health = Game.max_health()
	Game.health_changed.emit(Game.health, Game.max_health())
	Game.show_toast("You were knocked out! Your backpack was lost.")


func _spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	mesh.surface_add_vertex(from)
	mesh.surface_add_vertex(to)
	mesh.surface_end()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	get_parent().add_child(mi)
	var tween := mi.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.12)
	tween.tween_callback(mi.queue_free)

## One strike of the tool against the current target. Public so tests can drive it.
func hit() -> void:
	if not target["hit"]:
		return
	var id: int = target["id"]
	var hardness := Blocks.hardness(id)
	if hardness < 0.0:
		_toast_once("%s can't be mined" % Blocks.block_name(id))
		_spawn_debris(target["pos"], target["normal"], Color("#868784"), false)
		return
	if Blocks.is_collectable(id) and Game.is_backpack_full():
		_toast_once("Backpack full! Sell at the green pad (press R to go back)")
		return
	var center := dig_center()
	if _progress_id != id or center.distance_to(_progress_anchor) > Game.dig_radius() * 0.6:
		mine_progress = 0.0
		_progress_id = id
		_progress_anchor = center
	var tool := Game.tool()
	mine_progress += Upgrades.MINING_RATE * tool["power"] / (maxf(hardness, 0.05) * tool["hits_per_second"])
	_shake = maxf(_shake, 0.05 if tool["kind"] == "pickaxe" else 0.025)
	_spawn_debris(target["pos"], target["normal"], Blocks.color(id), mine_progress >= 1.0)
	if tool["kind"] == "pickaxe":
		Sfx.play("hit", -6.0)
	if mine_progress >= 1.0:
		Sfx.play("dig", -2.0)
		mine_progress = 0.0
		_progress_id = -1
		var removed := world.dig(center, Game.dig_radius())
		Game.add_materials(removed)
		if removed.get(Blocks.LOG, 0.0) > 0.0:
			_fell_tree(center)
		_shake = 0.12


## Chopping into a trunk brings the whole tree down: all its logs go in the backpack.
func _fell_tree(near: Vector3) -> void:
	var removed := world.fell_tree_near(near)
	if removed.is_empty():
		return
	var tree: Dictionary = removed["tree"]
	removed.erase("tree")
	var before: float = Game.backpack.get(Blocks.LOG, 0.0)
	Game.add_materials(removed)
	var got: float = Game.backpack.get(Blocks.LOG, 0.0) - before
	Game.show_toast("Timber! +%.1f logs" % got if got > 0.0 else "Timber! (backpack full, logs lost)")
	Sfx.play("dig", 0.0, 0.7)
	_spawn_falling_tree(tree)


## A quick falling-tree effect: a stand-in trunk and canopy tip over and sink away.
func _spawn_falling_tree(tree: Dictionary) -> void:
	var pivot := Node3D.new()
	pivot.top_level = true
	get_parent().add_child(pivot)
	var ground: Vector3 = tree.get("foot", Vector3(tree["base"].x, tree["ground"], tree["base"].z))
	var up: Vector3 = tree.get("up", Vector3.UP)
	pivot.global_position = ground
	var away := (ground - global_position).slide(up)
	away = away.normalized() if away.length() > 0.01 else -PlanetFrame.align(Basis.IDENTITY, up).z
	pivot.look_at(ground + away, up)
	var height: float = ground.distance_to(tree["top"])
	var trunk := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.42
	cyl.height = height
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Blocks.color(Blocks.LOG)
	cyl.material = bark
	trunk.mesh = cyl
	trunk.position = Vector3(0, height / 2, 0)
	pivot.add_child(trunk)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Blocks.color(Blocks.LEAVES)
	for blob in tree["blobs"]:
		var s := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = blob[1]
		sphere.height = blob[1] * 0.9
		sphere.radial_segments = 13
		sphere.rings = 5
		sphere.material = leaf_mat
		s.mesh = sphere
		s.position = pivot.to_local(blob[0])
		s.rotation.z = 0.12 * sin(s.position.x * 2.5)
		pivot.add_child(s)
	var tween := pivot.create_tween()
	tween.tween_property(pivot, "quaternion", pivot.quaternion * Quaternion(Vector3.RIGHT, -PI / 2), 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(func() -> void:
		_shake = maxf(_shake, 0.2)
		Sfx.play("dig", 2.0, 0.5))
	tween.tween_property(pivot, "scale", Vector3.ONE * 0.01, 0.8).set_delay(0.6)
	tween.tween_callback(pivot.queue_free)


## Where the next dig is centered: a little past the surface, so it scoops out a chunk.
func dig_center() -> Vector3:
	var into := -camera.global_basis.z
	return target["pos"] + into * Game.dig_radius() * 0.35


func _update_target() -> void:
	var from := camera.global_position
	var dir := -camera.global_basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * Game.reach)
	query.exclude = [get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		target = {"hit": false}
		mine_progress = 0.0
		_progress_id = -1
	else:
		var pos: Vector3 = result["position"]
		var normal: Vector3 = result["normal"]
		var id := world.material_at(pos - normal * 0.3)
		# Ignore things that aren't terrain, like the shop counter.
		target = {"hit": true, "pos": pos, "normal": normal, "id": id} if id != Blocks.AIR else {"hit": false}
	_dig_preview.visible = target["hit"] and not Game.building and not Game.ui_open
	if target["hit"]:
		_dig_preview.global_position = dig_center()
		_dig_preview.scale = Vector3.ONE * Game.dig_radius()
		var normal: Vector3 = target["normal"]
		var contact: Vector3 = target["pos"] - _dig_preview.global_position
		_preview_material.set_shader_parameter("surface_normal", normal)
		_preview_material.set_shader_parameter("surface_offset", contact.dot(normal) / Game.dig_radius())


func _toast_once(text: String) -> void:
	if _toast_cooldown <= 0.0:
		Game.show_toast(text)
		_toast_cooldown = 2.0


# --- Animation --------------------------------------------------------------------

func _animate(delta: float, wants_to_mine: bool) -> void:
	var tool := Game.tool()
	var rate: float = tool["hits_per_second"]
	var is_drill: bool = tool["kind"] == "drill"

	# Swing cycle. Finish the current swing even after the button is released.
	if wants_to_mine or _swinging:
		var before := _swing_phase
		_swing_phase += delta * rate
		if wants_to_mine and before < IMPACT_PHASE and _swing_phase >= IMPACT_PHASE:
			hit()
		if not is_drill and before < 0.3 and _swing_phase >= 0.3:
			Sfx.play("swing", -12.0)
		if _swing_phase >= 1.0:
			_swing_phase -= 1.0
			_swinging = wants_to_mine
			if not wants_to_mine:
				_swing_phase = 0.0
		else:
			_swinging = true
	if not wants_to_mine:
		mine_progress = maxf(mine_progress - delta * 0.5, 0.0)
	var drilling: bool = is_drill and wants_to_mine and target["hit"]
	if drilling != Sfx.is_looping("drill"):
		if drilling:
			Sfx.play_loop("drill", -10.0)
		else:
			Sfx.stop_loop("drill")

	# Walking bob.
	var flat_speed := velocity.slide(up_direction).length()
	if is_on_floor() and flat_speed > 0.5:
		_bob_time += delta * flat_speed * 1.7
	var bob := clampf(flat_speed / SPRINT_SPEED, 0.0, 1.0)
	camera.position.y = EYE_HEIGHT + sin(_bob_time * 2.0) * 0.04 * bob

	# Shake on hits.
	_shake = maxf(_shake - delta * 0.6, 0.0)
	camera.h_offset = randf_range(-1, 1) * _shake * 0.3
	camera.v_offset = randf_range(-1, 1) * _shake * 0.3

	var rest := Vector3(0.435, -0.39, -0.66)
	var sway := Vector3(cos(_bob_time) * 0.012, sin(_bob_time * 2.0) * 0.015, 0) * bob
	if is_drill:
		var active := wants_to_mine
		_drill_bit.rotate_object_local(Vector3.UP, delta * (40.0 if active else 6.0))
		var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (0.008 if active else 0.0)
		var push := Vector3(0, 0, -0.08) if active else Vector3.ZERO
		_tool.position = _tool.position.lerp(rest + sway + push + jitter, minf(delta * 18.0, 1.0))
		_tool.rotation = Vector3(deg_to_rad(-80), 0, 0)
	else:
		var angle := _swing_angle(_swing_phase) if _swinging else 0.0
		_tool.position = rest + sway + Vector3(0, 0, -0.12 * maxf(-angle, 0.0))
		_tool.rotation = Vector3(angle, deg_to_rad(-15), deg_to_rad(10))


## Pickaxe tilt through a swing: wind up, strike fast, then recover.
func _swing_angle(p: float) -> float:
	const RAISED := 0.95
	const STRUCK := -0.75
	if p < 0.5:
		return lerpf(0.0, RAISED, ease(p / 0.5, 0.5))
	if p < IMPACT_PHASE:
		return lerpf(RAISED, STRUCK, ease((p - 0.5) / (IMPACT_PHASE - 0.5), 2.2))
	return lerpf(STRUCK, 0.0, ease((p - IMPACT_PHASE) / (1.0 - IMPACT_PHASE), 0.6))


func _build_impact_effects() -> void:
	# Emitters and meshes are reused even while drilling and shooting together.
	var shale := PrismMesh.new()
	shale.size = Vector3(0.12, 0.036, 0.078)
	shale.left_to_right = 0.26
	var shard_material := _mat(Color.WHITE, 0.06, 0.82)
	shard_material.vertex_color_use_as_albedo = true
	shale.material = shard_material
	for i in 9:
		var chips := _impact_emitter(shale, 0.48)
		chips.gravity = Vector3.DOWN * 12.0
		chips.spread = 52.0
		chips.angle_max = 360.0
		chips.angular_velocity_min = -300.0
		chips.angular_velocity_max = 300.0
		chips.particle_flag_rotate_y = true
		_chip_emitters.append(chips)

	var falloff := Gradient.new()
	falloff.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.0)])
	var texture := GradientTexture2D.new()
	texture.width = 32
	texture.height = 32
	texture.gradient = falloff
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var haze := _mat(Color.WHITE)
	haze.albedo_texture = texture
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.vertex_color_use_as_albedo = true
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	haze.billboard_keep_scale = true
	var puff := QuadMesh.new()
	puff.size = Vector2(0.6, 0.6)
	puff.material = haze
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.0)])
	for i in 3:
		var dust := _impact_emitter(puff, 0.34)
		dust.amount = 5
		dust.spread = 55.0
		dust.gravity = Vector3.UP * 0.35
		dust.initial_velocity_min = 0.45
		dust.initial_velocity_max = 1.6
		dust.color_ramp = fade
		_dust_emitters.append(dust)


func _impact_emitter(mesh: Mesh, lifetime: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.local_coords = false
	particles.top_level = true
	particles.mesh = mesh
	particles.lifetime = lifetime
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.3
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles


func _spawn_debris(at: Vector3, normal: Vector3, tint: Color, breakthrough: bool) -> void:
	var chips := _chip_emitters[_next_chip]
	_next_chip = (_next_chip + 1) % _chip_emitters.size()
	chips.global_position = at + normal * 0.06
	chips.gravity = -world.up_at(at) * 12.0
	chips.direction = normal
	chips.color = tint
	chips.amount = 13 if breakthrough else 4
	chips.initial_velocity_min = 1.4 if breakthrough else 0.9
	chips.initial_velocity_max = 4.0 if breakthrough else 2.5
	chips.restart()
	if breakthrough:
		var dust := _dust_emitters[_next_dust]
		_next_dust = (_next_dust + 1) % _dust_emitters.size()
		dust.global_position = chips.global_position
		dust.gravity = world.up_at(at) * 0.35
		dust.direction = normal
		dust.color = Color(tint.lightened(0.22), 0.35)
		dust.restart()


# --- Models -----------------------------------------------------------------------

func _build_tool() -> void:
	if _tool:
		_tool.queue_free()
	var info := Game.tool()
	_tool = _make_drill(info["color"]) if info["kind"] == "drill" else _make_pickaxe(info["color"])
	camera.add_child(_tool)
	for child in _tool.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2


func _mat(color: Color, metallic := 0.0, roughness := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	mi.mesh = m
	mi.position = pos
	parent.add_child(mi)
	return mi


## A tapered sleeve between two points, for ferrules, grips and turned housings.
func _sleeve(parent: Node3D, start: Vector3, end: Vector3, r0: float, r1: float, mat: Material, sides := 14) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = start.distance_to(end)
	mesh.radial_segments = sides
	mesh.rings = 0
	mesh.material = mat
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = (start + end) * 0.5
	instance.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	parent.add_child(instance)
	return instance


func _pose_gun() -> void:
	var low := Vector3(-0.52, -0.50, -0.57)
	var raised := Vector3(-0.31, -0.32, -0.55)
	_gun.position = low.lerp(raised, _gun_raise) + Vector3.BACK * _recoil * 0.046
	_gun.rotation = Vector3(-0.20, -0.12, -0.16).lerp(Vector3(0.04, -0.05, 0), _gun_raise)
	_gun.rotation.x += _recoil * 0.12


func _build_gun() -> void:
	if _gun:
		_gun.queue_free()
	var w := Game.weapon()
	_gun = Node3D.new()
	var casing := _mat(Color("#596764"), 0.35, 0.53)
	var dark := _mat(Color("#323d3e"), 0.42, 0.55)
	var steel := _mat(Color("#92948b"), 0.64, 0.41)
	var grip := _mat(Color("#42382e"), 0.0, 0.86)
	var indicator := _mat(w["color"])
	indicator.emission_enabled = true
	indicator.emission = w["color"]
	indicator.emission_energy_multiplier = 0.5
	_sleeve(_gun, Vector3(0, 0, 0.12), Vector3(0, 0.01, -0.13), 0.07, 0.062, casing, 10)
	_sleeve(_gun, Vector3(0, 0, 0.135), Vector3(0, 0, 0.115), 0.052, 0.071, dark, 10)
	_sleeve(_gun, Vector3(0, 0, 0.14), Vector3(0, 0, 0.132), 0.025, 0.030, steel, 8)
	_sleeve(_gun, Vector3(0, 0.01, -0.13), Vector3(0, 0.02, -0.34), 0.054, 0.035, dark)
	_sleeve(_gun, Vector3(0, 0.02, -0.33), Vector3(0, 0.02, -0.38), 0.043, 0.039, steel)
	_sleeve(_gun, Vector3(0, 0.02, -0.379), Vector3(0, 0.02, -0.384), 0.026, 0.026, dark)
	_sleeve(_gun, Vector3(0, -0.16, 0.11), Vector3(0, -0.03, 0.055), 0.044, 0.041, grip, 10)
	_box(_gun, Vector3(0.036, 0.012, 0.12), Vector3(0, 0.065, -0.022), dark)
	_box(_gun, Vector3(0.012, 0.006, 0.067), Vector3(0, 0.072, -0.022), indicator)
	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = w["color"]
	_muzzle_light.omni_range = 4.0
	_muzzle_light.light_energy = 0.0
	_muzzle_light.position = Vector3(0, 0.02, -0.4)
	_gun.add_child(_muzzle_light)
	_gun.scale = Vector3.ONE * 0.75
	camera.add_child(_gun)
	_pose_gun()
	for child in _gun.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2


func _make_pickaxe(head_color: Color) -> Node3D:
	var root := Node3D.new()
	var wood := _mat(Color.WHITE, 0.0, 0.78)
	if _haft_grain == null:
		var grain := FastNoiseLite.new()
		grain.frequency = 0.14
		grain.fractal_octaves = 2
		var stain := Gradient.new()
		stain.colors = PackedColorArray([Color("#765039"), Color("#bd8e61")])
		_haft_grain = NoiseTexture2D.new()
		_haft_grain.width = 96
		_haft_grain.height = 96
		_haft_grain.noise = grain
		_haft_grain.color_ramp = stain
		_haft_grain.seamless = true
	wood.albedo_texture = _haft_grain
	wood.uv1_scale = Vector3(2.0, 0.22, 1.0)
	var ochre := _mat(Color("#c18a39"), 0.16, 0.58)
	var leather := _mat(Color("#453b32"), 0.0, 0.88)
	var collar := _mat(Color("#535856"), 0.55, 0.50)
	var pin := _mat(Color("#ac9068"), 0.55, 0.39)
	_sleeve(root, Vector3(0.01, -0.23, 0.01), Vector3(0, 0.399, 0), 0.029, 0.03, wood)
	for i in 7:
		var y := -0.209 + 0.025 * i
		_sleeve(root, Vector3(0.009, y, 0.008), Vector3(0.009, y + 0.024, 0.008), 0.033, 0.035, leather)
	_sleeve(root, Vector3(0, 0.244, 0), Vector3(0, 0.267, 0), 0.03, 0.03, ochre)
	_sleeve(root, Vector3(0, 0.28, 0), Vector3(0, 0.358, 0), 0.032, 0.039, collar, 10)
	_sleeve(root, Vector3(0, 0.30, 0.028), Vector3(0, 0.30, 0.036), 0.008, 0.008, pin, 8)
	_make_pick_head(root, head_color)
	return root


## Cross-sections of a forged head, ordered from the hooked point to the flat chisel.
## Each stores X, center height, half height and half width (in meters).
func _make_pick_head(root: Node3D, head_color: Color) -> void:
	var profile: Array[Vector4] = [
		Vector4(-0.247, 0.288, 0.001, 0.001), Vector4(-0.192, 0.328, 0.009, 0.012),
		Vector4(-0.119, 0.358, 0.016, 0.018), Vector4(-0.049, 0.370, 0.022, 0.025),
		Vector4(-0.031, 0.371, 0.031, 0.035), Vector4(0.036, 0.369, 0.030, 0.035),
		Vector4(0.071, 0.368, 0.018, 0.023), Vector4(0.154, 0.355, 0.014, 0.034),
		Vector4(0.184, 0.343, 0.002, 0.04)]
	var bevel := PackedVector2Array([Vector2(0.7, 1), Vector2(-0.5, 1), Vector2(-1, 0.47),
		Vector2(-1, -0.47), Vector2(-0.5, -1), Vector2(0.7, -1), Vector2(1, -0.56), Vector2(1, 0.56)])
	var steel := head_color.lerp(Color("#414a4c"), 0.54)
	var bright := head_color.lerp(Color("#c8cdc5"), 0.55)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal := _mat(Color.WHITE, 0.62, 0.47)
	metal.vertex_color_use_as_albedo = true
	surface.set_material(metal)
	for i in profile.size() - 1:
		for side in bevel.size():
			var next := (side + 1) % bevel.size()
			var a := _head_vertex(profile[i], bevel[side])
			var b := _head_vertex(profile[i + 1], bevel[side])
			var c := _head_vertex(profile[i + 1], bevel[next])
			var d := _head_vertex(profile[i], bevel[next])
			# The ground chisel and the worn ridges catch lighter than the oxidized flats.
			var worn := 0.35 if side == 1 or side == 5 or side == 7 else 0.04
			if i == 0 or i == profile.size() - 2:
				worn += 0.48
			var tint := steel.lerp(bright, worn).srgb_to_linear()
			var normal := (c - a).cross(b - a).normalized()
			for vertex: Vector3 in [a, b, c, a, c, d]:
				surface.set_color(tint)
				surface.set_normal(normal)
				surface.add_vertex(vertex)
	for end_index: int in [0, profile.size() - 1]:
		var section := profile[end_index]
		var center := Vector3(section.x, section.y, 0.0)
		var outward := Vector3.LEFT if end_index == 0 else Vector3.RIGHT
		for side in bevel.size():
			var first := _head_vertex(section, bevel[side])
			var second := _head_vertex(section, bevel[(side + 1) % bevel.size()])
			var face := [center, first, second] if end_index == 0 else [center, second, first]
			for vertex: Vector3 in face:
				surface.set_color(bright.srgb_to_linear())
				surface.set_normal(outward)
				surface.add_vertex(vertex)
	var head := MeshInstance3D.new()
	head.mesh = surface.commit()
	root.add_child(head)


func _head_vertex(section: Vector4, bevel: Vector2) -> Vector3:
	return Vector3(section.x, section.y + bevel.x * section.z, bevel.y * section.w)


func _make_drill(body_color: Color) -> Node3D:
	var root := Node3D.new()
	var body := _mat(body_color.lerp(Color("#9d7243"), 0.60), 0.28, 0.54)
	var dark := _mat(Color("#343f40"), 0.48, 0.58)
	var steel := _mat(Color("#a4a59a"), 0.68, 0.39)
	_sleeve(root, Vector3(0, -0.13, 0), Vector3(0, 0.12, 0), 0.094, 0.08, body, 12)
	_sleeve(root, Vector3(0, -0.17, 0), Vector3(0, -0.125, 0), 0.073, 0.097, dark)
	_sleeve(root, Vector3(0, 0.12, 0), Vector3(0, 0.20, 0), 0.084, 0.052, dark)
	_sleeve(root, Vector3(0, 0.17, 0), Vector3(0, 0.20, 0), 0.065, 0.057, steel)
	_sleeve(root, Vector3(0, -0.08, 0.16), Vector3(0, -0.05, 0.065), 0.045, 0.040, dark, 10)
	for i in 4:
		var y := -0.06 + 0.035 * i
		_sleeve(root, Vector3(0, y, 0), Vector3(0, y + 0.009, 0), 0.092 - i * 0.0015, 0.092 - i * 0.0015, dark, 12)
	_drill_bit = Node3D.new()
	_drill_bit.position = Vector3(0, 0.20, 0)
	root.add_child(_drill_bit)
	_sleeve(_drill_bit, Vector3.ZERO, Vector3(0, 0.23, 0), 0.04, 0.007, dark, 8)
	# Overlapping skewed cutters wind around the bit; the rotation reads in silhouette.
	for i in 7:
		var angle := 1.8 * i
		var radius := 0.025 * (1.0 - i / 8.0)
		var center := Vector3(cos(angle) * radius, 0.022 + i * 0.029, sin(angle) * radius)
		var cutter := _box(_drill_bit, Vector3(radius * 2.2, 0.026, radius * 2.1), center, steel)
		cutter.rotation = Vector3(0.35, -angle, -0.36)
	return root


func _make_dig_preview() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_preview_material = ShaderMaterial.new()
	_preview_material.shader = preload("res://shaders/dig_preview.gdshader")
	sphere.material = _preview_material
	mi.mesh = sphere
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
