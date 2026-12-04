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
	network.step(1.0,build.pieces,inputs)
	check.call(network.lots.size()==2 and depot.get_meta("freight").is_empty() and inputs[0].hopper.stone==3,"two actual ore parcels leave the hoppers before any stockpile or commission credit")
	check.call(inputs[0].hopper.iron==6 and inputs[1].hopper.iron==2 and state.metric("freight_units")==0,"two bores alternate at a shared intake while the assay filter keeps stone in the hopper")
	var first_pos: Vector3 = network.lots[0].pos
	network.step(.25,build.pieces,inputs)
	check.call(first_pos.distance_to(network.lots[0].pos)>.05,"a freight parcel moves between the bore and intake during a subsecond update")
	depot.get_meta("deposited")["stone"] = network.capacity()-5
	check.call(network.free_space(depot)==3,"two in-flight units reserve their destination against a manual deposit")
	var saved := build.serialize()
	var traffic: Dictionary = network.serialize()
	build.restore(saved)
	network.restore(traffic)
	network.step(0,build.pieces,inputs)
	check.call(build.serialize()==saved and network.serialize()==traffic,"fittings, filters, stockpiles and the exact positions of paid freight round trip during delivery")
	depot = build.sites[depot.get_meta("site")]
	collector = build.sites[collector.get_meta("site")]
	belt = build.sites[belt.get_meta("site")]
	filter = build.sites[filter.get_meta("site")]
	inlet = build.sites[inlet.get_meta("site")]
	network.step(14.0,build.pieces,inputs)
	check.call(depot.get_meta("freight").get("iron")==5 and network.free_space(depot)==0 and network.lots.is_empty(),"a nearly full stockpile receives exactly five units and all remaining ore stays in the hoppers")
	var held := inputs.duplicate(true)
	network.step(1.0,build.pieces,inputs)
	check.call(inputs==held and depot.get_meta("status")=="Stockpile full","full storage backpressures the entire upstream network")
	check.call(state.metric("freight_units")==5,"only five completed freight deliveries count towards the commission")
	depot.get_meta("deposited").clear()
	build.reclaim(belt)
	network.step(1.0,build.pieces,inputs)
	check.call(inputs==held and inlet.get_meta("status").begins_with("No route"),"reclaiming a belt breaks its line and preserves buffered ore")
	belt = put(build,"belt",start+Vector3.FORWARD*2.8,0,Basis(Vector3.UP,PI))
	network.step(1.0,build.pieces,inputs)
	check.call(inputs==held,"a backwards belt cannot export against its arrow")
	build.reclaim(belt)
	put(build,"junction",start+Vector3.FORWARD*2.8)
	filter.set_meta("filter","")
	network.step(12.0,build.pieces,inputs)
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
	var riding := 0
	for lot in network.lots: riding += int(lot.amount)
	check.call(yield_count>0 and prior-world.bodies[0].remaining==yield_count+in_bore+riding,"finite ore from a working ground drill is accounted for on belts, in the hopper and in delivered freight")
	_routes_and_recovery(build,state,check)
	_manual_feed(build,state,check)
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
	network.step(10.0,build.pieces,loads)
	var dispatch_us := Time.get_ticks_usec()-begin
	var traveling := 0
	for lot in network.lots:
		if lot.ore == "copper": traveling += lot.amount
	check.call(traveling==160 and vaults[0].get_meta("freight").is_empty(),"eight 40-belt lines each carry 20 physical copper units after ten seconds of travel")
	network.step(56.0,build.pieces,loads)
	var delivered := true
	for stockpile in vaults: delivered = delivered and int(stockpile.get_meta("freight").get("copper",0))==40
	check.call(delivered and network.lots.is_empty(),"all 320 units arrive at their selected stockpiles after crossing 40 segments")
	print("  freight benchmark · %d fittings · rebuild %.1f ms · admission and transport %.2f ms/s" % [network.nodes.size(),build_us/1000.0,dispatch_us/10000.0])
	view.queue_free()
	await tree.process_frame

