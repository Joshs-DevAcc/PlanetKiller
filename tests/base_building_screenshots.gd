extends SceneTree
## Requires a display renderer. Pass the screenshot directory after --.
## Builds a small showcase base with the base-building kits and captures it,
## the Utility palette, a real-shape placement ghost and the Supplies workshop.
const Kits = preload("res://solar/industry/base_kits.gd")

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	var dest := args[0]
	root.size = Vector2i(1600, 900)
	DirAccess.make_dir_recursive_absolute(dest)
	load("res://solar/frontier.gd").use_saves = false
	var game = load("res://solar/frontier.tscn").instantiate()
	root.add_child(game)
	game.world.regenerate(15731)
	game._command("play", "")
	game._command("close", "")
	game._command("deploy", "0")
	for i in 30:
		await physics_frame
	var pilot = game.pilot
	var build = game.outposts
	var body: int = pilot.body_id
	var center: Vector3 = game.world.center_of(body)
	var up: Vector3 = (pilot.global_position - center).normalized()
	var ahead: Vector3 = (-pilot.camera.global_basis.z).slide(up).normalized()
	var spot: Vector3 = game.world.surface_point(body, up)
	var origin := Transform3D(Basis.looking_at(ahead, up), spot + up * 0.35)
	var bay: float = build.BAY
	var put := func(kind: String, local: Vector3, turn := 0.0) -> StaticBody3D:
		var pose: Transform3D = origin * Transform3D(Basis(Vector3.UP, turn), local)
		if local.y == 0.0 and kind not in ["floor", "foundation"]:
			# Free-standing pieces rest on the real ground, upright to the planet.
			var ground: Vector3 = game.world.surface_point(body, (pose.origin - center).normalized())
			var radial: Vector3 = (ground - center).normalized()
			pose = Transform3D(Basis.looking_at((-pose.basis.z).slide(radial).normalized(), radial), ground)
		return build.place({"kind": kind, "pose": pose, "body": body, "anchored": false})
	# A 3 × 2 deck: foundations at the back, plain floor at the front.
	for x in [-1, 0, 1]:
		for z in [0, -1]:
			put.call("foundation" if z == -1 else "floor", Vector3(x * bay, 0, z * bay))
	# Back wall: glazed, shutter, glazed. Sides: archway and plain wall.
	put.call("glass_wall", Vector3(-bay, 0.18, -1.5 * bay))
	put.call("shutter", Vector3(0, 0.18, -1.5 * bay))
	put.call("glass_wall", Vector3(bay, 0.18, -1.5 * bay))
	put.call("archway", Vector3(-1.5 * bay, 0.18, -bay), PI / 2)
	put.call("wall", Vector3(1.5 * bay, 0.18, -bay), PI / 2)
	for x in [-1, 1]:
		put.call("railing", Vector3(x * bay, 0.18, 0.5 * bay))
	put.call("skylight", Vector3(-bay, 0.18 + 2.45, -bay))
	put.call("skylight", Vector3(bay, 0.18 + 2.45, -bay))
	# Fixtures on the decks and the ground around them.
	put.call("locker", Vector3(-1.75 * bay / 1.4, 0.18, -bay - 0.6))
	put.call("medbay", Vector3(-0.35 * bay, 0.18, -bay - 0.55), PI)
	put.call("crusher", Vector3(bay + 0.2, 0.18, -bay - 0.3))
	put.call("mess_table", Vector3(-bay, 0.18, 0.1))
	put.call("bench", Vector3(-bay, 0.18, 0.95))
	put.call("planter", Vector3(0, 0.18, 0.7))
	put.call("jump_pad", Vector3(bay, 0.18, 0))
	put.call("lamp_post", Vector3(-2.2 * bay, 0, 0.6 * bay))
	put.call("floodlight", Vector3(2.3 * bay, 0, 0.3 * bay), PI * 0.15)
	put.call("turret", Vector3(2.2 * bay, 0, -1.7 * bay))
	put.call("beacon", Vector3(-2.3 * bay, 0, -1.8 * bay))
	put.call("antenna", Vector3(1.2 * bay, 2.6, -1.2 * bay))
	put.call("flag", Vector3(0.4, 0, 1.1 * bay))
	put.call("crates", Vector3(-2.0 * bay, 0, -0.6 * bay))
	put.call("ramp", Vector3(0, 0, 1.4 * bay), PI)
	# Stand back and look at it through a free camera.
	pilot.global_position = origin * Vector3(0, 6.0, 30.0)
	var eye := Camera3D.new()
	game.add_child(eye)
	eye.global_position = origin * Vector3(5.5, 4.2, 12.5)
	eye.look_at(origin * Vector3(0, 1.0, -1.2), up)
	eye.fov = 62.0
	eye.make_current()
	game.ui.visible = false
	for i in 30:
		await physics_frame
	await shot(dest.path_join("base-showcase.png"))
	eye.global_position = origin * Vector3(-1.2, 1.7, 2.6)
	eye.look_at(origin * Vector3(0.4, 1.0, -3.6), up)
	await shot(dest.path_join("base-interior.png"))
	eye.queue_free()
	pilot.camera.make_current()
	game.ui.visible = true
	# Palette, Utility tab.
	game.economy.cargo = {"stone": 40, "iron": 30, "copper": 30, "quartz": 10}
	game.economy.items["lamp_post"] = 3
	game._command("build", "")
	game._command("palette_group", "Utility")
	await shot(dest.path_join("build-palette.png"))
	game._play()
	# The ghost of a turret, previewed on the middle front deck.
	var deck: StaticBody3D = null
	for part in build.pieces:
		if part.get_meta("kit") == "floor" and part.global_position.distance_to(origin.origin) < 0.5: deck = part
	var top: Vector3 = deck.global_position + deck.global_basis.y * 0.18
	var plan: Dictionary = build.layout("turret", {"collider": deck, "position": top, "normal": deck.global_basis.y}, center, ahead, 0)
	var ghost_eye := Camera3D.new()
	game.add_child(ghost_eye)
	ghost_eye.global_position = deck.global_transform * Vector3(1.5, 2.6, 4.4)
	ghost_eye.look_at(top + up * 0.6, up)
	ghost_eye.make_current()
	game.ui.visible = false
	game.set_physics_process(false)
	game.set_process(false)
	print("ghost plan ", not plan.is_empty())
	build.show_preview(plan)
	await shot(dest.path_join("placement-ghost.png"))
	game.set_physics_process(true)
	game.set_process(true)
	ghost_eye.queue_free()
	pilot.camera.make_current()
	game.ui.visible = true
	game.ui.work_mode = "Supplies"
	game._desk("craft")
	await shot(dest.path_join("workshop-supplies.png"))
	quit()

func shot(path: String) -> void:
	for i in 16:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png(path)
	print("Capture ", path, " / ", error_string(result))
