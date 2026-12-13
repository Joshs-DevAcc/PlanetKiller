extends RefCounted

const System = preload("res://solar/world/system.gd")
const Economy = preload("res://solar/economy/progression.gd")
const Bores = preload("res://solar/economy/extractor.gd")

static func run(tree: SceneTree, check: Callable) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var world := System.new()
	view.add_child(world)
	var state := Economy.new()
	var rigs := Bores.new()
	view.add_child(rigs)
	rigs.setup(world, state)
	rigs.set_active(false)
	for n in 3:
		await tree.physics_frame
	var up := Vector3.RIGHT
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, Vector3.BACK, Vector3.UP]:
		var solid_run := true
		for r in range(5, int(world.radius_of(0)) - 2):
			solid_run = solid_run and world.bodies[0].solid_at(direction * r)
		if solid_run:
			up = direction
			break
	var surface := world.surface_point(0, up)
	state.collect({"stone":8, "iron":5, "copper":4}, 0)
	state.perform("contracts","first_cut")
	state.perform("craft","extractor")
	check.call(state.items.get("extractor", 0) == 1, "a local starter deposit fabricates a bore")
	check.call(not rigs.deploy(surface+up*10,0) and state.items.get("extractor",0) == 1, "a bore rejected in empty space keeps its kit")
	var placed := rigs.deploy(surface,0)
	check.call(placed and not state.items.has("extractor"), "placing on an intact surface consumes exactly one bore kit")
	if not placed:
		view.queue_free()
		return
	var site: Dictionary = rigs._sites[0]
	var frame: Transform3D = site.rig.global_transform
	for route in [1,2]:
		site.route = route
		site.depth = 1.73 + PI * (1.5 if route == 1 else 1.2)
		var first := frame.affine_inverse() * rigs._cut_position(site,frame.basis.y)
		site.depth += PI * (3.0 if route == 1 else 2.4)
		var next := frame.affine_inverse() * rigs._cut_position(site,frame.basis.y)
		check.call(first.x > 2 and next.x < -2 and next.y < first.y,"route %d cuts opposite sides at descending elevations" % route)
		var layout := rigs.serialize()
		rigs.restore(layout)
		site = rigs._sites[0]
		check.call(rigs.serialize() == layout,"route %d resumes at its saved stroke" % route)
	site.route = 0
	site.depth = .65
	await tree.physics_frame
	state.items["extractor"] = 1
	check.call(not rigs.deploy(surface,0) and state.items.extractor == 1, "adjacent bores cannot occupy the same stand")
	var start := world.bodies[0].remaining
	var pre_xp := state.xp
	var pre_level := state.level
	rigs._physics_process(60.0)
	check.call(world.bodies[0].remaining == start and rigs.serialize()[0].hopper.is_empty(), "paused or offline machinery makes no progress")
	rigs.set_active(true)
	for n in 20:
		rigs._physics_process(4.0)
	var full: Dictionary = rigs.serialize()[0]
	var in_hopper := _sum(full.hopper)
	check.call(in_hopper == int(state.stat("bore_capacity")) and start - world.bodies[0].remaining == in_hopper, "a full hopper contains exactly the samples removed from real terrain")
	check.call(state.cargo_used() == 0 and state.xp == pre_xp and state.level == pre_level, "automatic excavation grants no personal cargo or XP until collected")
	rigs._physics_process(60.0)
	check.call(world.bodies[0].remaining == start - in_hopper, "a full hopper stops further terrain excavation")
	var saved := rigs.serialize()
	rigs.restore(saved)
	check.call(rigs.serialize() == saved, "restoring a bore preserves shaft depth, timer and actual hopper stock")
	state.collect({"stone":state.hold_capacity()-2},0)
	var rig := _live_rig(rigs)
	var partial := rigs.interact(rig)
	check.call(partial.begins_with("Collected 2") and _sum(rigs.serialize()[0].hopper) == in_hopper-2, "partial cargo collection leaves the excess in its hopper")
	check.call(rigs.interact(rig).begins_with("Cargo full") and _sum(rigs.serialize()[0].hopper) == in_hopper-2, "repeating a transfer with a full pack cannot duplicate ore")
	state.perform("market","sell_all")
	rigs.interact(rig)
	var core_reached := false
	for n in 40:
		rigs._physics_process(4.0)
		var info: Dictionary = rigs.serialize()[0]
		if not info.hopper.is_empty():
			rigs.interact(rig)
			state.perform("market","sell_all")
		if not info.stop.is_empty():
			core_reached = info.stop == "Core boundary reached"
			break
	check.call(core_reached, "a finite bore stops before drilling through the core")
	rigs.interact(rig)
	check.call(rigs.serialize().is_empty() and state.items.get("extractor",0) == 2, "emptying and retrieving a finished bore returns a reusable kit")
	var landing := world.surface_point(1, up)
	rigs.set_active(false)
	check.call(not rigs.deploy(landing,1),"an automatic bore cannot excavate a locked destination")
	world.inherit_landing(1)
	placed = rigs.deploy(landing,1)
	check.call(placed, "a recovered rig can prospect another planet")
	if placed:
		# A subsequently built structure overlapping the next cutter tip blocks extraction.
		var obstacle := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = Vector3.ONE * 0.9
		shape.shape = block
		obstacle.add_child(shape)
		view.add_child(obstacle)
		obstacle.global_position = landing - up * 0.65
		for n in 3:
			await tree.physics_frame
		var before := world.bodies[1].remaining
		rigs.set_active(true)
		rigs._physics_process(4.0)
		var blocked: Dictionary = rigs.serialize()[0]
		check.call(blocked.stop == "Bore path obstructed" and world.bodies[1].remaining == before, "a built obstruction stops the rig without modifying its target rock")
		check.call(blocked.power == 8.0, "a blocked shaft spends no charge on its obstruction")
		obstacle.collision_layer = 0
		for n in 3: await tree.physics_frame
		rigs._physics_process(4.0)
		check.call(rigs._sites[0].stop.is_empty() and rigs._sites[0].depth > blocked.depth, "a cleared obstruction restarts the existing shaft")
		world.mine(1,landing,4.5)
		rigs._physics_process(1.0)
		check.call(rigs.serialize()[0].stop=="Foundation excavated","removing all four outriggers stops a bore and leaves its hopper recoverable")
		rigs.retire_body(1)
		check.call(rigs.serialize().is_empty() and rigs.interact(obstacle).is_empty(), "fracturing a planet retires its rigs and other objects cannot transfer ore")
	_check_ejector(world,rigs,state,-up,check)
	view.queue_free()
	await tree.process_frame
	await _open_pit(tree, check)

