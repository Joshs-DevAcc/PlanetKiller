extends RefCounted
## Suit integrity, cave fauna and the arc pistol: the suit's armor and repair,
## where creatures may spawn, the pistol's hits and bounties, and the recovery
## drone that returns a downed pilot to the station.
const Suit = preload("res://solar/fauna/suit.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")

const WEAPON_NODES := ["arc_pistol_tuning", "suit_plating", "arc_capacitor", "medical_weave", "ceramic_carapace", "arc_lance"]

static func run(tree: SceneTree, check: Callable) -> bool:
	_suit(check)
	_research(check)
	await _field(tree, check)
	return true

static func _suit(check: Callable) -> void:
	var eco := Progression.new()
	var suit := Suit.new()
	suit.restore({})
	suit.tick(0.0, eco)
	check.call(is_equal_approx(suit.integrity, 100.0) and is_equal_approx(suit.max_integrity(eco), 100.0) and not suit.is_down(), "a suit restored without saved integrity starts full (%.1f)" % suit.integrity)
	var armored := Progression.new()
	armored._research["ceramic_carapace"] = true
	armored._stats.clear()
	suit.tick(0.0, armored)
	suit.integrity = suit.max_integrity(armored)
	var taken: float = suit.hurt(40.0, armored)
	check.call(is_equal_approx(armored.stat("suit_armor"), 0.25) and is_equal_approx(taken, 30.0) and is_equal_approx(suit.integrity, suit.max_integrity(armored) - 30.0), "with 25%% armor the suit takes 75%% of a hit (%.1f of 40)" % taken)
	suit.restore({"integrity": 50.0})
	suit.tick(0.0, eco)
	suit.hurt(10.0, eco)
	suit.tick(4.0, eco)
	var waiting := suit.integrity
	suit.tick(2.0, eco)
	check.call(is_equal_approx(waiting, 40.0) and suit.integrity > 40.0 and suit.integrity <= 52.0, "suit repair waits for the regen delay, then restores integrity (%.1f → %.1f)" % [waiting, suit.integrity])
	suit.tick(60.0, eco)
	check.call(is_equal_approx(suit.integrity, 100.0), "suit repair stops at maximum integrity")
	var saved: Dictionary = suit.serialize()
	var copy := Suit.new()
	suit.hurt(1000.0, eco)
	check.call(suit.is_down() and suit.integrity == 0.0, "a heavy hit downs the suit at zero integrity")
	copy.restore(saved)
	copy.tick(0.0, eco)
	check.call(is_equal_approx(copy.integrity, 100.0), "suit integrity round-trips through a save")
	copy.restore({"integrity": "torn"})
	copy.tick(0.0, eco)
	check.call(is_equal_approx(copy.integrity, 100.0), "a malformed saved integrity loads as a full suit")

static func _research(check: Callable) -> void:
	var present := true
	for id in WEAPON_NODES:
		var node: Dictionary = Catalog.RESEARCH.get(id, {})
		present = present and str(node.get("branch", "")) in ["Weapons", "Weapons and Destruction"]
		for parent in node.get("requires", []):
			present = present and Catalog.RESEARCH.has(parent)
	check.call(present, "the arc pistol and suit research appear under Weapons or Weapons and Destruction")
	check.call(float(Catalog.BASE_STATS.get("pistol_damage", 0.0)) == 14.0 and float(Catalog.BASE_STATS.get("suit_integrity", 0.0)) == 100.0 and float(Catalog.BASE_STATS.get("pistol_rate", 0.0)) == 3.0, "suit and pistol base stats are in the catalog")
	var eco := Progression.new()
	eco.credits = 100000
	eco.level = 30
	var damage := eco.stat("pistol_damage")
	for id in ["arc_pistol_tuning", "arc_capacitor", "arc_lance"]:
		eco.perform("research", id)
	check.call(is_equal_approx(eco.stat("pistol_damage"), damage + 34.0) and is_equal_approx(eco.stat("pistol_rate"), 4.5) and is_equal_approx(eco.stat("pistol_range"), 32.0), "pistol research raises damage, rate and range")

