extends RefCounted
## The procedural soundtrack: places switch the score's context, unknown places
## are ignored, volume is clamped, headless runs build nothing, the stem
## synthesis is a pure function, and the frontier drives the context.

static func run(tree: SceneTree, check: Callable) -> bool:
	var Score = load("res://solar/audio/score.gd")
	var score = Score.new()
	tree.root.add_child(score)
	check.call(score.current() == "", "a new score has no context until the game sets one")
	score.set_context("station")
	var station_ok: bool = score.current() == "station"
	score.set_context("flight")
	var flight_ok: bool = score.current() == "flight"
	score.set_world(2)
	score.set_context("surface")
	check.call(station_ok and flight_ok and score.current() == "surface" and score.world() == 2, "score context follows station, flight and surface on a chosen world")
	score.set_context("deep")
	score.set_context("disco")
	score.set_context("")
	check.call(score.current() == "deep", "an unknown place leaves the score's context unchanged")
	score.set_volume(2.0)
	var high: float = score.volume()
	score.set_volume(-1.0)
	var low: float = score.volume()
	score.set_volume(0.4)
	check.call(high == 1.0 and low == 0.0 and is_equal_approx(score.volume(), 0.4), "score volume is clamped to 0..1")
	score.set_threat(3.0)
	check.call(score.threat() == 1.0, "score threat is clamped to 0..1")
	if DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy":
		for i in 4:
			await tree.process_frame
		check.call(score.stems_built() == 0 and score.player_count() == 0 and score.get_child_count() == 0 and AudioServer.get_bus_index("Music") < 0, "a headless score generates no stems and creates no players or bus")
	score.queue_free()

	# A stem job: the main thread tracks its key itself and reads the worker's
	# result only once the task has completed.
	var worker = Score.new()
	worker._audio = true
	worker._streams["flight"] = AudioStreamWAV.new()
	worker._queue.append("station")
	worker._pump_jobs()
	var tracked: bool = worker._job_id >= 0 and worker._job_key == "station"
	worker._want("station")
	var not_requeued: bool = worker._queue.is_empty()
	var waited := 0
	while worker._job_id >= 0 and waited < 1200:
		await tree.process_frame
		worker._pump_jobs()
		waited += 1
	check.call(tracked and not_requeued and worker._job_id < 0 and worker._job_key == "" and worker.stems_built() == 2 and worker._streams["station"].get_length() > 1.0, "a stem job keeps its key on the main thread and hands over its result when done (%d frames)" % waited)
	worker.free()

	# Stem synthesis is pure math: the same request twice gives the same samples.
	var started := Time.get_ticks_msec()
	var a: PackedFloat32Array = Score.render("surface", 0, 2.0)
	var b: PackedFloat32Array = Score.render("surface", 0, 2.0)
	var peak := 0.0
	var energy := 0.0
	for s in a:
		peak = maxf(peak, absf(s))
		energy += s * s
	var rms := sqrt(energy / maxf(1.0, float(a.size())))
	check.call(a.size() == int(2.0 * Score.RATE) and a.size() == b.size() and a == b, "a music stem renders deterministically (%d samples, %d ms for two)" % [a.size(), Time.get_ticks_msec() - started])
	check.call(peak < 0.9 and rms > 0.01, "a music stem stays below clipping and is not silent (peak %.2f, rms %.3f)" % [peak, rms])
	var other: PackedFloat32Array = Score.render("surface", 2, 2.0)
	check.call(other.size() == a.size() and other != a, "each world gets its own surface music")

	# The frontier sets the context from the screen and the pilot's place.
	var Scene = load("res://solar/frontier.tscn")
	var Frontier = load("res://solar/frontier.gd")
	var old_saves: bool = Frontier.use_saves
	Frontier.use_saves = false
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(960, 540)
	tree.root.add_child(viewport)
	var game = Scene.instantiate()
	viewport.add_child(game)
	await tree.process_frame
	game._update_music()
	check.call(game.score != null and game.score.current() == "title", "the title screen plays the title music")
	game._command("play", "")
	for i in 3:
		await tree.physics_frame
	game._update_music()
	check.call(game.score.current() == "station", "docked at the station plays the station music")
	game._command("setting_preview", "music=0.2")
	check.call(is_equal_approx(game.score.volume(), 0.2), "the Music setting changes the score volume live")
	# In the field: surface and deep music with hysteresis, and field menus keep the field music.
	game.pilot.land_at(0)
	game._play()
	for i in 6:
		await tree.physics_frame
	game.fauna.force_depth = 0.0
	game._update_music()
	check.call(game.score.current() == "surface", "on foot under open sky plays the surface music (%s)" % game.score.current())
	game._desk("research")
	game._update_music()
	check.call(game.ui.screen == "desk" and game.score.current() == "surface", "the skill tree opened in the field keeps the field music (%s)" % game.score.current())
	game._play()
	var trail := PackedStringArray()
	for depth in [3.0, 4.0, 3.0, 2.5, 1.5, 3.0]:
		game.fauna.force_depth = depth
		game._update_music()
		trail.append(game.score.current())
	check.call(trail == PackedStringArray(["surface", "deep", "deep", "deep", "surface", "surface"]), "deep music starts past 3.5 m and ends above 2 m (%s)" % ", ".join(trail))
	game.fauna.force_depth = -1.0
	# The expedition clock stops on the pause page.
	game._pause()
	var clock: float = game.play_seconds
	game._process(0.5)
	var paused_clock: float = game.play_seconds
	game._play()
	game._process(0.5)
	check.call(is_equal_approx(paused_clock, clock) and game.play_seconds > paused_clock + 0.4, "time played does not count while paused (%.2f → %.2f → %.2f)" % [clock, paused_clock, game.play_seconds])
	game._begin_finale()
	check.call(game.score.current() == "finale", "the final breakup switches to the finale music")
	game.finale_pending = false
	Frontier.use_saves = old_saves
	game.queue_free()
	viewport.queue_free()
	await tree.process_frame
	return true
