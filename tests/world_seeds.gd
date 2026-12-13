extends SceneTree
## Extra full-system reproducibility pass, separate from the fast smoke probes.
const System = preload("res://solar/world/system.gd")
const Checks = preload("res://solar/living/terrain_checks.gd")
const SEEDS = [15731,7,32918,482211,2000000000]
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(test: bool, label: String) -> void:
	if not test:
		printerr("FAIL ",label)
		failures += 1

func _run() -> void:
	var world := System.new()
	world.layout_version = 3
	world.expedition_seed = SEEDS[0]
	root.add_child(world)
	var first := {}
	for pass_id in 2:
		for seed_id in SEEDS:
			if pass_id != 0 or seed_id != SEEDS[0]:
				world.regenerate(seed_id)
			for planet in world.bodies:
				var key := "%d/%s" % [seed_id, System.NAMES[planet.index]]
				var regions := PackedByteArray()
				for j in 720:
					var y := 1.0-2.0*(j+.5)/720.0
					var r := sqrt(1.0-y*y)
					regions.append(planet.biome_at(planet.surface(Vector3(r*cos(j*2.4),y,r*sin(j*2.4)))))
				for k in (5 if planet.index == 8 else 3):
					_expect(regions.has(k),key+" biome "+str(k))
				for path in [planet.cave_points,planet.branch_points,planet.arch_points]:
					_expect(Checks._walkable(planet,path),key+" open route")
				var sites = world.sites[planet.index]
				var ruins := 0
				for record in sites.records:
					if record.kind == "ruin": ruins += 1
					_expect(sites.standing(record.id),key+" supported "+record.id)
				_expect(ruins == 6 if planet.index == 8 else (ruins >= 2 and ruins <= 4),key+" ruins")
				_expect(sites.records.size() == ruins+2,key+" outcrops")
				var snapshot := [planet.density.duplicate(),planet.ores.duplicate(),regions,sites.records.duplicate(true)]
				if pass_id == 0:
					first[key] = snapshot
				else:
					_expect(first[key] == snapshot,key+" reproducibility")
			print("Checked all nine worlds for seed ",seed_id," pass ",pass_id+1)
	print("WORLD SEEDS ", "PASS" if failures == 0 else "FAIL", " | ", first.size(), " worlds, generated twice | ", failures, " failures")
	quit(0 if failures == 0 else 1)
