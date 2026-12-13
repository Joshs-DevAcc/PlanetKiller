extends RefCounted
## Exercise the physical inputs that distinguish a jump, powered flight, and hovercraft travel.

static func run(tree: SceneTree, pilot, economy, check: Callable) -> void:
	_check_tool_strokes(check)
	_check_flight_rig(pilot._rig,check)
	var start: Dictionary = pilot.serialize()
	var prior_economy: Dictionary = economy.serialize()
	var ground_height: float = pilot.altitude()
	pilot._pitch = 1.48
	pilot._apply_mouse()
	_key(KEY_SPACE, true)
	for frame in 64:
		await tree.physics_frame
	_key(KEY_SPACE, false)
	var used_fuel: float = pilot.fuel
	check.call(pilot.altitude() > ground_height + 1.0 and used_fuel < 98.0, "holding Space while looking up climbs smoothly and consumes fuel")
	pilot._pitch = 0.0
	pilot._apply_mouse()
	var forward_burst: Vector3 = -pilot.camera.global_basis.z
	var start_burst: Vector3 = pilot.global_position
	var start_speed: float = pilot.velocity.length()
	_key(KEY_SPACE, true)
	for frame in 48:
		await tree.physics_frame
	_key(KEY_SPACE, false)
	check.call((pilot.global_position - start_burst).dot(forward_burst) > 0.5 and pilot.velocity.length() <= maxf(start_speed, economy.stat("jet_speed")) + 0.5, "looking along the horizon carries the suit forward at a bounded speed")
	for frame in 270:
		await tree.physics_frame
		if pilot.is_on_floor() and pilot.fuel > used_fuel + 1.5:
			break
	check.call(pilot.is_on_floor() and pilot.fuel > used_fuel + 1.0, "local gravity returns the pilot and ground contact recharges the pack")
	check.call(not pilot.engage_hovercraft(), "a starter pilot cannot deploy an unbuilt hovercraft")
	pilot.set_gear(economy.tool_id(), 0.0, 0.0, true)
	check.call(pilot.engage_hovercraft(), "a pilot with a hovercraft can deploy it")
	var parked: Vector3 = pilot.global_position
	var forward: Vector3 = -pilot.basis.z
	var up: Vector3 = pilot.basis.y
	var planet: int = pilot.body_id
	var lip_point: Vector3 = pilot._system.surface_point(planet,parked+forward*2.5-pilot._system.center_of(planet))
	var lip := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var ridge := BoxShape3D.new()
	ridge.size = Vector3(5.0,1.08,.40)
	collision.shape = ridge
	lip.add_child(collision)
	pilot.get_parent().add_child(lip)
	lip.global_transform = Transform3D(pilot.global_basis,lip_point+up*.52)
	_key(KEY_W, true)
	for frame in 120:
		await tree.physics_frame
	_key(KEY_W, false)
	check.call((pilot.global_position-lip.global_position).dot(forward)>1.0 and not pilot.is_on_floor(), "the skimmer climbs across a raised metre-high ledge on curved ground")
	lip.free()
	var hold: Vector3 = pilot.global_position
	_key(KEY_SPACE,true)
	for n in 45:
		await tree.physics_frame
	_key(KEY_SPACE,false)
	var raised: Vector3 = pilot.global_position
	check.call((raised - hold).dot(up) > 0.8 and not pilot.launch_shuttle(), "holding Space lifts the Skimrunner without granting orbital travel")
	_key(KEY_CTRL, true)
	for frame in 43:
		await tree.physics_frame
	_key(KEY_CTRL, false)
	check.call((raised - pilot.global_position).dot(up) > .75, "Ctrl descends toward the excavated surface")
	var parked_pose: Transform3D = pilot.global_transform
	var center: Vector3 = pilot._system.center_of(planet)
	var old_up: Vector3 = pilot.basis.y
	for offset: float in [.5, .0, -.5]:
		pilot.global_position = center + old_up * offset
		pilot._orient_to_up(pilot._surface_up(1.0 / 60.0))
	check.call(pilot.basis.is_finite() and old_up.dot(pilot.basis.y) > .999, "crossing the core retains the previous skid and camera frame")
	pilot.global_position = center - old_up * pilot._system.radius_of(planet)
	var next_up: Vector3 = pilot._surface_up(1.0 / 60.0)
	check.call(old_up.angle_to(next_up) < .03, "the vehicle begins opposite-hemisphere realignment with a bounded turn")
	pilot.global_transform = parked_pose
	_check_mixer(pilot, check)
	pilot.engage_hovercraft()
	await _check_excavated_landing(tree, pilot, check)
	pilot.restore(start)
	economy.restore(prior_economy)
	pilot.set_stats(economy)
	for frame in 3:
		await tree.physics_frame

