extends CharacterBody3D
## One inertial body for EVA, a terrain-following hovercraft, and a short-range shuttle.

signal primary_pressed
signal secondary_pressed
signal notice(message: String)
signal mode_changed(mode_name: String)

const Rig := preload("res://solar/pilot/rig.gd")
const Sound := preload("res://solar/pilot/sound.gd")
const Grapple := preload("res://solar/pilot/grapple.gd")
const START_UP := Vector3(0.0, 0.92, 0.38)
const LOOK_SPEED := 0.00225  # radians per pixel at sensitivity 1
const BOOTS := 0.87
const STAND_SPEED := 5.4

var camera: Camera3D
var mode := "foot"
var body_id := 0
var fuel := 100.0
var active := false
var look_speed := LOOK_SPEED
var invert_y := false
var base_fov := 76.0

var _system: Node3D
var _economy: Object
var _station: Node3D
var _on_station := false
var _suit_ceiling_message := false
var _last_denied := -1
const STATION_ROUTE := -2
var _rig
## The grappling hook (G). While attached it owns the pilot's movement.
var grapple
var _sound
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _pitch := -0.57
var _cooldown := 0.0
var _jump_held := false
var _jump_started := 0.0
var _engine := 0.0
var _hover_speed := 0.0
var _hover_available := false
var _jet_bonus := 0.0
var _jet_spool := 0.0
var _jet_heading := Vector3.FORWARD
var _hover_trim := 0.0
var _hover_manual := false
var _drive_bonus := 0.0
var _travel_time := 0.0
var _travel_limit := 0.0
var _transfer_offset := Vector3.ZERO
var _surface_anchor := Vector3.ZERO
var _last_carried := Vector3.INF
var _anchor_body := -1
var _travel_body := -1
var _path := PackedVector3Array()
var _look_pending := Vector2.ZERO
var _primary_held := false
# Camera feel: shake trauma, head bob, landing dip and vehicle lean.
var _trauma := 0.0
var _bob_phase := 0.0
var _land_dip := 0.0
var _roll := 0.0
var _turn := 0.0
var _last_velocity := Vector3.ZERO
var _was_grounded := true

func _ready() -> void:
	name = "SurveyPilot"
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.25
	floor_constant_speed = true
	wall_min_slide_angle = deg_to_rad(8.0)
	platform_floor_layers = 0
	collision_layer = 2
	collision_mask = 1
	_capsule = CapsuleShape3D.new()
	_capsule.radius = .32
	_capsule.height = BOOTS * 2.0
	_collider = CollisionShape3D.new()
	_collider.shape = _capsule
	add_child(_collider)
	camera = Camera3D.new()
	camera.name = "PilotCamera"
	camera.near = .045
	camera.far = 1600.0
	camera.fov = 76.0
	add_child(camera)
	_rig = Rig.new()
	add_child(_rig)
	_rig.build(camera)
	_sound = Sound.new()
	add_child(_sound)
	grapple = Grapple.new()
	add_child(grapple)
	grapple.setup(self)
	_reset_camera()

func set_station(station: Node3D) -> void:
	_station = station

func at_station() -> bool:
	return _on_station

func dock_station() -> bool:
	if not is_instance_valid(_station):
		return false
	_cancel_transfer()
	_on_station = true
	body_id = 0
	fuel = 100.0
	_pitch = -0.08
	global_transform = _station.call("spawn_transform")
	velocity = Vector3.ZERO
	up_direction = _station.call("up_axis")
	_change_mode("foot")
	return true

func deploy_from_station(i: int) -> bool:
	if not _on_station:
		return false
	return land_at(i)

func configure(system: Node3D) -> void:
	_system = system
	_on_station = false
	mode = "foot"
	fuel = 100.0
	_cooldown = 0.0
	_jump_started = 0.0
	land_at(0)

func set_stats(progression: Object) -> void:
	_economy = progression
	if progression != null:
		set_gear(str(progression.call("tool_id")), 0.0, 0.0, bool(progression.call("has_vehicle","hovercraft")))

func set_gear(tool_id: String, jet_bonus: float = 0.0, drive_bonus: float = 0.0, hover_unlocked: bool = false) -> void:
	_jet_bonus = jet_bonus
	_drive_bonus = drive_bonus
	_hover_available = hover_unlocked
	if _rig:
		_rig.equip(tool_id)

func _stat(key: String, fallback: float) -> float:
	if _economy:
		return float(_economy.call("stat", key))
	return fallback

func configure_view(sensitivity: float, invert: bool, fov: float) -> void:
	look_speed = LOOK_SPEED * sensitivity
	invert_y = invert
	base_fov = fov

# An input that began with one tool must never activate the next one.
func cancel_primary() -> void:
	_primary_held = false

func set_active(value: bool) -> void:
	active = value
	cancel_primary()
	_look_pending = Vector2.ZERO
	_jump_held = Input.is_physical_key_pressed(KEY_SPACE)
	if active:
		camera.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _sound:
			_sound.power(0.0, mode)

func altitude() -> float:
	if _system == null:
		return 0.0
	return global_position.distance_to(_system.call("center_of",body_id)) - float(_system.call("radius_of",body_id))

func transfer_active() -> bool:
	return _travel_body != -1

func _outward() -> Vector3:
	if _on_station:
		return _station.call("up_axis")
	var radial: Vector3 = global_position - Vector3(_system.call("center_of",body_id))
	return radial.normalized() if radial.length_squared() > 0.001 else basis.y

func _heading(up: Vector3, towards: Vector3) -> Basis:
	var flat := towards.slide(up)
	if flat.length_squared() < 0.0001:
		flat = up.cross(Vector3.RIGHT if absf(up.x) < .85 else Vector3.BACK)
	flat = flat.normalized()
	var right := flat.cross(up).normalized()
	return Basis(right, up, -flat).orthonormalized()

