extends SceneTree
## godot --headless --path . -s res://tests/bore_stress.gd
## No player slots or profile data. Drive the real machinery clock in a private world.
const System = preload("res://solar/world/system.gd")
const Economy = preload("res://solar/economy/progression.gd")
const Bores = preload("res://solar/economy/extractor.gd")
const Outposts = preload("res://solar/outposts.gd")
const Piles = preload("res://solar/industry/spoil_piles.gd")
const Trial = preload("res://solar/industry/conveyor_trial.gd")

var world := System.new()
var eco := Economy.new()
var bores := Bores.new()
var posts := Outposts.new()
var piles := Piles.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var start := Time.get_ticks_msec()
	var fixture := Trial.expedition()
	world.expedition_seed = fixture.world.seed
	world.layout_version = fixture.world.layout
	root.add_child(world)
	root.add_child(posts)
	root.add_child(bores)
	posts.world = world
	posts.bores = bores
	bores.outposts = posts
	bores.setup(world,eco)
	bores.spoil_ejected.connect(func(body, outlet, ore): piles.deposit(world,body,outlet,ore))
	# Explicit steps below, including during restores. No incidental frame ticks.
	bores.set_active(true)
	bores.set_physics_process(false)
	eco.set_world_count(world.body_count())
	if not OS.get_cmdline_user_args().has("--fine-only"):
		for route in Bores.ROUTES.size():
			await _run_line(route)
		await _temporary_obstacle()
		await _fleet(2)
	await _fleet(3)
	print("BORE STRESS %s | %d checks | %d failures | %.1f wall seconds" % ["PASS" if failures == 0 else "FAIL",checks,failures,(Time.get_ticks_msec()-start)/1000.0])
	quit(0 if failures == 0 else 1)


