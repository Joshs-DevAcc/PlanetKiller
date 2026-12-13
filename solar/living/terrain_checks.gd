extends RefCounted
## Regression checks use a private deterministic system and restore the caller.
const Body := preload("res://solar/world/body.gd")
const Habitat := preload("res://solar/living/habitat.gd")
const Section := preload("res://solar/ui/geological_section.gd")


static func run(world, check: Callable) -> void:
	var original: Dictionary = world.serialize()
	world.restore({"layout":3,"seed":15731})
	var clear := true
	var diverse := true
	for planet: Body in world.bodies:
		var zones := {}
		for j in 180:
			var y := 1.0-2.0*(j+.5)/180.0
			var r := sqrt(1.0-y*y)
			var p := planet.surface(Vector3(r*cos(j*2.4),y,r*sin(j*2.4)))
			zones[planet.biome_at(p)] = true
		diverse = diverse and zones.size() == (5 if planet.index == 8 else 3)
		clear = clear and planet.spacing == .75 and _walkable(planet,planet.cave_points)
		clear = clear and _walkable(planet,planet.branch_points) and _walkable(planet,planet.arch_points)
		clear = clear and planet.solid_at(planet.arch_points[1]+planet.arch_axis*2.77)
	check.call(clear,"all nine fine worlds have open cave routes and destructible stone bridges")
	check.call(diverse,"surface samples cover three biomes per moon and five on Ilyra")
	_atlas(world.bodies[8],check)
	var body: Body = world.bodies[0]
	_habitat(body,check)
	_conservation(world,body,check)
	world.restore(original)
	check.call(world.serialize() == original,"terrain checks leave the pilot's original system intact")


static func _walkable(body: Body, path: PackedVector3Array) -> bool:
	if path.size() < 3: return false
	for j in range(1,path.size()):
		for tick in 10:
			var p := path[j-1].lerp(path[j],tick/9.0)
			if body.solid_at(p) or body.solid_at(p+p.normalized()*.70):
				return false
	return true


static func _atlas(body: Body,check: Callable) -> void:
	var side := body.size
	var atlas := Section._atlas(side,body.density)
	var cols := ceili(sqrt(float(side)))
	var matches := atlas.get_width() == side*cols and atlas.get_height() == side*cols
	for z in side:
		for k in 3:
			var x := (z*7+k*41)%side
			var y := (z*3+k*23)%side
			var pixel := atlas.get_pixel((z%cols)*side+x,floori(float(z)/cols)*side+y)
			matches = matches and roundi(pixel.r*255) == body.density[x+side*(y+side*z)]
	check.call(matches,"the tiled Ilyra cross-section retains density bytes across slice boundaries")


static func _habitat(body: Body,check: Callable) -> void:
	var habitat := Habitat.new()
	body.add_child(habitat)
	habitat.setup(body,15731)
	habitat.set_quality(0)
	var low := habitat.visible_count
	habitat.set_quality(3)
	var total := habitat.visible_count
	var previous := total+1
	var falls := true
	for stage in 5:
		body.remaining = body.initial_solid-ceili(body.initial_solid*stage/5.0)
		habitat.refresh()
		falls = falls and habitat.stage == stage and habitat.visible_count < previous
		previous = habitat.visible_count
	body.remaining = body.initial_solid
	habitat.refresh()
	check.call(falls and low < total and low > 0 and habitat.visible_count == total,
		"ground cover thins over five extraction stages and scales independently with quality")
	if total > 0:
		var plant := habitat.plants[0]
		body.mine(plant.root,1.6)
		check.call(not plant.standing and habitat.visible_count < total,"losing support removes the actual plant cluster")
		body.reset_volume()
		habitat.refresh()
		check.call(plant.standing and habitat.visible_count == total,"fresh terrain restores anchored cover")
	habitat.free()


static func _conservation(world,body: Body,check: Callable) -> void:
	var before := body.density.duplicate()
	var report := {"max_units":1}
	var center := Vector3.UP*body.radius
	var points := PackedVector3Array([center,center+Vector3.RIGHT])
	var one := body.mine_stroke(points,2.6,report)
	var saved: Dictionary = world.serialize()
	var carry := body.carry.duplicate()
	var rest := body.mine_stroke(points,2.6,{})
	var final := body.density.duplicate()
	world.restore(saved)
	check.call(report.blocked and report.removed_samples > 0 and one.values().reduce(func(x,y):return x+y,0) == 1 and
			not carry.is_empty() and body.carry == carry,"a capped hopper leaves excess rock and preserves each mineral's fractional volume on reload")
	var replay := body.mine_stroke(points,2.6,{})
	check.call(replay == rest and body.density == final and body.mine_stroke(points,2.6,{}).is_empty(),
			"finishing a partial stroke after reload produces the same ore and no duplicates")
	var removed := {}
	for i in before.size():
		if before[i] >= Body.ISO and body.density[i] < Body.ISO:
			var ore: String = Body.MATERIALS[body.ores[i]]
			removed[ore] = int(removed.get(ore,0))+1
	var exact := removed.size() > 1
	for ore in Body.MATERIALS:
		var units := int(one.get(ore,0))+int(replay.get(ore,0))
		exact = exact and units*64+int(body.carry.get(ore,0)) == int(removed.get(ore,0))*27
	check.call(exact,"each material conserves exact cubic volume through overlapping cuts and a restart")
