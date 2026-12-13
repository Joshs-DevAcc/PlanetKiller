extends SceneTree
## Visual benchmark capture for the overhaul. Stages a disposable expedition on
## seed 15731 and saves the same twelve views before and after a visual change.
##   godot --path . --fixed-fps 60 --resolution 1280x720 -s res://tests/visual_benchmark.gd -- <dir> [shot ...]
## Shots: title vesper cave pick drill bore belts skimmer station flight ilyra breakup
## Add "seq" to also save every frame of the pick and drill strokes for recordings.
var game
var output: String
var wanted: Array = []
var sequence := false
var frames := 0
var pilot
var world
var start: Dictionary
var timings := {}

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	for a in args.slice(1):
		if a == "seq": sequence = true
		else: wanted.append(a)
	DirAccess.make_dir_recursive_absolute(output)
	var script = load("res://solar/frontier.gd")
	script.use_saves = false
	game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	world = game.world
	pilot = game.pilot
	world.regenerate(15731)
	game._title()
	if want("title"):
		game.ui.show_globe(0)
		await hold(40)
		await snap("01-title")
	game._command("play","")
	game._command("deploy","0")
	game.shift.show(false)
	game._update_shift()
	await hold(32)
	start = game.snapshot()
	if want("vesper"):
		pilot._pitch = -.18
		await hold(20)
		await snap("02-vesper-surface")
	if want("arch"):
		await _arch()
	if want("pick"):
		await _pick()
	if want("cave"):
		await _cave()
	if want("drill"):
		await _drill()
	if want("skimmer"):
		await _skimmer()
	if want("bore") or want("belts"):
		await _factory()
	if want("station") or want("flight"):
		await _station_and_flight()
	if want("ilyra"):
		await _ilyra()
	if want("breakup"):
		await _breakup()
	var f := FileAccess.open(output.path_join("timings.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify(timings,"  "))
	print("benchmark done ",frames," frames")
	quit()


func want(shot: String) -> bool:
	return wanted.is_empty() or shot in wanted


func _pick() -> void:
	game._load_state(start)
	game._play()
	pilot._pitch = -.62
	await hold(16)
	# Three strokes; the second one is captured around contact.
	for stroke in 3:
		game._primary()
		for i in 30:
			if stroke == 1 and i in [3,7,9,14]:
				await snap("03-pick-%02d" % i)
			elif sequence and stroke == 1:
				await snap("seq-pick/%03d" % i,true)
			await step()


func _arch() -> void:
	# Stand a few metres from Vesper's first sandstone arch, facing it.
	var dressing = world.dressings.get(0)
	if dressing == null or dressing.arches.is_empty():
		return
	game._load_state(start)
	game._play()
	# The sunniest arch makes the clearest picture.
	var arch: Node3D = dressing.arches[0]
	for candidate: Node3D in dressing.arches:
		if candidate.position.normalized().dot(world.SUN_DIR.normalized()) > arch.position.normalized().dot(world.SUN_DIR.normalized()):
			arch = candidate
	var body = world.bodies[0]
	var mid: Vector3 = arch.position
	var up: Vector3 = mid.normalized()
	var side: Vector3 = arch.transform.basis.z.normalized()
	var stand: Vector3 = body.surface((mid + side*5.6 + arch.transform.basis.x*1.2).normalized())
	pilot.global_position = world.center_of(0) + stand + up*1.2
	pilot.velocity = Vector3.ZERO
	var toward: Vector3 = (mid - stand).normalized()
	pilot.global_basis = pilot._heading(stand.normalized(),toward)
	pilot._pitch = .16
	await hold(40)
	await snap("02-vesper-arch")


func _cave() -> void:
	game._load_state(start)
	game._play()
	var body = world.bodies[0]
	var chamber: Vector3 = body.cave_points[2]
	var up: Vector3 = chamber.normalized()
	pilot.global_position = world.center_of(0) + chamber - up*1.2
	pilot.velocity = Vector3.ZERO
	pilot._pitch = -.15
	await hold(50)
	await snap("04-cave")
	pilot._look_pending.x = 2.2
	await hold(30)
	await snap("04-cave-b")


func _drill() -> void:
	game._load_state(start)
	var gear: Dictionary = game.economy.serialize()
	gear.level = 6
	gear.credits = 2800
	gear.equipment = {"alloy_pick":true,"auger_drill":true}
	gear.research = {"edge":true,"powered_spindles":true}
	gear.selected_tool = "auger_drill"
	gear.tool_energy = 80.0
	game.economy.restore(gear)
	pilot.set_stats(game.economy)
	game._play()
	pilot._pitch = -.7
	await hold(24)
	for i in 72:
		if i%3 == 0: game._primary()
		if i == 30: await snap("05-drill")
		elif sequence and i < 60: await snap("seq-drill/%03d" % i,true)
		await step()


func _skimmer() -> void:
	game._load_state(start)
	var gear: Dictionary = game.economy.serialize()
	gear.level = 6
	gear.credits = 9000
	game.economy.restore(gear)
	game.economy.perform("market","buy_hovercraft")
	pilot.set_stats(game.economy)
	game._play()
	await hold(10)
	pilot.engage_hovercraft()
	await hold(30)
	for i in 70:
		pilot._pitch = -.25
		pilot._look_pending.x = 1.0
		if i == 50: await snap("08-skimmer")
		await step()


func _factory() -> void:
	game._conveyor_trial()
	game.shift.show(false)
	game._update_shift()
	await hold(148)
	for i in 168:
		pilot._pitch = -.44-.22*smoothstep(0.0,164.0,float(i))
		pilot._look_pending.x = -1.5
		if i == 35: await snap("07-conveyor")
		if i == 156: await snap("06-bore")
		await step()


func _station_and_flight() -> void:
	game._load_state(start)
	game._play()
	pilot.dock_station()
	game._play()
	await hold(32)
	for i in 50:
		pilot._pitch = -.1
		pilot._look_pending.x = 3.0
		if i == 40: await snap("09-station")
		await step()
	pilot.launch_shuttle()
	game._play()
	world.inherit_landing(2)
	pilot.dispatch_to(2)
	for i in 70:
		if i == 60: await snap("10-flight")
		await step()


func _ilyra() -> void:
	game._load_state(start)
	world.inherit_landing(8)
	pilot.land_at(8)
	game._play()
	await hold(40)
	pilot._pitch = -.12
	await hold(10)
	await snap("11-ilyra")


func _breakup() -> void:
	game._load_state(start)
	game._play()
	game._open_chart()
	game._command("select","2")
	await hold(15)
	world.fracture(2)
	game._play_breakup(2)
	for i in 110:
		if i == 101: await snap("12-breakup")
		await step()


func hold(n: int) -> void:
	for i in n: await step()


func step() -> void:
	frames += 1
	var t := Time.get_ticks_usec()
	await process_frame
	timings[frames] = (Time.get_ticks_usec()-t)/1000.0


func snap(name: String, quiet := false) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := output.path_join(name+".png")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	if not quiet:
		print("frame ",frames," ",name," ",img.get_size())