func _surface_up(delta: float) -> Vector3:
	if _on_station:
		return _station.call("up_axis")
	var radial := global_position - Vector3(_system.call("center_of", body_id))
	var previous := basis.y.normalized()
	# A position crossing the exact core has opposite radial directions in adjacent
	# ticks. Keep the inhabited frame there, then gradually transport it out again.
	var radius := float(_system.call("radius_of", body_id))
	var strength := smoothstep(0.14 * radius, 0.39 * radius, radial.length())
	if strength <= 0.0:
		return previous
	var target := radial.normalized()
	var angle := previous.angle_to(target)
	if angle < 0.0001:
		return previous
	var axis := previous.cross(target)
	if axis.length_squared() < 0.000001:
		axis = basis.x
	return previous.rotated(axis.normalized(), minf(angle, delta * 1.6 * strength)).normalized()

func _orient_to_up(up: Vector3) -> void:
	var transported := Quaternion(basis.y.normalized(), up) * (-basis.z)
	basis = _heading(up, transported)
	up_direction = up

func _change_mode(next: String) -> void:
	if grapple:
		grapple.release()
	mode = next
	_primary_held = false
	_hover_speed = 0.0
	_hover_trim = 0.0
	_hover_manual = false
	_jet_spool = 0.0
	_jump_started = 0.0
	_jump_held = Input.is_physical_key_pressed(KEY_SPACE)
	_last_velocity = velocity
	_engine = 0.0
	floor_snap_length = .25 if mode == "foot" else 0.0
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED if mode == "foot" else CharacterBody3D.MOTION_MODE_FLOATING
	if mode == "shuttle":
		_capsule.height = 1.74
		_capsule.radius = .78
	elif mode == "hovercraft":
		_capsule.radius = .50
		_capsule.height = 1.0
	else:
		_capsule.radius = .32
		_capsule.height = BOOTS * 2.0
	_rig.set_mode("station" if _on_station else mode)
	_reset_camera()
	mode_changed.emit(mode)

func _reset_camera() -> void:
	if camera == null:
		return
	if mode == "foot":
		camera.position = Vector3(0,.59,0)
		camera.rotation = Vector3(_pitch,0,0)
	elif mode == "hovercraft":
		camera.position = Vector3(0,1.85,3.65)
		camera.rotation = Vector3(_pitch,0,0)
	else:
		camera.position = Vector3(0,1.7,5.8)
		camera.rotation = Vector3(-.12,0,0)

func land_at(i: int) -> bool:
	if _system == null or i < 0 or i >= int(_system.call("body_count")):
		return false
	if not _system.call("can_land",i):
		notice.emit(_system.call("unlock_hint",i))
		return false
	if _system.has_method("is_fractured") and _system.call("is_fractured",i):
		notice.emit("Only debris remains here. Choose an intact landing site.")
		return false
	if _system.has_method("progress") and float(_system.call("progress",i)) >= 1.0:
		notice.emit("The survey finds no ground left for a landing.")
		return false
	var new_center: Vector3 = _system.call("center_of",i)
	var up := START_UP.normalized()
	if mode == "shuttle" and global_position.distance_squared_to(new_center) > .05:
		up = (global_position - new_center).normalized()
	var surface: Variant = _landing_site(i, new_center, up)
	if surface == null:
		notice.emit("No stable footing in the survey. The shuttle stays in flight.")
		return false
	up = (Vector3(surface) - new_center).normalized()
	var other_center: Vector3 = _system.call("center_of", (i+1)%int(_system.call("body_count")))
	_on_station = false
	_suit_ceiling_message = false
	body_id = i
	_cancel_transfer()
	# The extra relief can put the descending face of a slope beyond the
	# pick's reach. Look down at the landing shelf for a first strike.
	_pitch = -.94 if _system.get("layout_version") == 3 else -.57
	basis = _heading(up,other_center-new_center)
	global_position = Vector3(surface) + up*(BOOTS+.22)
	up_direction = up
	velocity = Vector3.ZERO
	_change_mode("foot")
	return true

func arrive_at_pad(id: int, pose: Transform3D) -> bool:
	if mode != "foot" or _on_station or _system == null or id < 0 or id >= int(_system.call("body_count")):
		return false
	if not _system.call("can_land", id) or _system.call("is_fractured", id):
		return false
	if not pose.is_finite() or pose.basis.determinant() < 0.001:
		return false
	_cancel_transfer()
	body_id = id
	_on_station = false
	_suit_ceiling_message = false
	basis = pose.basis.orthonormalized()
	up_direction = basis.y
	global_position = pose.origin + basis.y * (BOOTS + 0.1)
	velocity = Vector3.ZERO
	_change_mode("foot")
	return true

func _landing_site(id: int, center: Vector3, preferred: Vector3) -> Variant:
	# A radial ray can pass straight down a mine and hit the far hemisphere.
	# Survey the lip first, expanding to the rest of the body if it is hollow.
	var radius := float(_system.call("radius_of",id))
	var frame := _heading(preferred, Vector3.FORWARD)
	var lower_site: Variant = null
	for angle: float in [0.0, 0.10, 0.24, 0.48, 0.82, 1.2, 1.65, 2.12, 2.65, PI]:
		var samples := 1 if angle == 0.0 or is_equal_approx(angle,PI) else 12
		for index in samples:
			var phi := TAU*index/samples
			var tangent := frame.x*cos(phi) + frame.z*sin(phi)
			var direction := (preferred*cos(angle) + tangent*sin(angle)).normalized()
			var surface: Vector3 = _system.call("surface_point",id,direction)
			if _system.has_method("reserved_site") and _system.reserved_site(id,surface-center):
				continue
			var height := (surface-center).dot(direction)
			if height < 0.9:
				continue
			# Two feet need a ledge. Reject lips with a drop or a steep face.
			var stable := true
			var feet := _heading(direction,tangent)
			for step: Vector3 in [feet.x, -feet.x, feet.z, -feet.z]:
				var probe := (direction + step*(0.40/height)).normalized()
				var neighbour: Vector3 = _system.call("surface_point",id,probe)
				if absf((neighbour-center).dot(probe) - height) > 0.48:
					stable = false
					break
			if stable:
				if height >= radius*0.64:
					return surface
				if lower_site == null:
					lower_site = surface
	return lower_site

