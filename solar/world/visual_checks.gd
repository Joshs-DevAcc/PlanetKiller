extends RefCounted
## Visual overhaul checks: graphics presets, excavation break profiles,
## machinery status beacons and the anchored surface dressing.
const Settings = preload("res://solar/ui/settings.gd")
const Fx = preload("res://solar/pilot/fieldworks/impact_fx.gd")
const Beacon = preload("res://solar/industry/status_beacon.gd")
const Body = preload("res://solar/world/body.gd")
const Dressing = preload("res://solar/world/surface_dressing.gd")

static func run(tree: SceneTree, check: Callable) -> bool:
	var ok := true
	ok = _presets(check) and ok
	ok = _profiles(check) and ok
	ok = _beacons(check) and ok
	ok = await _dressing(tree,check) and ok
	return ok


static func _presets(check: Callable) -> bool:
	var low := Settings.sanitize({"quality": 0})
	var ultra := Settings.sanitize({"quality": 3})
	var a: bool = int(low.shadows) == 0 and not low.ambient_occlusion and is_equal_approx(float(low.render_scale),.75) and not low.cave_fog
	var b: bool = ultra.cave_fog and int(ultra.antialiasing) == 2 and ultra.bounce_light and int(ultra.shadows) == 2
	check.call(a and b,"Low and Ultra presets set shadows, occlusion, render scale, haze and anti-aliasing together")
	var high := Settings.sanitize({})
	var tweaked := Settings.change(high,{"glow": false})
	var custom_kept: bool = int(tweaked.quality) == Settings.CUSTOM and not tweaked.glow
	var same := Settings.change(high,{"shadows": 2})
	check.call(custom_kept and int(same.quality) == 2,"changing one video setting switches to Custom; restating a preset value does not")
	var back := Settings.change(tweaked,{"quality": 1})
	check.call(int(back.quality) == 1 and int(back.shadows) == 1 and back.glow and not back.bounce_light,"choosing a preset again overrides the custom choices")
	var path := "user://visual-checks.cfg"
	var legacy := ConfigFile.new()
	legacy.set_value("settings","shadows",0)
	legacy.set_value("settings","glow",false)
	legacy.save(path)
	var read := Settings.read(path)
	DirAccess.remove_absolute(path)
	var kept: bool = int(read.quality) == Settings.CUSTOM and int(read.shadows) == 0 and not read.glow
	check.call(kept,"a settings file from before presets keeps the player's own video choices")
	return a and b and custom_kept and kept


static func _profiles(check: Callable) -> bool:
	var vesper := Fx.profile(0,{"stone": 20})
	var rime := Fx.profile(1,{"stone": 20})
	var obsidia := Fx.profile(7,{"stone": 20})
	var ferrum := Fx.profile(5,{"stone": 20})
	var quartz := Fx.profile(0,{"stone": 6,"quartz": 6})
	var copper := Fx.profile(0,{"stone": 4,"copper": 8})
	var ok: bool = vesper.host == "sediment" and not vesper.sparks and rime.host == "ice" and float(rime.size) < 1.0 \
		and float(obsidia.slender) > 2.0 and ferrum.sparks and quartz.host == "crystal" and copper.sparks
	check.call(ok,"ice, glass, metal, crystal and sediment cuts each break with their own profile")
	return ok


static func _beacons(check: Callable) -> bool:
	var machine := Node3D.new()
	var belt := Node3D.new()
	Beacon.attach(machine,Vector3.ZERO)
	Beacon.attach(belt,Vector3.ZERO,false)
	var beacon: MeshInstance3D = machine.get_meta(&"status_beacon")
	var belt_beacon: MeshInstance3D = belt.get_meta(&"status_beacon")
	var idle_machine: bool = beacon.visible
	var quiet_belt: bool = not belt_beacon.visible
	Beacon.show_state(belt,Beacon.DISCONNECTED)
	Beacon.show_state(machine,Beacon.FULL)
	var ok: bool = idle_machine and quiet_belt and belt_beacon.visible and Beacon.state_of(machine) == Beacon.FULL
	# Every state needs a distinct symbol, not just a colour.
	var shapes := {}
	for state in 6:
		var mask := ""
		for y in range(-6,7,2):
			for x in range(-6,7,2):
				mask += "1" if Beacon._glyph(state,Vector2(x,y)/8.0) > 0.0 else "0"
		shapes[mask] = true
	ok = ok and shapes.size() == 6
	check.call(ok,"machine beacons show six states by symbol; healthy belts stay unmarked")
	machine.free()
	belt.free()
	return ok


static func _dressing(tree: SceneTree, check: Callable) -> bool:
	var terrain := Body.new()
	tree.root.add_child(terrain)
	terrain.build(0,22.0,15731,2)
	var dressing: Node3D = Dressing.populate(terrain,0,15731+3301)
	var start: Dictionary = dressing.standing()
	var placed: bool = int(start.rubble) > 600 and int(start.arches) == 3
	check.call(placed,"Vesper gets anchored rubble and three sandstone arches (%d stones, %d arches)" % [start.rubble,start.arches])
	var saved := terrain.serialize()
	var arch: Node3D = dressing.arches[0]
	var foot: Vector3 = arch.get_meta("roots")[0]
	terrain.mine(foot,1.6)
	var stone: Vector3 = dressing.rubble_roots[5]
	terrain.mine(stone,1.0)
	await tree.process_frame
	var after: Dictionary = dressing.standing()
	var fell: bool = not arch.visible and (arch as StaticBody3D).collision_layer == 0 and int(after.rubble) < int(start.rubble)
	check.call(fell,"cutting away an arch foot brings the arch down and loose stones go with their rock")
	if saved.is_empty():
		terrain.reset_volume()
	else:
		terrain.restore(saved)
	dressing.refresh()
	var restored: Dictionary = dressing.standing()
	var back: bool = int(restored.arches) == 3 and int(restored.rubble) == int(start.rubble)
	dressing.set_active(false)
	var silent := true
	for a: StaticBody3D in dressing.arches: silent = silent and a.collision_layer == 0
	dressing.set_active(true)
	dressing.refresh()
	for a: StaticBody3D in dressing.arches: silent = silent and a.collision_layer == 1
	check.call(silent,"arches stop colliding while their world is a debris field and collide again when it is restored")
	back = back and silent
	check.call(back,"reloading the untouched terrain stands the arch and rubble back up (%d/%d stones, %d arches)" % [restored.rubble,start.rubble,restored.arches])
	terrain.queue_free()
	return placed and fell and back