static func _routes_and_recovery(build, state, check: Callable) -> void:
	var network = build.network
	var origin := Vector3(0,240,0)
	put(build,"inlet",origin)
	var split := origin+Vector3.FORWARD*2.8
	put(build,"splitter",split)
	var short_bin := put(build,"depot",split+Vector3.RIGHT*2.8)
	put(build,"belt",split+Vector3.FORWARD*2.8)
	var long_bin := put(build,"depot",split+Vector3.FORWARD*5.6)
	var source := {"pos":origin,"body":0,"hopper":{"quartz":8}}
	network.step(12.0,build.pieces,[source])
	check.call(short_bin.get_meta("freight").get("quartz",0)==4 and long_bin.get_meta("freight").get("quartz",0)==4,"a splitter alternates between a short branch and a longer viable branch")
	short_bin.get_meta("deposited")["stone"] = network.capacity()-4
	source.hopper["gold"] = 2
	network.step(8.0,build.pieces,[source])
	check.call(long_bin.get_meta("freight").get("gold",0)==2 and not short_bin.get_meta("freight").has("gold"),"a full split branch yields its turns to the open branch")

	origin = Vector3(0,260,0)
	var inlet := put(build,"inlet",origin)
	var belt := put(build,"belt",origin+Vector3.FORWARD*2.8)
	var stock := put(build,"depot",origin+Vector3.FORWARD*5.6)
	source = {"pos":origin,"body":0,"hopper":{"iron":1}}
	network.step(.5,build.pieces,[source])
	build.reclaim(belt)
	network.step(0,build.pieces,[source])
	check.call(source.hopper.get("iron")==1 and network.lots.is_empty() and network.free_space(stock)==network.capacity(),"removing the next belt returns paid ore to its originating hopper and releases stockpile space")
	belt = put(build,"belt",origin+Vector3.FORWARD*2.8)
	network.step(.5,build.pieces,[source])
	build.reclaim(belt)
	network.step(0,build.pieces,[])
	var freight_before: int = state.metric("freight_units")
	var restored: Dictionary = network.serialize()
	network.restore(restored)
	var recovered: int = network.recover_salvage(0)
	check.call(recovered==1 and network.salvage_count(0)==0 and state.metric("freight_units")==freight_before,"a disappeared bore leaves its interrupted ore in saved local recovery, available exactly once")
	# A bore can make another cut between release and a later belt failure.
	belt = put(build,"belt",origin+Vector3.FORWARD*2.8)
	source.hopper = {"iron":1}
	network.step(.5,build.pieces,[source])
	source.hopper = {"stone":int(state.stat("bore_capacity"))}
	build.reclaim(belt)
	network.step(0,build.pieces,[source])
	check.call(network.quantity(source.hopper)==int(state.stat("bore_capacity")) and network.recover_salvage(0)==1,"a refilled bore keeps its physical hopper limit and makes every interrupted unit recoverable")
	# A genuine bearings upgrade shortens transit time without admitting more
	# parcels per second. Compare the same saved lot against the same terrain.
	belt = put(build,"belt",origin+Vector3.FORWARD*2.8)
	source.hopper = {"iron":3}
	network.step(.5,build.pieces,[source])
	var snapshot: Dictionary = network.serialize()
	var origin_pos: Vector3 = network.lots[0].pos
	var carry: Dictionary = source.hopper.duplicate()
	network.step(.2,build.pieces,[source])
	var standard := origin_pos.distance_to(network.lots[0].pos)
	network.restore(snapshot)
	source.hopper = carry
	var previous: Dictionary = state.serialize()
	var trained := previous.duplicate(true)
	trained.research = {"freight_network":true,"belt_bearings":true}
	state.restore(trained)
	network.step(.2,build.pieces,[source])
	var bearing := origin_pos.distance_to(network.lots[0].pos)
	check.call(bearing>standard*1.2 and network.lots.size()==1 and source.hopper==carry,"Precision belt bearings move a real ore parcel farther before the next dispatch")
	state.restore(previous)
	network.step(8.0,build.pieces,[source])
	check.call(stock.get_meta("freight").get("iron",0)==3 and network.lots.is_empty(),"restoring the original drive still delivers every test parcel")