func launch_shuttle() -> bool:
	if _system == null or mode == "shuttle":
		return false
	if mode == "hovercraft":
		notice.emit("Stow the hovercraft with V, then deploy the shuttle.")
		return false
	if _on_station:
		var up: Vector3 = _station.call("up_axis")
		var dock: Vector3 = _station.call("docking_point")
		var heading := (dock-_station.global_position).slide(up).normalized()
		_on_station = false
		body_id = 0
		global_position = dock + up*1.2
		basis = _heading(up,heading)
		velocity = heading*3.0
		_pitch = -.12
		_change_mode("shuttle")
		notice.emit("Shuttle launched. Choose a destination on the chart.")
		return true
	var up := _outward()
	var surface: Vector3 = _system.call("surface_point",body_id,up)
	var depth := (surface-global_position).dot(up)
	if depth > BOOTS + .4:
		notice.emit("Return to open sky to deploy the shuttle.")
		return false
	var clearance := _ray(global_position+up*.25,global_position+up*4.6)
	if not clearance.is_empty():
		notice.emit("The shuttle needs four metres of overhead clearance.")
		return false
	global_position += up * 3.6
	velocity = velocity.slide(up)*.45 + up*6.0
	basis = _heading(up,-basis.z)
	_pitch = -.12
	_change_mode("shuttle")
	notice.emit("Shuttle airborne. Press M to plot an approach on the star chart.")
	return true

func engage_hovercraft() -> bool:
	if _system == null or mode == "shuttle":
		return false
	if mode == "hovercraft":
		_pitch = -.20
		velocity = velocity.limit_length(STAND_SPEED)
		_change_mode("foot")
		notice.emit("Hovercraft stowed.")
		return true
	if _on_station:
		notice.emit("Deploy the hovercraft on a planet.")
		return false
	if not _hover_available:
		notice.emit("Fabricate the Skimrunner at level 3 or buy it at the exchange.")
		return false
	var up := _outward()
	var ground := _ray(global_position+up*.35,global_position-up*3.2)
	if not is_on_floor() and ground.is_empty():
		notice.emit("Move closer to the ground to deploy your hovercraft.")
		return false
	_pitch = -.49
	_change_mode("hovercraft")
	notice.emit("Skimrunner online. Space rises, Ctrl descends, X brakes, V stows.")
	return true

func _toggle_flight() -> void:
	if _system == null:
		return
	if mode != "shuttle":
		launch_shuttle()
		return
	if transfer_active():
		return
	if is_instance_valid(_station) and global_position.distance_to(_station.call("docking_point")) <= 12.0:
		if dock_station():
			notice.emit("Docked at the station.")
		return
	if altitude() > float(_system.call("radius_of",body_id))*.9 + 14.0:
		notice.emit("Approach a planet or press M to plot a route on the star chart.")
		return
	var label: String = _system.call("body_name", body_id)
	if land_at(body_id):
		notice.emit("Touchdown on %s." % label)

func dispatch_to(i: int) -> bool:
	if _system == null or mode != "shuttle" or i < 0 or i >= int(_system.call("body_count")) or transfer_active():
		return false
	if not _system.call("can_land",i):
		notice.emit(_system.call("unlock_hint",i))
		return false
	var center: Vector3 = _system.call("center_of",i)
	var arrival_up := (global_position - center).normalized()
	if arrival_up.length_squared() < .8:
		arrival_up = START_UP.normalized()
	var end := center + arrival_up*(float(_system.call("radius_of",i))+12.0)
	_begin_transfer(i,end,arrival_up)
	notice.emit("Approach locked for %s." % str(_system.call("body_name",i)))
	return true

func dispatch_station() -> bool:
	if mode != "shuttle" or not is_instance_valid(_station) or transfer_active():
		return false
	var dock: Vector3 = _station.call("docking_point")
	var approach := (dock-_station.global_position).normalized()
	_begin_transfer(STATION_ROUTE,dock,approach)
	notice.emit("Docking approach locked.")
	return true

func _begin_transfer(id: int, end: Vector3, arrival_up: Vector3) -> void:
	var arc := maxf(global_position.distance_to(end)*.23,12.0)
	_path = PackedVector3Array([global_position,global_position+_outward()*arc,end+arrival_up*arc,end])
	_travel_body = id
	if id >= 0: _transfer_offset = end - Vector3(_system.call("center_of",id))
	_travel_time = 0.0
	_travel_limit = clampf(global_position.distance_to(end)/_stat("ship_speed",48.0),1.1,6.0)
	velocity = Vector3.ZERO

func _cancel_transfer() -> void:
	_travel_body = -1
	_travel_time = 0
	_path.clear()

func follow_worlds(previous: Array[Vector3]) -> void:
	if transfer_active():
		if _travel_body >= 0:
			var end := Vector3(_system.call("center_of",_travel_body)) + _transfer_offset
			_path[2] += end - _path[3]
			_path[3] = end
		return
	if _on_station or body_id <= 0: return
	var center: Vector3 = _system.call("center_of",body_id)
	if mode == "shuttle":
		# Parking orbits inherit their world's drift. Fade to free flight as
		# the pilot leaves the local gravity well.
		var altitude := global_position.distance_to(previous[body_id]) - float(_system.call("radius_of",body_id))
		global_position += (center-previous[body_id]) * (1.0-smoothstep(14.0,34.0,altitude))
		return
	if _last_carried != global_position or _anchor_body != body_id:
		_surface_anchor = global_position - previous[body_id]
		_anchor_body = body_id
	global_position = center + _surface_anchor
	_last_carried = global_position