static func _check_ejector(world, rigs, state, up: Vector3, check: Callable) -> void:
	var piles := preload("res://solar/industry/spoil_piles.gd").new()
	rigs.spoil_ejected.connect(func(body, outlet, ore): piles.deposit(world,body,outlet,ore))
	state.level = 5
	state.credits = 1000
	for id in ["edge","powered_spindles","spoil_ejector"]: state.perform("research",id)
	var rig_pos: Vector3 = world.surface_point(0,up)
	rigs._add_site(rig_pos,0,.65,{"stone":int(state.stat("bore_capacity"))-1},0.0,"",0)
	var start: int = world.bodies[0].remaining
	var collected: int = state.metric("mined")
	for step in 24:
		rigs._physics_process(4.0)
		if piles.has_piles(): break
	var saved := piles.serialize()
	var ejected := 0
	for entry in saved: ejected += piles.units(entry.ore)
	check.call(ejected > 0 and start-world.bodies[0].remaining == ejected+1 and state.metric("mined") == collected,
		"an upgraded bore fills the last slot, continues cutting and drops every excess sample without collection credit")
	if saved.is_empty(): return
	piles.restore(world,saved)
	check.call(piles.serialize() == saved,"loose ore saves keep exact quantities and planet-local positions")
	var pile: StaticBody3D = piles._piles.keys()[0]
	var count := piles.amount(pile)
	var old_floor: Vector3 = pile.get_meta("rest")
	world.mine(0,pile.global_position-old_floor.normalized()*.45,2.1)
	check.call(Vector3(piles.serialize()[0].local).length() < old_floor.length()-.5 and piles.amount(pile) == count,
		"undercutting a pile drops it onto a lower floor while preserving its contents")
	state.cargo = {"stone":state.hold_capacity()-1}
	piles.collect(pile,state)
	check.call(state.cargo_used() == state.hold_capacity() and piles.amount(pile) == count-1,
		"partial ore recovery fills the last cargo slot and deducts exactly one unit from the pile")
	if piles.amount(pile) > 0:
		piles.collect(pile,state)
		check.call(piles.amount(pile) == count-1,"a full pack cannot collect or duplicate loose ore")
		state.perform("market","sell_all")
		piles.collect(pile,state)
	check.call(not piles.has_piles(),"collecting the last fragment retires the ore pile")
	rigs.retire_body(0)

