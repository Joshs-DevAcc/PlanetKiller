extends SceneTree
## Close-up renders of base construction for spotting z-fighting and checking
## decor placement. Stages a disposable Vesper expedition (seed 15731).
##   xvfb-run godot --path . --resolution 1280x720 -s res://tests/base_gallery.gd -- <dir>
var game
var output: String
var cam := Camera3D.new()

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	output = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(output)
	load("res://solar/frontier.gd").use_saves = false
	game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	game._title()
	game._command("play","")
	game._command("deploy","0")
	game.shift.show(false)
	game._update_shift()
	for i in 40: await process_frame
	var world = game.world
	var outposts = game.outposts
	# Build a level pad 30 m above the landing shelf so the ground never intrudes.
	var up: Vector3 = (game.pilot.global_position - world.center_of(0)).normalized()
	var origin: Vector3 = game.pilot.global_position + up * 30.0
	var east := up.cross(Vector3.FORWARD).normalized()
	var basis := Basis(east, up, east.cross(up)).orthonormalized()
	var kinds := ["floor","grate","platform","mount","foundation","skylight","ceiling","roof"]
	for i in kinds.size():
		var at := origin + basis * Vector3((i % 4) * 2.8 - 4.2, 0, (i / 4) * 2.8 - 1.4)
		outposts.place({"kind":kinds[i],"pose":Transform3D(basis,at),"body":0,"parent":0,"anchored":false})
	game.pilot.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(cam)
	cam.far = 4000.0
	cam.make_current()
	var views := {
		"overview": Vector3(0, 6.5, 9.0),
		"grazing": Vector3(-9.0, 1.2, 6.0),
		"far": Vector3(0, 9.0, 26.0),
	}
	for view in views:
		cam.global_position = origin + basis * views[view]
		cam.look_at(origin, up)
		for i in 6: await process_frame
		await snap(view)
	for i in kinds.size():
		var at := origin + basis * Vector3((i % 4) * 2.8 - 4.2, 0, (i / 4) * 2.8 - 1.4)
		cam.global_position = at + basis * Vector3(1.6, 1.3, 2.4)
		cam.look_at(at, up)
		for f in 4: await process_frame
		await snap("kit-" + kinds[i])
	if outposts.get("Kits") != null and "wall_lamp" in outposts.KITS:
		# Away from the station, on the sunward side of Vesper.
		var sunward: Vector3 = game.world.SUN_DIR.normalized()
		var room_up := sunward
		var room_east := room_up.cross(Vector3.UP).normalized()
		var room_basis := Basis(room_east, room_up, room_east.cross(room_up)).orthonormalized()
		await _room(outposts, game.world.center_of(0) + sunward * (game.world.radius_of(0) + 45.0), room_basis, room_up)
	quit()


## A furnished 2 x 2 room built with the same aim-and-snap rules as play.
func _room(outposts, origin: Vector3, basis: Basis, up: Vector3) -> void:
	var center: Vector3 = game.world.center_of(0)
	var aim := func(host, local: Vector3, kind: String, turns := 0):
		var plan: Dictionary = outposts.layout(kind, {"collider": host, "position": host.global_transform * local, "normal": up}, center, -basis.z, turns, up)
		if plan.is_empty():
			print("refused ", kind, " at ", local)
			return null
		return outposts.place(plan)
	var decks := []
	for x in 2:
		for z in 2:
			decks.append(outposts.place({"kind":"foundation" if z == 0 else "floor","pose":Transform3D(basis, origin + basis * Vector3(x * 2.8 - 1.4, 0, z * 2.8 - 1.4)),"body":0}))
	var back_left = aim.call(decks[0], Vector3(0, 0.18, -1.3), "wall")
	var back_right = aim.call(decks[2], Vector3(0, 0.18, -1.3), "bulkhead")
	var left = aim.call(decks[0], Vector3(-1.3, 0.18, 0), "wall")
	aim.call(decks[1], Vector3(-1.3, 0.18, 0), "window")
	var right = aim.call(decks[2], Vector3(1.3, 0.18, 0), "wall")
	aim.call(back_left, Vector3(-0.35, 1.7, 0.1), "banner")
	aim.call(back_left, Vector3(0.7, 1.6, 0.1), "wall_lamp")
	aim.call(back_right, Vector3(-0.7, 1.6, 0.12), "wall_lamp")
	aim.call(back_right, Vector3(0.35, 1.5, 0.12), "wall_screen")
	var shelf = aim.call(left, Vector3(0, 1.3, 0.1), "wall_shelf")
	if shelf == null: shelf = aim.call(left, Vector3(0, 1.3, -0.1), "wall_shelf")
	if shelf:
		aim.call(shelf, Vector3(-0.35, 0.0, 0.17), "lantern")
		aim.call(shelf, Vector3(0.35, 0.0, 0.17), "potted_fern")
	if right:
		aim.call(right, Vector3(0.0, 1.5, -0.1), "wall_lamp")
		aim.call(right, Vector3(0.0, 1.5, 0.1), "wall_lamp")
	aim.call(decks[0], Vector3(-1.3, 0.18, -1.3), "potted_fern")
	aim.call(decks[1], Vector3(-1.3, 0.18, -1.3), "crates")
	aim.call(decks[3], Vector3(1.3, 0.18, 1.3), "locker", 3)
	var table = aim.call(decks[3], Vector3(-1.1, 0.18, 0.2), "mess_table", 1)
	if table:
		aim.call(table, Vector3(0.5, 0.82, 0.2), "toolbox")
		aim.call(table, Vector3(-0.6, 0.82, -0.1), "lantern")
	aim.call(decks[1], Vector3(0.6, 0.18, 0.9), "bench")
	aim.call(decks[1], Vector3(-1.3, 0.18, 1.3), "potted_fern")
	var views := {"room-front": Vector3(0.4, 2.6, 5.8), "room-corner": Vector3(2.4, 1.9, 3.6), "room-left": Vector3(-0.6, 1.8, 2.2)}
	for view in views:
		cam.global_position = origin + basis * views[view]
		cam.look_at(origin + basis * Vector3(0, 0.9, -0.6), up)
		for i in 6: await process_frame
		await snap(view)



func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(output.path_join(name + ".png"))
	print("saved ", name)
