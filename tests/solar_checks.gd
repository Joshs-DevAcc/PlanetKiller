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
	check.call(system.expedition_seed > 0 and system.layout_version == system.CURRENT_LAYOUT, "a first expedition receives a new procedural system seed")
	await preload("res://solar/world/world_checks.gd").run(system, check)
	await preload("res://solar/world/orbit_checks.gd").run(game, check)
	preload("res://solar/living/terrain_checks.gd").run(system,check)
	preload("res://solar/living/wildlife_checks.gd").run(game,check)
	await preload("res://solar/station/station_checks.gd").run(game.station,check)
	check.call(game.ui.screen == "title" and ProjectSettings.get_setting("application/run/main_scene") == "res://solar/frontier.tscn", "a fresh launch opens the Solar Frontier title")
	var menu_labels := PackedStringArray()
	for button in game.ui.find_children("*","Button",true,false):
		menu_labels.append(button.text)
	check.call("New expedition" in menu_labels and "Load expedition" in menu_labels and ("Exit game" in menu_labels) == game.ui.supports_quit(),"the main menu offers new and saved voyages and a platform-appropriate exit")
	var initial_globe: int = game.ui.globe_index
	game._command("browse","1")
	check.call(game.ui.globe_index == (initial_globe+1)%system.body_count() and not game.started, "the title browses the live worlds without starting an expedition")
	game._command("chart","")
	game._command("select","2")
	check.call(game.selected == 2 and game.orbit.current and not pilot.active, "the orbital chart can inspect Cinder before starting")
	game._command("section","")
	check.call(game.ui.section.terrain == system.bodies[2] and game.ui.clear_site == null, "the title can inspect a locked world without modifying dig sites")
	game._command("close","")
	game._command("play","")
	check.call(game.ui.screen == "station" and pilot.at_station(), "Begin opens the flight console aboard the orbital station")
	game._command("tab","research")
	game._command("close","")
	check.call(game.ui.screen == "station", "closing the skill map returns to the station menu")
	game._command("deploy","1")
	check.call(pilot.at_station() and game.ui.screen == "station", "the station prevents deploying to Rime before the first excavation milestone")
	game._command("close","")
	for i in 12:
		await tree.physics_frame
	check.call(game.ui.screen == "play" and pilot.is_on_floor() and pilot.at_station(), "leaving the console puts the pilot on the physical deck")
	var deck: Vector3 = game.station.to_global(Vector3(-4.5,0,3.0))
	var normal: Vector3 = game.station.up_axis()
	var query := PhysicsRayQueryParameters3D.create(deck+normal*2,deck-normal,1)
	var deck_hit: Dictionary = pilot.get_world_3d().direct_space_state.intersect_ray(query)
	game.slot = 2
	var deck_plan: Dictionary = game._plan(deck_hit)
	check.call(not deck_plan.is_empty() and deck_plan.get("body", 0) == -1 and deck_plan.pose.basis.y.dot(normal) > 0.99,"player kit placement aligns to the station's own deck")
	if not deck_plan.is_empty() and game.economy.consume("floor"):
		game.outposts.place(deck_plan)
	game.slot = 0
	game._command("home","")
	# Use a reproducible expedition for input and collision regressions.
	system.regenerate(15731)
	preload("res://solar/living/site_checks.gd").run(game,check)
	game._command("chart","")
	game._command("journal","")
	check.call(game.ui.screen == "journal","open the expedition journal from the station chart")
	game._command("close","")
	check.call(game.ui.screen == "chart","closing the journal returns to the current star chart")
	game._command("close","")
	game._command("deploy","0")
	for i in 35:
		await tree.physics_frame
	check.call(game.ui.screen == "play" and pilot.camera.current and pilot.active and pilot.is_on_floor() and not pilot.at_station(), "Deploy lands the pilot on Vesper under local gravity")
	var hit: Dictionary = game._target()
	check.call(not hit.is_empty(), "the starting camera points at mineable ground in range")
	game._update_instruments()
	check.call(game.ui.hud_fx.aim in ["rock","ore"], "the reticle shows that the ground under it can be mined")
	await load("res://solar/pilot/pilot_checks.gd").run(tree, pilot, game.economy, check)
	var prior_mass: int = system.bodies[0].remaining
	game._primary()
	var had_pick_contact: bool = game.pick_contact != null
	game._select_key(KEY_2)
	check.call(had_pick_contact and game.pick_contact == null and game._gun_drawn(), "changing equipment cancels a pending pick strike")
	game._select_key(KEY_1)
	game.strike_left = 0.0
	game._primary()
	check.call(system.bodies[0].remaining == prior_mass,"pick wind-up leaves the aimed surface intact until contact")
	var rig = pilot._rig
	await tree.create_timer(rig.tool_motion.contact_time("pick")+.015,false,true).timeout
	var tip: Vector3 = pilot.camera.to_local(rig.pick.to_global(rig.tool_motion.PICK_TIP))
	check.call(Vector2(tip.x,tip.y).length() < .015 and tip.z < -.6,"the sharp end of the pick reaches the reticle on contact")
	check.call(system.bodies[0].remaining < prior_mass and game.economy.cargo_used() > 0, "the equipped pick modifies the live planet and puts ore in cargo")
	check.call(not game.ui.hud_fx._pickups.is_empty() and game.ui.hud_cargo.value > 0.0, "a strike floats its pickups by the reticle and fills the cargo bar")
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
	# Aim at a fresh, supported patch away from the first excavated pocket.
	var outward := Vector3.RIGHT
	var patch: Vector3 = system.surface_point(0,outward)
	pilot.global_transform = Transform3D(Basis.looking_at(Vector3.FORWARD,outward),patch + outward*1.2)
	pilot.velocity = Vector3.ZERO
	for i in 5: await tree.physics_frame
	pilot.camera.look_at(patch+outward*0.02,pilot.basis.z)
	check.call(not game._target().is_empty(), "the charge is aimed at an intact surface")
	game.slot = 1
	game._update_instruments()
	check.call(pilot._rig.held_charge.visible and not pilot._rig.tool.visible,"selecting dynamite puts the charge in hand")
	game.strike_left = 0.0
	game._primary()
	check.call(system.progress(0) == cleared_before and is_instance_valid(game.fuse_marker),"a planted charge is visible before it excavates")
	game._pause()
	await tree.create_timer(.65).timeout
	check.call(system.progress(0) == cleared_before and is_instance_valid(game.fuse_marker), "pause holds an active fuse until play resumes")
	game._play()
	await tree.create_timer(.65).timeout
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
	check.call(not pilot.transfer_active() and game.ui.screen == "chart", "the orbital map blocks a locked destination")
	system.mine(0,system.center_of(0),system.radius_of(0)*0.86)
	check.call(system.progress(0) >= 0.5 and system.can_land(1) and not system.can_land(2), "real excavation licenses Rime and leaves the next gate closed")
	game._command("transfer","1")
	game._open_chart()
	game._command("select","0")
	game._command("transfer","0")
	check.call(pilot.transfer_active() and "Transfer in progress" in game.ui.toast_label.text and not "Board the shuttle" in game.ui.toast_label.text, "re-plotting during a transfer explains the shuttle is already under way (%s)" % game.ui.toast_label.text)
	game._play()
	var mid_flight: Dictionary = game.snapshot()
	game._load_state(mid_flight)
	check.call(game.excavated[0] == -1.0 and game._expedition_stats().terrain_removed > 0.0, "an in-flight reload preserves live excavation progress before breakup")
	check.call(pilot.transfer_active() and pilot.mode == "shuttle" and pilot._travel_body == 1, "a save taken mid-transfer resumes the approach to Rime on load")
	for i in 480:
		await tree.physics_frame
		if not pilot.transfer_active():
			break
	check.call(not pilot.transfer_active() and pilot.body_id == 1 and pilot.mode == "shuttle", "the chart flies an approach to Rime")
	pilot.land_at(1)
	for i in 30:
		await tree.physics_frame
	check.call(pilot.is_on_floor() and pilot.body_id == 1, "the arrival pilot stands on the new planet")
	check.call(pilot.launch_shuttle() and pilot.dispatch_station(),"an unlocked world can return its shuttle to the station")
	for i in 600:
		await tree.physics_frame
		if not pilot.transfer_active(): break
	check.call(pilot.at_station() and game.outposts.pieces[0].get_meta("home_body") == -1,"the return trip docks at the player's constructed base")
	var state: Dictionary = game.snapshot()
	game._load_state(state)
	check.call(game.economy.credits == state.economy.credits and game.outposts.pieces.size() == 3 and game.outposts.pieces[2].get_meta("open") and system.serialize() == state.world and pilot.at_station(), "restoring retains the home deck, cut terrain, airlock, credits and station location")
	game.save_path = "user://solar-test-%d/legacy.save" % Time.get_ticks_usec()
	game.library.root = game.save_path + ".slots"
	game.library.legacy = game.save_path
	game.library.open_library()
	Frontier.use_saves = true
	for i in 3:
		game._save()
	var id: String = game.expedition_id
	var elapsed: float = game.play_seconds
	game.autosave_left = 0.1
	game._process(0.2)
	check.call(game.library.read_state(id).preview.seconds >= elapsed+0.19,"the play clock and periodic autosave advance together")
	var primary: String = game.library.root.path_join(id).path_join("autosave")
	check.call(game.library.read_state(id).data.world == state.world and FileAccess.file_exists(primary+".bak"),"repeated disk saves round-trip exact terrain and retain a backup")
	var resumed = Scene.instantiate()
	resumed.save_path = game.save_path
	viewport.add_child(resumed)
	check.call(resumed.has_save and resumed.ui.screen == "title" and resumed.economy.credits == game.economy.credits and resumed.world.serialize() == state.world,"a fresh game instance discovers the expedition and resumes the saved terrain")
	resumed.free()
	var saved_pilot: Dictionary = game.library.read_state(id).data.pilot
	var broken := FileAccess.open(primary,FileAccess.WRITE)
	broken.store_var({"incomplete":true})
	broken.close()
	check.call(game.library.read_state(id).data.pilot == saved_pilot and game.library.recovered,"a damaged primary save recovers the previous flight")
	game._save()
	check.call(FileAccess.file_exists(primary + ".bak") and not game.library.recovered,"saving after recovery preserves the valid backup")
	game._title()
	game._command("checkpoint","")
	game._resume()
	game.economy.credits += 91
	game._title()
	game._command("restart","")
	var second: String = game.expedition_id
	check.call(second != id and game.library.list_slots(false).size() == 2,"starting another expedition keeps the original active")
	game._command("library","")
	game._command("library_select",id)
	game._command("rename_slot","First survey")
	game._command("archive_slot",id)
	game._command("library_tab","archive")
	game._command("library_select",id)
	check.call(game.library.list_slots(true)[0].name == "First survey" and game.library.points(id).size() == 1,"renaming and archiving keep the original manual point")
	game._command("archive_slot",id)
	game._command("library_tab","active")
	game._command("library_select",id)
	game._command("load_point",game.library.points(id)[0].id)
	check.call(game.expedition_id == id and game.world.serialize() == state.world and game.economy.credits == state.economy.credits,"loading an older expedition's checkpoint restores its terrain and ledger")
	var newer_balance := 0
	for saved_point in game.library.points(id):
		if saved_point.get("label","") == "Before checkpoint restore":
			newer_balance = int(game.library.read_state(id,saved_point.id).data.economy.credits)
	check.call(newer_balance == state.economy.credits+91,"restoring a checkpoint preserves the newer autosave as an independently loadable point")
	game._command("library","")
	game._command("library_select",second)
	var delete_button: Button = null
	for button in game.ui.find_children("*","Button",true,false):
		if button.text == "Delete…": delete_button = button
	if delete_button: delete_button.pressed.emit()
	var confirm: ConfirmationDialog = game.ui.get_child(-1) as ConfirmationDialog
	check.call(confirm != null and game.library.list_slots(false).size() == 2,"clicking Delete opens confirmation and preserves both expeditions")
	if confirm:
		confirm.canceled.emit()
		await tree.process_frame
	if delete_button: delete_button.pressed.emit()
	confirm = game.ui.get_child(-1) as ConfirmationDialog
	if confirm: confirm.confirmed.emit()
	check.call(game.library.list_slots(false).size() == 1 and not game.library.read_state(id).is_empty(),"confirming deletion removes only the selected expedition")
	game._command("library_back","")
	game._resume()
	preload("res://solar/saves/library_checks.gd").run(game,check)
	Frontier.use_saves = false
	game.economy.perform("market","sell_all")
	for i in system.body_count():
		game.economy.visit(i)
		game.economy.collect({"prism":1}, i)
	game.economy.perform("contracts","atlas")
	check.call(game.economy.atlas_complete(),"the expedition ledger authorizes breakup after all world samples")
	game.core_seen.fill(true)
	for i in system.body_count(): system.inherit_landing(i)
	pilot.land_at(0)
	check.call(pilot.launch_shuttle(), "the endgame pilot can evacuate to the shuttle")
	game._open_chart()
	for i in system.body_count():
		game._command("select",str(i))
		game._command("fracture",str(i))
		check.call(not system.is_fractured(i),"breakup awaits a separate confirmation on body %d" % i)
		game._command("fracture",str(i))
	check.call(game._fractured_count() == system.body_count() and system.gravity_at(Vector3.ONE).is_zero_approx() and system.mine(0,Vector3.UP*20,3).is_empty() and game.outposts.pieces.size() == 1,"all confirmed breakups retire the gravity wells and keep the station base intact")
	var remains: Dictionary = system.serialize()
	system.restore({})
	system.restore(remains)
	check.call(system.is_fractured(1) and system.progress(2) == 1.0, "breakup survives restoring a slot")
	game._title()
	game._command("restart","")
	game._command("restart","")
	check.call(game.ui.screen == "station" and game._fractured_count() == 0 and game.economy.level == 1 and system.expedition_seed != state.world.seed and not system.can_land(1), "a completed campaign starts a fresh station expedition with a new seed and reset permits")
	var legacy: Dictionary = state.duplicate(true)
	legacy.version = 1
	legacy.world = {"seed":32918}
	legacy.economy.landings = {"0":true,"2":true}
	legacy.pilot.erase("station")
	legacy.pilot.body = 0
	game._load_state(legacy)
	check.call(system.expedition_seed == 32918 and system.layout_version == 0 and system.center_of(2) == Vector3(108,-12,-148) and system.can_land(2) and not system.can_land(1) and not system.can_land(3), "legacy expeditions keep their old orbital coordinates and previously visited destinations")
	var migrated: Dictionary = game.snapshot()
	game._load_state(migrated)
	check.call(migrated.version == 3 and system.can_land(2), "grandfathered landing permits survive subsequent saves")
	var industry_ok = await preload("res://tests/fieldworks_industry_checks.gd").run(game,tree,check)
	check.call(industry_ok == true, "the Fieldworks industry integration suite completed")
	var kits_ok = await preload("res://solar/industry/kit_checks.gd").in_game(game,tree,check)
	check.call(kits_ok == true, "the base-building integration checks completed")
	await _check_drill_overflow(game,tree,check)
	await preload("res://solar/ui/section_checks.gd").run(game,tree,check)
	viewport.queue_free()
	await tree.process_frame
	Frontier.use_saves = old_saves
	return true

