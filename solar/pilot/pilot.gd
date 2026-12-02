extends CharacterBody3D
## One inertial body for EVA, a terrain-following hovercraft, and a short-range shuttle.

signal primary_pressed
signal secondary_pressed
signal notice(message: String)
signal mode_changed(mode_name: String)

const Rig := preload("res://solar/pilot/rig.gd")
const Sound := preload("res://solar/pilot/sound.gd")
const START_UP := Vector3(0.0, 0.92, 0.38)
const LOOK_SPEED := 0.00225
const BOOTS := 0.87
const STAND_SPEED := 5.4

var camera: Camera3D
var mode := "foot"
var body_id := 0
var fuel := 100.0
var active := false

var _system: Node3D
var _economy: Object
var _station: Node3D
var _on_station := false
var _suit_ceiling_message := false
var _last_denied := -1
const STATION_ROUTE := -2
var _rig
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
var _drive_bonus := 0.0
var _travel_time := 0.0
var _travel_limit := 0.0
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

func set_active(value: bool) -> void:
	active = value
	_primary_held = false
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

func _orient_to_up(up: Vector3) -> void:
	# Carry the old tangent frame over the pole without choosing a global north.
	var transported := Quaternion(basis.y.normalized(),up) * (-basis.z)
	basis = _heading(up, transported)
	up_direction = up

func _change_mode(next: String) -> void:
	mode = next
	_primary_held = false
	_hover_speed = 0.0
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
	_pitch = -.57
	basis = _heading(up,other_center-new_center)
	global_position = Vector3(surface) + up*(BOOTS+.22)
	up_direction = up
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
	notice.emit("Shuttle airborne. Open the atlas to plot an approach.")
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
	notice.emit("Skimrunner online. WASD to skim, mouse to steer, V to dismount.")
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
		notice.emit("Approach a planet or plot a route in the atlas to land.")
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
	_travel_time = 0.0
	_travel_limit = clampf(global_position.distance_to(end)/_stat("ship_speed",48.0),1.1,6.0)
	velocity = Vector3.ZERO

