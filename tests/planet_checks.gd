extends RefCounted


static func geography(world: VoxelWorld, check: Callable) -> void:
	var center := world.planet_center()
	check.call(world.material_at(center) == Blocks.CORE and world.depth_at(center) >= 20.0,
			"the protected core is near the center of the small planet")
	var round_sides := 0
	for dir: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var shell := false
		for metres in range(14, 23):
			shell = shell or not world.is_air(center + dir * metres)
		if shell and world.is_air(center + dir * 31.0):
			round_sides += 1
	check.call(round_sides == 6 and world.is_air(center + Vector3.ONE * 19.0),
			"solid terrain ends in open sky on all six sides and outside the spherical silhouette")
	check.call(world.survey_original_m3 > 30000.0 and world.survey_original_m3 < 55000.0,
			"a fresh planet contains %.3f m³ of mineable material" % world.survey_original_m3)
	check.call(Goals.for_world(15, false)["target"] < world.depth_at(center) and Goals.for_world(15, true)["target"] == 93,
			"the round planet has a reachable core goal and old saves keep their milestones")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7349
	var reachable := true
	for i in 32:
		reachable = reachable and Contracts.make("cave", 22.0, rng)["id"] <= 14
		var id: int = Contracts.make("sell", 80.0, rng, true)["id"]
		reachable = reachable and id <= Blocks.STARSTONE
	check.call(reachable, "cave contracts fit the radius and legacy contracts use their original ore catalogue")


static func underside(main: Node, check: Callable) -> void:
	var world: VoxelWorld = main.world
	var player: CharacterBody3D = main.player
	var tree := player.get_tree()
	var center := world.planet_center()
	player.global_position = center + Vector3.DOWN * 27.0
	player.velocity = Vector3.ZERO
	for i in 130:
		await tree.physics_frame
		if i > 5 and player.is_on_floor():
			break
	check.call(player.is_on_floor() and player.global_basis.y.dot(Vector3.DOWN) > 0.98
			and player.global_position.y < center.y - 17.0,
			"the miner lands upright under local gravity on the far side of the planet")
	var start := player.global_position
	Input.action_press("move_forward")
	for i in 22:
		await tree.physics_frame
	Input.action_release("move_forward")
	check.call(player.global_position.distance_to(start) > 0.8 and player.up_direction.dot(Vector3.DOWN) > 0.9,
			"walking on the southern hemisphere follows a tangent to the surface")
	var location := player.global_position
	var piece: Node3D = main.builder.place("lamp", location, 0.45)
	var expected := piece.global_basis
	var saved: Array = main.builder.to_save()
	main.builder.from_save(saved)
	var restored: Node3D = main.builder.pieces.back()["node"]
	check.call(expected.y.dot(Vector3.DOWN) > 0.9 and expected.is_equal_approx(restored.global_basis),
			"a building on the southern hemisphere retains its local vertical after reloading")
	player.respawn()
