extends RefCounted
## Called after the normal mining checks, because this test opens a real hillside.


static func run(main: Node, game: Node, check: Callable) -> void:
	var survey = main.survey_map
	var world: VoxelWorld = main.world
	var globe = survey._globe
	var original_setting: bool = game.settings["compact_survey"]
	var was_driving: bool = game.driving
	game.driving = false
	survey.set_compact_enabled(true, false)
	check.call(InputMap.has_action("survey_compact") and survey._mini.visible and not game.ui_open,
			"the compact survey is available during normal play without taking input")
	survey.set_compact_enabled(false, false)
	check.call(not survey._mini.visible and not globe.active and not game.ui_open,
			"switching off the compact survey stops its renderer and keeps gameplay active")
	survey.set_compact_enabled(true, false)
	survey.open()
	check.call(survey.is_open() and not survey._mini.visible and globe.active
			and globe.camera.get_world_3d() != world.get_world_3d(),
			"the full survey opens its isolated 3D camera and hides the compact instrument")

	var matching := true
	var count := 0
	for key: Vector3i in world._chunks:
		var source: MeshInstance3D = world._chunks[key]["mesh"]
		if source.mesh != null:
			count += 1
			var mirror: MeshInstance3D = globe.terrain.get(key)
			if mirror == null or mirror.mesh != source.mesh or mirror.material_override == null:
				matching = false
	check.call(count > 0 and matching and globe.terrain.size() == count,
			"the globe uses the current accepted terrain meshes and a dedicated geological finish")
	var initial_camera: Transform3D = globe.camera.transform
	var initial_zoom: float = globe.camera.size
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(37, -16)
	survey._globe_input(drag)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	survey._globe_input(wheel)
	check.call(not globe.camera.transform.is_equal_approx(initial_camera) and globe.camera.size < initial_zoom,
			"drag changes the orbit and the scroll wheel changes magnification")
	survey.set_view_mode(survey.Mode.CUTAWAY)
	var index := clampi(roundi(world.size.z * 0.63), 0, world.size.z - 1)
	survey._slider.value = index
	check.call(globe.cutaway and globe._plane.visible and survey._last_slice == index
			and globe._slice == index and globe._slice_texture == survey._plot.texture,
			"the cutaway displays the selected live survey section at its terrain plane")
	survey.set_view_mode(survey.Mode.SECTION)
	check.call(survey._plot.visible and not globe.active and survey._last_slice == index,
			"the flat section retains the same plane without rendering the globe")
	survey.close()
	check.call(not game.ui_open and survey._mini.visible and not globe.cutaway,
			"closing the cutaway restores the complete planet in the compact view")
	if not world.legacy_quarry:
		var radial: Vector3 = (world.planet_center() - globe.camera.position).normalized()
		globe.keep_near_side(world.planet_center() + radial * WorldConfig.PLANET_RADIUS)
		var facing: Vector3 = (globe.camera.position - world.planet_center()).normalized()
		check.call(facing.dot(radial) > 0.75, "the compact camera brings the far hemisphere into view as the miner rounds the planet")

	# The same surface chunk must swap to the exact new resource after its worker finishes.
	var direction := Vector3(0.52, 0.43, 0.74).normalized()
	var sample := Vector3i.ZERO
	for distance in range(1, world.size.x):
		var pos := world.planet_center() + direction * (WorldConfig.PLANET_RADIUS * 1.4 - distance * world.voxel_size)
		var point := Vector3i((pos / world.voxel_size).round())
		if world.get_density(point) >= VoxelWorld.ISO and Blocks.hardness(world.get_material(point)) >= 0.0:
			sample = point
			break
	var chunk := sample / VoxelWorld.CHUNK
	var before: MeshInstance3D = globe.terrain.get(chunk)
	check.call(before != null, "the test excavation starts on a mapped surface")
	if before != null:
		var old_mesh := before.mesh
		world.dig(Vector3(sample) * world.voxel_size, 1.65)
		while world.is_busy():
			await main.get_tree().process_frame
		var accepted: MeshInstance3D = world._chunks[chunk]["mesh"]
		var updated: MeshInstance3D = globe.terrain.get(chunk)
		var agrees := updated == null if accepted.mesh == null else updated != null and updated.mesh == accepted.mesh
		check.call(accepted.mesh != old_mesh and agrees,
				"an excavation replaces the mapped geometry after terrain remeshing settles")
	survey.set_compact_enabled(original_setting, false)
	game.driving = was_driving