func _cancel_transfer() -> void:
	_travel_body = -1
	_travel_time = 0
	_path.clear()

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
	_turn = lerpf(_turn, clampf(motion.x*.02,-1.0,1.0), .35)
	if mode == "hovercraft":
		_pitch = clampf(_pitch-motion.y*LOOK_SPEED,-1.05,.45)
		basis = (basis*Basis(Vector3.UP,-motion.x*LOOK_SPEED)).orthonormalized()
	elif mode == "shuttle":
		basis = (basis*Basis(Vector3.UP,-motion.x*LOOK_SPEED)*Basis(Vector3.RIGHT,-motion.y*LOOK_SPEED)).orthonormalized()
	else:
		_pitch = clampf(_pitch-motion.y*LOOK_SPEED,-1.53,1.53)
		basis = (basis*Basis(Vector3.UP,-motion.x*LOOK_SPEED)).orthonormalized()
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
			var up := _outward()
			_orient_to_up(up)
			if mode == "foot":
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
	var speed := STAND_SPEED*(1.52 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	var wish := basis.x*axes.x + basis.z*axes.y
	var tangent := velocity.slide(up)
	if grounded:
		tangent = tangent.move_toward(wish*speed,delta*32.0)
	elif not wish.is_zero_approx():
		# Air steering adds thrust and preserves lateral drift on release.
		var room := maxf(0.0,speed*1.7-tangent.dot(wish.normalized()))
		tangent += wish.normalized()*minf(delta*7.5,room)
	var lift := velocity.dot(up)
	var space := Input.is_physical_key_pressed(KEY_SPACE)
	if grounded and space and not _jump_held:
		lift = 4.6
		_jump_started = 0.0
	_jump_started = _jump_started+delta if space else 0.0
	_engine = 0.0
	if space and not _on_station and not grounded and _jump_started > .10 and fuel > .001:
		var duration := _stat("jet_capacity",6.5)
		var powered := minf(delta,fuel*.01*duration)
		lift += powered*(_stat("jet_force",17.0)+_jet_bonus)
		fuel = maxf(0.0,fuel-100.0*powered/duration)
		_engine = 1.0
	elif grounded and not space:
		fuel = minf(100.0,fuel+100.0*delta*_stat("jet_recharge",.85)/_stat("jet_capacity",6.5))
	_jump_held = space
	velocity = tangent+up*lift+gravity*delta
	var falling := velocity.dot(up)
	move_and_slide()
	var landed := is_on_floor()
	if landed and not _was_grounded and falling < -3.2:
		# Soft knees: a short dip and a little shake sell the weight of the suit.
		_land_dip = clampf(-falling*.018,.04,.22)
		add_shake(clampf(-falling*.025,.05,.35))
	_was_grounded = landed

func _confine_suit(up: Vector3) -> void:
	# Suit jets and the surface vehicle work inside a body's operating envelope.
	# Keeping body_id fixed while on foot also prevents interplanetary EVA shortcuts.
	var center: Vector3 = _system.call("center_of",body_id)
	var envelope := float(_system.call("radius_of",body_id)) + 18.0
	var distance := global_position.distance_to(center)
	if distance > envelope:
		global_position = center + up*envelope
		velocity -= up*maxf(0.0,velocity.dot(up))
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

func _drive(delta: float, axes: Vector2, gravity: Vector3, up: Vector3) -> void:
	var speed := _stat("hover_speed",4.1) + _drive_bonus
	var wish := basis.x*axes.x + basis.z*axes.y
	var tangent := velocity.slide(up).move_toward(wish*speed,delta*_stat("hover_accel",8.0))
	var target_height := _stat("hover_height",1.45)
	var lift := velocity.dot(up)
	# Bow, stern and side feelers bridge narrow excavations and detect a rising lip
	# before the hull hits it. Suspension seeks terrain clearance, never world Y.
	var direction := tangent.normalized() if tangent.length_squared() > .05 else -basis.z
	var probes := [Vector3.ZERO,direction*(1.0+tangent.length()*.12),-direction*.8,basis.x*.76,-basis.x*.76]
	var clearance := INF
	for offset: Vector3 in probes:
		var anchor := global_position+offset
		var hit := _ray(anchor+up*2.7,anchor-up*(target_height+5.0))
		if not hit.is_empty() and Vector3(hit.normal).dot(up) > .18:
			clearance = minf(clearance,(global_position-Vector3(hit.position)).dot(up))
	if clearance < INF:
		var desired_lift := clampf((target_height-clearance)*6.5,-7.0,9.5)
		lift = move_toward(lift,desired_lift,delta*43.0)
	else:
		lift = move_toward(lift,-7.0,delta*maxf(7.0,gravity.length()))
	velocity = tangent + up*lift
	move_and_slide()
	_hover_speed = velocity.slide(up).length()
	_engine = .22 + .78*clampf(_hover_speed/speed,0.0,1.0)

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
		velocity = velocity.move_toward(Vector3.ZERO,delta*speed*1.25)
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
	var target_fov := 76.0
	if mode == "shuttle":
		target_fov += minf(velocity.length()*.16,12.0)
	elif mode == "foot":
		target_fov += minf(velocity.slide(up_direction).length()*.33,3.4)
	camera.fov = lerpf(camera.fov,target_fov,1.0-exp(-delta*5.0))
	if mode != "foot":
		var full := Vector3(0,1.85,3.65) if mode == "hovercraft" else Vector3(0,1.7,5.8)
		var pivot := Vector3(0,.55,0)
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

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	if not is_inside_tree():
		return {}
	var query := PhysicsRayQueryParameters3D.create(a,b,1,[get_rid()])
	query.hit_from_inside = false
	return get_world_3d().direct_space_state.intersect_ray(query)

func target_hit(reach: float = 7.0) -> Dictionary:
	if _system == null or mode == "shuttle":
		return {}
	var origin := camera.global_position
	var extra := camera.position.length() if mode == "hovercraft" else 0.0
	var hit := _ray(origin,origin-camera.global_basis.z*(reach+extra))
	if mode == "hovercraft" and not hit.is_empty() and global_position.distance_to(Vector3(hit.position)) > reach+1.1:
		return {}
	return hit

func play_strike(heavy := false) -> void:
	_rig.swing(heavy)
	_sound.strike()
	add_shake(.55 if heavy else (.16 if mode == "hovercraft" else .12))

func serialize() -> Dictionary:
	var p := global_position
	var q := basis.get_rotation_quaternion()
	return {"position":[p.x,p.y,p.z],"rotation":[q.x,q.y,q.z,q.w],"velocity":[velocity.x,velocity.y,velocity.z],"pitch":_pitch,"fuel":fuel,"mode":mode,"body":body_id,"station":_on_station}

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
	global_position = saved_pos
	basis = Basis(q.normalized())
	velocity = Vector3.ZERO
	if momentum is Array and momentum.size()==3:
		var incoming := Vector3(float(momentum[0]),float(momentum[1]),float(momentum[2]))
		if incoming.is_finite():
			velocity = incoming.limit_length(250.0)
	fuel = clampf(float(data.get("fuel",100)),0,100)
	_pitch = clampf(float(data.get("pitch",-.18)),-1.53,1.53)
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