static func _check_tool_strokes(check: Callable) -> void:
	var mount := Node3D.new()
	var head := Node3D.new()
	mount.add_child(head)
	var motion := preload("res://solar/pilot/fieldworks/tool_motion.gd").new()
	var dt := 1.0/120.0
	for id: String in ["pick","alloy_pick"]:
		for i in 90:
			motion.apply(mount,head,id,dt,3.0,false,0,0,0,true,0)
		var lift: Vector3 = motion.LIFT_TIP
		var tip: Vector3 = mount.transform * motion.PICK_TIP
		var max_side := absf(tip.x)
		for i in ceili(motion.contact_time(id)/dt)+1:
			motion.apply(mount,head,id,dt,i*dt,false,0,0,0,true,0)
			tip = mount.transform * motion.PICK_TIP
			max_side = maxf(max_side,absf(tip.x))
		check.call(tip.distance_to(motion.CONTACT_TIP)<.004 and lift.z-tip.z>3.0*max_side,
			"the %s drives its sharp point forward in a narrow plane through the reticle" % id)
		# The point lands on the struck face at whatever distance it is in reach.
		var landed := true
		for distance: float in [.75,1.0,1.3,4.0]:
			for i in 90:
				motion.apply(mount,head,id,dt,3.0,false,0,0,0,true,0)
			motion.contact_depth = motion.depth_for(distance)
			for i in ceili(motion.contact_time(id)/dt)+1:
				motion.apply(mount,head,id,dt,i*dt,false,0,0,0,true,0)
			tip = mount.transform * motion.PICK_TIP
			var expected := minf(distance-.015,motion.FURTHEST_CONTACT)
			landed = landed and absf(tip.x)<.004 and absf(tip.y)<.004 and absf(-tip.z-expected)<.006
		motion.contact_depth = -motion.CONTACT_TIP.z
		check.call(landed,"the %s point lands on the reticle at the depth of the struck face" % id)
	var runner := preload("res://solar/pilot/fieldworks/tool_motion.gd").new()
	for i in 60:
		runner.apply(mount,head,"pick",dt,3.0,false,0,0,8.0,true,0)
	var low := mount.position.y
	for i in 60:
		runner.apply(mount,head,"pick",dt,3.0,false,0,0,3.0,true,0)
	check.call(low < mount.position.y-.04,"sprinting carries the pick low and clears the view")
	for id: String in ["auger_drill","bore_drill","industrial_drill","prism_drill","laser_drill","plasma_drill","resonance_drill"]:
		for i in 120:
			motion.apply(mount,head,id,dt,5.0,false,0,0,0,true,0)
		var idle := absf(motion.spindle_speed)
		var angle := head.rotation.z
		motion.apply(mount,head,id,dt,5.0,false,0,0,0,true,0)
		var rotating := absf(angle_difference(angle,head.rotation.z))>.005
		for i in 36:
			motion.apply(mount,head,id,dt,i*dt,false,1,0,0,true,0)
		check.call(rotating and idle>1.0 and absf(motion.spindle_speed)>idle*1.8,
			"the %s spins continuously at idle and accelerates under load" % id)
	mount.free()

