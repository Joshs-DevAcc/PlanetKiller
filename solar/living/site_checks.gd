extends RefCounted

const Journal := preload("res://solar/living/journal.gd")
const Progress := preload("res://solar/economy/progression.gd")
const Library := preload("res://solar/saves/expeditions.gd")

static func run(game,check: Callable) -> void:
	var world = game.world
	var original: Dictionary = world.serialize()
	var book := Journal.new()
	var eco := Progress.new()
	var valid := true
	for id in world.body_count():
		var sites = world.sites[id]
		var n := 0
		for site in sites.records:
			if site.kind == "ruin": n += 1
			valid = valid and sites.standing(site.id) and world.reserved_site(id,site.point)
		valid = valid and n >= 2 and n <= 6 and (n == 6 if id == 8 else n <= 4) and sites.records.size() == n + 2
	check.call(valid, "all planets have supported ruins, fossils and a crystal outcrop away from landing sites")
	var garden = world.sites[0]
	var part: Dictionary = garden.parts[0]
	var point: Vector3 = garden.records[0].point
	book.survey(world,0,world.center_of(0)+point,1.0)
	book.observe(0,1,point)
	var before: Dictionary = eco.items.duplicate()
	book.salvage(world,0,part.piece,eco)
	var saved := book.serialize()
	book.clear()
	book.restore(saved,world)
	book.salvage(world,0,part.piece,eco)
	check.call(book.pages(world,0).size() >= 2 and eco.items.floor == before.floor+2 and eco.items.belt == 1 and book.has_blueprint(),"site and species discoveries survive reload and the same cache cannot be redeemed twice")
	eco.cargo = {"stone":3,"iron":2}
	check.call(book.fabricate(eco) and not book.fabricate(eco) and eco.cargo_used() == 0,"a recovered plan consumes its exact backpack cost")
	world.mine(0,world.center_of(0)+part.root,1.22)
	check.call(part.piece.collision_layer == 0 and not part.piece.visible, "a cut under a ruin immediately clears its collider and headless mesh")
	var state: Dictionary = game.snapshot()
	check.call(Library.valid(state), "the save reader accepts edited fine terrain")
	state.world["0"].density = ""
	check.call(not Library.valid(state),"truncated fine terrain is rejected before loading")
	world.restore(original)
	check.call(part.piece.collision_layer == 1 and part.piece.visible,"reloading the pristine seed restores the ruin")
	world.fracture(0)
	check.call(garden.parts.all(func(module): return module.piece.collision_layer == 0), "fracturing a planet retires every ruin collider")
	world.restore(original)
	var generated: Array = garden.records.duplicate(true)
	world.regenerate(world.expedition_seed)
	check.call(generated == world.sites[0].records,"site placement repeats independently of harvested ore and visibility")
	world.restore(original)