func _advance_transfer(delta: float) -> void:
	_travel_time += delta
	var t := smoothstep(0.0,1.0,minf(_travel_time/_travel_limit,1.0))
	var pos := _path[0].bezier_interpolate(_path[1],_path[2],_path[3],t)
	for i in int(_system.call("body_count")):
		var center: Vector3 = _system.call("center_of",i)
		var offset := pos-center
		var safe_radius := float(_system.call("radius_of",i)) + (3.5 if _system.call("can_land",i) else 9.0)
		if offset.length_squared() < safe_radius*safe_radius:
			var direction := offset.normalized() if offset.length_squared() > .001 else _outward()
			pos = center+direction*safe_radius
	global_position = pos
	body_id = int(_system.call("nearest_body",global_position))
	var destination: Vector3 = _station.global_position if _travel_body == STATION_ROUTE else _system.call("center_of",_travel_body)
	var sight := (destination-pos).normalized()
	var side := sight.cross(basis.y)
	if side.length_squared() < .006:
		side = sight.cross(basis.x)
	var desired := Basis(side.normalized(),side.normalized().cross(sight).normalized(),-sight).orthonormalized()
	basis = basis.slerp(desired,1.0-exp(-delta*3.4)).orthonormalized()
	_engine = 1.0
	if _travel_time >= _travel_limit:
		if _travel_body == STATION_ROUTE:
			dock_station()
			notice.emit("Docked at the station.")
			return
		body_id = _travel_body
		_cancel_transfer()
		var radial := _outward()
		var orbit_radius := global_position.distance_to(destination)
		var gravity: Vector3 = _system.call("gravity_at",global_position)
		var tangent := basis.x.slide(radial).normalized()
		velocity = tangent * sqrt(maxf(0.0, -gravity.dot(radial) * orbit_radius))
		notice.emit("Parking orbit. Press F for surface landing.")

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_pending += event.relative
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_primary_held = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			secondary_pressed.emit()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F:
				_toggle_flight()
				get_viewport().set_input_as_handled()
			KEY_V:
				engage_hovercraft()
				get_viewport().set_input_as_handled()

func _axes() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).limit_length(1.0)

func _apply_mouse() -> void:
	var motion := _look_pending
	_look_pending = Vector2.ZERO
	if invert_y: motion.y = -motion.y
	_turn = lerpf(_turn, clampf(motion.x*.02,-1.0,1.0), .35)
	if mode == "hovercraft":
		_pitch = wrapf(_pitch-motion.y*look_speed,-PI,PI)
		basis = (basis*Basis(Vector3.UP,-motion.x*look_speed)).orthonormalized()
	elif mode == "shuttle":
		basis = (basis*Basis(Vector3.UP,-motion.x*look_speed)*Basis(Vector3.RIGHT,-motion.y*look_speed)).orthonormalized()
	else:
		_pitch = clampf(_pitch-motion.y*look_speed,-1.53,1.53)
		basis = (basis*Basis(Vector3.UP,-motion.x*look_speed)).orthonormalized()
	if mode != "shuttle":
		camera.rotation.x = _pitch

func _physics_process(delta: float) -> void:
	if not active or _system == null:
		return
	if mode == "shuttle":
		body_id = int(_system.call("nearest_body",global_position))
	if transfer_active():
		_look_pending = Vector2.ZERO
		_advance_transfer(delta)
	else:
		_apply_mouse()
		var axes := _axes()
		var gravity: Vector3 = _system.call("gravity_at",global_position)
		if mode == "shuttle":
			_flight(delta,axes,gravity)
			_respect_landing_zones()
		else:
			var up := _surface_up(delta)
			_orient_to_up(up)
			if mode == "foot" and grapple.attached and not _on_station:
				var space := Input.is_physical_key_pressed(KEY_SPACE)
				if space and not _jump_held:
					grapple.release(true)
				else:
					grapple.step(delta)
				_jump_held = space
				_confine_suit(up)
			elif mode == "foot":
				_walk(delta,axes,-up*14.0 if _on_station else gravity,up)
				if _on_station:
					var deck_offset := global_position-Vector3(_station.call("spawn_point"))
					if deck_offset.dot(up) < -5.0 or deck_offset.length() > 90.0:
						dock_station()
						notice.emit("Station tether recovered you to the deck.")
				else:
					_confine_suit(up)
			else:
				_drive(delta,axes,gravity,up)
				_confine_suit(up)
	_cooldown = maxf(0.0,_cooldown-delta)
	if _primary_held and _cooldown <= 0 and mode != "shuttle":
		_cooldown = _stat("hover_cycle",.82) if mode == "hovercraft" else maxf(.07,_stat("cooldown",.44))
		primary_pressed.emit()
	_update_camera(delta)
	_update_lean(delta)
	var charge := 0.0
	if _primary_held and mode == "foot":
		charge = 1.0 - clampf(_cooldown/maxf(.07,_stat("cooldown",.44)),0.0,1.0)
	_rig.animate(delta,velocity.length(),mode == "foot" and is_on_floor(),_engine,_hover_speed*delta,charge)
	_sound.power(_engine,mode)