# Open-pit bores dig a wide terraced pit with a ramp instead of a thin shaft.
static func _open_pit(tree: SceneTree, check: Callable) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var world := System.new()
	view.add_child(world)
	var state := Economy.new()
	var rigs := Bores.new()
	view.add_child(rigs)
	rigs.setup(world, state)
	rigs.set_active(false)
	for n in 3:
		await tree.physics_frame
	check.call(Bores.route_for(0) == Bores.PIT and Bores.ROUTES[Bores.PIT] == "Open pit", "a newly selected bore starts on the open-pit path")
	var surface := Vector3.ZERO
	for direction: Vector3 in [Vector3.UP, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3.DOWN]:
		var point: Vector3 = world.surface_point(0, direction)
		var hit := rigs._ray(point + direction*0.9, point - direction*0.8)
		if not hit.is_empty() and hit.normal.dot(direction) > 0.7:
			surface = point
			break
	state.items["extractor"] = 2
	var placed := rigs.deploy(surface, 0, Bores.PIT)
	check.call(placed, "an open-pit bore deploys on level rock")
	if not placed:
		view.queue_free()
		return
	var site: Dictionary = rigs._sites[0]
	var center: Vector3 = world.center_of(0)
	var cells: PackedVector3Array = rigs._pit_cells(site)
	var middle: Vector3 = rigs._pit_center(site) - center
	var widest := 0.0
	var deepest := 0.0
	var nearest_rig := INF
	for cell in cells:
		widest = maxf(widest, (cell - middle).slide(middle.normalized()).length())
		deepest = maxf(deepest, (site.pos - center).length() - cell.length())
		nearest_rig = minf(nearest_rig, cell.distance_to(site.pos - center))
	check.call(widest > 7.0 and deepest > 6.0 and cells.size() > 900,
		"the planned pit is about %d m wide and %d m deep with %d samples" % [roundi(widest*2.0), roundi(deepest), cells.size()])
	check.call(nearest_rig > 1.6, "the pit leaves the rig's outriggers on solid ground")
	check.call(not rigs.deploy(world.surface_point(0, rigs._pit_center(site).normalized()), 0, Bores.PIT) and state.items.extractor == 1,
		"a second rig cannot stand inside an open pit")
	# A crate standing in the pit holds back the samples around it until it moves.
	var guarded := -1
	for i in range(200, cells.size()):
		if world.bodies[0].solid_at(cells[i]):
			guarded = i
			break
	var crate := StaticBody3D.new()
	var crate_shape := CollisionShape3D.new()
	crate_shape.shape = BoxShape3D.new()
	crate_shape.shape.size = Vector3.ONE * 0.5
	crate.add_child(crate_shape)
	view.add_child(crate)
	crate.global_position = center + cells[guarded]
	for n in 3:
		await tree.physics_frame
	var start: int = world.bodies[0].remaining
	rigs.set_active(true)
	# Start in the short feed to the first uncut cell. Saving mid-travel
	# must preserve both the physical tool position and its credit balance.
	var before_head: Vector3 = site.cutter.global_position
	var initial_rock := PackedVector3Array()
	for cell in cells:
		if world.bodies[0].solid_at(cell): initial_rock.append(cell)
	var bounded := true
	var contact := false
	for frame in 1200:
		var before_mass: int = world.bodies[0].remaining
		rigs._physics_process(1.0/60)
		var head: Vector3 = site.cutter.global_position
		bounded = bounded and head.distance_to(before_head) <= 4.0/60+.001
		before_head = head
		if world.bodies[0].remaining < before_mass:
			for cut_point in initial_rock:
				if not world.bodies[0].solid_at(cut_point):
					contact = head.distance_to(center+cut_point+cut_point.normalized()*1.15) < 4.0/60+.002
					break
			break
	check.call(bounded and contact,"a pit cut changes terrain only on arrival and the head never jumps between samples")
	var partial := rigs.serialize()
	var terrain_mass: int = world.bodies[0].remaining
	rigs.restore(partial)
	site = rigs._sites[0]
	check.call(site.cutter.global_position.is_equal_approx(before_head) and rigs.serialize() == partial,
		"the pit cutter resumes at the saved physical position with its remaining motor contacts")
	var old := partial.duplicate(true)
	for key in ["head","spin","contacts","sweep_version"]: old[0].erase(key)
	rigs.restore(old)
	check.call(rigs._sites[0].step == 0 and world.bodies[0].remaining == terrain_mass and rigs._sites[0].hopper == partial[0].hopper,
		"a PR 16 pit keeps its terrain and ore and rescans the old angular cursor for remaining rock")
	rigs.restore(partial)
	site = rigs._sites[0]
	var mined := 0
	var resumed := false
	var held := false
	for n in 700:
		if is_instance_valid(crate) and rigs._sites[0].step > guarded + 400:
			held = world.bodies[0].solid_at(cells[guarded]) and rigs._sites[0].deferred >= 0
			crate.queue_free()
			for f in 3:
				await tree.physics_frame
		rigs._physics_process(4.0)
		var info: Dictionary = rigs.serialize()[0]
		mined += _sum(info.hopper)
		if not info.hopper.is_empty():
			rigs.interact(site.rig)
			state.perform("market","sell_all")
			if not rigs.serialize()[0].hopper.is_empty():
				state.cargo.clear()
				rigs._sites[0].hopper.clear()
		if n == 40 and not resumed:
			var saved := rigs.serialize()
			rigs.restore(saved)
			site = rigs._sites[0]
			resumed = rigs.serialize() == saved and rigs._pit_cells(site) == cells
		if not info.stop.is_empty() and info.stop != Bores.PIT_BLOCKED:
			break
	var final: Dictionary = rigs.serialize()[0]
	check.call(held, "a structure in the pit keeps the samples around it in place")
	check.call(resumed, "a reloaded pit resumes at its saved step with the same plan")
	check.call(final.stop == "Open pit complete" and start - world.bodies[0].remaining == mined,
		"the pit runs to completion and every removed sample reaches the hopper (%s, %d units)" % [final.stop, mined])
	check.call(mined > 400, "an open pit yields far more than a single shaft (%d units)" % mined)
	var standing := 0
	for cell in cells:
		if world.bodies[0].solid_at(cell): standing += 1
	check.call(standing == 0, "nothing planned is left standing in a finished pit, including where a structure stood")
	rigs.set_active(false)
	rigs.retire_body(0)
	world.regenerate(15731,3)
	for i in 2: await tree.physics_frame
	_fine_hopper(world, rigs, state, check)
	view.queue_free()
	await tree.process_frame

