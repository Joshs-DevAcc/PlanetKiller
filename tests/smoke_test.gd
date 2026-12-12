extends SceneTree
## Headless smoke test. Run from the project folder:
##   godot --headless --path . -s res://tests/smoke_test.gd
## Loads the game, checks the player lands on the ground, digs into the terrain,
## sells what was dug, buys upgrades and checks the numbers.
## Exits with code 1 on failure.

var _failures := 0
const SurveyChecks := preload("res://tests/survey_checks.gd")
const PlanetChecks := preload("res://tests/planet_checks.gd")
const MineralChecks := preload("res://tests/mineral_checks.gd")
const GlobeChecks := preload("res://tests/globe_checks.gd")


func _initialize() -> void:
	# Godot 4.3's dummy renderer queries a freed mesh RID at scene teardown.
	# Release the visual at tree exit, after all the live mesh and physics checks.
	var version := Engine.get_version_info()
	if DisplayServer.get_name() == "headless" and version.major == 4 and version.minor == 3:
		node_added.connect(_prepare_dummy_mesh)
	_run.call_deferred()


func _prepare_dummy_mesh(node: Node) -> void:
	if node is MeshInstance3D and not node.tree_exiting.is_connected(node.set_mesh.bind(null)):
		node.tree_exiting.connect(node.set_mesh.bind(null), CONNECT_ONE_SHOT)


