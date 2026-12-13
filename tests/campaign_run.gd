extends SceneTree
## Full progression regression. Run with --headless --fixed-fps 60 --path .
## -s res://tests/campaign_run.gd -- 15731. The optional argument selects the system.
## Append --drills after the seed to use powered hand tools in place of charges.
## Add --invest to buy each freight rank after research with a 2,000 cr reserve.
## Fixed FPS skips real-time waiting. The bot jumps directly between exposed rock
## faces and calls workshop/market transactions without browsing menus. It uses a
## charge-heavy route once it can afford restocking. Headless breakup skips visuals.
## Flight, collision checks, mining inputs, cooldown, energy, inventory, prices,
## autosaves, landing permits, samples and the finale all use production logic.
## This measures reachability, not player completion time or rendering performance.
const Frontier = preload("res://solar/frontier.tscn")
const UPGRADES := ["edge","pannier","powered_spindles","rack","handle","bearings",
	"charge","shaped_charge","cavity_blasting","harmonics","lattice","shock_ring","resonant_blasting"]
const DRILL_UPGRADES := ["edge","pannier","powered_spindles","rack","handle","bearings",
	"field_notes","impact_piston","harmonics","indexer","auger","shank","cutting_flutes"]
var drills_only := false
var invest := false
var game
var elapsed_ms := 0
var route := RandomNumberGenerator.new()
var cuts := {}
var sold := 0
var selected_seed := 15731


func _initialize() -> void:
	run.call_deferred()
	create_timer(5000.0).timeout.connect(func(): fail("Simulation time limit exceeded."))


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): selected_seed = args[0].to_int()
	drills_only = args.has("--drills")
	invest = args.has("--invest")
	if selected_seed <= 0 or DisplayServer.get_name() != "headless":
		fail("Run in headless mode with a positive expedition seed.")
		return
	elapsed_ms = Time.get_ticks_msec()
	route.seed = selected_seed
	game = Frontier.instantiate()
	# A separate path prevents discovery, import or replacement of player saves.
	game.save_path = "user://qa-campaign/%s/legacy.save" % Crypto.new().generate_random_bytes(8).hex_encode()
	game.settings_path = game.save_path + ".settings"
	root.add_child(game)
	game.world.regenerate(selected_seed)
	game._command("restart","")
	if game.ui.screen != "station" or game.world.expedition_seed != selected_seed or game.world.body_count() != 9:
		fail("Fresh nine-world expedition unavailable.")
		return
	print("CAMPAIGN start seed=%d" % selected_seed)
	game._command("deploy","1")
	if not game.pilot.at_station():
		fail("The first permit was bypassed.")
		return
	game._command("deploy","0")
	for id in game.world.body_count():
		if id > 0 and not await flight(id):
			fail("Could not reach %s." % game.world.body_name(id))
			return
		if not await excavate(id):
			fail("Excavation stalled on %s." % game.world.body_name(id))
			return
		if not await launch(id):
			fail("No shuttle launch from %s." % game.world.body_name(id))
			return
	if not await finish_campaign():
		fail("Campaign completion or record recovery failed.")
		return
	if invest and game.economy.freight_rank != game.world.body_count():
		fail("Missing freight expansion after the final reload.")
		return
	print("CAMPAIGN PASS seed=%d cuts=%s sales=%d stats=%s elapsed_ms=%d" % [
		selected_seed,cuts,sold,game._expedition_stats(),Time.get_ticks_msec()-elapsed_ms])
	await shutdown(0)


func fail(reason: String) -> void:
	if is_instance_valid(game):
		print("screen=",game.ui.screen," mode=",game.pilot.mode," atlas=",game.economy.metric("atlas"),
			" cores=",game.core_seen," stats=",game._expedition_stats())
	push_error("CAMPAIGN FAIL " + reason)
	shutdown(1)


func shutdown(code: int) -> void:
	if is_instance_valid(game): game.queue_free()
	await process_frame
	await preload("res://tests/test_audio.gd").drain(root)
	quit(code)


func flight(id: int) -> bool:
	game._open_chart()
	game._command("select",str(id))
	game._command("transfer",str(id))
	if not game.pilot.transfer_active(): return false
	for tick in 500:
		await physics_frame
		if tick == 30 and id == 4:
			if not reload_slot() or not game.pilot.transfer_active(): return false
		if not game.pilot.transfer_active(): break
	if game.pilot.transfer_active() or game.pilot.body_id != id: return false
	game.pilot._toggle_flight()
	return game.pilot.mode == "foot" and game.pilot.body_id == id


func reload_slot() -> bool:
	if not game._save(): return false
	var before: Dictionary = game.snapshot()
	var expedition: String = game.expedition_id
	if not game._switch_state(expedition): return false
	game._resume()
	var after: Dictionary = game.snapshot()
	for key in ["world","economy","cores","excavated","finale_seen"]:
		if before[key] != after[key]:
			print("Reload mismatch: ",key)
			return false
	return game.expedition_id == expedition


func radial() -> Vector3:
	var angle := route.randf_range(0,TAU)
	var y := route.randf_range(-1.0,1.0)
	return Vector3(cos(angle)*sqrt(1-y*y),y,sin(angle)*sqrt(1-y*y))


func aim(id: int, up: Vector3) -> bool:
	var face: Vector3 = game.world.surface_point(id,up)
	if (face-Vector3(game.world.center_of(id))).dot(up) <= 0.0: return false
	var pilot = game.pilot
	pilot.basis = pilot._heading(up,Vector3.FORWARD)
	pilot.up_direction = up
	pilot.global_position = face+up*1.6
	pilot.velocity = Vector3.ZERO
	pilot._pitch = -1.52
	pilot._reset_camera()
	var hit: Dictionary = game._target()
	return not hit.is_empty() and hit.collider.get_meta("solar_body",-1) == id


