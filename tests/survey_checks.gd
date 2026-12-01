extends RefCounted
## The main smoke test supplies its existing material census and assertion logger.


static func check_initial(world: VoxelWorld, counts: Dictionary, check: Callable) -> void:
	var mineable := 0
	for id: int in counts:
		if id != Blocks.AIR and Blocks.hardness(id) >= 0.0:
			mineable += int(counts[id])
	var expected := mineable * pow(world.voxel_size, 3)
	check.call(expected > 0.0 and world.survey_original_m3 == expected and world.survey_remaining_m3 == expected,
			"fresh survey counts solid mineable terrain and excludes protected material")


static func run(main: Node, game: Node, check: Callable) -> void:
	var world: VoxelWorld = main.world
	var viewport := main.get_viewport()
	var toggle := InputEventAction.new()
	toggle.action = &"survey_map"
	toggle.pressed = true
	viewport.push_input(toggle)
	check.call(main.survey_map.is_open() and game.ui_open, "the survey action opens the map and takes gameplay input")
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	viewport.push_input(cancel)
	check.call(not main.survey_map.is_open() and not game.ui_open and not viewport.get_tree().paused,
			"cancel closes the survey and returns control to the player")

	var column := Vector3i(world.size.x / 3, 0, world.size.z / 3)
	var original := world.survey_original_m3
	var remaining := world.survey_remaining_m3
	var revision := world.survey_revision
	var radius := world.voxel_size * 0.49
	world.dig(Vector3(column) * world.voxel_size, radius)
	world.dig(world.base_position - Vector3.UP * world.voxel_size, radius)
	check.call(world.survey_remaining_m3 == remaining and world.survey_revision == revision,
			"digging the protected core and base leaves the survey unchanged")

	# Use a real occupied grid point. This sub-voxel brush can open only its
	# center, although nearby densities can soften and generate fractional payouts.
	var target := column
	for y in range(world.size.y - 2, 1, -1):
		target.y = y
		var id := world.get_material(target)
		if world.get_density(target) >= VoxelWorld.ISO and id != Blocks.AIR and Blocks.hardness(id) >= 0.0:
			break
	var pixel := Vector2i(target.x, world.size.y - 1 - target.y)
	var before := world.survey_slice(target.z)
	check.call(before.get_size() == Vector2i(world.size.x, world.size.y), "survey image spans the world X/Y grid")
	var was_solid := world.get_density(target) >= VoxelWorld.ISO
	var spot := Vector3(target) * world.voxel_size
	world.dig(spot, radius)
	var after := world.survey_slice(target.z)
	var cut_color := after.get_pixelv(pixel)
	check.call(was_solid and world.get_density(target) < VoxelWorld.ISO and world.survey_revision > revision
			and remaining - world.survey_remaining_m3 == pow(world.voxel_size, 3) and world.survey_original_m3 == original,
			"opening one grid point decreases the remaining volume by exactly one voxel")
	check.call(cut_color != before.get_pixelv(pixel) and cut_color != after.get_pixel(target.x, 0),
			"the mined X/Y sample changes color and remains distinct from natural air")
	remaining = world.survey_remaining_m3
	revision = world.survey_revision
	world.dig(spot, radius)
	check.call(world.survey_remaining_m3 == remaining and world.survey_revision == revision,
			"repeating the same dig cannot count the cleared voxel again")
	while world.is_busy():
		await viewport.get_tree().process_frame

	var save_script = load("res://scripts/save_game.gd")
	var dir := "user://test_save/"
	var saved: bool = save_script.save(world, main.builder, main.seed_value, dir)
	var survey := {}
	var loaded: Array = save_script.load_world(world.density.size(), dir, survey)
	check.call(saved and loaded.size() == 2 and survey.get("original_m3", -1.0) == original
			and survey.get("excavated", PackedByteArray()) == world.survey_excavated,
			"the terrain file round-trips the starting volume and exact excavation marks")
	_check_legacy(save_script, dir, check)
	save_script.delete(dir)


static func _check_legacy(save_script, dir: String, check: Callable) -> void:
	# A compact terrain-only v1 file exercises the same loader as an old game.
	# Its one piece of stone is still mineable and its previously open space
	# has no recorded history. Using coarser spacing keeps the fixture small.
	var fixture := VoxelWorld.new()
	fixture.voxel_size = 2.0
	var grid := Vector3i(WorldConfig.WORLD_SIZE / fixture.voxel_size)
	var density := PackedByteArray()
	density.resize(grid.x * grid.y * grid.z)
	var material := PackedByteArray()
	material.resize(density.size())
	var cell := Vector3i(5, 7, 5)
	var offset := cell.x + grid.x * (cell.y + cell.z * grid.y)
	density[offset] = 255
	material[offset] = Blocks.STONE
	var writer := FileAccess.open(dir + "world.bin", FileAccess.WRITE)
	if writer == null:
		check.call(false, "could write the legacy test terrain")
		fixture.free()
		return
	writer.store_32(1)
	for data: PackedByteArray in [density, material]:
		var packed := data.compress(FileAccess.COMPRESSION_ZSTD)
		writer.store_32(data.size())
		writer.store_32(packed.size())
		writer.store_buffer(packed)
	writer.close()
	var metadata := {"original_m3": 123.0}
	var arrays: Array = save_script.load_world(density.size(), dir, metadata)
	var loaded: bool = arrays.size() == 2 and arrays[0] == density and arrays[1] == material and metadata.is_empty()
	check.call(loaded, "a terrain-only v1 file loads intact without inheriting survey metadata")
	if loaded:
		fixture.generate(41, arrays[0], arrays[1])
		check.call(fixture.survey_original_m3 < 0.0 and fixture.survey_remaining_m3 == 8.0,
				"a legacy world measures its remaining terrain and keeps its original volume unknown")
	fixture.free()
