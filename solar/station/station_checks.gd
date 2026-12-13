extends RefCounted

static func run(station, check: Callable) -> void:
	await station.get_tree().physics_frame
	await station.get_tree().physics_frame
	var up: Vector3 = station.deck_up()
	var spawn: Vector3 = station.spawn_point()
	var space: PhysicsDirectSpaceState3D = station.get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(spawn+up*0.2,spawn-up*2.0,1))
	check.call(not floor_hit.is_empty() and floor_hit.normal.dot(up)>0.999 and station.contains(spawn),"station spawn is above a solid correctly oriented deck")
	check.call(not station.buildable_hit(floor_hit),"new structures leave the station spawn aisle clear")
	for side in [-1,1]:
		var pad: Vector3 = station.to_global(Vector3(side*4.0,0,4.0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pad+up*2.4,pad-up*1.0,1))
		check.call(station.buildable_hit(hit),"customizable station bay %s accepts construction" % side)
	check.call(not station.can_build_at(station.to_global(Vector3(1.5,2.45,4.0))) and not station.can_build_at(station.docking_point()),"snapped upper-level pieces preserve the dock and its open aisle")
	for kind: String in station.CONSOLES:
		var pos: Vector3 = station.CONSOLES[kind]
		var point: Vector3 = station.to_global(pos+Vector3(0,1.1,0))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(point+station.global_basis.z*1.3,point,1))
		check.call(station.terminal_kind(hit.get("collider")) == kind and not station.buildable_hit(hit),"station %s terminal responds to an interaction ray" % kind)
	var view: Transform3D = station.spawn_transform()
	var eye := view.origin + up*0.59
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,eye-(view.basis.z+up*0.081).normalized()*4.3,1))
	check.call(station.terminal_kind(hit.get("collider")) == "deploy","the first view gives the pilot a reachable launch console")
	var rim: Vector3 = station.to_global(Vector3(0,1,-6.0))
	check.call(not space.intersect_ray(PhysicsRayQueryParameters3D.create(rim,rim-station.global_basis.z*1.5,1)).is_empty(),"the forward observation gallery has a physical window guard")
	var berth: Vector3 = station.docking_point()
	var berth_probe := PhysicsRayQueryParameters3D.create(berth-up*1.0,berth+up*1.0,1)
	check.call(not station.contains(berth) and space.intersect_ray(berth_probe).is_empty(),"the shuttle arrival clears the station collar")