func launch(id: int) -> bool:
	for attempt in 64:
		await physics_frame
		if aim(id,radial()) and game.pilot.launch_shuttle(): return true
	return false


# One hand-in per large blast makes room in a small starter pack.
func sell() -> void:
	if game.economy.cargo_used() == 0: return
	game.economy.perform("market","sell_all")
	sold += 1
	for skill in (DRILL_UPGRADES if drills_only else UPGRADES):
		if not game.economy.installed(skill):
			if game.economy.perform("research",skill) == "Unavailable": break
	if invest:
		var eco = game.economy
		while eco.freight_rank < eco.freight_limit():
			var offer: Dictionary = eco.freight_offer()
			if not offer.enabled or eco.credits < offer.price + 2000: break
			if eco.perform("market", offer.id) == "Unavailable": break
	game.pilot.set_stats(game.economy)


func prepare() -> bool:
	var eco = game.economy
	for kit in ["alloy_pick","liner","auger_drill","bore_drill"]:
		if kit == "bore_drill" and cuts.get("auger_drill",0) < 2: continue
		if kit == "liner":
			if eco.owns_tool("auger_drill") or eco.items.get("liner",0) >= 2: continue
		if eco.can_fabricate(kit):
			eco.perform("craft",kit)
			game.pilot.set_stats(eco)
	var use_charge: bool = not drills_only and eco.owns_tool("bore_drill") and cuts.get("bore_drill",0) >= 3
	if not eco.can_mine() or (use_charge and eco.cargo_used() > 0): sell()
	if use_charge and eco.items.get("dynamite",0) == 0:
		if eco.perform("market","buy_dynamite") == "Unavailable": return false
	game._select_key(KEY_3 if use_charge else KEY_1)
	return true


func excavate(id: int) -> bool:
	var world = game.world
	var eco = game.economy
	var next := id+1
	for tick in 120:
		await physics_frame
		if tick >= 20 and game.pilot.is_on_floor(): break
	if not eco.has_landed(id) or not game.pilot.is_on_floor(): return false
	if next < world.body_count() and world.can_land(next): return false
	if eco.perform("contracts","atlas") != "Unavailable": return false
	var mass: int = world.bodies[id].remaining
	var direction := radial()
	var strokes := 0
	for attempt in 1100:
		if not prepare(): return false
		var blast: bool = game.slot == 1
		var cost: float = 0.0 if blast else eco.tool_energy_cost()
		for tick in 180:
			await physics_frame
			if game.strike_left <= 0.0 and eco.tool_energy >= cost: break
		if game.pilot.mode != "foot" or game.pilot.at_station(): return false
		if game.core_seen[id] or attempt%(15 if drills_only else 7) == 0: direction = radial()
		if not aim(id,direction):
			direction = radial()
			continue
		var before: int = world.bodies[id].remaining
		var source: String = "charge" if blast else eco.tool_id()
		game._primary()
		for tick in 100:
			await physics_frame
			if game.pick_contact == null and not is_instance_valid(game.fuse_marker): break
		var removed: int = before - world.bodies[id].remaining
		if removed <= 0:
			direction = radial()
			continue
		cuts[source] = int(cuts.get(source,0))+1
		strokes += 1
		if next < world.body_count() and world.can_land(next) != (world.progress(id) >= .5): return false
		if strokes%100 == 0:
			print("CAMPAIGN progress ",world.body_name(id)," ",world.progress(id)," ",cuts," ",eco.cargo)
		if game.core_seen[id] and world.progress(id) >= .5: break
	sell()
	print("ECONOMY %s credits=%d earned=%d freight=%d pack=%d sales=%d" % [
		world.body_name(id),eco.credits,eco.lifetime_credits,eco.freight_rank,eco.hold_capacity(),sold])
	print("CAMPAIGN %s removed=%d cleared=%.2f%% core=%s cuts=%d level=%d atlas=%d prism=%d" % [
		world.body_name(id),mass-world.bodies[id].remaining,100.0*world.progress(id),game.core_seen[id],
		strokes,eco.level,eco.metric("atlas"),eco.metric("prism")])
	if id == 2 and eco.metric("prism") == 0: return false
	if id == 6 and not reload_slot(): return false
	return world.progress(id) >= .5 and game.core_seen[id]


func finish_campaign() -> bool:
	if game.economy.metric("atlas") != 19: return false
	game._command("tab","contracts")
	game._command("perform","atlas")
	game._command("close","")
	if not game.economy.atlas_complete(): return false
	game._open_chart()
	for id in game.world.body_count():
		game._command("select",str(id))
		game._command("fracture",str(id))
		if game.world.is_fractured(id): return false
		game._command("fracture",str(id))
		if not game.world.is_fractured(id): return false
		for tick in 10:
			await process_frame
			if game.ui.screen != "breakup": break
		if game.ui.screen != ("complete" if id == 8 else "chart"): return false
		if id == 3:
			if not reload_slot() or game._fractured_count() != 4: return false
			game._open_chart()
	if not game.finale_seen or game._fractured_count() != 9: return false
	var removed: float = game.ui.complete_stats.terrain_removed
	if removed < 50.0 or removed >= 100.0: return false
	game._command("keep_exploring","")
	if not reload_slot(): return false
	game._open_chart()
	game._command("record","")
	return game.ui.screen == "complete" and game._expedition_stats().worlds == 9 and is_equal_approx(game.ui.complete_stats.terrain_removed,removed)
