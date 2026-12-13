extends SceneTree
## Record gameplay from disposable staged expeditions. Never load a player's save.
var game
var output: String
var frames := 0
var pilot
var world

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	output = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	var script = load("res://solar/frontier.gd")
	script.use_saves = false
	game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	world = game.world
	pilot = game.pilot
	world.regenerate(15731)
	game._title()
	game._command("play","")
	game._command("deploy","0")
	game.shift.show(false)
	game._update_shift()
	await hold(32)
	var start := game.snapshot() as Dictionary
	print("shot mining ",frames)
	for i in 112:
		pilot._pitch = -.54 - .66*smoothstep(0.0,102.0,float(i))
		if i in [18,42,66,90]: game._primary()
		if i == 12: await snap("01-vesper")
		if i == 50: await snap("02-excavation")
		await step()
	print("shot survey ",frames)
	game._open_chart()
	game._command("section","")
	for i in 100:
		game.yaw += .005
		game.pitch -= .001
		if i == 48: game._mark_site(game.ui.section.global_position+game.ui.section.size*.5+Vector2(110,63))
		await step()
	game._command("close","")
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
	await hold(24)
	print("shot drill ",frames)
	for i in 108:
		pilot._pitch = -.54-.74*smoothstep(0.0,100.0,float(i))
		if i >= 18 and i%3 == 0: game._primary()
		if i == 27: await snap("03-auger")
		await step()
	game._load_state(start)
	game.economy.restore(gear)
	game.economy.perform("market","buy_hovercraft")
	pilot.set_stats(game.economy)
	game._play()
	await hold(10)
	pilot.engage_hovercraft()
	await hold(22)
	print("shot skimmer ",frames)
	for i in 120:
		pilot._pitch = -.12-.48*smoothstep(0.0,120.0,float(i))
		pilot._look_pending.x = 1.2
		if i == 60: await snap("04-skimmer")
		await step()
	game._conveyor_trial()
	game.shift.show(false)
	game._update_shift()
	await hold(148)
	print("shot trial ",frames)
	for i in 168:
		pilot._pitch = -.44-.22*smoothstep(0.0,164.0,float(i))
		pilot._look_pending.x = -1.5
		if i == 35: await snap("05-freight")
		if i == 156: await snap("06-auto-bore")
		await step()
	game._load_state(start)
	game._play()
	pilot.dock_station()
	game._play()
	await hold(32)
	print("shot station ",frames)
	for i in 90:
		pilot._pitch = -.2 + .35*smoothstep(0.0,89.0,float(i))
		pilot._look_pending.x = 3.4
		if i == 48: await snap("07-deck")
		await step()
	pilot.launch_shuttle()
	game._play()
	world.inherit_landing(2)
	pilot.dispatch_to(2)
	print("shot flight ",frames)
	for i in 205:
		if i == 60: await snap("08-flight")
		if i == 129: await snap("09-approach")
		await step()
	game._open_chart()
	game._command("select","2")
	await hold(15)
	print("shot cinder ",frames)
	for i in 80:
		game.yaw -= .006
		await step()
	world.fracture(2)
	game._play_breakup(2)
	print("shot fracture ",frames)
	for i in 185:
		if i == 101: await snap("10-fracture")
		await step()
	game._title()
	game.ui.show_globe(8)
	await hold(72)
	print("shot end ",frames)
	quit()


func hold(n: int) -> void:
	for i in n: await step()


func step() -> void:
	frames += 1
	await process_frame


func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(output.path_join(name+".png"))
	print("frame ",frames," ",name," ",img.get_size())