static func _manual_feed(build, state, check: Callable) -> void:
	var network = build.network
	var origin := Vector3(0,280,0)
	var intake := put(build,"inlet",origin)
	var belt := put(build,"belt",origin+Vector3.FORWARD*2.8)
	var filter := put(build,"filter",origin+Vector3.FORWARD*5.6)
	var stock := put(build,"depot",origin+Vector3.FORWARD*8.4)
	filter.set_meta("filter","iron")
	stock.get_meta("deposited")["stone"] = network.capacity()-3
	state.cargo = {"iron":20,"stone":4}
	var credit: int = state.metric("freight_units")
	var xp: int = state.xp
	var loaded: int = network.load_backpack(intake,build.pieces)
	check.call(loaded==3 and state.cargo=={"iron":17,"stone":4} and network.free_space(stock)==0,"manual intake accepts only filtered ore with real destination space and leaves the remainder in the backpack")
	network.step(.5,build.pieces,[])
	check.call(network.lots.size()==1 and network.lots[0].assayed and network.waiting_at(intake.get_meta("site"))==2,"hand-mined ore enters the visible conveyor at the actual line rate")
	var transfer: Dictionary = network.serialize()
	network.restore(transfer)
	network.step(0,build.pieces,[])
	check.call(network.serialize()==transfer and network.free_space(stock)==0,"an in-flight and two queued backpack units retain identity and reservations after loading")
	network.step(8.0,build.pieces,[])
	check.call(stock.get_meta("deposited").get("iron",0)==3 and stock.get_meta("freight").is_empty() and state.metric("freight_units")==credit and state.xp==xp,"hand-mined ore arrives in the assayed storage compartment and earns zero duplicate rewards")
	stock.get_meta("deposited").erase("stone")
	build.storage_transfer(stock,state,false)
	check.call(state.cargo=={"iron":20,"stone":4} and state.xp==xp,"withdrawing the delivered hand-mined ore restores the original personal stack with no extra XP")

	loaded = network.load_backpack(intake,build.pieces)
	check.call(loaded==16 and network.waiting_at(intake.get_meta("site"))==16 and state.cargo.iron==4,"an intake has a 16-unit manual buffer even when more stockpile space is available")
	network.step(.5,build.pieces,[])
	build.reclaim(belt)
	network.step(0,build.pieces,[])
	var recovered: int = network.recover_salvage(0)
	check.call(recovered==16 and state.cargo.iron==20 and state.xp==xp and network.lots.is_empty() and network.free_space(stock)==network.capacity(),"a broken manual route returns every queued and traveling assayed unit through local recovery")
	belt = put(build,"belt",origin+Vector3.FORWARD*2.8)
	state.cargo = {"iron":4}
	network.load_backpack(intake,build.pieces)
	var bore := {"pos":origin+Vector3.LEFT,"body":0,"hopper":{"iron":2}}
	var second := {"pos":origin+Vector3.RIGHT,"body":0,"hopper":{"iron":2}}
	network.step(1.0,build.pieces,[bore,second])
	var hand_count := 0
	for lot in network.lots:
		if lot.assayed: hand_count += 1
	check.call(network.lots.size()==2 and hand_count==1,"a full manual feeder and a working bore share a conveyor without starving either source")
	network.step(1.0,build.pieces,[bore,second])
	check.call(bore.hopper.get("iron")==1 and second.hopper.get("iron")==1,"a constantly loaded manual feeder gives each of two real bores its turn")
	network.step(11.0,build.pieces,[bore,second])
	check.call(stock.get_meta("freight").get("iron",0)==4 and stock.get_meta("deposited").get("iron",0)==4 and state.metric("freight_units")==credit+4,"only the four true bore exports count towards contracts on a mixed-input conveyor")
	build._remove_piece(stock)
	var loose: Dictionary = network.serialize().salvage
	check.call(loose.get(0,{}).get("fresh",{}).get("iron",0)==4 and loose.get(0,{}).get("assayed",{}).get("iron",0)==4,"a lost stockpile preserves distinct assayed and unassayed stacks for recovery")
	var xp_before: int = state.xp
	var returned: int = network.recover_salvage(0)
	check.call(returned==8 and state.xp==xp_before+4 and state.metric("freight_units")==credit+4,"recovering a fallen stockpile grants XP only on the four previously unassayed ore units")
