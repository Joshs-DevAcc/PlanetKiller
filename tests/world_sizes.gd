extends SceneTree
## Prints world radii, orbit lanes and generation time for a few expedition
## seeds under the current size scheme (and the classic one for comparison).
##   godot --headless --path . -s res://tests/world_sizes.gd -- [seed ...]
func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var System = load("res://solar/world/system.gd")
	var seeds := [15731, 32918, 1, 777, 424242]
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		seeds.clear()
		for a in args: seeds.append(int(a))
	var world = System.new()
	root.add_child(world)
	for scheme in [0, System.CURRENT_SIZES]:
		for seed_value in seeds:
			var t := Time.get_ticks_msec()
			world.regenerate(seed_value, System.CURRENT_LAYOUT, scheme)
			var ms := Time.get_ticks_msec() - t
			var sizes := []
			var lanes := []
			var gates := []
			var voxels := 0
			for i in world.body_count():
				sizes.append(roundi(world.radius_of(i)))
				voxels += world.bodies[i].size ** 3
				if i < world.orbits.lane_floor.size(): lanes.append(roundi(world.orbits.lane_floor[i]))
				if i < world.body_count() - 1: gates.append(roundi(world.route_threshold(i) * 100.0))
			print("scheme %d seed %d: radii %s lanes %s gates%% %s voxels %.2fM built %d ms" % [scheme, seed_value, sizes, lanes, gates, voxels / 1.0e6, ms])
	quit()