func _walk(delta: float, axes: Vector2, gravity: Vector3, up: Vector3) -> void:
	var grounded := is_on_floor()
	var space := Input.is_physical_key_pressed(KEY_SPACE)
	var brake := Input.is_physical_key_pressed(KEY_X)
	var tap := _jump_held and not space and _jump_started > 0.0 and _jump_started < 0.12
	_jump_started = _jump_started + delta if space else 0.0
	var firing := space and _jump_started >= 0.12
	var holding := brake and _stat("jet_hover", 0.0) > 0.0 and not grounded
	var powered := not _on_station and fuel > .001 and (holding or firing)
	_jet_spool = move_toward(_jet_spool, 1.0 if powered else 0.0, delta * (3.2 if powered else 5.0))
	if powered or (_jet_spool > 0.001 and not _on_station and fuel > 0.001):
		floor_snap_length = 0.0
		_fly_pack(delta, axes, gravity, brake, holding, powered)
	else:
		floor_snap_length = 0.25
		var speed := _stat("walk_speed", STAND_SPEED)
		if Input.is_physical_key_pressed(KEY_SHIFT):
			speed = speed * 1.52 + _stat("sprint_bonus", 0.0)
		var wish := basis.x * axes.x + basis.z * axes.y
		var tangent := velocity.slide(up)
		if grounded:
			tangent = tangent.move_toward(wish * speed, delta * 32.0)
		elif not wish.is_zero_approx():
			var room := maxf(0.0, speed * 1.3 - tangent.dot(wish.normalized()))
			tangent += wish.normalized() * minf(delta * 7.5, room)
		if not grounded and (brake or _stat("jet_stability", 0.0) > 0.0):
			var damping := 4.0 + _stat("jet_brake", 0.0) if brake else _stat("jet_stability", 0.0)
			tangent = tangent.move_toward(Vector3.ZERO, damping * delta)
		var lift := velocity.dot(up)
		if grounded and (tap or (_on_station and space and not _jump_held)):
			lift = 4.6 + _stat("jump_bonus", 0.0)
		velocity = tangent + up * lift + gravity * delta
		if grounded and not space:
			fuel = minf(100.0, fuel + 100.0 * delta * _stat("jet_recharge", .85) / maxf(1.0, _stat("jet_capacity", 6.5)))
	_engine = _jet_spool if fuel > .001 else 0.0
	_jump_held = space
	var falling := velocity.dot(up)
	move_and_slide()
	var landed := is_on_floor()
	if landed and not _was_grounded and falling < -3.2:
		_land_dip = clampf(-falling * .018, .04, .22)
		add_shake(clampf(-falling * .025, .05, .35))
	_was_grounded = landed

func _pack_direction(axes: Vector2) -> Vector3:
	var sight := -camera.global_basis.z.normalized()
	if axes.is_zero_approx():
		return sight
	# Articulated nozzles can translate sideways or backwards at full speed.
	var vectoring := _stat("jet_vector", 0.0) > 0.0
	var forward := -axes.y
	if not vectoring and absf(forward) < .05:
		forward = .65
	return (sight * forward + basis.x * axes.x * (1.0 if vectoring else .65)).normalized()

func _fly_pack(delta: float, axes: Vector2, gravity: Vector3, brake: bool, holding: bool, powered: bool) -> void:
	var duration := maxf(1.0, _stat("jet_capacity", 6.5) * _stat("jet_efficiency", 1.0))
	var requested := 100.0 * delta * _jet_spool * (0.6 if holding else 1.0) / duration
	var fraction := minf(1.0, fuel / maxf(.00001, requested))
	var power := fraction * _jet_spool
	fuel = maxf(0.0, fuel - requested)
	if powered:
		var desired := _pack_direction(axes)
		if _jet_spool < .1 or _jet_heading.dot(desired) < -.99:
			_jet_heading = desired
		else:
			_jet_heading = _jet_heading.slerp(desired, 1.0 - exp(-delta * (7.0 + _stat("jet_turn", 0.0)))).normalized()
	var cap := maxf(1.0, _stat("jet_speed", 6.2))
	var force := maxf(3.0, (_stat("jet_force", 17.0) + _jet_bonus) * .60)
	var target := Vector3.ZERO
	if powered and not brake:
		var speed := _safe_speed(_jet_heading, cap, force + 4.0)
		target = _jet_heading * speed
	var response := force + (_stat("jet_brake", 0.0) + 3.0 if brake else 0.0)
	velocity += gravity * (1.0 - power) * delta
	velocity = velocity.move_toward(target, delta * response * power)
	if velocity.length() > cap:
		velocity = velocity.move_toward(velocity.limit_length(cap), delta * response)

func _safe_speed(direction: Vector3, top_speed: float, braking: float) -> float:
	# Measure clearance from the leading edge, including the pilot's head in shafts.
	var margin := _capsule.radius + absf(direction.dot(basis.y)) * (_capsule.height * .5 - _capsule.radius)
	var reach := margin + 0.12 + top_speed * top_speed / (2.0 * braking)
	var hit := _ray(global_position, global_position + direction * reach)
	if hit.is_empty():
		return top_speed
	var free := maxf(0.0, global_position.distance_to(Vector3(hit.position)) - margin - .12)
	return minf(top_speed, sqrt(2.0 * braking * free))

func _confine_suit(_up: Vector3) -> void:
	# Suit jets and the surface vehicle work inside a body's operating envelope.
	# Keeping body_id fixed while on foot also prevents interplanetary EVA shortcuts.
	var center: Vector3 = _system.call("center_of",body_id)
	var envelope := float(_system.call("radius_of",body_id)) + 18.0
	var distance := global_position.distance_to(center)
	if distance > envelope:
		var radial := (global_position - center).normalized()
		global_position = center + radial * envelope
		velocity -= radial * maxf(0.0, velocity.dot(radial))
		if not _suit_ceiling_message:
			notice.emit("Surface operating limit. Use the shuttle for orbit.")
			_suit_ceiling_message = true
	elif distance < envelope-2:
		_suit_ceiling_message = false