static func _check_flight_rig(rig, check: Callable) -> void:
	rig.set_mode("hovercraft")
	rig.ground_clearance = 1.35
	rig.lean = Vector2(-.12,-.24)
	for i in 35:
		rig.animate(1.0/60.0,4.0,false,.8,.04)
	var left: Node3D = rig.impellers[0].get_parent_node_3d()
	var right: Node3D = rig.impellers[2].get_parent_node_3d()
	check.call(absf(left.rotation.x)>.10 and absf(left.position.y-right.position.y)>.045 and rig.wash.emitting,
		"Skimrunner fan pods vector and share lift independently close to the ground")
	rig.ground_clearance = INF
	rig.animate(1.0/60.0,4.0,false,.8,.04)
	check.call(not rig.wash.emitting,"fan wash stops when the suspension has no nearby ground echo")
	rig.set_mode("shuttle")
	rig.lean = Vector2(0,.33)
	var plume: Node3D = rig.exhaust[0]
	var lip := plume.position
	for i in 40:
		rig.animate(1.0/60.0,30,false,.8,0)
	var lit := plume.visible and plume.scale.y>.65
	var rudders := signf(rig.elevons[0].rotation.x) != signf(rig.elevons[1].rotation.x)
	for i in 75:
		rig.animate(1.0/60.0,30,false,0.0,0)
	check.call(lit and rudders and not plume.visible and plume.position == lip,
		"shuttle steering deflects opposite wing tabs and the plume spools down at its nozzle")
	rig.lean = Vector2.ZERO
	rig.set_mode("foot")

static func _check_mixer(pilot, check: Callable) -> void:
	var mixer = pilot.get_node("/root/Sfx")
	mixer.play("drill")
	mixer.play("drill")
	var strikes := 0
	for p: AudioStreamPlayer in mixer._players:
		if p.playing and p.bus == "Machinery":
			strikes += 1
			check.call(p.stream.loop_mode == AudioStreamWAV.LOOP_DISABLED and p.volume_db <= -16.0, "a drill contact uses a quiet finite envelope")
	check.call(strikes == 1, "repeated drill contacts share the machinery voice budget")
	mixer.play_loop("drill")
	mixer._process(.05)
	var motor: AudioStreamPlayer = mixer._loops["drill"].player
	var running_db := motor.volume_db
	mixer.stop_loop("drill")
	mixer._process(.02)
	check.call(motor.volume_db < running_db and not mixer.is_looping("drill"), "releasing a continuous drill starts its fade immediately")
	mixer._process(1.0)
	check.call(not mixer._loops.has("drill") and pilot._sound._motor.bus == "Vehicles", "the faded drill is released and flight audio has a separate mixer")

