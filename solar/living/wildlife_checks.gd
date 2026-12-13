extends RefCounted
## Exercise real planetary surfaces without moving the live pilot, mining ore or
## granting a sighting to a player's journal.
const Wildlife = preload("res://solar/living/wildlife.gd")

class Surveyor extends Node3D:
	var body_id := 0
	var mode := "foot"
	func at_station() -> bool:
		return false

class Machines extends Node:
	var _sites := []

static func run(game, check: Callable) -> void:
	var surveyor := Surveyor.new()
	var rigs := Machines.new()
	var animals := Wildlife.new()
	game.add_child(surveyor)
	game.add_child(rigs)
	game.add_child(animals)
	animals.setup(game.world,surveyor,rigs)
	var sightings := []
	animals.observed.connect(func(body,kind,point): sightings.append([body,kind,point]))
	var all_worlds := true
	var acted := false
	var sensed := false
	var budgets := true
	for body in game.world.body_count():
		surveyor.body_id = body
		var center: Vector3 = game.world.center_of(body)
		surveyor.global_position = game.world.surface_point(body,Wildlife.START.normalized()) + Wildlife.START
		animals.tick(.05,"High")
		var roster := animals.state_snapshot()
		if roster.is_empty():
			all_worlds = false
			continue
		all_worlds = all_worlds and animals.global_position.is_equal_approx(center)
		for member in roster:
			all_worlds = all_worlds and member.body == body and member.species_id in [0,1] and member.local_point.is_finite()
		var point: Vector3 = roster[0].local_point
		animals._on_cut(PackedVector3Array([point+point.normalized()]),.1)
		acted = acted or animals.state_snapshot().any(func(m): return m.behavior=="flee")
		animals.clear_all()
		rigs._sites = [{"body":body,"anchor":point,"power":8.0,"stop":""}]
		surveyor.global_position = center + point + point.normalized() * 3.4
		animals.tick(.05,"High")
		sensed = sensed or animals.state_snapshot().any(func(m): return m.behavior=="flee")
		rigs._sites.clear()
		for quality in Wildlife.LIMITS:
			animals.tick(.08,quality)
			budgets = budgets and animals.active_count() <= Wildlife.LIMITS[quality]
	check.call(all_worlds,"wildlife occupies grounded local habitats on all nine worlds")
	check.call(budgets and Wildlife.LIMITS.high == 24,"wildlife populations respect live graphics quality changes")
	check.call(acted and sensed and not sightings.is_empty(),"nearby wildlife reacts to cuts and operating rigs and can be observed")
	surveyor.mode = "shuttle"
	animals.tick(.1,"High")
	check.call(animals.active_count()==0,"surface wildlife retires when leaving by shuttle")
	animals.clear_all()
	animals.free()
	surveyor.free()
	rigs.free()
