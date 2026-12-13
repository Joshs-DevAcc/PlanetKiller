extends RefCounted
const Orbits = preload("res://solar/world/orbits.gd")


static func run(game, check: Callable) -> void:
	var world = game.world
	var original: Dictionary = game.snapshot()
	var lane_distance := 0.0
	var safe := true
	for id in Orbits.CROWN:
		var start: Vector3 = world.orbits.position_at(id,0.0)
		var speed := start.distance_to(world.orbits.position_at(id,1.0))
		safe = safe and speed > 0.05 and speed < 1.0
		safe = safe and absf(start.length()-world.orbits.position_at(id,789.0).length()) < 0.001
		safe = safe and start.distance_to(world.orbits.position_at(id,world.orbits.periods[id])) < 0.001
		safe = safe and start.length()-lane_distance > 50.0 and world.radius_of(Orbits.CROWN) > world.radius_of(id)
		lane_distance = start.length()
	check.call(safe,"eight slow, disjoint orbits close around a larger ninth world")

	var body := 1
	world.inherit_landing(body)
	var anchor: Vector3 = world.surface_point(body,Vector3.UP)
	var local: Vector3 = anchor-world.center_of(body)
	var site_at := anchor + Vector3.BACK
	game.extractors._add_site(site_at,body,0.65,{"iron":3},1.0,"",0)
	var site: Dictionary = game.extractors._sites[0]
	var net = game.outposts.network
	var inlet = game.outposts.place({"kind":"inlet","pose":Transform3D(Basis.IDENTITY,anchor),"body":body})
	game.outposts.place({"kind":"depot","pose":Transform3D(Basis.IDENTITY,anchor+Vector3.FORWARD*2.4),"body":body})
	net.step(0.51,game.outposts.pieces,game.extractors._sites)
	var rolling: bool = not net.lots.is_empty()
	var local_load := Vector3.ZERO
	if rolling: local_load = Vector3(net.lots[0].pos)-world.center_of(body)
	game.pilot.land_at(body)
	var boots: Vector3 = game.pilot.global_position - world.center_of(body)
	game.started = true
	game._physics_process(240.0)
	game.started = false
	var center: Vector3 = world.center_of(body)
	check.call(world.center_of(0) == Vector3.ZERO and world.bodies[body].global_position == center
			and world.decorations[body].global_position == center and world.debris[body].global_position == center
			and center.distance_to(anchor-local) > 10.0,"orbit time moves the physical world, scenery and debris while the home station stays above Vesper")
	check.call((game.pilot.global_position-center).distance_to(boots)<0.001 and (inlet.global_position-center).distance_to(local)<0.001
			and Vector3(site.pos).distance_to(inlet.global_position+Vector3.BACK)<0.001
			and net._near(site.pos).has(inlet.get_meta("site")),"boots, bore, intake and freight routing remain anchored after planets cross spatial cells")
	check.call(rolling and (Vector3(net.lots[0].pos)-center).distance_to(local_load)<0.001,"a moving world carries ore already halfway along its conveyor")
	var saved: Dictionary = game.snapshot()
	game.started = true
	for tick in 1500:
		game._physics_process(1.5)
	game.started = false
	var later_center: Vector3 = world.center_of(body)
	check.call(rolling and (Vector3(net.lots[0].pos)-later_center).distance_to(local_load)<0.001
			and (inlet.global_position-later_center).distance_to(local)<0.001,"a stopped belt holds its load within one millimetre through a full planetary revolution")
	game._load_state(saved)
	check.call(world.center_of(body) == center and game.outposts.pieces[0].global_position.distance_to(center+local)<0.001
			and game.pilot.global_position.distance_to(center+boots)<0.001,"loading a running expedition restores its orbital time, pilot and factory together")
	net.step(7.0,game.outposts.pieces,game.extractors._sites)
	check.call(game.outposts.pieces[1].get_meta("freight").get("iron",0)==3,"in-flight ore and the remaining bore hopper reach the stockpile after an orbital save and reload")
	var tree: SceneTree = world.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	var probe := PhysicsRayQueryParameters3D.create(center+Vector3.DOWN*50.0,center,1)
	var ground: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(probe)
	check.call(not ground.is_empty() and ground.collider.get_meta("solar_body",-1)==body,"a physics ray hits the travelling terrain collider at the resumed orbital position")
	game._load_state(original)