static func _field(tree: SceneTree, check: Callable) -> void:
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
	var pilot = game.pilot
	var eco = game.economy
	var fauna = game.fauna
	# Field tests use a fixed seed so spawn positions and kinds repeat run to run.
	fauna._rng.seed = 12345
	game._command("play", "")
	game._command("close", "")
	for i in 3:
		await tree.physics_frame
	check.call(game.ui.screen == "play" and pilot.at_station() and fauna != null, "fauna checks start on the station deck")
	fauna.force_depth = 6.0
	check.call(fauna.underground_depth() == 0.0 and fauna.try_spawn() == null and fauna.living() == 0, "no creature spawns on the station, even with a forced depth")
	fauna.force_depth = -1.0
	pilot.land_at(0)
	game._play()
	for i in 6:
		await tree.physics_frame
	check.call(fauna.underground_depth() == 0.0 and fauna.try_spawn() == null, "no creature spawns under open sky")
	# Depth is rock overhead, not cave air: a 5 m roof 2 m above the head reads 5 m,
	# and a second 2 m layer above another gap adds its own thickness.
	var sky: Vector3 = (pilot.camera.global_position - Vector3(game.world.center_of(pilot.body_id))).normalized()
	var crown: Vector3 = pilot.camera.global_position
	var roofs: Array = []
	for layer in [[2.0, 5.0], [9.0, 2.0]]:
		var roof := StaticBody3D.new()
		var roof_shape := CollisionShape3D.new()
		var slab := BoxMesh.new()
		slab.size = Vector3(8.0, float(layer[1]), 8.0)
		roof_shape.shape = slab.create_trimesh_shape()
		roof.add_child(roof_shape)
		game.add_child(roof)
		roof.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, sky)), crown + sky * (float(layer[0]) + float(layer[1]) * 0.5))
		roofs.append(roof)
	await tree.physics_frame
	await tree.physics_frame
	var two_layers: float = fauna.rock_above(crown, sky)
	check.call(absf(two_layers - 7.0) < 0.3, "cave depth sums the rock layers overhead and skips the air between them (%.2f m)" % two_layers)
	roofs[1].free()
	await tree.physics_frame
	var one_layer: float = fauna.underground_depth()
	check.call(absf(one_layer - 5.0) < 0.3, "a 5 m roof 2 m above the head reads as 5 m of rock, not 7 (%.2f m)" % one_layer)
	roofs[0].free()
	await tree.physics_frame
	check.call(fauna.underground_depth() == 0.0, "a chamber open to the sky reads 0 m once the roof is gone")
	fauna.force_depth = 3.0
	for i in 40:
		fauna.try_spawn()
	var head: Vector3 = pilot.camera.global_position
	var near := true
	var kinds := {}
	for creature in fauna.creatures:
		near = near and head.distance_to(creature.global_position) <= 10.5 and head.distance_to(creature.global_position) >= 4.5
		kinds[creature.kind] = true
	check.call(fauna.living() >= 1 and fauna.living() <= 4 and near, "at 3 m depth creatures spawn 5–10 m away, up to the cap of 4 (%d)" % fauna.living())
	check.call(not kinds.has("wisp"), "ember wisps stay out of shallow caves on the first world")
	fauna.clear_all()
	check.call(fauna.living() == 0, "clearing the fauna frees every creature")
	fauna.force_depth = 12.0
	for i in 60:
		fauna.try_spawn()
	check.call(fauna.living() > 4 and fauna.living() <= 7, "deeper caves hold more creatures, never more than 7 (%d)" % fauna.living())
	fauna.clear_body(pilot.body_id)
	check.call(fauna.living() == 0, "clearing a world frees all of its creatures")

	# The arc pistol. Rock blocks shots; creatures take damage and pay a bounty when killed.
	var up: Vector3 = (pilot.global_position - Vector3(game.world.center_of(pilot.body_id))).normalized()
	var side: Vector3 = pilot.camera.global_basis.x
	head = pilot.camera.global_position
	var buried = fauna.spawn("mite", head - up * 5.0)
	await tree.physics_frame
	var blocked: Dictionary = fauna.fire(head, (buried.global_position - head).normalized(), 14.0, 22.0)
	check.call(not blocked.hit and is_equal_approx(buried.health, 20.0), "rock between the pilot and a creature blocks the arc pistol")
	fauna.clear_all()
	var mite = fauna.spawn("mite", head + up * 3.0)
	await tree.physics_frame
	var shot: Dictionary = fauna.fire(head, (mite.global_position - head).normalized(), 14.0, 22.0)
	check.call(shot.hit and not shot.killed and shot.kind == "mite" and is_equal_approx(mite.health, 6.0), "an arc pistol shot damages a burrow mite (%.1f left)" % mite.health)
	var bounties: Array = []
	fauna.creature_killed.connect(func(kind: String, bounty: int): bounties.append([kind, bounty]))
	eco.xp = 0
	eco.level = 1
	var credits: int = eco.credits
	var kills: int = fauna.kills
	var second: Dictionary = fauna.fire(head, (mite.global_position - head).normalized(), 14.0, 22.0)
	check.call(second.killed and bounties.size() == 1 and bounties[0][1] == 6 and fauna.kills == kills + 1 and fauna.living() == 0, "a killed mite emits its bounty and counts toward lifetime kills")
	check.call(eco.credits == credits + 6 and (eco.xp == 12 or eco.level > 1) and "Burrow mite repelled" in game.ui.toast_label.text, "a kill pays its bounty in credits and twice that in experience (%s)" % game.ui.toast_label.text)
	var lurker = fauna.spawn("lurker", head + up * 3.5 + side * 0.4)
	await tree.physics_frame
	pilot.camera.look_at(lurker.global_position, up.cross(side).normalized())
	game._update_aim()
	check.call(game.ui.hud_fx.aim == "creature" and game.ui.hud_fx.aim_label == "Shale lurker", "the reticle rings a creature in pistol range and names it (%s, %s)" % [game.ui.hud_fx.aim, game.ui.hud_fx.aim_label])
	game.pistol_left = 0.0
	game._fire_pistol()
	check.call(is_equal_approx(lurker.health, 70.0 - eco.stat("pistol_damage")) and game.pistol_left > 0.0, "Q fires the pistol along the view at the pilot's pistol damage (%.1f)" % lurker.health)
	# A lunge that runs out without reaching the pilot leaves the lurker recovering.
	lurker._attack_left = 0.0
	lurker._windup = 0.0
	lurker._lunge = 0.01
	var far: Vector3 = lurker.global_position + side * 3.0
	lurker.step(0.05, far)
	var recovery: float = lurker._attack_left
	lurker.step(0.05, far)
	check.call(recovery > 1.0 and lurker._windup <= 0.0 and lurker._lunge <= 0.0, "a lurker that misses its lunge recovers before winding up again (%.2f s)" % recovery)
	var wisp = fauna.spawn("wisp", head + up * 4.0)
	fauna._spit(wisp, head)
	check.call(fauna.last_sound != "shoot" and fauna.last_sound == fauna.SPIT_SOUND, "wisp spit has its own sound, not the arc pistol's (%s)" % fauna.last_sound)
	fauna.clear_all()

	# Creatures never hurt the pilot from a menu.
	var full: float = game.suit.integrity
	fauna.force_depth = 4.0
	game._pause()
	var biter = fauna.spawn("mite", pilot.global_position + side * 0.8)
	for i in 30:
		await tree.physics_frame
	check.call(is_equal_approx(game.suit.integrity, full) and is_instance_valid(biter), "creatures do not hurt the pilot while the game is paused")
	game._play()
	for i in 90:
		await tree.physics_frame
		if game.suit.integrity < full: break
	check.call(game.suit.integrity < full, "a mite beside the pilot bites in play (%.1f/%.1f)" % [game.suit.integrity, full])
	fauna.clear_all()

	# Melee needs an open line: a mite in reach cannot bite through a wall.
	game._pause()
	var across: Vector3 = side.slide(up).normalized()
	var walled = fauna.spawn("mite", pilot.global_position + across * 5.0 + up * 2.0)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var slab_shape := BoxShape3D.new()
	slab_shape.size = Vector3(0.1, 3.0, 3.0)
	wall_shape.shape = slab_shape
	wall.add_child(wall_shape)
	game.add_child(wall)
	wall.global_transform = Transform3D(Basis(across, up, across.cross(up).normalized()), walled.global_position + across * 0.45)
	await tree.physics_frame
	await tree.physics_frame
	walled._attack_left = 0.0
	var behind: float = walled.step(0.01, walled.global_position + across * 0.9 + up * 0.3)
	wall.free()
	await tree.physics_frame
	walled._attack_left = 0.0
	var open_bite: float = walled.step(0.01, walled.global_position + across * 0.9 + up * 0.3)
	check.call(behind == 0.0 and open_bite > 0.0, "a mite in reach bites only with no wall between it and the pilot (%.1f behind the wall, %.1f in the open)" % [behind, open_bite])
	fauna.clear_all()

	# Under open sky creatures stop attacking and leave within the surface grace.
	var hits: Array = []
	var count_hit := func(amount: float) -> void: hits.append(amount)
	fauna.pilot_hurt.connect(count_hit)
	fauna.force_depth = 0.0
	fauna.spawn("mite", pilot.global_position + side * 0.8)
	game._play()
	var waited := 0
	while fauna.living() > 0 and waited < 300:
		await tree.physics_frame
		waited += 1
	fauna.pilot_hurt.disconnect(count_hit)
	check.call(hits.is_empty() and fauna.living() == 0 and float(waited) / Engine.physics_ticks_per_second <= fauna.SURFACE_GRACE + 0.5, "at depth 0 a creature beside the pilot never bites and leaves within about 2 s (%.2f s)" % (float(waited) / Engine.physics_ticks_per_second))
	fauna.force_depth = 4.0
	game._update_instruments()
	check.call(is_instance_valid(game.ui.hud_integrity) and is_equal_approx(game.ui.hud_integrity.value, game.suit.integrity / game.suit.max_integrity(eco)) and game.ui.hud_depth.visible, "the HUD shows suit integrity and cave depth")
	var record: Dictionary = game.snapshot()
	check.call(record.has("suit") and int(record.get("fauna_kills", -1)) == fauna.kills, "saves record suit integrity and lifetime kills")

	# Knockout: the recovery drone docks the pilot and the hold loses 35% of each ore.
	eco.cargo = {"iron": 10, "copper": 3, "stone": 1}
	eco.vehicle_cargo = {"gold": 4}
	credits = eco.credits
	fauna.pilot_hurt.emit(1000.0)
	check.call(pilot.at_station() and pilot.mode == "foot" and game.ui.screen == "station", "a downed suit returns the pilot to the station")
	check.call(int(eco.cargo.get("iron", 0)) == 7 and int(eco.cargo.get("copper", 0)) == 2 and int(eco.cargo.get("stone", 0)) == 1 and int(eco.vehicle_cargo.get("gold", 0)) == 4 and eco.credits == credits, "suit failure costs 35%% of each carried ore (floor), not credits or the pod (%s)" % str(eco.cargo))
	check.call("Lost 4 ore" in game.ui.toast_label.text and is_equal_approx(game.suit.integrity, game.suit.max_integrity(eco)) and fauna.living() == 0, "the recovery notice names the loss and the suit is restored (%s)" % game.ui.toast_label.text)
	# A knockout in the hovercraft returns the pilot on foot and keeps the craft and its pod.
	eco.credits = 100000
	eco.level = 30
	eco.perform("market", "buy_hovercraft")
	pilot.set_stats(eco)
	pilot.land_at(0)
	game._play()
	for i in 20:
		await tree.physics_frame
	fauna.force_depth = 4.0
	fauna.spawn("mite", pilot.global_position + side * 3.0)
	var mounted: bool = pilot.engage_hovercraft()
	await tree.physics_frame
	await tree.physics_frame
	check.call(mounted and fauna.living() == 0, "mounting the hovercraft sends every creature away at once (%d left)" % fauna.living())
	fauna.force_depth = -1.0
	eco.vehicle_cargo = {"gold": 4}
	eco.cargo = {}
	fauna.pilot_hurt.emit(1000.0)
	check.call(not ("Lost 0" in game.ui.toast_label.text) and "intact" in game.ui.toast_label.text, "a knockout with an empty pack does not report losing 0 ore (%s)" % game.ui.toast_label.text)
	check.call(mounted and pilot.at_station() and pilot.mode == "foot" and eco.has_vehicle("hovercraft") and int(eco.vehicle_cargo.get("gold", 0)) == 4, "a hovercraft knockout returns the pilot on foot and keeps the hovercraft and its pod (%s, %s)" % [pilot.mode, str(eco.vehicle_cargo)])
	var old_save: Dictionary = game.snapshot()
	old_save.erase("suit")
	old_save.erase("fauna_kills")
	game.suit.integrity = 3.0
	game._load_state(old_save)
	check.call(is_equal_approx(game.suit.integrity, game.suit.max_integrity(game.economy)) and game.fauna.kills == 0, "a save from before suits loads at full integrity")
	game.queue_free()
	viewport.queue_free()
	Frontier.use_saves = old_saves
	await tree.process_frame
