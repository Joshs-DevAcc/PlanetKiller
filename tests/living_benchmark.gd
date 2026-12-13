extends SceneTree
## godot --windowed --resolution 1920x1080 --path . -s res://tests/living_benchmark.gd -- <absolute-output-directory>
## Real frame intervals, including HUD, pilot physics, wildlife, orbital motion and
## terrain rendering. No screenshot readbacks during the timed camera sweeps.
const SEED := 15731
const FRAMES := 240
const SIZE := Vector2i(1920,1080)
var game
var view := SubViewport.new()
var world
var pilot
var output := ""
var results := {}
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path() or DisplayServer.get_name() == "headless" or "--fixed-fps" in OS.get_cmdline_args():
		printerr("Use a windowed renderer at native speed and an absolute capture path after --")
		quit(1)
		return
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Cannot create ",output)
		quit(1)
		return
	Engine.max_fps = 0
	# Capture a fixed-resolution render target independently of Windows DPI
	# scaling, full-screen overrides, and desktop pixel dimensions.
	view.size = SIZE
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.size_2d_override = Vector2i(1280,720)
	view.size_2d_override_stretch = true
	root.add_child(view)
	var controller = load("res://solar/frontier.gd")
	controller.use_saves = false
	controller.settings_path = "user://qa-living-%s.cfg" % Crypto.new().generate_random_bytes(8).hex_encode()
	game = load("res://solar/frontier.tscn").instantiate()
	view.add_child(game)
	world = game.world
	pilot = game.pilot
	world.regenerate(SEED)
	game._title()
	game._command("play","")
	game._command("deploy","0")
	game.shift.show(false)
	game._update_shift()
	await _hold(30)
	game._command("setting_preview","vsync=false")
	game._command("setting_preview","music=0")
	if pilot.at_station() or world.layout_version < 3 or Vector2i(view.get_texture().get_size()) != SIZE:
		printerr("Expected a live Vesper deployment at 1920x1080, got ",view.get_texture().get_size())
		quit(1)
		return
	results = {"seed":SEED,"layout":world.layout_version,"width":SIZE.x,"height":SIZE.y,
		"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),
		"vsync":DisplayServer.window_get_vsync_mode(),"frames_per_preset":FRAMES}
	var heading: Basis = pilot.global_basis
	for quality in [0,2]:
		game._command("setting_preview","quality=%d" % quality)
		var name: String = game.Settings.QUALITY_NAMES[quality]
		await _sweep(heading,name)
		await _capture("vesper-" + name.to_lower())
	await _living_views()
	world.inherit_landing(8)
	if pilot.land_at(8):
		game._play()
		pilot._pitch = -.16
		await _hold(42)
		await _capture("ilyra-high")
	else:
		failed = true
		printerr("Ilyra landing failed")
	if game.ui.has_method("journal"):
		game._open_chart()
		await _hold(3)
		game._command("journal","")
		await _hold(5)
		if game.ui.screen == "journal":
			await _capture("journal")
		else:
			printerr("Journal command did not open the journal")
			failed = true
	var log_file := FileAccess.open(output.path_join("timings.json"),FileAccess.WRITE)
	if log_file == null:
		printerr("Could not write timing report")
		failed = true
	else:
		log_file.store_string(JSON.stringify(results,"  "))
		log_file.close()
	print("LIVING BENCHMARK ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _hold(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func _sweep(heading: Basis, label: String) -> void:
	pilot.global_basis = heading
	pilot._pitch = -.17
	await _hold(48)
	var intervals := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var previous := start
	for i in FRAMES:
		# Pan out and return to the same heading for both reference images.
		var yaw := sin(TAU*(i+1)/FRAMES)*1.45
		pilot.global_basis = heading.rotated(heading.y.normalized(),yaw)
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		intervals.append((now-previous)/1000.0)
		previous = now
	intervals.sort()
	var fps := 1000000.0 * FRAMES / (previous-start)
	var p95 := intervals[ceili(.95*FRAMES)-1]
	var wildlife = game.get("wildlife")
	var active: int = wildlife.active_count() if wildlife != null else 0
	results[label] = {"mean_fps":fps,"p95_ms":p95,"max_ms":intervals[-1],
		"render_scale":view.scaling_3d_scale,"active_animals":active}
	print("VESPER %s | %d frames | %.1f FPS | p95 %.2f ms | max %.2f ms | %d animals" % [
		label,FRAMES,fps,p95,intervals[-1],active])

func _living_views() -> void:
	var wildlife = game.get("wildlife")
	if wildlife != null:
		# Pick an unobstructed three-quarter portrait from a stable ledge.
		var best := -INF
		var animal := Vector3.ZERO
		var lookout := Vector3.ZERO
		var terrain = world.bodies[0]
		var herd: Array = wildlife.state_snapshot()
		for member in herd:
			if member.species_id != 0 or member.behavior == "flee":
				continue
			var feet: Vector3 = member.local_point
			var radial := feet.normalized()
			var chest := feet + radial*.54
			for angle in [-.85,.85,-1.05,1.05,-1.34,1.34]:
				var offset: Vector3 = member.heading.rotated(radial,angle)
				var normal := (feet+offset*3.75).normalized()
				var frame: Transform3D = terrain.surface_frame(normal,0.0,0.0)
				var eye := frame.origin + normal*1.5
				if frame.basis.y.dot(normal) < .8 or not wildlife._visible_ground(eye,feet+radial*.16):
					continue
				var distance := eye.distance_to(chest)
				if distance < 2.95 or distance > 4.3:
					continue
				var score := offset.dot(world.SUN_DIR) - absf(distance-3.6) - absf((eye-chest).dot(radial)-.65)
				# Keep a respectful distance so the herd stays grazing and doesn't
				# flee through the shot. Reject foreground bodies in the sightline.
				for other in herd:
					var point: Vector3 = other.local_point
					if (frame.origin+normal*.87).distance_to(point) < 3.2:
						score -= 4.0
					if point != feet and (point+point.normalized()*.55).distance_to(Geometry3D.get_closest_point_to_segment(point+point.normalized()*.55,eye,chest)) < .83:
						score -= 2.0
				if member.group == 0:
					score += 1.0
				if score > best:
					best = score
					animal = chest
					lookout = frame.origin + normal*1.04
		if is_finite(best):
			pilot.global_position = world.center_of(0) + lookout
			pilot.velocity = Vector3.ZERO
			await _hold(12)
			_look_at(world.center_of(0) + animal)
			await _hold(5)
			await _capture("wildlife-high")
		else:
			failed = true
			printerr("No clear viewpoint for a grazer portrait")
	var sites = world.get("sites")
	if sites == null or sites.is_empty() or sites[0] == null or sites[0].records.is_empty():
		return
	var target: Vector3 = sites[0].records[0].point
	var up := target.normalized()
	var side: Vector3 = pilot._heading(up,world.SUN_DIR).z
	var stand: Vector3 = world.bodies[0].surface((target - side*6.5).normalized())
	pilot.global_position = world.center_of(0) + stand + stand.normalized() * 1.15
	pilot.velocity = Vector3.ZERO
	await _hold(16)
	_look_at(world.center_of(0) + target + up * 1.2)
	await _hold(12)
	await _capture("ruins-high")

func _look_at(target: Vector3) -> void:
	var up: Vector3 = (pilot.global_position-world.center_of(0)).normalized()
	var direction: Vector3 = (target-pilot.camera.global_position).normalized()
	pilot.global_basis = pilot._heading(up,direction)
	pilot._pitch = asin(clampf(up.dot(direction),-1.0,1.0))
	pilot._reset_camera()

func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var status := image.save_png(output.path_join(label+".png"))
	if status != OK or image.get_size() != SIZE:
		failed = true
		printerr("Capture failed ",label," ",image.get_size()," ",error_string(status))
	else:
		print("Captured ",label," ",image.get_size())