static func _check_drill_overflow(game, tree: SceneTree, check: Callable) -> void:
	var pilot = game.pilot
	var eco = game.economy
	var owned: Dictionary = eco.serialize()
	owned.equipment = {"auger_drill":true}
	owned.research = {"edge":true,"powered_spindles":true}
	owned.selected_tool = "auger_drill"
	owned.level = 5
	owned.credits = 500
	owned.tool_energy = 60.0
	eco.restore(owned)
	eco.cargo = {"stone":eco.hold_capacity()}
	game.spoil.restore(game.world,[])
	game.slot = 0
	game.strike_left = 0
	pilot.set_stats(eco)
	pilot.land_at(0)
	game._play()
	var radial := Vector3.RIGHT
	var face: Vector3 = game.world.surface_point(0,radial)
	pilot.global_transform = Transform3D(Basis.looking_at(Vector3.FORWARD,radial),face+radial*1.6)
	pilot.velocity = Vector3.ZERO
	for i in 3: await tree.physics_frame
	pilot.camera.look_at(face,Vector3.UP)
	var before: int = game.world.bodies[0].remaining
	var cell: float = eco.tool_energy
	game._primary()
	check.call(before == game.world.bodies[0].remaining and eco.tool_energy == cell, "a full backpack stops a powered drill before it spends energy without an ejector")
	eco.perform("research","spoil_ejector")
	game._primary()
	var removed: int = before - game.world.bodies[0].remaining
	var saved: Dictionary = game.snapshot()
	var count := 0
	for pile in saved.spoil: count += game.spoil.units(pile.ore)
	check.call(removed > 0 and removed == count and is_equal_approx(eco.tool_energy,cell-eco.tool_energy_cost()) and eco.cargo_used() == eco.hold_capacity(),
		"a full backpack with an ejector cuts the aimed face, spends one stroke of energy and saves its complete yield as loose ore")
	if count <= 0: return
	game._load_state(saved)
	var pile: StaticBody3D = game.spoil._piles.keys()[0]
	var up := (pile.global_position-Vector3(game.world.center_of(0))).normalized()
	pilot.global_position = pile.global_position + up*1.6
	pilot.velocity = Vector3.ZERO
	for i in 3: await tree.physics_frame
	pilot.camera.look_at(pile.global_position,Vector3.UP if absf(up.y)<.8 else Vector3.RIGHT)
	eco.perform("market","sell_all")
	game._interact()
	check.call(eco.cargo_used() == count and not game.spoil.has_piles(),
		"right-clicking a restored ore pile returns its contents exactly once after selling cargo")