func _respect_landing_zones() -> void:
	var nearest := int(_system.call("nearest_body",global_position))
	if _system.call("can_land",nearest):
		_last_denied = -1
		return
	var center: Vector3 = _system.call("center_of",nearest)
	var offset := global_position-center
	var boundary := float(_system.call("radius_of",nearest)) + 9.0
	if offset.length_squared() >= boundary*boundary:
		return
	var normal := offset.normalized() if offset.length_squared() > .01 else Vector3.UP
	global_position = center + normal*boundary
	velocity -= normal*minf(0.0,velocity.dot(normal))
	if _last_denied != nearest:
		notice.emit(_system.call("unlock_hint",nearest))
		_last_denied = nearest

func _drive(delta: float, axes: Vector2, _gravity: Vector3, up: Vector3) -> void:
	var speed := _stat("hover_speed", 4.1) + _drive_bonus
	var accel := _stat("hover_accel", 8.0)
	var brake := Input.is_physical_key_pressed(KEY_X)
	var vertical := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_CTRL))
	var wish := Vector3.ZERO if brake else (basis.x * axes.x + basis.z * axes.y)
	var tangent := velocity.slide(up).move_toward(wish * speed, delta * accel * (2.0 if wish.is_zero_approx() else 1.0))
	var ride := _stat("hover_height", 1.45)
	var direction := tangent.normalized() if tangent.length_squared() > .05 else -basis.z
	var probes := [Vector3.ZERO, direction * (1.0 + tangent.length() * .12), -direction * .8, basis.x * .76, -basis.x * .76]
	var clearance := INF
	for offset: Vector3 in probes:
		var anchor := global_position + offset
		var hit := _ray(anchor + up * 1.6, anchor - up * (ride + _hover_trim + 4.0))
		if not hit.is_empty() and Vector3(hit.normal).dot(up) > .18:
			var distance := (global_position - Vector3(hit.position)).dot(up)
			# A deck above the craft is not its floor.
			if distance > -0.4:
				clearance = minf(clearance, distance)
	_rig.ground_clearance = clearance
	var climb := minf(6.0, 2.8 + accel * .10)
	var target_lift := 0.0
	if not brake and vertical != 0.0:
		_hover_manual = true
		target_lift = vertical * _safe_speed(up * vertical, climb, accel * 1.6)
		if is_finite(clearance):
			_hover_trim = clampf(clearance + target_lift * delta - ride, .70 - ride, 16.0)
	elif is_finite(clearance):
		target_lift = clampf((ride + _hover_trim - clearance) * 5.5, -climb, maxf(climb, 7.5))
		if _hover_manual:
			# Once the pilot takes vertical control, a returning ground echo must
			# not chase the floor down a bore after the pilot releases descent.
			target_lift = maxf(0.0, target_lift)
	if is_finite(clearance) and clearance < .78:
		target_lift = maxf(target_lift, (.78 - clearance) * 6.0)
	if target_lift > 0.05:
		target_lift = minf(target_lift, _safe_speed(up, target_lift, accel * 2.0))
	var lift := move_toward(velocity.dot(up), target_lift, delta * (34.0 if clearance < ride else accel * 1.8))
	velocity = tangent + up * lift
	move_and_slide()
	_hover_speed = velocity.slide(up).length()
	_engine = .18 + .72 * clampf(maxf(_hover_speed / speed, absf(lift) / climb), 0.0, 1.0)

func _flight(delta: float, axes: Vector2, gravity: Vector3) -> void:
	var vertical := float(Input.is_physical_key_pressed(KEY_SPACE))-float(Input.is_physical_key_pressed(KEY_CTRL))
	var control := (basis.x*axes.x+basis.z*axes.y+basis.y*vertical).limit_length(1.0)
	var boost := Input.is_physical_key_pressed(KEY_SHIFT)
	var speed := _stat("ship_speed",48.0)+_drive_bonus
	var acceleration := speed*(1.18 if boost else .60)
	var cap := speed*(1.65 if boost else 1.0)
	velocity += gravity*delta
	if not control.is_zero_approx():
		var along := velocity.dot(control.normalized())
		velocity += control*minf(acceleration*delta,maxf(0.0,cap-along))
	if Input.is_physical_key_pressed(KEY_X):
		velocity = velocity.move_toward(Vector3.ZERO,delta*(speed*1.25 + _stat("ship_brake", 0.0)))
	_engine = clampf(control.length()*(1.0 if boost else .76),0.0,1.0)
	move_and_slide()

## Adds camera shake. 0.1 is a pick tap, 0.5 a charge going off nearby.
func add_shake(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _update_lean(delta: float) -> void:
	# Vehicle hulls lean into acceleration and turns. Only the mesh moves; physics stays upright.
	var accel := (velocity-_last_velocity)/maxf(delta,.001)
	_last_velocity = velocity
	var local := basis.inverse()*accel
	if mode == "hovercraft":
		_rig.lean = Vector2(clampf(local.z*.022,-.16,.16), clampf(-local.x*.03-_turn*.22,-.26,.26))
	elif mode == "shuttle":
		var strafe := float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)) if active and not transfer_active() else 0.0
		_rig.lean = Vector2(clampf(local.z*.006,-.12,.12), clampf(-strafe*.30-_turn*.35,-.5,.5))
	else:
		_rig.lean = Vector2.ZERO