func _run() -> void:
	# Scripts that use the Game autoload are loaded at runtime (a -s script compiles before autoloads exist).
	load("res://scripts/main.gd").use_saves = false
	var SaveGame = load("res://scripts/save_game.gd")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _frames(90)

	var world = main.world
	var player = main.player
	var shop = main.shop
	var game: Node = root.get_node("Game")
	var spawner = main.spawner
	spawner.enabled = false
	game.goal_index = Goals.LIST.size() # goal rewards would upset the money checks; goals are tested at the end
	_check(world.world_size().is_equal_approx(WorldConfig.WORLD_SIZE), "world has the configured size")
	_check(player.is_on_floor(), "player is standing on the ground (at %s)" % player.global_position)
	print("  info generating took %d ms, meshing %d ms, grid %s" % [world.last_generate_ms, world.last_build_ms, world.size])

	# Every material the generator promises should exist somewhere as solid ground.
	var counts := {}
	for i in world.density.size():
		if world.density[i] >= VoxelWorld.ISO:
			counts[world.material[i]] = counts.get(world.material[i], 0) + 1
	for id in Blocks.DEFS.size():
		if id != Blocks.AIR and not Blocks.is_item(id):
			_check(counts.get(id, 0) > 0, "%s appears in the world (%d)" % [Blocks.block_name(id), counts.get(id, 0)])
	SurveyChecks.check_initial(world, counts, _check)
	PlanetChecks.geography(world, _check)
	MineralChecks.run(world, _check)

	# The terrain has collision: a physics ray straight down hits the base floor.
	var from: Vector3 = world.base_position + Vector3(0.3, 3.0, 0.3)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(not hit.is_empty() and absf(hit["position"].y - world.base_position.y) < 0.2, "a ray down lands on the base floor")
	if not hit.is_empty():
		_check(world.material_at(hit["position"] + Vector3.DOWN * 0.3) == Blocks.BASE_FLOOR, "the floor under the base is Base Floor")

	# Dig straight down a few times somewhere away from the base.
	var x := int(world.base_position.x) + 14
	var z := int(world.base_position.z)
	player.camera.rotation.x = -PI / 2 + 0.01
	player.rotation.y = 0
	var digs := 0
	for step in 4:
		var top := _surface_at(world, x, z)
		var p := Vector3(x, top, z)
		var id: int = world.material_at(p + Vector3.DOWN * 0.3)
		player.target = {"hit": true, "pos": p, "normal": Vector3.UP, "id": id}
		var before := top
		for i in 40:
			player.hit()
			if _surface_at(world, x, z) < before - 0.5:
				break
		await _frames(3)
		var after := _surface_at(world, x, z)
		_check(after < before - 0.5, "dig %d through %s lowered the ground from %.1f to %.1f" % [step + 1, Blocks.block_name(id), before, after])
		digs += 1
	_check(game.backpack_count() > 0, "backpack has %d blocks" % game.backpack_count())
	var t0 := Time.get_ticks_usec()
	world.dig(Vector3(x + 0.5, _surface_at(world, x, z), z + 0.5), 3.5)
	print("  info a max-size dig took %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))

	var value: int = game.backpack_value()
	player.global_position = main.get_node("SellPad").global_position + Vector3(0, 1.0, 0)
	await _frames(30)
	_check(game.money == value and value > 0, "selling at the pad paid $%d (expected $%d)" % [game.money, value])
	_check(game.backpack_count() == 0, "backpack is empty after selling")

	# Shop: can't buy when broke, can when rich, and upgrades change the stats.
	game.money = 0
	_check(not game.buy("tool"), "can't buy a tool with no money")
	game.money = 100000
	var old_radius: float = game.dig_radius()
	_check(game.buy("tool") and game.tool()["name"] == Upgrades.TOOLS[1]["name"], "bought %s" % Upgrades.TOOLS[1]["name"])
	_check(game.buy("dig") and game.dig_radius() > old_radius, "bought a bigger dig size (%.1f)" % game.dig_radius())
	_check(game.buy("backpack") and game.backpack_capacity() == Upgrades.BACKPACK[1]["capacity"], "bought a bigger backpack")
	_check(not game.buy("tool") or game.tool_level < 3, "the Hand Drill needs Iron Bars")
	game.storage = {Blocks.IRON_BAR: 100, Blocks.GOLD_BAR: 100}
	for i in 10:
		game.buy("tool")
	_check(game.tool_level == Upgrades.TOOLS.size() - 1 and game.next_upgrade("tool").is_empty(), "tool upgrades stop at the last level")
	await _frames(5)
	player.global_position = shop.global_position + Vector3(0, 1.0, 1.5)
	await _frames(5)
	_check(shop.is_player_near(), "player standing at the counter can use the shop")
	shop.open()
	_check(game.ui_open, "opening the shop takes over the mouse")
	shop.close()

	# The base floor can't be dug.
	var base_top: float = world.base_position.y
	player.target = {"hit": true, "pos": world.base_position + Vector3(1.5, 0, 1.5), "normal": Vector3.UP, "id": Blocks.BASE_FLOOR}
	for i in 30:
		player.hit()
	_check(absf(_surface_at(world, int(world.base_position.x) + 1, int(world.base_position.z) + 1) - base_top) < 0.3, "the base floor can't be dug")

	# A full backpack stops digging.
	game.backpack = {Blocks.STONE: float(game.backpack_capacity())}
	var fx := x + 8
	var ftop := _surface_at(world, fx, z)
	player.target = {"hit": true, "pos": Vector3(fx, ftop, z), "normal": Vector3.UP, "id": Blocks.GRASS + 1}
	for i in 40:
		player.hit()
	_check(absf(_surface_at(world, fx, z) - ftop) < 0.01, "a full backpack stops digging")

	# Caves: there should be open air well below the surface.
	var cave_air := 0
	var vs: float = world.voxel_size
	for gz in range(4, world.size.z - 4, 4):
		for gx in range(4, world.size.x - 4, 4):
			for gy in range(4, world.size.y - 4, 4):
				var point := Vector3i(gx, gy, gz)
				if world.depth_at(Vector3(point) * vs) > 5.0 and world.get_density(point) < VoxelWorld.ISO:
					cave_air += 1
	_check(cave_air > 30, "caves: found %d open air samples inside the planet" % cave_air)

	# Monsters: none at the surface, some when deep.
	game.backpack.clear()
	player.respawn()
	await _frames(2)
	_check(spawner.spawn_near_player() == null, "no monsters spawn at the surface")
	player.global_position = world.planet_center() + Vector3.UP * 9.0
	world.dig(player.global_position, 4.5)
	while world.is_busy():
		await process_frame
	var mon = spawner.spawn_near_player()
	_check(mon != null, "a monster spawns in the deep interior (%s)" % (mon.kind["name"] if mon else "none"))
	if mon:
		var mdepth: float = world.depth_at(mon.global_position)
		_check(mdepth >= spawner.minimum_depth(), "it spawned deep enough (%.0fm)" % mdepth)
		# Shoot it point blank until it dies.
		mon.global_position = player.camera.global_position - player.camera.global_basis.z * 3.0
		var money_before: int = game.money
		var reward: int = mon.kind["reward"]
		var shots := 0
		for i in 200:
			await _frames(1)
			if not is_instance_valid(mon) or mon._dying:
				break
			mon.global_position = player.camera.global_position - player.camera.global_basis.z * 3.0
			await physics_frame
			player.shoot()
			shots += 1
		_check(not is_instance_valid(mon) or mon._dying, "shooting kills it (%d shots)" % shots)
		_check(game.money == money_before + reward, "killing it pays $%d" % reward)

	# A monster that reaches you bites.
	game.health = game.max_health()
	var biter = spawner.spawn_near_player()
	if biter:
		biter.global_position = player.global_position + Vector3(0.5, 0.3, 0)
		var hp: float = game.health
		await _frames(10)
		_check(game.health < hp, "a monster bite hurts (%.0f -> %.0f)" % [hp, game.health])
		biter.queue_free()

	# Dying sends you home and empties the backpack.
	game.backpack = {Blocks.GOLD: 5.0}
	game.damage_player(10000.0)
	await _frames(2)
	_check(game.backpack_count() == 0, "dying empties the backpack")
	_check(player.global_position.distance_to(player.spawn_position) < 1.0, "dying sends you back to base")
	_check(is_equal_approx(game.health, game.max_health()), "you come back with full health")

	# Armor raises max health.
	var hp_before: float = game.max_health()
	game.money = 100000
	_check(game.buy("armor") and game.max_health() > hp_before, "armor raises max health to %d" % game.max_health())
	_check(game.buy("weapon") and game.weapon()["name"] == Upgrades.WEAPONS[1]["name"], "bought the %s" % Upgrades.WEAPONS[1]["name"])

	# Fall damage.
	game.health = game.max_health()
	player.global_position = world.base_position + Vector3(0, 14.0, 3.0)
	player.velocity = Vector3.ZERO
	var left_floor := false
	for i in 180:
		await physics_frame
		# On the first tick the body can still report its pre-teleport contact.
		if not player.is_on_floor():
			left_floor = true
		elif left_floor:
			break
	await _frames(2)
	_check(game.health < game.max_health(), "falling 14m hurts (%.0f / %d)" % [game.health, game.max_health()])

	# --- Base building ---------------------------------------------------------------
	var builder = main.builder
	player.global_position = world.base_position + Vector3(0, 1.0, 3.0)
	player.velocity = Vector3.ZERO
	player.global_basis = Basis.IDENTITY
	player.camera.rotation.x = -0.9 # look down at the floor in front
	for i in 12:
		await physics_frame
	game.money = 1000
	game.storage = {}
	builder.set_building(true)
	builder.select(Buildables.index_of("wall"))
	var count_before: int = builder.pieces.size()
	_check(not builder.try_place(), "can't build a wall without planks")
	game.storage = {Blocks.PLANKS: 10}
	_check(builder.try_place(), "placing a wall in build mode works")
	_check(builder.pieces.size() == count_before + 1 and game.material_count(Blocks.PLANKS) == 6, "the wall cost 4 planks (%d left)" % game.material_count(Blocks.PLANKS))
	if builder.pieces.size() > count_before:
		var built: Node3D = builder.pieces.back()["node"]
		player.camera.look_at(built.global_position + built.global_basis.y * 0.8, player.up_direction)
		await physics_frame
		await physics_frame
	_check(builder.try_remove(), "removing the wall works")
	player.camera.rotation = Vector3.ZERO
	_check(game.material_count(Blocks.PLANKS) == 10 and game.money == 1000, "removing gives the planks back")
	builder.set_building(false)
	_check(not game.building, "build mode turns off")

	# Beacon and teleport.
	var beacon_spot: Vector3 = world.base_position + Vector3(10, 0, 10)
	beacon_spot.y = _surface_at(world, beacon_spot.x, beacon_spot.z)
	builder.place("beacon", beacon_spot, 0.0)
	builder.place("beacon", beacon_spot + Vector3(1, 0, 0), 0.0)
	var beacons: Array = builder.pieces.filter(func(p): return p["id"] == "beacon")
	_check(beacons.size() == 1, "there is only ever one beacon")
	player.global_position = world.base_position + Vector3(0, 1, 3)
	builder.teleport_to_beacon()
	_check(player.global_position.distance_to(game.beacon_position) < 2.0, "T teleports you to the beacon")

	# Ladders let you climb.
	var lad_pos: Vector3 = world.base_position + Vector3(-4, 0.0, 4)
	lad_pos.y = _surface_at(world, lad_pos.x, lad_pos.z)
	builder.place("ladder", lad_pos, 0.0)
	player.global_position = lad_pos + Vector3(0, 1.0, 0.45)
	player.rotation.y = 0.0
	player.velocity = Vector3.ZERO
	for i in 60:
		await physics_frame
		if player.is_on_floor():
			break
	Input.action_press("move_forward")
	var y0: float = player.global_position.y
	for i in 40:
		await physics_frame
	Input.action_release("move_forward")
	_check(player.on_ladder, "standing at a ladder counts as on it")
	_check(player.global_position.y > y0 + 0.8, "holding W climbs the ladder (%.1f -> %.1f)" % [y0, player.global_position.y])

	# Refinery pays more.
	game.money = 100000
	game.backpack = {Blocks.STONE: 10.0}
	var plain: int = game.backpack_value()
	_check(game.buy("refinery") and game.backpack_value() > plain, "the refinery raises sell value ($%d -> $%d)" % [plain, game.backpack_value()])
	var regen_before: float = game.regen_rate()
	_check(game.buy("medbay") and game.regen_rate() > regen_before, "the med bay heals faster")

	# Doors open and close with E.
	game.storage = {}
	var door_base: Vector3 = world.base_position + Vector3(0, 0, -2.5)
	player.global_position = world.base_position + Vector3(0, 0.9, 0.5)
	player.rotation.y = 0.0
	player.camera.rotation.x = 0.0
	builder.place("door", door_base, 0.0)
	await _frames(3)
	_check(builder.try_toggle_door(), "looking at a door and pressing E opens it")
	await _frames(20)

	# Chopping a tree trunk fells the whole tree.
	_check(world.trees.size() > 20, "the world knows where its %d trees are" % world.trees.size())
	var tree: Dictionary = world.trees[0]
	var trunk_spot: Vector3 = tree["foot"] + tree["up"]
	var felled: Dictionary = world.fell_tree_near(trunk_spot)
	_check(felled.get(Blocks.LOG, 0.0) > 0.5, "felling a tree gives %.1f logs" % felled.get(Blocks.LOG, 0.0))
	_check(world.is_air(trunk_spot), "the trunk is gone")
	_check(world.fell_tree_near(trunk_spot).is_empty(), "a felled tree can't be felled twice")

	# Snapping pieces to each other.
	var floor_def: Dictionary = Buildables.PIECES[Buildables.index_of("wood_floor")]
	var wall_def: Dictionary = Buildables.PIECES[Buildables.index_of("wall")]
	var roof_def: Dictionary = Buildables.PIECES[Buildables.index_of("roof")]
	var P := Vector3(10, 5, 10)
	var ft := {"id": "wood_floor", "pos": P, "yaw": 0.0}
	var far_eye := P + Vector3(0, 1.6, 8)
	_snap_check(builder.snap_to_piece(floor_def, ft, P + Vector3(0.9, 0.2, 0.1), Vector3.UP, far_eye), P + Vector3(2, 0, 0), 0.0, "a floor snaps to the next tile over")
	_snap_check(builder.snap_to_piece(wall_def, ft, P + Vector3(0.1, 0.2, 0.95), Vector3.UP, far_eye), P + Vector3(0, 0.2, 1), 0.0, "a wall snaps onto the floor's near edge")
	_snap_check(builder.snap_to_piece(wall_def, ft, P + Vector3(-0.95, 0.2, 0.0), Vector3.UP, far_eye), P + Vector3(-1, 0.2, 0), PI / 2, "a wall on a side edge turns to follow it")
	var W := P + Vector3(0, 0.2, 1)
	var wt := {"id": "wall", "pos": W, "yaw": 0.0}
	var wall_eye := W + Vector3(0, 1.6, 5)
	_snap_check(builder.snap_to_piece(wall_def, wt, W + Vector3(0.8, 1, 0.1), Vector3.BACK, wall_eye), W + Vector3(2, 0, 0), 0.0, "a wall continues the wall in a line")
	_snap_check(builder.snap_to_piece(wall_def, wt, W + Vector3(0, 2.5, 0), Vector3.UP, wall_eye), W + Vector3(0, 2.5, 0), 0.0, "a wall stacks on top of a wall")
	_snap_check(builder.snap_to_piece(wall_def, wt, W + Vector3(0.8, 1, 0.1), Vector3.BACK, wall_eye, 1), W + Vector3(1, 0, 1), PI / 2, "Q makes a corner")
	var roof_snap: Dictionary = builder.snap_to_piece(roof_def, wt, W + Vector3(0, 2.5, 0), Vector3.UP, wall_eye)
	_snap_check(roof_snap, W + Vector3(0, 2.5, -1), 0.0, "a roof sits on the wall top and rises away from you")
	var rt := {"id": "roof", "pos": roof_snap.get("pos", Vector3.ZERO), "yaw": 0.0}
	_snap_check(builder.snap_to_piece(roof_def, rt, rt["pos"] + Vector3(0, 0.9, -0.8), Vector3.UP, wall_eye), rt["pos"] + Vector3(0, 0, -2), PI, "a second roof makes a peak")
	var taken_node: Node3D = builder.place("wood_floor", P, 0.0)
	_check(builder.is_taken("wood_floor", P, PI / 2) and not builder.is_taken("wood_floor", P + Vector3(2, 0, 0), 0.0), "you can't place a floor on top of the same floor")
	for rec in builder.pieces.duplicate():
		if rec["node"] == taken_node:
			builder._remove_record(rec)

	# Logs, storage, crafting and upgrades that need materials.
	game.backpack = {Blocks.LOG: 3.0, Blocks.STONE: 5.0}
	game.money = 0
	game.sell_all()
	_check(game.storage.get(Blocks.LOG, 0) == 3 and game.money == floori(5 * Blocks.value(Blocks.STONE) * game.sell_multiplier()), "the sell pad keeps logs and sells the rest")
	_check(game.craft(Recipes.LIST[0], 10) == 3 and game.storage.get(Blocks.PLANKS, 0) == 18, "3 logs craft into 18 planks")
	game.storage[Blocks.IRON] = 4
	game.storage[Blocks.COAL] = 1
	_check(game.craft(Recipes.LIST[2], 5) == 1 and game.storage.get(Blocks.IRON_BAR, 0) == 1, "crafting is limited by the scarcest input (1 Iron Bar)")
	game.storage[Blocks.IRON_BAR] = 2
	game.money = 250
	_check(game.buy("jetpack") and game.jetpack_level == 1 and game.storage.get(Blocks.IRON_BAR, 0) == 0, "the jetpack costs $250 and 2 Iron Bars")
	_check(game.sell_from_storage(Blocks.PLANKS, 10) > 0 and game.storage[Blocks.PLANKS] == 8, "you can sell from storage")

	# Jetpack flight.
	player.global_position = world.base_position + Vector3(6, 3.0, 6)
	player.velocity = Vector3.ZERO
	await physics_frame
	game.jet_fuel = game.jetpack()["fuel"]
	player._jet_armed = true
	Input.action_press("jump")
	var jy: float = player.global_position.y
	for i in 30:
		await physics_frame
	Input.action_release("jump")
	_check(player.global_position.y > jy + 0.5, "holding Space in the air flies up (%.1f -> %.1f)" % [jy, player.global_position.y])
	_check(game.jet_fuel < game.jetpack()["fuel"] - 0.3, "flying burns fuel (%.2f left)" % game.jet_fuel)
	var fuel_low: float = game.jet_fuel
	for i in 60:
		await physics_frame
	_check(game.jet_fuel > fuel_low, "fuel recharges when you let go")

	# Menus.
	main.inventory.open()
	await _frames(2)
	_check(game.ui_open and main.inventory.is_open(), "the inventory opens")
	main.inventory.close()
	main.pause_menu.open()
	_check(paused, "the Esc menu pauses the game")
	main.pause_menu.close()
	_check(not paused and not game.ui_open, "closing it unpauses")

	# The listening spike.
	var deep: Vector3 = world.planet_center() + Vector3(-4, 0, 2)
	var echo: Dictionary = world.echo_scan(deep, 32.0, true)
	_check(echo["cave"] != Vector3.INF, "a listening spike inside the planet hears a cave (%s)" % echo["cave"])
	_check(echo["ore"] != Vector3.INF, "and rings off %s" % Blocks.block_name(echo["ore_id"]))
	world.dig(deep + Vector3(4, 0, 0), 2.5)
	var echo2: Dictionary = world.echo_scan(deep, 32.0, false)
	_check(world.is_dug(deep + Vector3(4, 0, 0)) and (echo2["cave"] == Vector3.INF or not world.is_dug(echo2["cave"])), "it ignores tunnels you dug yourself")
	game.spike_level = 0
	player.target = {"hit": true, "pos": deep, "normal": Vector3.UP, "id": Blocks.STONE}
	_check(player.use_spike() == null, "no spike before you buy one")
	game.money = 1000
	_check(game.buy("spike"), "bought a Listening Spike")
	player.target = {"hit": true, "pos": deep, "normal": Vector3.UP, "id": Blocks.STONE}
	_check(player.use_spike() != null, "pressing G drives the spike in")
	_check(player.use_spike() == null, "it needs a few seconds before the next use")

	# The hauler bot.
	var hauler = main.hauler
	_check(not hauler.visible, "no hauler bot before you buy one")
	game.money = 10000
	game.storage[Blocks.IRON_BAR] = 3
	_check(game.buy("hauler") and hauler.visible, "buying the Hauler Bot makes it follow you")
	var walk_from: Vector3 = world.base_position + Vector3(0, 1.0, 3.0)
	for i in 20:
		player.global_position = walk_from + Vector3(i * 1.0, 0, 0)
		await process_frame
	await _frames(90)
	_check(hauler.global_position.distance_to(player.global_position) < 5.0, "it keeps up with you (%.1fm away)" % hauler.global_position.distance_to(player.global_position))
	game.backpack = {Blocks.STONE: float(game.backpack_capacity()) * 0.6, Blocks.LOG: 2.0}
	var haul_money: int = game.money
	var taken: float = hauler.take_load()
	_check(taken > 0.0 and hauler.state == 1, "pressing H hands it your load (%.0f)" % taken)
	for i in 600:
		await process_frame
		if game.money > haul_money:
			break
	_check(game.money > haul_money, "it flies home and sells the load (+$%d)" % (game.money - haul_money))
	_check(game.storage.get(Blocks.LOG, 0) >= 2, "kept items it hauls go into storage")
	for i in 600:
		await process_frame
		if hauler.state == 0:
			break
	_check(hauler.state == 0 and hauler.global_position.distance_to(player.global_position) < 6.0, "then it comes back to you")
	game.backpack = {}

	# The seam splitter.
	var seam := Vector3i(-1, -1, -1)
	var seam_size := 0
	for sz in range(4, world.size.z - 4, 3):
		for sy in range(4, world.size.y - 4, 2):
			for sx in range(4, world.size.x - 4, 3):
				var sp := Vector3i(sx, sy, sz)
				if world.get_material(sp) != Blocks.IRON or world.get_density(sp) < 255:
					continue
				var n := 0
				for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
					if world.get_material(sp + d) == Blocks.IRON:
						n += 1
				if n > seam_size:
					seam_size = n
					seam = sp
				if seam_size >= 5:
					break
			if seam_size >= 5:
				break
		if seam_size >= 5:
			break
	_check(seam_size > 0, "found an iron seam to split (%s)" % seam)
	var seam_m: Vector3 = Vector3(seam) * world.voxel_size
	game.splitter_level = 0
	game.backpack = {}
	player.target = {"hit": true, "pos": seam_m, "normal": Vector3.UP, "id": Blocks.IRON}
	_check(player.use_splitter() == 0.0, "no splitting before you buy a splitter")
	game.money = 1000
	game.backpack = {Blocks.IRON: 6.0}
	game.storage.erase(Blocks.IRON)
	_check(game.buy("splitter") and game.splitter_level == 1, "bought a Seam Splitter with raw iron")
	player.target = {"hit": true, "pos": seam_m, "normal": Vector3.UP, "id": Blocks.IRON}
	var split := SurveyChecks.strike_seam(world, player, seam_m, _check)
	_check(split > 0.5 and absf(float(game.backpack.get(Blocks.IRON, 0.0)) - split) < 0.01 and game.backpack.size() == 1, "pressing V peels %.1f blocks of iron, and only iron" % split)
	_check(world.get_density(seam) == 0, "the seam is cut out of the rock")
	player.target = {"hit": true, "pos": seam_m, "normal": Vector3.UP, "id": Blocks.IRON}
	_check(player.use_splitter() == 0.0, "it needs a moment before the next strike")
	var bare: Dictionary = world.split_seam(world.base_position + Vector3(0, 60, 0), 50, 100.0)
	_check(bare["cells"].is_empty(), "splitting thin air does nothing")
	var capped: Dictionary = world.split_seam(seam_m, 500, 0.3)
	_check(float(capped["removed"].get(Blocks.IRON, 0.0)) <= 0.3001, "it never takes more than your backpack has room for")
	game.backpack = {}

	# Contracts.
	var Contracts = load("res://scripts/data/contracts.gd")
	var board = main.board
	_check(game.contract.is_empty() and game.contract_offers.size() == 3, "the contract board offers 3 jobs")
	player.global_position = board.global_position + Vector3(0, 0.9, 1.5)
	await _frames(2)
	_check(board.is_player_near(), "you can read the board when you walk up to it")
	board.open()
	_check(game.ui_open and board.is_open(), "pressing E opens the contracts")
	board.close()
	var sell_job: Dictionary = Contracts.make("sell", 20.0, RandomNumberGenerator.new())
	sell_job["id"] = Blocks.IRON
	sell_job["target"] = 5.0
	game.contract_offers[0] = sell_job
	_check(game.accept_contract(0) and game.contract["kind"] == "sell", "taking a job makes it your contract")
	_check(not game.accept_contract(0), "only one contract at a time")
	game.backpack = {Blocks.IRON: 3.0, Blocks.STONE: 4.0}
	game.sell_all()
	_check(is_equal_approx(game.contract["progress"], 3.0), "selling iron counts toward it, stone doesn't")
	var job_money: int = game.money
	game.backpack = {Blocks.IRON: 3.0}
	game.sell_all()
	_check(game.contract.is_empty() and game.contracts_done == 1 and game.money >= job_money + sell_job["reward"], "finishing it pays +$%d" % sell_job["reward"])
	_check(game.contract_offers.size() == 3, "and new offers go up")
	var deliver_job: Dictionary = Contracts.make("deliver", 20.0, RandomNumberGenerator.new())
	deliver_job["id"] = Blocks.IRON_BAR
	deliver_job["target"] = 2.0
	game.contract_offers[1] = deliver_job
	game.accept_contract(1)
	game.storage[Blocks.IRON_BAR] = 1
	game.backpack = {}
	_check(not game.turn_in_contract(), "a delivery needs the full amount")
	game.storage[Blocks.IRON_BAR] = 3
	_check(game.turn_in_contract() and game.storage.get(Blocks.IRON_BAR, 0) == 1, "handing over iron bars completes a delivery")
	var kill_job: Dictionary = Contracts.make("kill", 20.0, RandomNumberGenerator.new())
	kill_job["target"] = 2.0
	game.contract_offers[0] = kill_job
	game.accept_contract(0)
	game.contract_event("kill", 0, 1.0)
	game.contract_event("kill", 0, 1.0)
	_check(game.contract.is_empty() and game.contracts_done == 3, "monster contracts count kills")
	var cave_job: Dictionary = Contracts.make("cave", 0.0, RandomNumberGenerator.new())
	cave_job["id"] = 8
	game.contract_offers[0] = cave_job
	game.accept_contract(0)
	var cave_spot: Vector3 = world.echo_scan(deep, 32.0, false)["cave"]
	player.global_position = cave_spot
	player.velocity = Vector3.ZERO
	await _frames(40)
	_check(game.contract.is_empty() and game.contracts_done == 4, "standing in a natural cave finishes a cave contract")
	var split_job: Dictionary = Contracts.make("split", 20.0, RandomNumberGenerator.new())
	game.contract_offers[0] = split_job
	game.accept_contract(0)
	_check(game.contract["kind"] == "split", "seam splitter contracts can be taken")
	game.abandon_contract()
	_check(game.contract.is_empty() and game.contract_offers.size() == 3, "abandoning a contract brings fresh offers")
	var spare_rng := RandomNumberGenerator.new()
	var all_ok := true
	for k in 60:
		for kind in ["sell", "deliver", "cave", "kill", "split"]:
			var c: Dictionary = Contracts.make(kind, float(k), spare_rng)
			if c["target"] < 1.0 or c["reward"] <= 0 or c["text"] == "":
				all_ok = false
	_check(all_ok, "every kind of contract makes sense at every depth")
	game.contract_offers[0] = kill_job.duplicate()
	game.contract_offers[0]["progress"] = 0.0
	game.accept_contract(0)

	# The drill tank.
	var tank = main.tank
	_check(not tank.visible, "there's no drill tank before you buy one")
	game.money = 100000
	game.storage[Blocks.IRON_BAR] = 6
	_check(game.buy("tank") and tank.visible, "buying the Drill Tank parks it at the base")
	player.global_position = tank.global_position + Vector3(0, 0.9, 2.2)
	await _frames(3)
	_check(tank.is_player_near(), "walking up to the tank lets you get in")
	tank.enter()
	_check(game.driving and player.driving and not player.visible, "pressing F puts you in the driver's seat")
	var spot: Vector3 = world.base_position + Vector3(16, 0, -2)
	spot.y = _surface_at(world, spot.x, spot.z) + 0.3
	tank.global_position = spot
	tank.rotation.y = 0.0
	for i in 30:
		await physics_frame
	var start_pos: Vector3 = tank.global_position
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
	Input.action_release("move_forward")
	var moved: float = Vector2(tank.global_position.x - start_pos.x, tank.global_position.z - start_pos.z).length()
	_check(moved > 1.0, "W drives the tank forward (%.1fm)" % moved)
	_check(player.global_position.distance_to(tank.global_position) < 2.0, "you ride along inside it")
	tank.drill_pitch = -1.0
	var bore: Vector3 = tank.drill_center()
	var was_solid: bool = not world.is_air(bore)
	for i in 6:
		tank.drill(1.0)
	_check(was_solid and world.is_air(bore), "holding left click bores a tunnel")
	_check(game.tank_cargo_amount() > 5.0, "the spoil goes in the hopper (%.1f)" % game.tank_cargo_amount())
	var cargo_before: float = game.tank_cargo_amount()
	game.tank_discard = true
	tank.drill_pitch = 0.0
	for i in 6:
		tank.drill(1.0)
	_check(is_equal_approx(game.tank_cargo_amount(), cargo_before), "clear passage mode throws spoil away")
	game.tank_discard = false
	var hp_before_bite: float = game.health
	game.damage_player(10.0)
	_check(absf((hp_before_bite - game.health) - 4.0) < 0.01, "the tank's armor soaks up most of a bite")
	game.health = game.max_health()
	game.tank_cargo = {Blocks.STONE: 10.0}
	var m_before: int = game.money
	game.sell_tank_cargo()
	_check(game.tank_cargo.is_empty() and game.money == m_before + floori(10 * Blocks.value(Blocks.STONE) * game.sell_multiplier()), "the hopper sells like a backpack")
	tank.exit()
	_check(not game.driving and player.visible and player.collision_layer == 1, "F again gets you out")
	_check(player.global_position.distance_to(tank.global_position) < 4.0, "you step out next to the tank")
	tank.recall()
	_check(tank.global_position.distance_to(tank.garage) < 0.1, "R sends the tank back to its garage")

	# Save and load.
	var dir := "user://test_save/"
	SaveGame.delete(dir)
	var pieces_saved: int = builder.pieces.size()
	var money_saved: int = game.money
	world.dig(world.base_position + Vector3(8, 0, -8), 2.0)
	_check(SaveGame.save(world, builder, main.seed_value, dir), "saving writes the files")
	var state: Dictionary = SaveGame.load_state(dir)
	_check(state.get("world_shape") == "sphere" and not SaveGame.is_legacy_quarry(state)
			and SaveGame.is_legacy_quarry({"seed": 1337, "grid": [160, 192, 160]}),
			"the loader distinguishes an original quarry save from a spherical survey save")
	_check(int(state.get("game", {}).get("money", -1)) == money_saved, "the save remembers your money")
	_check(state.get("pieces", []).size() == pieces_saved, "the save remembers %d built pieces" % pieces_saved)
	var arrays: Array = SaveGame.load_world(world.density.size(), dir)
	_check(arrays.size() >= 2 and arrays[0] == world.density and arrays[1] == world.material, "the saved terrain loads back byte for byte")
	_check(arrays.size() == 3 and arrays[2] == world.dug_mask, "the save remembers where you dug")
	game.reset()
	_check(game.money == 0 and game.refinery_level == 0, "start over resets progress")
	game.from_save(state["game"])
	_check(game.money == money_saved and game.refinery_level == 1, "loading restores progress")
	builder.from_save(state["pieces"])
	_check(builder.pieces.size() == pieces_saved and game.beacon_position != Vector3.INF, "loading rebuilds your base and beacon")
	_check(game.storage.get(Blocks.PLANKS, 0) == 8 and game.jetpack_level == 1, "loading restores storage and the jetpack")
	_check(game.tank_level == 1 and game.tank_position != Vector3.INF, "loading restores the drill tank and where it's parked")
	_check(game.hauler_level == 1 and game.splitter_level == 1, "loading restores the hauler bot and seam splitter")
	_check(game.contract.get("kind", "") == "kill" and game.contracts_done == 4 and game.contract_offers.size() == 2, "loading restores your contract and the board")

	# Goals pay out in order.
	game.goal_index = 0
	game.stats["earned"] = 0
	var m0: int = game.money
	await _frames(2)
	_check(game.goal_index == 0, "the first goal waits until you sell something")
	game.stats["earned"] = 50
	await _frames(2)
	_check(game.goal_index >= 1 and game.money >= m0 + Goals.LIST[0]["reward"], "finishing a goal pays its reward")
	SaveGame.delete(dir)

	await _check_ground_cover(world)
	await SurveyChecks.run(main, game, _check)
	await PlanetChecks.underside(main, _check)
	await GlobeChecks.run(main, game, _check)
	var solar_settings_path := "user://smoke-test-settings.cfg"
	DirAccess.remove_absolute(solar_settings_path)
	var frontier_script = load("res://solar/frontier.gd")
	frontier_script.settings_path = solar_settings_path
	load("res://solar/economy/economy_checks.gd").run(_check)
	load("res://solar/ui/skill_index_checks.gd").run(_check)
	await load("res://solar/economy/extractor_checks.gd").run(self, _check)
	await preload("res://solar/industry/industry_checks.gd").run(self,_check)
	await preload("res://solar/industry/belt_snap_checks.gd").run(self,_check)
	await load("res://solar/industry/kit_checks.gd").run(self,_check)
	var ui_ok = await load("res://solar/ui/interface_checks.gd").run(self, _check)
	await load("res://solar/ui/sell_checks.gd").run(self, _check)
	await load("res://solar/ui/tree_checks.gd").run(self, _check)
	_check(ui_ok == true, "station and skill interface checks completed")
	var settings_ok = await load("res://solar/ui/settings_checks.gd").run(self, _check)
	_check(settings_ok == true, "settings and pause checks completed")
	var facts_ok = await load("res://solar/ui/facts_checks.gd").run(self, _check)
	_check(facts_ok == true, "item inspector checks completed")
	var fauna_ok = await load("res://solar/fauna/fauna_checks.gd").run(self, _check)
	_check(fauna_ok == true, "suit, cave fauna and arc pistol checks completed")
	var arsenal_ok = await load("res://solar/fauna/arsenal_checks.gd").run(self, _check)
	_check(arsenal_ok == true, "arc pistol on key 2, Weapons tree and grapple checks completed")
	var finale_ok = await load("res://solar/world/breakup_checks.gd").run(self, _check)
	_check(finale_ok == true, "core breakup and expedition summary checks completed")
	var score_ok = await load("res://solar/audio/score_checks.gd").run(self, _check)
	_check(score_ok == true, "procedural soundtrack checks completed")
	var solar_complete = await load("res://tests/solar_checks.gd").run(self, _check)
	_check(solar_complete == true, "the complete solar campaign integration suite ran")
	var shift_complete = await load("res://solar/guide/shift_checks.gd").run(self, _check)
	_check(shift_complete == true, "the First Shift guide suite ran")
	DirAccess.remove_absolute(solar_settings_path)
	await _drain_test_audio()
	print("\n%s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _drain_test_audio() -> void:
	# The audio mixer releases stopped one-shots asynchronously. Let it finish
	# while the server is still alive, including when the suite exits on a failure.
	var pending: Array[WeakRef] = []
	for voice in root.find_children("*", "AudioStreamPlayer", true, false):
		if voice.playing:
			pending.append(weakref(voice.get_stream_playback()))
		voice.stop()
		voice.stream = null
	var deadline := Time.get_ticks_msec() + 4000
	while not pending.is_empty() and Time.get_ticks_msec() < deadline:
		for i in range(pending.size()-1, -1, -1):
			if not pending[i].get_ref():
				pending.remove_at(i)
		if not pending.is_empty():
			await process_frame


## Exercise a real surface chunk after all gameplay checks, away from the base.
func _check_ground_cover(world: VoxelWorld) -> void:
	var chosen := Vector3i(-1, -1, -1)
	var entry: Dictionary = {}
	for c: Vector3i in world._chunks:
		if c.x != 2 or c.z != 2:
			continue
		var candidate: Dictionary = world._chunks[c]
		var tufts: MultiMeshInstance3D = candidate.get("tufts")
		if tufts != null and tufts.multimesh != null and tufts.multimesh.instance_count > 0:
			chosen = c
			entry = candidate
			break
	_check(not entry.is_empty(), "an intact grass patch has rendered clumps")
	if entry.is_empty():
		return
	var batch: MultiMeshInstance3D = entry["tufts"]
	var original := batch.multimesh
	var middle := chosen * VoxelWorld.CHUNK + Vector3i.ONE * (VoxelWorld.CHUNK / 2)
	world._rebuild_region(middle, middle)
	while world.is_busy():
		await process_frame
	var rebuilt := batch.multimesh
	_check(rebuilt != null and rebuilt != original and rebuilt.instance_count == original.instance_count
			and rebuilt.buffer == original.buffer, "remeshing unchanged ground reproduces its grass")
	# A sphere extending beyond the selected chunk removes every possible anchor.
	var radius := VoxelWorld.CHUNK * world.voxel_size * 1.12
	world.dig(Vector3(middle) * world.voxel_size, radius)
	while world.is_busy():
		await process_frame
	var oats: MultiMeshInstance3D = entry.get("oats")
	_check(batch.multimesh == null and (oats == null or oats.multimesh == null),
			"excavating the patch removes both blades and seed heads")


## Height in meters of the topmost surface in a column (x, z in meters), from the density data.
func _surface_at(world, x: float, z: float) -> float:
	var vs: float = world.voxel_size
	var gx := roundi(x / vs)
	var gz := roundi(z / vs)
	for y in range(world.size.y - 2, -1, -1):
		var d_hi: int = world.get_density(Vector3i(gx, y + 1, gz))
		var d_lo: int = world.get_density(Vector3i(gx, y, gz))
		if d_lo >= VoxelWorld.ISO and d_hi < VoxelWorld.ISO:
			return (y + (d_lo - (VoxelWorld.ISO - 0.5)) / float(d_lo - d_hi)) * vs
	return 0.0


func _snap_check(snap: Dictionary, pos: Vector3, yaw: float, what: String) -> void:
	var ok: bool = not snap.is_empty() and snap["pos"].distance_to(pos) < 0.01 and absf(wrapf(snap["yaw"] - yaw, -PI, PI)) < 0.01
	_check(ok, what + ("" if ok else "  (got %s, wanted pos %s yaw %.2f)" % [snap, pos, yaw]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures += 1
