extends SceneTree
## Saves screenshots of the game for checking visuals without a person at the keyboard.
##   godot --path . -s res://tests/screenshot.gd -- <output_dir>
## Needs a display (use xvfb-run on a headless Linux box).

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := "user://"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	load("res://scripts/main.gd").use_saves = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(60)
	var player = main.player
	var world = main.world
	var base: Vector3 = world.base_position
	main.spawner.enabled = false
	var g: Node = root.get_node("Game")
	g.armor_level = Upgrades.ARMOR.size() - 1
	g.health = 100000.0

	# 1: the base, with the shop and sell pad
	player.global_position = base + Vector3(0, 1.0, 6.0)
	player.rotation.y = 0
	player.camera.rotation.x = -0.15
	await _frames(20)
	_save(out_dir + "/shot_base.png")

	# 2: the countryside, after digging a few craters
	var c := base + Vector3(-16, 0, 6)
	for i in 5:
		var p := Vector3(c.x + i * 2.5, world.surface_height(int(c.x + i * 2.5), int(c.z)), c.z)
		world.dig(p, 1.3 + i * 0.5)
	await _settle(world)
	player.global_position = base + Vector3(-6, 1.5, 12)
	player.rotation.y = deg_to_rad(60)
	player.camera.rotation.x = -0.35
	await _frames(20)
	_save(out_dir + "/shot_craters.png")

	# 3: a big pit dug down to the ore layers
	var pit := base + Vector3(12, 0, -8)
	pit.y = world.surface_height(pit.x, pit.z)
	var outward: Vector3 = world.up_at(pit)
	for depth in range(0, 16, 2):
		world.dig(pit - outward * depth, 3.5)
	await _settle(world)
	player.global_position = pit + Vector3(-7, 1.5, 0)
	player.rotation.y = deg_to_rad(-90)
	player.camera.rotation.x = -0.75
	await _frames(20)
	_save(out_dir + "/shot_pit.png")

	# 4: down in the pit with a drill
	g.tool_level = Upgrades.TOOLS.size() - 1
	g.upgraded.emit("tool")
	player.global_position = pit - outward * 13.0
	player.rotation.y = deg_to_rad(30)
	player.camera.rotation.x = -0.1
	await _frames(30)
	_save(out_dir + "/shot_deep.png")
	main.survey_map.open()
	await _frames(3)
	_save(out_dir + "/shot_survey.png")
	main.survey_map.close()

	# 5: in a cave, with monsters
	main.spawner.enabled = false
	var cave := _find_cave(world)
	if cave != Vector3.INF:
		player.global_position = cave
		player.rotation.y = deg_to_rad(-90)
		player.camera.rotation.x = 0.0
		await _frames(5)
		for i in 3:
			var m = main.spawner.spawn_near_player()
			if m:
				m.global_position = cave + Vector3(5.0 + i * 2.0, 0.6 + i * 0.4, -1.8 + i * 1.8)
				m.set_physics_process(false)
				m.look_at(player.camera.global_position, Vector3.UP)
		g.weapon_level = 2
		g.upgraded.emit("weapon")
		await _frames(30)
		player.camera.rotation.x = 0.12
		player.shoot()
		await _frames(1)
		_save(out_dir + "/shot_cave.png")
	else:
		print("no cave found for screenshot")

	# 6: build mode, with a little house
	var b = main.builder
	var h := base + Vector3(-5.0, 0.0, 3.0)
	for x in 2:
		for z in 2:
			b.place("wood_floor", h + Vector3(x * 2.0, 0, z * 2.0), 0.0)
	var top := h + Vector3(0, 0.2, 0)
	b.place("window", top + Vector3(0, 0, -1.0), 0.0)
	b.place("wall", top + Vector3(2, 0, -1.0), 0.0)
	b.place("door", top + Vector3(0, 0, 3.0), 0.0)
	b.place("window", top + Vector3(2, 0, 3.0), 0.0)
	b.place("brick_wall", top + Vector3(-1.0, 0, 0), PI / 2)
	b.place("wall", top + Vector3(-1.0, 0, 2.0), PI / 2)
	b.place("wall", top + Vector3(3.0, 0, 0), PI / 2)
	b.place("window", top + Vector3(3.0, 0, 2.0), PI / 2)
	var eaves := top + Vector3(0, 2.5, 0)
	for z in 2:
		b.place("roof", eaves + Vector3(0, 0, z * 2.0), -PI / 2)
		b.place("roof", eaves + Vector3(2, 0, z * 2.0), PI / 2)
	b.place("lamp", h + Vector3(4.2, 0, 3.8), 0.0)
	b.place("floor", h + Vector3(6.0, 0, 0.0), 0.0)
	b.place("floor", h + Vector3(6.0, 0, 2.0), 0.0)
	b.place("beacon", base + Vector3(-9.0, 0, -3.0), 0.0)
	g.money = 640
	g.storage = {Blocks.PLANKS: 23, Blocks.STONE_BRICK: 6}
	player.global_position = base + Vector3(2.5, 2.0, 12.0)
	player.rotation.y = atan2(6.5, 8.0)
	player.camera.rotation.x = -0.2
	await _frames(30)
	b.set_building(true)
	b.select(Buildables.index_of("door"))
	await _frames(10)
	_save(out_dir + "/shot_build.png")
	b.set_building(false)

	# 6b: snapping: a wall ghost snapping onto the edge of a floor next to a wall
	var sp := base + Vector3(5.0, 0.0, -6.0)
	b.place("wood_floor", sp, 0.0)
	b.place("wood_floor", sp + Vector3(2, 0, 0), 0.0)
	b.place("wall", sp + Vector3(0, 0.2, -1), 0.0)
	player.global_position = sp + Vector3(2.3, 0.9, 4.0)
	player.rotation.y = 0.0
	player.camera.rotation.x = -0.26
	await _frames(10)
	b.set_building(true)
	b.select(Buildables.index_of("wall"))
	await _frames(10)
	_save(out_dir + "/shot_snap.png")
	b.set_building(false)

	# 6c: the drill tank boring into a hillside
	g.tank_level = 1
	g.upgraded.emit("tank")
	var tank = main.tank
	var tw = main.world
	var tspot: Vector3 = base + Vector3(17.0, 0.0, 8.0)
	tank.global_position = Vector3(tspot.x, tw.surface_height(tspot.x, tspot.z) + 0.5, tspot.z)
	tank.rotation.y = deg_to_rad(-90)
	await _frames(20)
	tank.enter()
	tank.drill_pitch = -0.25
	g.tank_discard = false
	tank.auto_drill = true
	Input.action_press("move_forward")
	for i in 150:
		await physics_frame
	Input.action_release("move_forward")
	for i in 20:
		await process_frame
	_save(out_dir + "/shot_tank.png")
	tank.auto_drill = false
	tank.exit()
	tank.recall()

	# 7: the inventory
	player.global_position = base + Vector3(0, 1.0, 2.0)
	g.backpack = {Blocks.DIRT: 6.4, Blocks.STONE: 18.2, Blocks.LOG: 3.6, Blocks.COAL: 4.0, Blocks.IRON: 5.5}
	g.storage = {Blocks.LOG: 7, Blocks.PLANKS: 23, Blocks.STONE_BRICK: 6, Blocks.IRON_BAR: 1}
	g.backpack_changed.emit()
	await _frames(5)
	main.inventory.open()
	await _frames(10)
	_save(out_dir + "/shot_inventory.png")
	main.inventory.close()

	# 8: the shop menu
	g.money = 420
	player.global_position = main.shop.global_position + Vector3(0, 1.0, 1.6)
	await _frames(5)
	g.tool_level = 0
	g.upgraded.emit("tool")
	main.shop.open()
	await _frames(10)
	_save(out_dir + "/shot_shop.png")
	main.shop.close()

	# 9: the contract board, in the world and its menu
	player.global_position = main.board.global_position + Vector3(-1.5, 1.0, 4.5)
	player.rotation.y = -0.3
	player.camera.rotation.x = -0.1
	await _frames(10)
	_save(out_dir + "/shot_board.png")
	player.global_position = main.board.global_position + Vector3(0, 1.0, 1.6)
	await _frames(3)
	main.board.open()
	await _frames(10)
	_save(out_dir + "/shot_contracts.png")
	g.accept_contract(0)
	main.board.close()
	await _frames(5)
	_save(out_dir + "/shot_contract_hud.png")
	g.abandon_contract()

	# A shallow worked face, made with the same dig and building APIs as play.
	# Shoot from the ramp so the turf, soil and newly exposed stone share a frame.
	g.weapon_level = 0
	g.upgraded.emit("weapon")
	var bank := Vector3(20.0, world.surface_height(20.0, 25.0), 25.0)
	for step in 9:
		var ramp := bank + Vector3(sin(step * 0.55) * 0.7, 0.8 - 0.78 * step, 9.0 - 1.5 * step)
		world.dig(ramp, 3.2)
		if step < 7:
			world.dig(ramp + Vector3(-2.2, 1.3, 0), 3.1)
			# Remove the overburden on the sunny side of the bench.
			for rise in range(2, 9, 2):
				world.dig(ramp + Vector3(-1.9, rise, 0), 3.4)
	for step in 4:
		world.dig(bank + Vector3(0.2 * step, -5.8, -3.0 - 1.5 * step), 2.5)
	await _settle(world)
	await physics_frame
	var lamp_ray := PhysicsRayQueryParameters3D.create(bank + Vector3(-1.0, -4.5, -1.0), bank + Vector3(-1.0, -12.0, -1.0), 1)
	var floor_hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(lamp_ray)
	if not floor_hit.is_empty():
		b.place("lamp", floor_hit["position"], 0.0)
	player.global_position = bank + Vector3(-2.6, -2.2, 3.4)
	player.rotation.y = -0.42
	player.camera.rotation.x = 0.075
	await _frames(190)
	_save(out_dir + "/shot_quarry.png")
	quit()


## Finds a spot inside the shell with open cave space ahead (+x).
func _find_cave(world) -> Vector3:
	var vs: float = world.voxel_size
	for gz in range(20, world.size.z - 20, 3):
		for gx in range(20, world.size.x - 40, 3):
			for gy in range(8, world.size.y - 8, 2):
				var p := Vector3(gx * vs, gy * vs, gz * vs)
				if world.depth_at(p) < 5.0:
					continue
				var ok := true
				for k in 8:
					if not world.is_air(p + Vector3(k * 1.0, 0, 0)) or not world.is_air(p + Vector3(k * 1.0, 1.5, 0)):
						ok = false
						break
				if ok and not world.is_air(p + Vector3(0, -2.0, 0)):
					return p
	return Vector3.INF


func _save(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path)


func _settle(world) -> void:
	for i in 300:
		await process_frame
		if not world.is_busy():
			break


func _frames(n: int) -> void:
	for i in n:
		await process_frame