func _update_camera(delta: float) -> void:
	_trauma = maxf(0.0,_trauma-delta*1.6)
	var shake := _trauma*_trauma
	var t := Time.get_ticks_msec()*.001
	camera.h_offset = shake*.09*sin(t*47.0)*cos(t*13.0)
	camera.v_offset = shake*.09*sin(t*53.0+1.3)
	var target_fov := base_fov
	if mode == "shuttle":
		target_fov += minf(velocity.length()*.16,12.0)
	elif mode == "foot":
		target_fov += minf(velocity.slide(up_direction).length()*.33,3.4)
	camera.fov = lerpf(camera.fov,target_fov,1.0-exp(-delta*5.0))
	if mode != "foot":
		var full := Vector3(0,1.85,3.65) if mode == "hovercraft" else Vector3(0,1.7,5.8)
		var pivot := Vector3(0,.55,0)
		if mode == "hovercraft":
			_rig.set_mining_view(-sin(_pitch))
			full = pivot + Basis(Vector3.RIGHT,_pitch) * Vector3(0,.45,3.65)
		var hit := _ray(to_global(pivot),to_global(full))
		var wanted := full
		if not hit.is_empty():
			wanted = to_local(Vector3(hit.position))+(pivot-full).normalized()*.2
		camera.position = camera.position.lerp(wanted,1.0-exp(-delta*14.0))
		camera.rotation.z = shake*.03*sin(t*31.0)
	else:
		# Walking bob and a strafe roll, both small enough to stay comfortable.
		var ground_speed := velocity.slide(up_direction).length() if is_on_floor() else 0.0
		_bob_phase += delta*ground_speed*1.9
		var amplitude := minf(ground_speed*.006,.045)
		_land_dip = move_toward(_land_dip,0.0,delta*.9)
		var dip := sin(minf(_land_dip/.22,1.0)*PI*.5)*_land_dip
		camera.position = Vector3(cos(_bob_phase)*amplitude*.5, .59+absf(sin(_bob_phase))*amplitude-dip, 0)
		var strafe := velocity.dot(basis.x)
		_roll = lerpf(_roll,-clampf(strafe*.0045,-.025,.025),1.0-exp(-delta*8.0))
		camera.rotation.z = _roll + shake*.035*sin(t*31.0)

func _ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	if not is_inside_tree():
		return {}
	var query := PhysicsRayQueryParameters3D.create(a,b,mask,[get_rid()])
	query.hit_from_inside = false
	return get_world_3d().direct_space_state.intersect_ray(query)

func target_hit(reach: float = 7.0, mask := 1) -> Dictionary:
	if _system == null or mode == "shuttle":
		return {}
	var origin := camera.global_position
	var extra := camera.position.length() if mode == "hovercraft" else 0.0
	var hit := _ray(origin,origin-camera.global_basis.z*(reach+extra),mask)
	if mode == "hovercraft" and not hit.is_empty() and global_position.distance_to(Vector3(hit.position)) > reach+1.1:
		return {}
	return hit

func cutter_sound() -> String:
	if mode == "hovercraft":
		return "drill"
	match _rig.equipment:
		"auger_drill": return "auger"
		"laser_drill": return "laser"
		"plasma_drill": return "plasma"
		"resonance_drill": return "resonance"
		"bore_drill", "industrial_drill", "prism_drill": return "drill"
	return "dig"

func play_strike(heavy := false) -> void:
	_rig.swing(heavy)
	strike_feedback(heavy)

## Drifting dust motes around the camera while the pilot is under rock.
func set_cave_dust(underground: bool) -> void:
	_rig.set_dust(underground and mode == "foot" and not _on_station)

# In biome order: colour, coverage, tangential acceleration, radial drift.
# Positive radial drift lifts spores; negative drift settles snow and ash.
const WEATHER := [
	[[Color("ffc589"),.55,.97,-.06],[Color("fdad80"),.38,.78,-.04],[Color("ffda98"),.72,1.18,-.09]],
	[[Color("ebf9ff"),.81,.82,-.52],[Color("a6dcfa"),.45,.44,-.21],[Color("f8fcff"),.76,1.26,-.42]],
	[[Color("f79870"),.45,.38,.28],[Color("bfabb3"),.62,.64,-.22],[Color("ffdb83"),.42,.32,.31]],
	[[Color("d0eda2"),.44,.28,.12],[Color("e6d475"),.51,.38,.06],[Color("84ffda"),.37,.19,.18]],
	[[Color("ffdf95"),.74,1.33,-.08],[Color("ffb380"),.5,.85,-.06],[Color("ffd0e8"),.4,.64,.06]],
	[[Color("dae6f0"),.37,.66,-.19],[Color("87d5ed"),.36,.25,.23],[Color("caae97"),.57,.94,-.13]],
	[[Color("ffc594"),.63,.17,.14],[Color("daed7e"),.52,.29,-.09],[Color("fb98bf"),.38,.22,.21]],
	[[Color("bdabf8"),.4,.38,-.14],[Color("c1a1a1"),.48,.61,-.22],[Color("fa844e"),.45,.35,.27]],
	[[Color("d9f5ff"),.72,.59,-.36],[Color("ffa074"),.51,.41,.32],[Color("69edd6"),.52,.29,.14],
		[Color("dc97ff"),.48,.36,.02],[Color("ffe2a7"),.46,.76,-.04]]]
const AIR_DENSITY := [1.0,1.24,.76,.34,.045]
const AIR_LIGHT := [1.0,.97,.79,.48,.16]


func set_weather_quality(quality: int) -> void:
	_rig.set_weather_quality(quality)


func _surface_weather(terrain, stage: int) -> void:
	var p: Vector3 = global_position - _system.center_of(body_id)
	var ceiling := 1.0-smoothstep(5.5,10.0,p.length()-float(terrain.radius))
	var weights: PackedFloat32Array = terrain.biome_weights(p) if terrain.layout >= 3 else PackedFloat32Array([1.0])
	var tint := Color(0,0,0,0)
	var amount := 0.0
	var drift := Vector2.ZERO
	for j in weights.size():
		if weights[j] <= 0.0: continue
		var climate: Array = WEATHER[body_id][j]
		tint += Color(climate[0])*weights[j]
		amount += float(climate[1])*weights[j]
		drift += Vector2(climate[2],climate[3])*weights[j]
	var up := p.normalized()
	var wind := up.cross(terrain.climate_axis).normalized()*drift.x + up*drift.y
	if stage > 0:
		tint = tint.lerp(Color("ddba9a"),.28)
	if stage == 2:
		# Patches of dust drift through gaps in the thinning atmosphere.
		amount *= .76+.22*sin(float(_system.orbit_seconds)*.86+p.dot(terrain.ridge_axis)*.36)
	tint.a = .68*AIR_LIGHT[stage]
	_rig.set_weather(tint,amount*AIR_DENSITY[stage]*ceiling,wind)


