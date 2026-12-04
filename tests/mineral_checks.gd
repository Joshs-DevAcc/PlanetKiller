extends RefCounted
## Run against the smoke suite's seeded planet. The small assay fixture exercises
## each crystal in isolation so a nearby, more valuable mineral cannot win a scan.

const MINERALS := preload("res://scripts/data/minerals.gd")
const CRYSTALS := [Blocks.QUARTZ, Blocks.AMETHYST, Blocks.HELIODOR]


static func run(world: VoxelWorld, check: Callable) -> void:
	for band in MINERALS.BANDS:
		var id: int = band["id"]
		if id in CRYSTALS:
			check.call(_has_pocket(world, id, band["min_depth"], band["max_depth"]),
					"%s forms a connected solid pocket within its shell" % Blocks.block_name(id))
	_check_extraction_and_sales(check)


static func _has_pocket(world: VoxelWorld, id: int, min_depth: float, max_depth: float) -> bool:
	var size := world.size
	var index := world.material.find(id)
	while index >= 0:
		if world.density[index] >= VoxelWorld.ISO:
			var grid := Vector3i(index % size.x, (index / size.x) % size.y, index / (size.x * size.y))
			var depth := world.depth_at(Vector3(grid) * world.voxel_size)
			if depth >= min_depth and depth <= max_depth:
				for axis in [Vector3i.RIGHT, Vector3i.UP, Vector3i.BACK]:
					var neighbor: Vector3i = grid + axis
					if world.get_material(neighbor) == id and world.get_density(neighbor) >= VoxelWorld.ISO:
						return true
		index = world.material.find(id, index + 1)
	return false


static func _check_extraction_and_sales(check: Callable) -> void:
	var fixture := VoxelWorld.new()
	fixture.size = Vector3i(58, 32, 32)
	var sample_count := fixture.size.x * fixture.size.y * fixture.size.z
	fixture.density.resize(sample_count)
	fixture.density.fill(255)
	fixture.material.resize(sample_count)
	fixture.material.fill(Blocks.STONE)
	fixture._init_survey(false, -1.0, PackedByteArray())
	var ledger: Node = load("res://scripts/game_state.gd").new()
	for k in CRYSTALS.size():
		var id: int = CRYSTALS[k]
		var name := Blocks.block_name(id)
		var origin := Vector3i(8 + 18 * k, 12, 12)
		# Eight 0.5 m cubes make exactly one saleable cubic meter.
		for z in 2:
			for y in 2:
				for x in 2:
					var cell := origin + Vector3i(x, y, z)
					fixture.material[cell.x + fixture.size.x * (cell.y + fixture.size.y * cell.z)] = id
		var spot := Vector3(origin) * fixture.voxel_size
		var scan := fixture.echo_scan(spot + Vector3.BACK * 3.0, 3.1, true)
		check.call(scan["ore_id"] == id, "the upgraded listening spike identifies %s" % name)
		var strike := fixture.split_seam(spot, 8, 1.0)
		var extracted: Dictionary = strike["removed"]
		check.call(strike["id"] == id and extracted.size() == 1 and is_equal_approx(extracted.get(id, 0.0), 1.0),
				"the seam splitter extracts one cubic meter of %s" % name)
		ledger.keep[id] = true
		ledger.add_materials(extracted)
		var earned: int = ledger.sell_all()
		check.call(earned == 0 and ledger.storage.get(id, 0) == 1
				and ledger.sell_from_storage(id, 1) == Blocks.value(id),
				"kept %s goes to storage and sells at its block value" % name)
		ledger.keep.erase(id)
		ledger.add_materials(extracted)
		check.call(ledger.sell_all() == Blocks.value(id), "%s sells directly from the backpack" % name)
		var loose := origin + 7 * Vector3i.UP
		fixture.material[loose.x + fixture.size.x * (loose.y + fixture.size.y * loose.z)] = id
		var scoop := fixture.dig(Vector3(loose) * fixture.voxel_size, 0.25)
		check.call(scoop.get(id, 0.0) > 0.0, "ordinary mining collects exposed %s" % name)
	ledger.free()
	fixture.free()
