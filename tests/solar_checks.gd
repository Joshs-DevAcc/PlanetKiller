extends RefCounted
## Exercise the same title, flight, exchange, terrain, construction and save paths used in play.

static func run(tree: SceneTree, check: Callable) -> bool:
	var Scene = load("res://solar/frontier.tscn")
	var Frontier = load("res://solar/frontier.gd")
	var old_saves: bool = Frontier.use_saves
	Frontier.use_saves = false
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960,540)
	tree.root.add_child(viewport)
	var game = Scene.instantiate()
	viewport.add_child(game)
	var system = game.world
	var pilot = game.pilot
	await preload("res://solar/world/world_checks.gd").run(system, check)
	check.call(game.ui.screen == "title" and ProjectSettings.get_setting("application/run/main_scene") == "res://solar/frontier.tscn", "a fresh launch opens the Solar Frontier title")
	game._command("chart","")
	game._command("select","2")
	check.call(game.selected == 2 and game.orbit.current and not pilot.active, "the orbital chart can inspect Cinder before starting")
	game._command("close","")
	game._command("play","")
	for i in 35:
		await tree.physics_frame
	check.call(pilot.camera.current and pilot.active and pilot.is_on_floor(), "the title starts the pilot on Vesper under local gravity")
	var hit: Dictionary = game._target()
	check.call(not hit.is_empty(), "the starting camera points at mineable ground in range")
	await load("res://solar/pilot/pilot_checks.gd").run(tree, pilot, game.economy, check)
	game._primary()
	check.call(system.progress(0) > 0 and game.economy.cargo_used() > 0, "the equipped pick modifies the live planet and puts ore in cargo")
	var cash: int = game.economy.credits
	game._desk("market")
	for row in game.economy.rows("market"):
		if row.enabled and str(row.id).begins_with("sell"):
			game._command("perform", row.id)
			break
	check.call(game.economy.credits > cash, "an available exchange action sells the actual mining proceeds")
	game._command("close","")
	var cleared_before: float = system.progress(0)
	var charges_before: int = game.economy.items.dynamite
	pilot.camera.look_at(pilot.global_position - pilot.basis.y * 3 + pilot.basis.x * 0.05,pilot.basis.y)
	game.slot = 1
	game.strike_left = 0.0
	game._primary()
	check.call(system.progress(0) > cleared_before and int(game.economy.items.get("dynamite",0)) == charges_before - 1,"a flux charge removes real ground and spends one charge")
	game.slot = 0
	pilot.land_at(0)
	for i in 10:
		await tree.physics_frame
	var away := Vector3.DOWN
	var base: Vector3 = system.surface_point(1, away)
	var plan: Dictionary = game.outposts.layout("floor", {"position":base, "normal":away}, system.center_of(1), Vector3.FORWARD, 0)
	check.call(not plan.is_empty() and plan.pose.basis.y.dot(away) > 0.99, "a southern hemisphere foundation follows the local vertical")
	if not plan.is_empty():
		var floor_piece = game.outposts.place(plan)
		var door_plan: Dictionary = game.outposts.layout("door", {"collider":floor_piece,"position":floor_piece.global_transform * Vector3(0,0.18,1.25),"normal":away},system.center_of(1),Vector3.FORWARD,0)
		check.call(not door_plan.is_empty(), "door frame snaps to a floor edge")
		if not door_plan.is_empty():
			var door = game.outposts.place(door_plan)
			check.call(game.outposts.operate(door) and door.get_meta("open"), "a constructed airlock responds to interaction")
	check.call(pilot.launch_shuttle(), "the starter shuttle deploys under open sky")
	game._open_chart()
	game._command("select","1")
	game._command("transfer","1")
	for i in 480:
		await tree.physics_frame
		if not pilot.transfer_active():
			break
	check.call(not pilot.transfer_active() and pilot.body_id == 1 and pilot.mode == "shuttle", "the chart flies an approach to Rime")
	pilot.land_at(1)
	for i in 30:
		await tree.physics_frame
	check.call(pilot.is_on_floor() and pilot.body_id == 1, "the arrival pilot stands on the new planet")
	var state: Dictionary = game.snapshot()
	game._load_state(state)
	check.call(game.economy.credits == state.economy.credits and game.outposts.pieces.size() == 2 and game.outposts.pieces[1].get_meta("open") and system.serialize() == state.world, "restoring retains the cut terrain, airlock, credits and expedition")
	game.save_path = "user://solar-test-%d.save" % Time.get_ticks_usec()
	Frontier.use_saves = true
	for i in 3:
		game._save()
	check.call(game._read_save().get("world") == state.world and FileAccess.file_exists(game.save_path + ".bak"), "repeated disk saves round-trip exact terrain and retain a backup")
	var resumed = Scene.instantiate()
	resumed.save_path = game.save_path
	viewport.add_child(resumed)
	check.call(resumed.has_save and resumed.ui.screen == "title" and resumed.economy.credits == game.economy.credits and resumed.world.serialize() == state.world,"a fresh game instance discovers the expedition and resumes the saved terrain")
	resumed.free()
	var saved_pilot: Dictionary = game._read_save().pilot
	var broken := FileAccess.open(game.save_path, FileAccess.WRITE)
	var damaged := state.duplicate()
	damaged["structures"] = "incomplete"
	broken.store_var(damaged)
	broken.close()
	check.call(game._read_save().get("pilot") == saved_pilot and game.recovered_backup, "a damaged primary save recovers the previous flight")
	game._save()
	check.call(FileAccess.file_exists(game.save_path + ".bak") and not game.recovered_backup, "saving after recovery preserves the valid backup")
	for suffix in ["", ".bak", ".new"]:
		if FileAccess.file_exists(game.save_path + suffix):
			DirAccess.remove_absolute(game.save_path + suffix)
	Frontier.use_saves = false
	game.economy.perform("market","sell_all")
	for i in 3:
		game.economy.visit(i)
		game.economy.collect({"prism":1}, i)
	game.economy.perform("contracts","atlas")
	check.call(game.economy.atlas_complete(),"the expedition ledger authorizes breakup after all world samples")
	game.core_seen = [true,true,true]
	pilot.land_at(0)
	check.call(pilot.launch_shuttle(), "the endgame pilot can evacuate to the shuttle")
	game._open_chart()
	for i in 3:
		game._command("select",str(i))
		game._command("fracture",str(i))
		check.call(not system.is_fractured(i),"breakup awaits a separate confirmation on body %d" % i)
		game._command("fracture",str(i))
	check.call(game._fractured_count() == 3 and system.gravity_at(Vector3.ONE).is_zero_approx() and system.mine(0,Vector3.UP*20,3).is_empty(),"three confirmed breakups end the campaign and retire the gravity wells")
	var remains: Dictionary = system.serialize()
	system.restore({})
	system.restore(remains)
	check.call(system.is_fractured(1) and system.progress(2) == 1.0, "breakup survives restoring a slot")
	game._title()
	game._command("restart","")
	game._command("restart","")
	check.call(game.ui.screen == "play" and game._fractured_count() == 0 and game.economy.level == 1 and system.expedition_seed != 0, "a completed campaign can begin a fresh expedition with new geology")
	viewport.queue_free()
	await tree.process_frame
	Frontier.use_saves = old_saves
	return true