## Depth-driven atmosphere: cave motes, the headlamp, optional cave haze
## (volumetric fog, Forward+ only) and wind-borne surface weather.
func set_surroundings(depth: float, environment: Environment) -> void:
	var on_foot := mode == "foot" and not _on_station
	var terrain = null
	if _system != null and not _on_station and mode in ["foot","hovercraft"]:
		if body_id >= 0 and body_id < _system.bodies.size() and not _system.is_fractured(body_id):
			terrain = _system.bodies[body_id]
	var stage := 0
	if terrain != null:
		stage = mini(4,floori(5.0*(terrain.initial_solid-terrain.remaining)/maxi(1,terrain.initial_solid)))
	_rig.set_dust(on_foot and depth > 0.0 and terrain != null, AIR_DENSITY[stage])
	var shadows := environment == null or bool(environment.get_meta(&"headlamp_shadows",true))
	_rig.set_headlamp(clampf((depth-.25)/1.8,0.0,1.0) if on_foot else 0.0,shadows)
	if environment != null:
		var haze := on_foot and stage < 4 and depth > .8 and bool(environment.get_meta(&"cave_fog",false)) and bool(environment.get_meta(&"bounce_supported",false))
		if environment.volumetric_fog_enabled != haze:
			environment.volumetric_fog_enabled = haze
		if haze:
			environment.volumetric_fog_density = lerpf(.006,.028,clampf((depth-.8)/5.0,0.0,1.0))*AIR_LIGHT[stage]
	if depth <= 0.0 and terrain != null:
		_surface_weather(terrain,stage)
	else:
		_rig.set_weather(Color.WHITE,0.0,Vector3.ZERO)

## Call after show_charge: the pistol replaces the mining tool while drawn.
func show_pistol(drawn: bool) -> void:
	if drawn and mode == "foot" and not _on_station:
		_rig.show_pistol(true)
	else:
		_rig.pistol.hide()

func pistol_kick() -> void:
	_rig.kick()

func show_charge(selected: bool, available: bool) -> void:
	_rig.held_charge.visible = mode == "foot" and not _on_station and selected and available
	_rig.tool.visible = mode == "foot" and not _on_station and not selected

func charge_pose() -> Transform3D:
	return _rig.held_charge.global_transform

func begin_swing(distance := -1.0) -> void:
	_rig.swing(false,distance)

func strike_feedback(heavy := false) -> void:
	_sound.strike()
	add_shake(.55 if heavy else (.16 if mode == "hovercraft" else .12))

func serialize() -> Dictionary:
	var p := global_position
	var q := basis.get_rotation_quaternion()
	return {"position":[p.x,p.y,p.z],"rotation":[q.x,q.y,q.z,q.w],"velocity":[velocity.x,velocity.y,velocity.z],"pitch":_pitch,"fuel":fuel,"mode":mode,"body":body_id,"station":_on_station,"route":_travel_body}

func restore(data: Dictionary) -> void:
	if _system == null or data.is_empty():
		return
	var point = data.get("position",[])
	var orient = data.get("rotation",[])
	var momentum = data.get("velocity",[])
	if not point is Array or point.size()!=3 or not orient is Array or orient.size()!=4:
		return
	var saved_pos := Vector3(float(point[0]),float(point[1]),float(point[2]))
	var q := Quaternion(float(orient[0]),float(orient[1]),float(orient[2]),float(orient[3]))
	if not saved_pos.is_finite() or not q.is_finite() or q.length_squared() < .01:
		return
	var saved_mode := str(data.get("mode","foot"))
	if saved_mode == "rover":
		saved_mode = "hovercraft"
	_on_station = data.get("station",false) == true and is_instance_valid(_station) and saved_mode == "foot"
	if saved_mode not in ["foot","shuttle","hovercraft"] or (saved_mode == "hovercraft" and not _hover_available):
		saved_mode = "foot"
	_cancel_transfer()
	_last_carried = Vector3.INF
	global_position = saved_pos
	basis = Basis(q.normalized())
	velocity = Vector3.ZERO
	if momentum is Array and momentum.size()==3:
		var incoming := Vector3(float(momentum[0]),float(momentum[1]),float(momentum[2]))
		if incoming.is_finite():
			velocity = incoming.limit_length(250.0)
	fuel = clampf(float(data.get("fuel",100)),0,100)
	_pitch = wrapf(float(data.get("pitch",-.18)),-PI,PI) if saved_mode == "hovercraft" else clampf(float(data.get("pitch",-.18)),-1.53,1.53)
	body_id = int(_system.call("nearest_body",global_position))
	if _on_station:
		body_id = 0
	elif saved_mode != "shuttle" and not _system.call("can_land",body_id):
		if is_instance_valid(_station):
			dock_station()
		else:
			land_at(0)
		return
	up_direction = _outward()
	_change_mode(saved_mode)
	# A save taken mid-transfer resumes the same approach instead of leaving the shuttle adrift.
	var route: Variant = data.get("route", -1)
	if saved_mode == "shuttle" and (route is int or route is float):
		var target := int(route)
		if target == STATION_ROUTE:
			dispatch_station()
		elif target >= 0 and target < int(_system.call("body_count")) and _system.call("can_land", target):
			dispatch_to(target)
