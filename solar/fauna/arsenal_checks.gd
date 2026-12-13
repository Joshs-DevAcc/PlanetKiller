extends RefCounted
## The arc pistol as a drawn weapon on key 2, its magazine and Weapons research,
## and the grappling hook on G.
const Progression = preload("res://solar/economy/progression.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const SkillMap = preload("res://solar/ui/skill_map.gd")

static func run(tree: SceneTree, check: Callable) -> bool:
	_catalog(check)
	_magazine(check)
	await _field(tree, check)
	return true

static func _catalog(check: Callable) -> void:
	var Arsenal = load("res://solar/economy/arsenal.gd")
	check.call(Arsenal != null, "the arsenal catalog exists")
	if Arsenal == null:
		return
	var weapons := 0
	var sound := true
	for id in Catalog.RESEARCH:
		var node: Dictionary = Catalog.RESEARCH[id]
		if node.branch == "Weapons":
			weapons += 1
		for parent in node.get("requires", []):
			sound = sound and Catalog.RESEARCH.has(parent)
		sound = sound and SkillMap.GROUPS.has(SkillMap.group_for(id))
	check.call(weapons >= 13 and sound, "the Weapons tree holds at least 13 nodes and every node resolves into a skill map group (%d)" % weapons)
	for id in ["arc_pistol_tuning", "arc_capacitor", "arc_lance"]:
		check.call(Catalog.RESEARCH[id].branch == "Weapons", "%s moved to the Weapons tree with its id unchanged" % id)
	check.call(Catalog.BASE_STATS.get("pistol_capacity", 0.0) == 10.0 and Catalog.BASE_STATS.get("pistol_reload", 0.0) == 1.4 and Catalog.BASE_STATS.get("grapple_range", -1.0) == 0.0, "magazine, reload and grapple base stats are in the catalog")
	var eco := Progression.new()
	eco.credits = 100000
	eco.level = 30
	for id in ["extended_cell", "quick_cradle", "drum_cell"]:
		check.call(eco.perform("research", id) != "Unavailable", "%s can be researched" % id)
	check.call(eco.stat("pistol_capacity") == 28.0 and is_equal_approx(eco.stat("pistol_reload"), 0.7), "magazine research gives 28 rounds and a 0.7 s reload (%d, %.2f)" % [eco.stat("pistol_capacity"), eco.stat("pistol_reload")])
	var fresh := Progression.new()
	check.call(fresh.stat("grapple_range") == 0.0, "a new expedition has no grapple launcher")
	var row: Dictionary = {}
	for r in fresh.rows("craft"):
		if r.id == "grapple": row = r
	check.call(not row.is_empty() and int(Catalog.RECIPES.grapple.get("level", 1)) == 1, "the grapple launcher is a level 1 workshop recipe")
	fresh.collect({"stone": 8, "iron": 4, "copper": 2}, 0)
	check.call(fresh.perform("craft", "grapple") != "Unavailable" and fresh.stat("grapple_range") == 26.0 and fresh.stat("grapple_speed") == 15.0, "fabricating the grapple launcher grants 26 m of line at 15 m/s")
	var copy := Progression.new()
	copy.restore(fresh.serialize())
	check.call(copy.stat("grapple_range") == 26.0, "the grapple launcher survives a save")

static func _magazine(check: Callable) -> void:
	var Magazine = load("res://solar/fauna/magazine.gd")
	check.call(Magazine != null, "the pistol magazine exists")
	if Magazine == null:
		return
	var eco := Progression.new()
	var mag = Magazine.new()
	var fired := 0
	for i in 12:
		if mag.fire(eco): fired += 1
	check.call(fired == 10 and mag.rounds == 0 and mag.reloading(), "a full magazine fires 10 shots, then starts reloading (%d)" % fired)
	mag.tick(1.0, eco)
	check.call(not mag.fire(eco) and mag.reloading(), "no shot leaves the pistol mid-reload")
	mag.tick(0.5, eco)
	check.call(mag.rounds == 10 and not mag.reloading(), "after 1.4 s the magazine is full again")
	mag.fire(eco)
	check.call(mag.reload(eco) and mag.reloading() and not mag.reload(eco), "R reloads a partial magazine once")
	mag.tick(2.0, eco)
	check.call(not mag.reload(eco) and mag.rounds == 10, "a full magazine does not reload")

static func _key(game, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.physical_keycode = key
	ev.keycode = key
	game._input(ev)

static func _slab(parent: Node3D, at: Vector3, up: Vector3, size: Vector3) -> StaticBody3D:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	slab.add_child(shape)
	parent.add_child(slab)
	slab.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), at)
	return slab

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
	fauna._rng.seed = 777
	game._command("play", "")
	game._command("close", "")
	for i in 3:
		await tree.physics_frame

	# Grapple research alone is not a launcher.
	eco._research["grapple_winch"] = true
	eco._research["long_line"] = true
	eco._stats.clear()
	pilot.set_stats(eco)
	var unbuilt: String = pilot.grapple.fire()
	check.call(not pilot.grapple.attached and "Fabricate" in unbuilt, "grapple research without the launcher does not fire the hook (%s)" % unbuilt)
	eco._research.erase("grapple_winch")
	eco._research.erase("long_line")
	eco._stats.clear()
	# On the station deck the pistol stays quiet and the hook refuses.
	_key(game, KEY_2)
	var rounds_before: int = game.magazine.rounds
	game._fire_pistol()
	check.call(game.magazine.rounds == rounds_before, "the pistol does not fire on the station deck")
	eco.collect({"stone": 8, "iron": 4, "copper": 2}, 0)
	eco.perform("craft", "grapple")
	pilot.set_stats(eco)
	var refusal: String = pilot.grapple.fire()
	check.call(not pilot.grapple.attached and not refusal.is_empty(), "the grapple does not fire on the station deck (%s)" % refusal)

	pilot.land_at(0)
	game._play()
	for i in 20:
		await tree.physics_frame
	fauna.force_depth = 4.0

	# Key 2 draws the pistol; the HUD names it with its rounds.
	_key(game, KEY_2)
	game._update_instruments()
	check.call(game.armed and game.slot == 0 and "Arc pistol" in game.ui.hud_tool.text and "10/10" in game.ui.hud_tool.text, "key 2 draws the arc pistol and the HUD shows its rounds (%s)" % game.ui.hud_tool.text)
	check.call("R reload" in game.ui.hud_use.text, "the cue names fire and reload keys (%s)" % game.ui.hud_use.text)
	_key(game, KEY_3)
	check.call(not game.armed and game.slot == 1, "key 3 now selects the flux charge")
	_key(game, KEY_8)
	check.call(not game.armed and game.SLOTS[game.slot] == "extractor", "key 8 now selects the automatic bore")
	_key(game, KEY_1)
	check.call(not game.armed and game.slot == 0, "key 1 returns to the mining tool")

	# Left click with the pistol drawn fires one round at a creature in view.
	var up: Vector3 = (pilot.global_position - Vector3(game.world.center_of(pilot.body_id))).normalized()
	var side: Vector3 = pilot.camera.global_basis.x
	var head: Vector3 = pilot.camera.global_position
	var lurker = fauna.spawn("lurker", head + up * 3.5 + side * 0.4)
	await tree.physics_frame
	pilot.camera.look_at(lurker.global_position, up.cross(side).normalized())
	_key(game, KEY_2)
	game.pistol_left = 0.0
	game._primary()
	check.call(game.magazine.rounds == 9 and lurker.health < 70.0, "left click with the pistol drawn fires one round (%d left, lurker %.0f)" % [game.magazine.rounds, lurker.health])
	game.pistol_left = 0.0
	_key(game, KEY_R)
	check.call(game.magazine.reloading(), "R reloads while the pistol is drawn")
	fauna.clear_all()

	# Stun coils freeze a creature; chain arc reaches a second one.
	var mite = fauna.spawn("mite", head + up * 3.0)
	var neighbour = fauna.spawn("mite", head + up * 3.0 + side * 2.0)
	await tree.physics_frame
	var shot: Dictionary = fauna.fire(head, (mite.global_position - head).normalized(), 1.0, 22.0, 1, 0.7)
	check.call(shot.hit and neighbour.health < 20.0 and shot.chained.size() == 1, "a chain arc jumps to a second creature within 6 m (%.1f)" % neighbour.health)
	var held: Vector3 = mite.global_position
	for i in 10:
		await tree.physics_frame
	check.call(mite.stunned > 0.0 and mite.global_position.distance_to(held) < 0.05, "a stunned creature holds still")
	fauna.clear_all()

	# Trophy rig: bounties pay more.
	eco.credits = 100000
	eco.level = 30
	for id in ["arc_pistol_tuning", "stun_coils", "trophy_rig"]:
		eco.perform("research", id)
	var credits: int = eco.credits
	game._creature_killed("mite", 6)
	check.call(eco.credits == credits + 9, "the trophy rig pays 50%% more per kill (%d)" % (eco.credits - credits))

	# Rock-splitter rounds carve rock and collect its ore.
	for id in ["focusing_barrel", "rock_splitter"]:
		eco.perform("research", id)
	eco.cargo = {}
	game.pistol_left = 0.0
	game.magazine.rounds = 5
	game.magazine.reload_left = 0.0
	var dug: float = game.world.progress(pilot.body_id)
	pilot.camera.look_at(pilot.camera.global_position - up * 3.0 + side * 0.3, side.cross(up).normalized())
	game._fire_pistol()
	check.call(game.world.progress(pilot.body_id) > dug and eco.cargo_used() > 0, "a rock-splitter round carves the ground and collects its ore (%d)" % eco.cargo_used())

	# The grappling hook pulls the pilot to the aimed point and holds them there.
	_key(game, KEY_1)
	var body: Node3D = game.world.bodies[pilot.body_id]
	up = (pilot.global_position - Vector3(game.world.center_of(pilot.body_id))).normalized()
	head = pilot.camera.global_position
	var ceiling := _slab(body, head + up * 11.0, up, Vector3(6, 1, 6))
	await tree.physics_frame
	pilot.camera.look_at(head + up * 11.0, up.cross(side).normalized().cross(up))
	_key(game, KEY_G)
	check.call(pilot.grapple.attached, "G fires the grapple at a surface in range")
	var waited := 0
	while not pilot.grapple.hanging and waited < 180:
		await tree.physics_frame
		waited += 1
	var target: Vector3 = pilot.grapple.anchor_point()
	check.call(pilot.grapple.hanging and pilot.global_position.distance_to(target) < 0.6, "the pilot reels to the hook point and hangs there (%.2f m, %d frames)" % [pilot.global_position.distance_to(target), waited])
	var hang: Vector3 = pilot.global_position - Vector3(game.world.center_of(pilot.body_id))
	for i in 60:
		await tree.physics_frame
	var drift: float = (pilot.global_position - Vector3(game.world.center_of(pilot.body_id))).distance_to(hang)
	check.call(drift < 0.1, "a hanging pilot does not fall (%.2f m)" % drift)
	game._update_instruments()
	check.call("G release" in game.ui.hud_use.text, "the cue says how to let go (%s)" % game.ui.hud_use.text)
	_key(game, KEY_G)
	check.call(not pilot.grapple.attached, "G again releases the hook")
	for i in 30:
		await tree.physics_frame
	var fell: float = hang.distance_to(pilot.global_position - Vector3(game.world.center_of(pilot.body_id)))
	check.call(fell > 0.3, "after release gravity takes over (%.2f m)" % fell)
	ceiling.free()

	# A target beyond the line's reach is refused; an obstacle mid-reel leaves the pilot hanging.
	waited = 0
	while not pilot.is_on_floor() and waited < 600:
		await tree.physics_frame
		waited += 1
	check.call(pilot.is_on_floor(), "the pilot lands again after letting go (%d frames)" % waited)
	up = (pilot.global_position - Vector3(game.world.center_of(pilot.body_id))).normalized()
	head = pilot.camera.global_position
	var far := _slab(body, head + up * 40.0, up, Vector3(6, 1, 6))
	await tree.physics_frame
	pilot.camera.look_at(head + up * 40.0, up.cross(side).normalized().cross(up))
	var too_far: String = pilot.grapple.fire()
	check.call(not pilot.grapple.attached and "range" in too_far, "a target past the line's reach is refused (%s)" % too_far)
	far.free()
	var roof := _slab(body, head + up * 12.0, up, Vector3(6, 1, 6))
	await tree.physics_frame
	# The pilot's own look pitch is applied every physics frame, so aim right before firing.
	pilot.camera.look_at(head + up * 12.0, up.cross(side).normalized().cross(up))
	pilot.grapple.fire()
	var blocker := _slab(body, head + up * 4.0, up, Vector3(6, 0.4, 6))
	waited = 0
	while not pilot.grapple.hanging and waited < 180:
		await tree.physics_frame
		waited += 1
	check.call(pilot.grapple.hanging and pilot.global_position.distance_to(pilot.grapple.anchor_point()) > 2.0, "an obstacle mid-reel stops the pilot and leaves them hanging (%d frames, %.2f m left, attached %s)" % [waited, pilot.global_position.distance_to(pilot.grapple.anchor_point()), pilot.grapple.attached])
	pilot.grapple.release()
	roof.free()
	blocker.free()

	# Saves: the drawn weapon is not saved, the launcher is.
	var record: Dictionary = game.snapshot()
	game._load_state(record)
	check.call(not game.armed and game.economy.stat("grapple_range") == 26.0, "a reload keeps the launcher and starts with the pick in hand")
	game.queue_free()
	viewport.queue_free()
	Frontier.use_saves = old_saves
	await tree.process_frame