func _expect(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL: ",what)


func _load(data: Dictionary) -> void:
	world.restore(data.world)
	eco.restore(data.economy)
	posts.restore(data.structures)
	bores.restore(data.extractors)
	posts.network.restore(data.freight)
	piles.restore(world,data.get("spoil",[]))
	for i in 2: await physics_frame


func _roundtrip() -> void:
	var save := {"world":world.serialize(),"economy":eco.serialize(),"structures":posts.serialize(),
		"extractors":bores.serialize(),"freight":posts.network.serialize(),"spoil":piles.serialize()}
	await _load(bytes_to_var(var_to_bytes(save)))
	_expect(save.extractors == bores.serialize(), "rig stock, motion, power and cursors survive binary save/load")
	_expect(save.spoil == piles.serialize(), "loose ore survives binary save/load")


func _assay(stock: Dictionary, ore: Dictionary) -> void:
	for id in ore:
		stock[id] = int(stock.get(id,0)) + int(ore[id])


func _removed(before: PackedByteArray, id: int) -> Dictionary:
	var body = world.bodies[id]
	var ore := {}
	for i in before.size():
		if before[i] >= body.ISO and body.density[i] < body.ISO:
			var name: String = body.MATERIALS[body.ores[i]]
			ore[name] = int(ore.get(name,0))+1
	if body.layout >= 3:
		# Reconstruct expected whole units and fractional residue from the raw
		# changed density and static mineral IDs, independently of the cutter.
		var carry := {}
		for name in ore.keys():
			var shares: int = ore[name] * body.SAMPLE_SHARE
			if shares % body.WHOLE_UNIT:
				carry[name] = shares % body.WHOLE_UNIT
			ore[name] = shares / body.WHOLE_UNIT
			if ore[name] == 0: ore.erase(name)
		_expect(body.carry == carry, "exact fractional mineral conservation on " + world.body_name(id))
	return ore


func _run_line(route: int) -> void:
	var data := Trial.expedition()
	data.extractors[0].route = route
	await _load(data)
	var terrain = world.bodies[0]
	var virgin: PackedByteArray = terrain.density.duplicate()
	var start: int = terrain.remaining
	var collected := {}
	var stalled := false
	var restored := false
	var elapsed := 0.0
	var complete := false
	var capacity: int = posts.network.capacity()
	var high := 0
	var calls := 0
	var label: String = Bores.ROUTES[route]
	# Exercise the authored intake, curved belts and stockpile. Wait for both
	# storage and hopper to fill before resuming, then keep unloading as needed.
	for tick in 24000:
		bores._physics_process(.1)
		elapsed += .1
		if tick % 200 == 0: await physics_frame
		if not posts.sites.has(4): break
		var site: Dictionary = bores._sites.front()
		var bin: StaticBody3D = posts.sites[4]
		var stored: int = posts.network.stored(bin)
		var lots: int = posts.network.lots.size()
		high = maxi(high,lots)
		if not restored and lots > 0:
			await _roundtrip()
			restored = true
			continue
		if stored == capacity and bores._hopper_blocked(site) and not stalled:
			var rock: int = terrain.remaining
			var depth: float = site.depth
			var cursor: int = site.step
			await _roundtrip()
			for i in 120: bores._physics_process(.1)
			elapsed += 12.0
			site = bores._sites.front()
			_expect(terrain.remaining == rock and site.depth == depth and site.step == cursor, label+" does not cut or skip ore while blocked")
			stalled = true
			continue
		complete = not site.stop.is_empty() and site.hopper.is_empty() and lots == 0
		if stored > 0 and (complete or (stored == capacity and (stalled or not site.stop.is_empty()))):
			posts.storage_transfer(bin,eco,false)
			_assay(collected,eco.cargo)
			eco.perform("market","sell_all")
			calls += 1
		if complete: break
	var reason: String = bores._sites[0].stop
	var cut: int = start-terrain.remaining
	_expect(restored and high > 0 and complete and calls > 0, label+" completes with working freight and reload")
	_expect(collected == _removed(virgin,0), label+" stockpile contains exactly every excavated mineral")
	_expect(eco.metric("freight_units") == cut and eco.metric("mined") == cut, label+" awards each freight and collection unit once")
	if route == Bores.PIT:
		_expect(reason == "Open pit complete" and cut > 400 and stalled, "terraced trial finishes after a stalled stockpile")
	else:
		_expect(reason == "Core boundary reached" or reason == "Open cavity reached", label+" reaches the core or a genuine void")
	print("LINE %s | %s | %d units | %d withdrawals | peak %d lots | %.1f sim seconds" % [label,reason,cut,calls,high,elapsed])


func _temporary_obstacle() -> void:
	var data := Trial.expedition()
	data.extractors[0].route = 0
	await _load(data)
	var site: Dictionary = bores._sites[0]
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	block.add_child(shape)
	root.add_child(block)
	block.global_position = bores._cut_position(site,site.rig.global_basis.y)
	await physics_frame
	var before: int = world.bodies[0].remaining
	for i in 150: bores._physics_process(.1)
	_expect(site.stop == "Bore path obstructed" and before == world.bodies[0].remaining, "blocked shaft protects nearby structures")
	await _roundtrip()
	site = bores._sites[0]
	block.queue_free()
	await physics_frame
	await physics_frame
	for i in 150: bores._physics_process(.1)
	_expect(world.bodies[0].remaining < before and site.stop != "Bore path obstructed", "clearing a temporary obstruction resumes a shaft")
	print("OBSTACLE | cleared | removed ",before-world.bodies[0].remaining)


func _fleet(layout: int) -> void:
	var upgrades := {}
	for id in Economy.Catalog.RESEARCH: upgrades[id] = true
	await _load({"world":{"layout":layout,"seed":32918,"permits":[1,2,3,4,5,6,7,8]},
		"economy":{"level":25,"research":upgrades,"items":{"extractor":24}},
		"structures":[],"extractors":[],"freight":{}})
	var before := []
	var start := 0
	for id in world.body_count():
		before.append(world.bodies[id].density.duplicate())
		start += world.bodies[id].remaining
	# One wide high-throughput pit on each of three well-separated worlds.
	# Spread 21 upgraded shaft rigs across the remaining six worlds.
	var permitted := bores.max_rigs()
	var initial_plans := {}
	for id in world.body_count():
		var count := 1 if id < 3 else (4 if id < 6 else 3)
		for n in 56:
			if count == 0: break
			var heading := Vector3(cos(n*2.4),sin(n*1.81),sin(n*2.4)).normalized()
			var spot := world.surface_point(id,heading)
			var path := Bores.PIT if id < 3 else (bores._sites.size()%3)
			if not bores.deploy(spot,id,path): continue
			var site: Dictionary = bores._sites.back()
			bores._check_footing(site)
			if not site.stop.is_empty():
				bores.interact(site.rig)
				continue
			count -= 1
			if path == Bores.PIT:
				initial_plans[id] = bores._pit_cells(site)
	_expect(permitted == 24 and bores._sites.size() == permitted, "fleet fits the researched 24-bore cap")
	await physics_frame
	var elapsed := 0.0
	var restored := false
	var ticks := 0
	var times := PackedInt64Array()
	var worst := 0
	var worst_tick := -1
	var peak_rock := 0
	var peak_shafts := 0
	var burst_us := 0
	var plans_ready := 0
	var plan_peak_us := 0
	var plan_ticks := 0
	var bounded := true
	var last_depth := PackedFloat32Array()
	last_depth.resize(bores._sites.size())
	last_depth.fill(.65)
	for tick in 20000:
		var prev: Array[Vector3] = world.centers.duplicate()
		# Reproduce a synchronized start at the game physics cadence.
		# Use larger simulation steps once every shaft has fired.
		var dt := 1.0/60.0 if tick < 240 else .1
		world.advance_orbits(dt)
		bores.follow_worlds(prev)
		var removed := 0
		for body in world.bodies: removed += body.remaining
		var begin := Time.get_ticks_usec()
		bores._physics_process(dt)
		var cost := Time.get_ticks_usec()-begin
		times.append(cost)
		if cost > worst:
			worst = cost
			worst_tick = tick
			for body in world.bodies: removed -= body.remaining
			peak_rock = removed
		if tick < 240:
			burst_us = maxi(cost,burst_us)
			var active := 0
			for i in bores._sites.size():
				var depth: float = bores._sites[i].depth
				if depth > last_depth[i]+.01:
					active += 1
					last_depth[i] = depth
			peak_shafts = maxi(active,peak_shafts)
		elapsed += dt
		ticks += 1
		if tick % 100 == 0: await physics_frame
		if tick == 60:
			_expect(bores._sites.any(func(site): return site.passes > 0), "a save can interrupt a quad-head burst between contacts")
			var rigs := bores.serialize()
			bores.restore(bytes_to_var(var_to_bytes(rigs)))
			_expect(bores.serialize() == rigs, "remaining quad-head passes survive a mid-burst save")
			for site in bores._sites:
				if site.route == Bores.PIT: bores._pit_cells(site)
			await physics_frame
		if tick == 1200:
			await _roundtrip()
			restored = true
		if tick > 1200 and plans_ready < initial_plans.size():
			plan_ticks += 1
			plan_peak_us = maxi(plan_peak_us,cost)
			var ready := 0
			for site in bores._sites:
				if site.route != Bores.PIT or not site.has("cells"): continue
				ready += 1
				if ready > plans_ready:
					_expect(initial_plans[site.body] == site.cells, "orbit and reload preserve the planned sequence on "+world.body_name(site.body))
			bounded = bounded and ready - plans_ready <= 1
			plans_ready = ready
		if bores._sites.all(func(s): return not s.stop.is_empty() and s.stop != Bores.PIT_BLOCKED): break
	var expected := {}
	for id in world.body_count():
		start -= world.bodies[id].remaining
		_assay(expected,_removed(before[id],id))
	var accounted := {}
	var stops := {}
	var standing := 0
	for site in bores._sites:
		_assay(accounted,site.hopper)
		stops[site.stop] = int(stops.get(site.stop,0))+1
		if site.route == Bores.PIT:
			for point in initial_plans[site.body]:
				if world.bodies[site.body].solid_at(point): standing += 1
	var loose := 0
	for pile in piles.serialize():
		_assay(accounted,pile.ore)
		loose += piles.units(pile.ore)
	_expect(bounded and plans_ready == 3 and (plan_ticks == 3 if layout < 3 else plan_ticks > 3 and plan_ticks < 240),
		"restored pits budget planning across ticks and finish at most one plan per tick")
	print("PLANNING layout ",layout," | ticks ",plan_ticks," | peak whole step ",plan_peak_us," us")
	_expect(peak_shafts == 1, "synchronized shaft strokes are spread over separate physics frames")
	_expect(restored and stops.get("Open pit complete",0) == 3 and not stops.has(""), "loaded fleet finishes all three pits and all shafts")
	_expect(standing == 0, "%d planned cells left standing after moving and reloading the fleet" % standing)
	var whole: int = piles.units(accounted)
	var balance := whole == start
	if layout >= 3:
		var carry := 0
		for terrain in world.bodies:
			for fraction in terrain.carry.values(): carry += int(fraction)
		balance = whole * System.Body.WHOLE_UNIT + carry == start * System.Body.SAMPLE_SHARE
	_expect(loose > 0 and accounted == expected and balance, "all ejected and stored minerals balance real density loss by type")
	_expect(eco.metric("mined") == 0 and eco.cargo.is_empty(), "automatic stock earns no collection credit")
	times.sort()
	print("MAX | tick ",worst_tick," | removed ",peak_rock," samples | peak simultaneous shafts ",peak_shafts," | first four seconds at 60 Hz, max us ",burst_us)
	print("FLEET layout ",layout," | ",stops," | %d units | %d loose | %d piles | %d ticks | %.1f sim seconds | step p50/p95/max %d/%d/%d us" % [whole,loose,piles.serialize().size(),ticks,elapsed,times[ticks/2],times[int(ticks*.95)],times[-1]])
