extends SceneTree
## Headless checks for the Living Worlds art collection (solar/living/art).
##   godot --headless --path . -s res://tests/living_art_checks.gd
## Builds every animal at every preset and in every state, every biome's plants,
## every ruin, the distant meshes and the weather, and checks the contract
## Codex builds against: foot origin, no collisions, pooled meshes, pose() states.

const LivingArt := preload("res://solar/living/art/collection.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)

func run() -> void:
	var t0 := Time.get_ticks_msec()
	_api()
	_animals()
	_plants()
	_relics()
	_extras()
	print("\n%d checks, %d failures, %d ms" % [checks, failures, Time.get_ticks_msec() - t0])
	print("PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _api() -> void:
	ok(LivingArt != null, "collection.gd preloads")
	var names := ["specimen", "vegetation", "relic"]
	var listed := []
	for m in (LivingArt as Script).get_script_method_list():
		listed.append(m.name)
	for n in names:
		ok(listed.has(n), "static func %s exists" % n)

func _colliders(n: Node) -> int:
	var count := 1 if n is CollisionObject3D or n is CollisionShape3D else 0
	for c in n.get_children():
		count += _colliders(c)
	return count

func _lowest_foot(rig) -> float:
	var low := INF
	for leg in rig.legs:
		low = minf(low, LivingArt._relative(rig, leg.foot).origin.y)
	return low

func _animals() -> void:
	for w in 9:
		for s in 2:
			var rig = LivingArt.specimen(w, s, "Medium")
			ok(rig != null, "%s species %d builds" % [LivingArt.WORLD_NAMES[w], s])
			if rig == null:
				continue
			var tag := "%s %s" % [LivingArt.WORLD_NAMES[w], rig.display_name]
			ok(rig is Node3D and rig.has_method("pose"), tag + ": root is a Node3D with pose()")
			ok(_colliders(rig) == 0, tag + ": no collision nodes")
			ok(rig.meshes().size() >= 4, tag + ": has visible parts (%d)" % rig.meshes().size())
			if not rig.legs.is_empty():
				rig.instant = true
				rig.pose(0.0, "walk", 0.0)
				# Neutral stance: hip and knee at rest angles.
				for leg in rig.legs:
					leg.hip.rotation = leg.hip0
					leg.knee.rotation = leg.knee0
				rig.body.position = rig._body_rest
				ok(absf(_lowest_foot(rig)) < 0.02, tag + ": feet at the origin (%.3f)" % _lowest_foot(rig))
			var before: Transform3D = rig.body.transform if rig.body else Transform3D()
			var moved := false
			for st in ["walk", "rest", "graze", "fly", "flee", "idle", "run", "unknown"]:
				for f in 4:
					rig.pose(f * 0.13, st, rig.walk_speed)
				if rig.body and not rig.body.transform.is_equal_approx(before):
					moved = true
			ok(moved, tag + ": pose() moves the body")
			var weights: Dictionary = rig.state_weights()
			ok(absf(weights.values().reduce(func(a, b): return a + b, 0.0) - 1.0) < 0.01, tag + ": state weights sum to 1")
			var twin = LivingArt.specimen(w, s, "Medium")
			ok((rig.meshes()[0] as MeshInstance3D).mesh == (twin.meshes()[0] as MeshInstance3D).mesh, tag + ": meshes are pooled")
			var lo = LivingArt.specimen(w, s, "Low")
			var ultra = LivingArt.specimen(w, s, "Ultra")
			var far_lo: float = lo.meshes()[0].visibility_range_end
			var far_hi: float = ultra.meshes()[0].visibility_range_end
			ok(far_hi > far_lo, tag + ": Ultra draws detail further than Low")
			var dm: ArrayMesh = LivingArt.distant_mesh(w, s)
			ok(dm.get_surface_count() == 1 and dm.surface_get_array_len(0) > 30, tag + ": distant mesh (%d verts)" % (dm.surface_get_array_len(0) if dm.get_surface_count() else 0))
			var info: Dictionary = LivingArt.info(w, s)
			ok(info.has("name") and info.has("note"), tag + ": journal info")
			var plate: Texture2D = LivingArt.journal_plate(w, s)
			ok(plate != null and plate.get_width() == 1024, tag + ": journal plate loads")
			LivingArt.degrade(rig, 0.7)
			ok(float(rig.meshes()[0].get_instance_shader_parameter("decay")) > 0.69, tag + ": degrade sets decay")
			for n in [rig, twin, lo, ultra]:
				n.free()

func _plants() -> void:
	for w in 9:
		var biomes: int = LivingArt.biome_count(w)
		ok(biomes == (5 if w == 8 else 3), "%s has %d biomes" % [LivingArt.WORLD_NAMES[w], biomes])
		for b in biomes:
			var kinds: Array = LivingArt.vegetation_kinds(w, b)
			var empty := 0
			for k in kinds:
				for m in k.meshes:
					if m.get_surface_count() == 0 or m.surface_get_array_len(0) < 9:
						empty += 1
			ok(empty == 0, "%s biome %d: %d kinds with meshes" % [LivingArt.WORLD_NAMES[w], b, kinds.size()])
			var seen := {}
			for seed_value in 40:
				var p: Node3D = LivingArt.vegetation(w, b, seed_value)
				seen[p.get_meta("kind")] = true
				if seed_value == 0:
					ok(_colliders(p) == 0 and p.get_child_count() > 0, "%s biome %d: clump has no collisions" % [LivingArt.WORLD_NAMES[w], b])
				p.free()
			ok(seen.size() == kinds.size(), "%s biome %d: seeds reach every kind (%d/%d)" % [LivingArt.WORLD_NAMES[w], b, seen.size(), kinds.size()])
			var a: Node3D = LivingArt.vegetation(w, b, 5)
			var c: Node3D = LivingArt.vegetation(w, b, 5)
			ok((a.get_child(0) as MeshInstance3D).transform.is_equal_approx((c.get_child(0) as MeshInstance3D).transform), "%s biome %d: same seed, same clump" % [LivingArt.WORLD_NAMES[w], b])
			a.free()
			c.free()

func _relics() -> void:
	for w in 9:
		var r: Node3D = LivingArt.relic(w, 4)
		var r2: Node3D = LivingArt.relic(w, 5)
		ok(r.get_child_count() >= 4 and _colliders(r) == 0, "%s ruin %s: %d pieces, no collisions" % [LivingArt.WORLD_NAMES[w], r.name, r.get_child_count()])
		ok(float(r.get_meta("footprint")) > 3.0, "%s ruin footprint %.1f m" % [LivingArt.WORLD_NAMES[w], r.get_meta("footprint")])
		var differs := false
		for i in mini(r.get_child_count(), r2.get_child_count()):
			if not (r.get_child(i) as Node3D).transform.is_equal_approx((r2.get_child(i) as Node3D).transform):
				differs = true
		ok(differs or r.get_child_count() != r2.get_child_count(), "%s ruin varies with seed" % LivingArt.WORLD_NAMES[w])
		r.free()
		r2.free()

func _extras() -> void:
	for w in 9:
		for b in LivingArt.biome_count(w):
			var weather: Node3D = LivingArt.weather(w, b, "Low")
			ok(weather.get_child_count() >= 1 and weather.get_child(0) is GPUParticles3D, "%s biome %d weather" % [LivingArt.WORLD_NAMES[w], b])
			weather.free()
			var m0: Dictionary = LivingArt.mood(w, b, 0.0)
			var m1: Dictionary = LivingArt.mood(w, b, 1.0)
			ok(m1.fog_density > m0.fog_density and m1.sun_energy < m0.sun_energy, "%s biome %d mood darkens with degradation" % [LivingArt.WORLD_NAMES[w], b])
	var count := LivingArt.pooled_mesh_count()
	LivingArt.prewarm(0)
	ok(LivingArt.pooled_mesh_count() == count, "prewarm after use adds no new meshes")
