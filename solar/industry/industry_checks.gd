extends RefCounted
const System = preload("res://solar/world/system.gd")
const Outposts = preload("res://solar/outposts.gd")
const Economy = preload("res://solar/economy/progression.gd")
const Operations = preload("res://solar/industry/operations.gd")
const Bores = preload("res://solar/economy/extractor.gd")

static func put(build, kind: String, pos: Vector3, planet := 0, axes := Basis.IDENTITY) -> StaticBody3D:
	return build.place({"kind":kind,"pose":Transform3D(axes,pos),"body":planet})

static func run(tree: SceneTree, check: Callable) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var world := System.new()
	view.add_child(world)
	var build := Outposts.new()
	view.add_child(build)
	build.world = world
	var state := Economy.new()
	build.network.economy = state
	var point := world.surface_point(0,Vector3.UP)
	var floor_plan := build.layout("floor",{"position":point,"normal":Vector3.UP},world.center_of(0),Vector3.FORWARD,0)
	var floor_piece := build.place(floor_plan)
	var center := floor_piece.global_position
	var stairs_plan := build.layout("stairs",{"collider":floor_piece,"position":center,"normal":Vector3.UP},world.center_of(0),Vector3.FORWARD,1)
	var stairs := build.place(stairs_plan)
	var landing := build.layout("ceiling",{"collider":stairs,"position":stairs.global_transform*Vector3(0,2.4,-1.2),"normal":Vector3.UP},world.center_of(0),Vector3.FORWARD,0)
	check.call(stairs.global_basis.z.dot(floor_piece.global_basis.x) > .99 and absf(landing.pose.origin.y-center.y-2.63)<.01,"quarter-turn stairs snap onto a foundation and reach an upper deck")
	var upstairs := build.place(landing)
	check.call(build.reclaim(floor_piece).is_empty(),"reclaim protects occupied support sockets")
	world.mine(0,point,3.5)
	build.validate_supports()
	check.call(floor_piece not in build.pieces and stairs not in build.pieces and upstairs not in build.pieces,"mining a foundation detaches the whole unsupported assembly")

	# An elevated test line lets us inspect topology independently of terrain geometry.
	var start := Vector3(0,32,0)
	var inlet := put(build,"inlet",start)
	var belt := put(build,"belt",start+Vector3.FORWARD*2.8)
	var filter := put(build,"filter",start+Vector3.FORWARD*5.6)
	var collector := put(build,"collector",start+Vector3.FORWARD*8.4)
	var depot := put(build,"depot",start+Vector3.FORWARD*11.2)
	filter.set_meta("filter","iron")
	var inputs := [{"pos":start+Vector3.RIGHT,"body":0,"hopper":{"iron":7,"stone":3}},{"pos":start+Vector3.LEFT,"body":0,"hopper":{"iron":3}}]
	var network = build.network
	network.dispatch(build.pieces,inputs)
	check.call(depot.get_meta("freight").get("iron",0)==2 and inputs[0].hopper.stone==3,"two drills share the belt's two-unit throughput and the assay filter blocks stone")
	network.dispatch(build.pieces,inputs)
	check.call(inputs[1].hopper.iron==1 and depot.get_meta("freight").iron==4,"a second bore gets its turn on a congested feeder")
	depot.get_meta("deposited")["stone"] = network.capacity()-5
	network.dispatch(build.pieces,inputs)
	check.call(depot.get_meta("freight").iron==5 and network.free_space(depot)==0,"a nearly full stockpile accepts its last unit without spilling or duplicating ore")
	var held := inputs.duplicate(true)
	network.dispatch(build.pieces,inputs)
	check.call(inputs==held and depot.get_meta("status")=="Stockpile full","full storage backpressures the entire upstream network")
	check.call(state.metric("freight_units")==5,"specialist freight progress counts only resources that reached the stockpile")
	var saved := build.serialize()
	build.restore(saved)
	check.call(build.serialize()==saved,"filters, stockpiles, sockets and stable machine IDs round trip")
	depot = build.sites[depot.get_meta("site")]
	collector = build.sites[collector.get_meta("site")]
	belt = build.sites[belt.get_meta("site")]
	filter = build.sites[filter.get_meta("site")]
	inlet = build.sites[inlet.get_meta("site")]
	depot.get_meta("deposited").clear()
	build.reclaim(belt)
	network.dispatch(build.pieces,inputs)
	check.call(inputs==held and inlet.get_meta("status").begins_with("No route"),"reclaiming a belt breaks its line and preserves buffered ore")
	belt = put(build,"belt",start+Vector3.FORWARD*2.8,0,Basis(Vector3.UP,PI))
	network.dispatch(build.pieces,inputs)
	check.call(inputs==held,"a backwards belt cannot export against its arrow")
	build.reclaim(belt)
	put(build,"junction",start+Vector3.FORWARD*2.8)
	filter.set_meta("filter","")
	network.dispatch(build.pieces,inputs)
	check.call(depot.get_meta("freight").get("stone",0)==3,"reconnecting a junction and opening its filter resumes mixed ore export")
	check.call(build.reclaim(depot).is_empty(),"stockpiles containing resources must be emptied before reclamation")

	build.storage_transfer(depot,state,false)
	var xp: int = state.xp
	var cargo: Dictionary = state.cargo.duplicate()
	build.storage_transfer(depot,state,true)
	build.storage_transfer(depot,state,false)
	check.call(state.xp==xp and state.cargo==cargo,"redeposit and withdrawal preserve previously assayed cargo without awarding XP twice")
	var before: int = state.items.floor
	state.cargo.clear()
	depot.get_meta("deposited")["stone"]=3
	var ops := Operations.new()
	var receipt := ops.bench_craft(state,[depot],"floor")
	check.call(receipt != "Unavailable" and state.items.floor==before+2 and depot.get_meta("deposited").is_empty() and state.cargo.is_empty(),"field workshop crafts against adjacent stock without putting excess ore in the backpack")
	check.call(ops.bench_craft(state,[depot],"floor")=="Unavailable" and state.items.floor==before+2,"unfunded field fabrication cannot consume inventory")
	check.call(network.port_accepts("splitter",Vector3.RIGHT,true) and not network.port_accepts("splitter",Vector3.RIGHT,false) and network.port_accepts("merger",Vector3.RIGHT,false) and not network.port_accepts("merger",Vector3.RIGHT,true),"splitters and mergers expose opposite side ports")
	var pad_a := put(build,"teleporter",world.surface_point(0,Vector3.FORWARD)+Vector3.UP*4)
	var pad_b := put(build,"teleporter",world.surface_point(1,Vector3.UP)+Vector3.UP*2,1)
	check.call(build.destinations(pad_a).is_empty(),"a locked remote pad cannot bypass initial route progression")
	world.inherit_landing(1)
	for i in 3: await tree.physics_frame
	check.call(build.destinations(pad_a).size()==1 and not build.arrival(pad_a,pad_b.get_meta("site")).is_empty(),"two permitted bases advertise a clear, exact pad arrival")
	var wall := put(build,"bulkhead",pad_b.global_position+Vector3.UP*.26,1)
	for i in 3: await tree.physics_frame
	check.call(build.arrival(pad_a,pad_b.get_meta("site")).is_empty(),"an obstructed arrival cannot move the pilot")
	build.reclaim(wall)
	build.retire_body(1)
	check.call(build.destinations(pad_a).is_empty(),"retiring a destination immediately removes it from the phase network")
	# Use the real bore physics, inventory and transport path together.
	var rigs := Bores.new()
	view.add_child(rigs)
	rigs.outposts = build
	rigs.setup(world,state)
	rigs.set_active(true)
	var surface := world.surface_point(0,Vector3.RIGHT)
	rigs._add_site(surface,0,1.2,{},0.1,"",0)
	var frame := Basis.looking_at(Vector3.FORWARD,Vector3.RIGHT)
	var foot := surface + Vector3.UP*1.6
	put(build,"inlet",foot,0,frame)
	put(build,"collector",foot+Vector3.FORWARD*2.8,0,frame)
	var central := put(build,"depot",foot+Vector3.FORWARD*5.6,0,frame)
	var prior := world.bodies[0].remaining
	for i in 12: rigs._physics_process(4.0)
	var yield_count: int = network.quantity(central.get_meta("freight"))
	var in_bore: int = network.quantity(rigs.serialize()[0].hopper)
	check.call(yield_count>0 and prior-world.bodies[0].remaining==yield_count+in_bore,"finite ore cut by a running ground drill reaches a base with exact mass conservation")
	# A sizeable installation uses one shared visual mesh per fitting type and
	# builds its spatial graph once. Time the rebuild separately from dispatch.
	var branch_count := 8
	var length := 40
	var loads := []
	var vaults := []
	for lane in branch_count:
		var origin := Vector3(0,100+lane*7,0)
		put(build,"inlet",origin)
		loads.append({"pos":origin+Vector3.RIGHT,"body":0,"hopper":{"copper":40}})
		for i in length: put(build,"belt",origin+Vector3.FORWARD*2.8*(i+1))
		put(build,"collector",origin+Vector3.FORWARD*2.8*(length+1))
		vaults.append(put(build,"depot",origin+Vector3.FORWARD*2.8*(length+2)))
	var begin := Time.get_ticks_usec()
	network.rebuild(build.pieces)
	var build_us := Time.get_ticks_usec()-begin
	begin = Time.get_ticks_usec()
	for i in 10: network.dispatch(build.pieces,loads)
	var dispatch_us := Time.get_ticks_usec()-begin
	var delivered := true
	for depot_piece in vaults: delivered = delivered and int(depot_piece.get_meta("freight").get("copper",0))==20
	check.call(delivered,"eight 40-belt lines simultaneously export at their two-unit limit")
	print("  freight benchmark · %d fittings · rebuild %.1f ms · steady one-second dispatch %.2f ms" % [network.nodes.size(),build_us/1000.0,dispatch_us/10000.0])
	view.queue_free()
	await tree.process_frame