# A whole-unit delivery can land in the middle of a fine-grained shaft pass.
# Pause with one slot free, reload, then resume without losing any rock or ore.
static func _fine_hopper(world, rigs, state, check: Callable) -> void:
	var terrain = world.bodies[0]
	var up := Vector3.RIGHT
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN, Vector3.BACK, Vector3.UP]:
		var p: Vector3 = direction * (terrain.radius - 3.0)
		if terrain.solid_at(p) and terrain.solid_at(p+direction) and terrain.solid_at(p-direction):
			up = direction
			break
	var depth := 3.0
	var capacity := int(state.stat("bore_capacity"))
	rigs._add_site(up * terrain.radius,0,depth,{"stone":capacity-1},0.0,"",0)
	var site: Dictionary = rigs._sites[0]
	var start: int = terrain.remaining
	var excess := []
	rigs.spoil_ejected.connect(func(_body,_outlet,stock): excess.append(stock))
	rigs._stroke(site)
	check.call(site.depth == depth and _sum(site.hopper) == capacity and terrain.remaining < start and excess.is_empty(),
		"one free slot pauses a fine shaft mid-pass without premature ejection")
	var snapshot: Array = rigs.serialize()
	var partial: int = terrain.remaining
	rigs.restore(snapshot)
	site = rigs._sites[0]
	rigs.set_active(true)
	rigs._physics_process(5.0)
	check.call(terrain.remaining == partial and site.depth == depth, "the full fine shaft waits at the same depth after reload")
	state.perform("market","sell_all")
	rigs.interact(site.rig)
	rigs._physics_process(5.0)
	var removed: int = start-terrain.remaining
	var paid := 1 + _sum(site.hopper)
	check.call(terrain.remaining < partial and site.depth > depth and site.skips == 0 and excess.is_empty()
		and removed * System.Body.SAMPLE_SHARE == paid * System.Body.WHOLE_UNIT + _sum(terrain.carry),
		"unloading resumes a fine shaft and preserves exact paid and fractional ore")
	rigs.retire_body(0)
	# One fine sample is less than one cargo unit, but is still a real cut.
	rigs._add_site(-up * terrain.radius,0,.65,{},0.0,"",0,8.0,Bores.PIT)
	site = rigs._sites[0]
	var initial: int = terrain.remaining
	rigs._physics_process(.05)
	var pending: Array = rigs.serialize()
	check.call(site.has("plan") and not site.has("cells") and terrain.remaining == initial and site.step == 0,
		"a new fine pit budgets its first planning tick without digging or advancing the cursor")
	rigs.restore(pending)
	site = rigs._sites[0]
	check.call(rigs.serialize() == pending and not site.has("plan"), "a mid-planning save keeps only the authoritative cursor and motor state")
	for tick in 300:
		rigs._physics_process(.05)
		if terrain.remaining < initial: break
	var saved: Array = rigs.serialize()
	rigs.restore(saved)
	site = rigs._sites[0]
	check.call(initial-terrain.remaining == 1 and site.power == 7.0 and site.contacts == Bores.PIT_SAMPLES * System.Body.WHOLE_UNIT - System.Body.SAMPLE_SHARE
		and rigs.serialize() == saved, "the first fine pit contact spends power and retains exact motor credit across reload")

static func _sum(data: Dictionary) -> int:
	var result := 0
	for count in data.values():
		result += int(count)
	return result

static func _live_rig(rigs: Node3D) -> StaticBody3D:
	for rig in rigs.get_children():
		if rig is StaticBody3D and rig.collision_layer == 1:
			return rig
	return null
