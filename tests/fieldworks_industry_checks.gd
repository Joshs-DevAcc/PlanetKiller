extends RefCounted
const Catalog = preload("res://solar/economy/catalog.gd")
const Progression = preload("res://solar/economy/progression.gd")

static func run(game, tree: SceneTree, check: Callable) -> bool:
	var eco := Progression.new()
	eco.restore({"items":{"pipe":7,"belt":2},"credits":4000,"level":10,
		"research":{"indexer":true,"torque_clutch":true,"freight_network":true}})
	check.call(eco.items.get("belt") == 9 and not eco.items.has("pipe") and not Catalog.RECIPES.has("pipe"),
		"old loose pipe kits convert one for one and the workshop only offers belts")
	var line: Dictionary = Catalog.RECIPES.first_line
	eco.collect(line.cost, 0)
	var built := eco.perform("craft","first_line") != "Unavailable"
	check.call(built and eco.items.extractor == 1 and eco.items.inlet == 1 and eco.items.belt == 13
		and eco.items.depot == 1 and not eco.items.has("first_line") and eco.cargo_used() == 0,
		"one workshop transaction consumes the recipe and puts seven usable first-line kits into the palette")
	for id in ["cavity_guides","stator_windings","belt_bearings"]: eco.perform("research",id)
	check.call(eco.stat("bore_void_limit") == 6 and is_equal_approx(eco.stat("bore_recharge"),.40)
		and eco.stat("freight_velocity") == 1.5 and eco.stat("freight_rate") == 1.0,
		"cavity guides, charging windings and bearings change distinct machinery settings")

	var legacy: Dictionary = game.snapshot()
	legacy.version = 2
	legacy.erase("slot_kind")
	legacy.erase("freight")
	legacy.slot = 17
	legacy.structures = [{"kind":"pipe","pose":Transform3D.IDENTITY,"body":-1,"site":47}]
	game._load_state(legacy)
	check.call(game.SLOTS[game.slot] == "belt" and game.outposts.sites.has(47) and game.outposts.sites[47].get_meta("kit") == "belt",
		"a version-two placed pipe and selected pipe convert into a belt while preserving the site ID")
	legacy.slot = 18
	game._load_state(legacy)
	check.call(game.SLOTS[game.slot] == "splitter" and game.snapshot().slot_kind == "splitter",
		"slots following the old pipe keep their equipped fitting and now save by name")

	game._title()
	var controller = game.get_script()
	var old_saves: bool = controller.use_saves
	game.library.root = "user://fieldworks-test-%d/slots" % Time.get_ticks_usec()
	var previous: String = game.library.create("Existing expedition", game.snapshot())
	game.library.select(previous)
	game.expedition_id = previous
	controller.use_saves = true
	var before: Dictionary = game.library.read_state(previous)
	var count := int(game.library.list_slots(false).size())
	game._command("conveyor_trial","")
	check.call(game.ui.screen == "play" and game.expedition_id != previous and game.library.list_slots(false).size() == count+1
		and game.library.read_state(previous) == before and not game.pilot.at_station(),
		"the title's conveyor trial opens a separate playable expedition beside the line")
	if game.ui.screen != "play":
		controller.use_saves = old_saves
		return false
	var trial: Dictionary = game.snapshot()
	game.extractors.restore([])
	for n in 3: await tree.physics_frame
	var intake: StaticBody3D = game.outposts.sites[1]
	var socket := intake.global_transform * Vector3(0,.38,1.4)
	game.slot = 6
	var fit: Dictionary = game._plan({"collider":intake,"position":socket,"normal":intake.global_basis.y})
	check.call(not fit.is_empty() and fit.has("joined_socket") and game.extractors.deploy(fit.pose.origin,0,fit.route,fit.front,intake),
		"a bore placed after a Vesper intake fits the open receiving socket")
	if not fit.is_empty() and not game.extractors._sites.is_empty():
		var replacement = game.extractors._sites[0].rig
		check.call((replacement.global_transform*Vector3(0,.38,.66)).distance_to(socket) <= .34 and replacement.global_basis.z.dot(intake.global_basis.z) < -.8,
			"the installed replacement spout faces the intake and the pit opens away from the line")
	game._load_state(trial)
	game.outposts.restore([])
	for n in 3: await tree.physics_frame
	var rig: StaticBody3D = game.extractors._sites[0].rig
	game.pilot.global_transform = rig.global_transform.translated_local(Vector3(2.4,1.5,3.4))
	game.pilot.camera.look_at(rig.global_position+rig.global_basis.y*.7,rig.global_basis.y)
	game.slot = game.SLOTS.find("belt")
	game.turns = 0
	var belts: int = game.economy.items.belt
	var inlets: int = game.economy.items.inlet
	var preview: Dictionary = game._plan(game._target())
	game.outposts.show_preview(preview)
	game.strike_left = 0
	game.latched = false
	game.economy.items.erase("inlet")
	game._primary()
	check.call(game.outposts.pieces.is_empty() and game.economy.items.belt == belts,
		"a missing intake kit leaves the belt and the terrain untouched")
	game.economy.items.inlet = inlets
	game._primary()
	var coupled_ok: bool = game.outposts.pieces.size() == 1 and preview.get("fit_intake",false)
	if coupled_ok:
		var segment: StaticBody3D = game.outposts.pieces[0]
		coupled_ok = segment.global_transform.is_equal_approx(preview.pose) and segment.get_meta("coupled",false) and game.economy.items.belt == belts-1 and game.economy.items.inlet == inlets-1
		var installed: Array = game.outposts.serialize()
		game.outposts.restore(installed)
		segment = game.outposts.pieces[0]
		coupled_ok = coupled_ok and segment.get_meta("coupled",false)
		await tree.physics_frame
		game.pilot.camera.look_at(segment.global_transform*Vector3(0,.28,0),rig.global_basis.y)
		game._reclaim()
	check.call(coupled_ok,"clicking the preview couples a belt to the bore and spends exactly one belt and one intake kit")
	check.call(coupled_ok and game.outposts.pieces.is_empty() and game.economy.items.belt == belts and game.economy.items.inlet == inlets,
		"reclaiming the coupled belt returns both original kits")
	game._load_state(trial)
	for n in 3: await tree.physics_frame
	game._command("build","")
	game._command("palette_group","Industry")
	game._command("kit_info","belt")
	check.call(game.ui.screen == "desk" and game.ui.inspected.craft == "belt" and game.ui.work_mode == "Industry",
		"selecting a kit name in the build palette opens its specific Workshop guide")
	game._command("close","")
	for i in 4: await tree.physics_frame
	var starting_mass: int = game.world.bodies[0].remaining
	var mid := {}
	for i in 180:
		game.extractors._physics_process(.1)
		if mid.is_empty() and not game.outposts.network.lots.is_empty(): mid = game.snapshot()
	var delivered: int = game.economy.metric("freight_units")
	check.call(delivered > 0 and delivered <= starting_mass - game.world.bodies[0].remaining and not mid.is_empty(),
		"the trial bore removes virgin terrain, shows the resulting cargo in flight and delivers it")
	if not mid.is_empty():
		game._load_state(mid)
		var shipment: Array = game.outposts.network.serialize().lots
		check.call(shipment.size() == mid.freight.lots.size() and shipment[0].ore == mid.freight.lots[0].ore
			and is_equal_approx(shipment[0].t,mid.freight.lots[0].t),"the expedition snapshot resumes a real trial load at its saved place")
		var display = game.outposts.get_node("FreightLoads")
		display._process(0.0)
		var visible_units := 0
		for batch: MultiMeshInstance3D in display.get_children():
			visible_units += batch.multimesh.visible_instance_count
		check.call(visible_units == shipment.size() and visible_units > 0,
			"resumed freight displays exactly one specimen for each real traveling lot")
		var batch: MultiMeshInstance3D = display.get_node_or_null("Freight_" + str(shipment[0].ore))
		var shown: bool = batch != null and batch.multimesh.mesh == preload("res://solar/industry/mineral_sample.gd").mesh_for(shipment[0].ore)
		if shown and DisplayServer.get_name() != "headless":
			var world_pose := batch.global_transform * batch.multimesh.get_instance_transform(0)
			shown = world_pose.origin.distance_to(shipment[0].pos) < .001
		check.call(shown,"the visible load uses the saved mineral and the renderer places it at the simulated centre")
		game.outposts.network.step(.5,game.outposts.pieces,[])
		display._process(.5)
		var phase: float = game.outposts.network.belt_distance
		var drive: ShaderMaterial = game.outposts.get_meta("tread_drive")
		display._process(2.0)
		check.call(phase > 0.0 and is_equal_approx(float(drive.get_shader_parameter("belt_distance")),phase),
			"tread animation follows actual travel and stays still when the expedition simulation pauses")
		for i in 100: game.outposts.network.step(.1,game.outposts.pieces,[])
		display._process(0.0)
		var cleared: bool = game.outposts.network.lots.is_empty()
		for finished: MultiMeshInstance3D in display.get_children():
			cleared = cleared and finished.multimesh.visible_instance_count == 0
		check.call(cleared,"delivered specimens disappear from the belts without leaving stale instances")
	var depot: StaticBody3D = game.outposts.sites[4]
	var workbench: StaticBody3D = game.outposts.place({"kind":"workbench", "pose":depot.global_transform.translated_local(Vector3.RIGHT*2.5), "body":0})
	depot.set_meta("deposited", {"stone":2,"iron":1})
	var before_kits := int(game.economy.items.get("belt",0))
	game.industry.open(game,workbench)
	game._command("bench_info","belt")
	check.call(game.ui.screen == "industry" and depot.get_meta("deposited") == {"stone":2,"iron":1} and game.economy.cargo.is_empty(),
		"reading field workbench instructions preserves stockpile supplies")
	game._command("field_craft","belt")
	check.call(game.economy.items.belt == before_kits+4 and depot.get_meta("deposited").is_empty(),
		"fabricating from the recipe guide uses adjacent storage and grants the four advertised belts")
	controller.use_saves = old_saves
	return true