static func _check_excavated_landing(tree: SceneTree, pilot, check: Callable) -> void:
	var world = pilot._system
	var before: Dictionary = world.serialize()
	var planet := 1
	var center: Vector3 = world.center_of(planet)
	var radius: float = world.radius_of(planet)
	pilot.launch_shuttle()
	check.call(not pilot.land_at(planet) and not pilot.dispatch_to(planet), "the early shuttle cannot route or land on a locked world")
	pilot.global_position = center + Vector3.UP*(radius + 2.0)
	pilot._respect_landing_zones()
	check.call(pilot.global_position.distance_to(center) >= radius+8.9, "manual flight is kept above an unlicensed planet")
	world.inherit_landing(planet)
	pilot.global_position = center + Vector3.UP*(radius + 9.0)
	# Cut past the center but leave a far wall that a naive radial ray could hit.
	# Varied world sizes: enough cuts to pass the centre of a larger Rime too.
	for i in range(ceili((radius+1.0)/3.6)+1):
		world.mine(planet, center + Vector3.UP*(radius+1.0-i*3.6), 3.5)
	var shaft_hit: Vector3 = world.surface_point(planet,Vector3.UP) - center
	var landed: bool = pilot.land_at(planet)
	check.call(shaft_hit.y < 0.0 and landed and pilot.global_position.y > center.y + radius*0.55,
		"assisted landing diverts from a through-center shaft to an intact nearby ledge")
	# The far end of the landing-test shaft depends on the seeded planet radius.
	# Open a measured cavern so both physics engines start without a floor echo.
	world.mine(planet, center - Vector3.UP * 3.0, 8.0)
	await _check_core_controls(tree, pilot, center, check)
	var said: Array[String] = []
	var listen := func(line: String) -> void: said.append(line)
	pilot.notice.connect(listen)
	pilot.launch_shuttle()
	pilot.notice.disconnect(listen)
	check.call(not said.is_empty() and "star chart" in said[-1] and not ("atlas" in said[-1]), "launching names the star chart and its key, not the atlas contract (%s)" % str(said))
	var in_orbit: Transform3D = pilot.global_transform
	world.mine(planet, center, radius*2.2)
	check.call(not pilot.land_at(planet) and pilot.mode == "shuttle" and pilot.global_transform == in_orbit,
		"an entirely mined-out planet leaves the shuttle in flight when landing is requested")
	world.restore(before)

static func _check_core_controls(tree: SceneTree, pilot, center: Vector3, check: Callable) -> void:
	var original: Dictionary = pilot.serialize()
	pilot.global_transform = Transform3D(Basis.IDENTITY, center + Vector3.UP * .6)
	pilot.velocity = Vector3.ZERO
	pilot._change_mode("hovercraft")
	pilot._pitch = 0
	pilot._look_pending = Vector2(0,PI/2.0/pilot.LOOK_SPEED)
	pilot._apply_mouse()
	check.call((-pilot.camera.global_basis.z).dot(-pilot.basis.y) > .999,"hovercraft mouse aim reaches directly beneath the hull")
	pilot._update_camera(.1)
	check.call(not pilot._rig.hull_meshes[0].visible,"the roof clears the downward mining sight")
	pilot._pitch = 0
	pilot._apply_mouse()
	pilot._update_camera(.1)
	check.call(pilot._rig.hull_meshes[0].visible,"returning to forward flight restores the Skimrunner hull")
	pilot._pitch = -PI/2
	pilot._look_pending = Vector2(0,TAU/pilot.LOOK_SPEED)
	pilot._apply_mouse()
	check.call(absf(pilot._pitch+PI/2) < .001,"vertical hovercraft orbit completes a full revolution")
	_key(KEY_CTRL, true)
	for frame in 41:
		await tree.physics_frame
	_key(KEY_CTRL, false)
	check.call(pilot.global_position.y < center.y - .6 and pilot.basis.y.dot(Vector3.UP) > .99,
		"a piloted hovercraft descends through an excavated core without inverting")
	for frame in 30:
		await tree.physics_frame
	check.call(pilot.velocity.length() < .2, "without a ground return the hovercraft brakes and holds its level")
	pilot._change_mode("foot")
	pilot._pitch = -1.48
	pilot._apply_mouse()
	var start: Vector3 = pilot.global_position
	_key(KEY_SPACE, true)
	for frame in 43:
		await tree.physics_frame
	_key(KEY_SPACE, false)
	check.call(pilot.global_position.y < start.y - .5 and pilot.velocity.length() <= 7.0,
		"a suit aimed down the excavated shaft burns toward the target at controlled speed")
	var box := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(2.0, .20, 2.0)
	collider.shape = slab
	box.add_child(collider)
	pilot.get_parent().add_child(box)
	pilot.velocity = Vector3.ZERO
	box.global_position = pilot.global_position + Vector3.UP * 1.12
	await tree.physics_frame
	check.call(pilot._safe_speed(Vector3.UP, 6.2, 14.0) < 2.3, "an overhead slab inside the stopping distance restricts upward thrust")
	box.free()
	pilot.restore(original)

static func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()
