extends RefCounted
## The campaign finale: a confirmed core breakup plays its sequence, the last
## world ends the expedition with a summary, the summary shows once per
## expedition and a new expedition can start from it.

const STAT_KEYS := ["play_seconds", "worlds", "terrain_removed", "credits_earned", "research", "creatures", "level"]

static func run(tree: SceneTree, check: Callable) -> bool:
	var Scene = load("res://solar/frontier.tscn")
	var Frontier = load("res://solar/frontier.gd")
	var Breakup = load("res://solar/world/breakup.gd")
	var audio := tree.root.get_node_or_null("Sfx")
	if audio != null:
		var fresh: Node = load("res://scripts/sfx.gd").new()
		var idle: bool = not fresh._streams.has("breakup")
		fresh._build_lazy("breakup")
		var built: AudioStreamWAV = fresh._streams.get("breakup")
		fresh.free()
		audio._streams.erase("breakup")
		audio.play("breakup", -80.0)
		check.call(idle and built != null and built.get_length() > 5.0 and audio._streams.has("breakup"), "the breakup rumble is synthesized on first play, not at boot")
	var old_saves: bool = Frontier.use_saves
	Frontier.use_saves = false
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960, 540)
	tree.root.add_child(viewport)
	var game = Scene.instantiate()
	viewport.add_child(game)
	var system = game.world
	var pilot = game.pilot
	game._command("play", "")
	for i in 3:
		await tree.physics_frame

	# The effect alone finishes and frees itself, headless or not.
	var effect = Breakup.new()
	game.add_child(effect)
	var ended: Array[bool] = [false]
	effect.finished.connect(func() -> void: ended[0] = true)
	effect.play(system, 3, game.orbit, 0.2)
	var frames := 0
	while not ended[0] and frames < 40:
		await tree.process_frame
		frames += 1
	await tree.process_frame
	check.call(ended[0] and not is_instance_valid(effect), "a core breakup sequence emits finished and frees itself (%d frames)" % frames)
	check.call(not system.is_fractured(3), "the breakup effect alone never changes the world's state")

	# Stage the endgame: atlas filed, every core exposed, pilot in the shuttle.
	game.economy.credits = 0
	for i in system.body_count():
		game.economy.visit(i)
		game.economy.collect({"prism": 1}, i)
		system.inherit_landing(i)
	game.economy.perform("contracts", "atlas")
	game.core_seen.fill(true)
	pilot.land_at(0)
	if not pilot.launch_shuttle():
		# Some random landing sites sit under an overhang; stage the shuttle in open sky instead.
		var sky: Vector3 = (pilot.global_position - Vector3(system.center_of(0))).normalized()
		pilot.global_position = Vector3(system.center_of(0)) + sky * (float(system.radius_of(0)) + 20.0)
		pilot._change_mode("shuttle")
	game.fauna.kills = 3
	game._open_chart()
	check.call(game.economy.atlas_complete() and pilot.mode == "shuttle" and game.ui.screen == "chart", "the finale checks start in the star chart from the shuttle")
	var last: int = system.body_count() - 1
	var doomed = game.fauna.spawn("mite", Vector3(system.center_of(0)) + Vector3.UP * (float(system.radius_of(0)) + 4.0))
	doomed.body_id = 0
	var bystander = game.fauna.spawn("mite", Vector3(system.center_of(1)) + Vector3.UP * (float(system.radius_of(1)) + 4.0))
	bystander.body_id = 1
	for i in last:
		game._command("select", str(i))
		game._command("fracture", str(i))
		game._command("fracture", str(i))
		if i == 0:
			check.call((not is_instance_valid(doomed) or doomed.is_queued_for_deletion()) and not game.fauna.creatures.has(doomed) and is_instance_valid(bystander) and not bystander.is_queued_for_deletion(), "fracturing a world frees the live creatures on it and only those")
			game.fauna.clear_all()
			check.call(system.is_fractured(0) and game.ui.screen == "breakup" and is_instance_valid(game.breakup), "confirming a breakup fractures the world at once and plays the sequence")
		for f in 4:
			await tree.process_frame
	check.call(game._fractured_count() == last and game.ui.screen == "chart" and game.breakup == null and not game.finale_seen, "breakups before the last return to the star chart without the summary")
	game._command("select", str(last))
	game._command("fracture", str(last))
	game._command("fracture", str(last))
	check.call(game.ui.screen == "breakup" and game._fractured_count() == system.body_count(), "the last world's breakup plays before the summary")
	for f in 4:
		await tree.process_frame
	var stats: Dictionary = game.ui.complete_stats
	var keyed := true
	for key in STAT_KEYS:
		keyed = keyed and stats.has(key)
	check.call(game.ui.screen == "complete" and keyed and game.finale_seen, "the last breakup ends in the expedition summary with every stat (%s)" % game.ui.screen)
	check.call(int(stats.get("worlds", 0)) == system.body_count() and int(stats.get("creatures", -1)) == 3 and int(stats.get("credits_earned", -1)) >= int(game.economy.credits) and int(stats.get("credits_earned", 0)) > 0, "the summary counts reclaimed worlds, repelled creatures and lifetime credits")
	var removed: float = float(stats.get("terrain_removed", -1.0))
	check.call(removed >= 0.0 and removed < 100.0, "terrain excavated reports the digging done before each breakup (%.1f%%)" % removed)
	var labels: Array[String] = []
	for button in game.ui.find_children("*", "Button", true, false):
		labels.append(button.text)
	check.call("New expedition" in labels and "Keep exploring" in labels, "the summary offers a new expedition and more exploring")

	game._command("keep_exploring", "")
	check.call(game.ui.screen == "play" and pilot.active, "Keep exploring returns to flight")
	game._command("chart", "")
	labels.clear()
	for button in game.ui.find_children("*", "Button", true, false):
		labels.append(button.text)
	check.call("Expedition record" in labels, "a finished campaign keeps the expedition record in the star chart")
	game._command("record", "")
	check.call(game.ui.screen == "complete", "the expedition record reopens the summary")
	game._command("keep_exploring", "")
	check.call(game.ui.screen == "chart", "closing the record returns to the star chart")

	var saved: Dictionary = game.snapshot()
	check.call(saved.get("finale_seen", false) == true, "the expedition remembers that its finale was shown")
	game._load_state(saved)
	game._resume()
	check.call(game.ui.screen != "complete", "reloading a finished expedition does not show the summary again")
	var older: Dictionary = saved.duplicate(true)
	older.erase("finale_seen")
	older.erase("excavated")
	game._load_state(older)
	check.call(not game.finale_seen, "a save without the finale key loads with the finale unseen")
	game._resume()
	check.call(game.ui.screen == "complete" and game.finale_seen, "a finished expedition that never saw its summary shows it on resume")

	var old_seed: int = system.expedition_seed
	game._command("finale_new", "")
	check.call(game.ui.screen == "station" and game._fractured_count() == 0 and system.expedition_seed != old_seed and not game.finale_seen and game.fauna.kills == 0, "New expedition from the summary starts a fresh system in-game")

	Frontier.use_saves = old_saves
	game.queue_free()
	viewport.queue_free()
	await tree.process_frame
	return true
