extends Node3D
const System = preload("res://solar/world/system.gd")
const Pilot = preload("res://solar/pilot/pilot.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Outposts = preload("res://solar/outposts.gd")
const Extractor = preload("res://solar/economy/extractor.gd")
const Console = preload("res://solar/console.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const SAVE := "user://solar-frontier-v1.save"
const SLOTS := ["tool", "dynamite", "floor", "wall", "door", "window", "extractor"]
static var use_saves := true
var save_path := SAVE

var world
var pilot
var economy
var outposts
var extractors
var ui
var orbit: Camera3D
var selected := 0
var slot := 0
var turns := 0
var survey_on := true
var started := false
var has_save := false
var recovered_backup := false
var chart_from_title := false
var overview := false
var core_seen := [false, false, false]
var confirm_core := false
var restart_confirmation := false
var yaw := 0.24
var pitch := 0.29
var zoom := 3.35
var dragging := false
var refresh_left := 0.0
var autosave_left := 12.0
var strike_left := 0.0
var latched := false

func _ready() -> void:
	economy = Progression.new()
	world = System.new()
	add_child(world)
	outposts = Outposts.new()
	add_child(outposts)
	outposts.world = world
	extractors = Extractor.new()
	add_child(extractors)
	extractors.setup(world,economy)
	pilot = Pilot.new()
	add_child(pilot)
	pilot.configure(world)
	pilot.set_stats(economy)
	pilot.primary_pressed.connect(_primary)
	pilot.secondary_pressed.connect(_interact)
	pilot.notice.connect(_notice)
	pilot.mode_changed.connect(_mode_changed)
	orbit = Camera3D.new()
	orbit.fov = 46.0
	orbit.near = 0.08
	orbit.far = 1800.0
	add_child(orbit)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Console.new()
	layer.add_child(ui)
	ui.configure(economy, world)
	ui.command.connect(_command)
	if use_saves:
		var save := _read_save()
		if not save.is_empty():
			_load_state(save)
			has_save = true
	_title()

func _title() -> void:
	if started:
		_save()
	extractors.set_active(false)
	chart_from_title = true
	pilot.set_active(false)
	selected = 0
	yaw = 0.15
	pitch = 0.39
	zoom = 2.65
	orbit.fov = 62
	orbit.make_current()
	restart_confirmation = false
	ui.title(has_save, _fractured_count() == 3)
	_update_orbit()

func _play() -> void:
	chart_from_title = false
	started = true
	extractors.set_active(true)
	ui.play()
	pilot.camera.make_current()
	pilot.set_active(true)
	if pilot.mode != "shuttle" and not world.is_fractured(pilot.body_id):
		economy.visit(pilot.body_id)
	refresh_left = 0.0
	_update_instruments()

func _open_chart() -> void:
	chart_from_title = ui.screen == "title"
	overview = chart_from_title
	pilot.set_active(false)
	selected = 0 if chart_from_title else int(pilot.body_id)
	yaw = 0.24
	pitch = 0.34
	zoom = 3.35
	orbit.fov = 46
	confirm_core = false
	orbit.make_current()
	_draw_chart()

func _draw_chart() -> void:
	var status := ""
	var cleared := _fractured_count()
	var possible: bool = not chart_from_title and pilot.mode == "shuttle" and economy.atlas_complete() and core_seen[selected] and not world.is_fractured(selected)
	if cleared == 3:
		status = "Expedition complete  ·  All three worlds fractured."
	elif world.is_fractured(selected):
		status = "Debris field  ·  Core fractured"
	elif not chart_from_title:
		if not economy.atlas_complete():
			status = "Complete the system atlas to authorize core breakup."
		elif not core_seen[selected]:
			status = "Bore to within 4 m of this world's center to expose its core."
		elif pilot.mode != "shuttle":
			status = "Core exposed. Board the shuttle for breakup."
		else:
			status = "Breakup permanently consumes the remaining ore and outposts on this world."
	ui.chart(selected, pilot.mode == "shuttle", chart_from_title, "" if overview else status, possible and not overview, confirm_core, overview)
	_update_orbit()

func _update_orbit() -> void:
	if ui.screen == "chart" and overview:
		var middle: Vector3 = (world.center_of(0) + world.center_of(1) + world.center_of(2)) / 3.0
		var aspect: float = get_viewport().get_visible_rect().size.aspect()
		var span := maxf(175.0, 313.0 / aspect)
		orbit.global_position = middle + Vector3(0,0.62,0.78).normalized() * span / tan(deg_to_rad(orbit.fov * 0.5))
		orbit.look_at(middle - Vector3.RIGHT * span * aspect * 0.32, Vector3.UP)
		ui.plot_labels(orbit)
		return
	var focus: Vector3 = world.center_of(selected)
	var rad: float = world.radius_of(selected)
	var eye := Vector3(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))
	orbit.global_position = focus + eye * rad * zoom
	orbit.look_at(focus, Vector3.UP)
	var width: float = get_viewport().get_visible_rect().size.aspect()
	var offset := rad * zoom * tan(deg_to_rad(orbit.fov * 0.5)) * width * 0.32
	orbit.look_at(focus - orbit.global_basis.x * offset, Vector3.UP)

func _desk(topic: String) -> void:
	pilot.set_active(false)
	ui.desk(topic)

func _command(action: String, argument: String) -> void:
	match action:
		"play": _play()
		"restart":
			if _fractured_count() != 3:
				return
			if not restart_confirmation:
				restart_confirmation = true
				ui.title(has_save, true, true)
				return
			if use_saves:
				var archive := FileAccess.open("user://solar-voyage-%d-%d.save" % [int(Time.get_unix_time_from_system()),Time.get_ticks_msec()], FileAccess.WRITE)
				if not archive:
					return
				archive.store_var(snapshot())
				archive.flush()
				if archive.get_error() != OK:
					return
				archive.close()
			var next_seed := randi_range(1, 999999)
			world.regenerate(next_seed if next_seed != world.expedition_seed else next_seed + 1)
			outposts.restore([])
			economy = Progression.new()
			extractors.restore([])
			extractors.setup(world,economy)
			ui.eco = economy
			pilot.set_stats(economy)
			pilot.configure(world)
			core_seen = [false,false,false]
			slot = 0
			restart_confirmation = false
			_play()
			_save()
		"legacy":
			if started:
				_save()
			get_tree().change_scene_to_file("res://scenes/main.tscn")
		"chart": _open_chart()
		"overview":
			overview = true
			confirm_core = false
			_draw_chart()
		"select":
			overview = false
			selected = clampi(argument.to_int(), 0, 2)
			confirm_core = false
			_draw_chart()
		"close":
			if chart_from_title:
				_title()
			else:
				_play()
		"transfer":
			if pilot.mode == "shuttle" and pilot.dispatch_to(selected):
				_play()
			else:
				_notice("Board the shuttle with F to start a transfer.")
		"fracture":
			if not confirm_core:
				confirm_core = true
				_draw_chart()
			elif pilot.mode == "shuttle" and economy.atlas_complete() and core_seen[selected] and world.fracture(selected):
				outposts.retire_body(selected)
				extractors.retire_body(selected)
				confirm_core = false
				_draw_chart()
				_sound("split")
				_notice("Expedition complete. Three worlds reclaimed." if _fractured_count() == 3 else "%s fractured. Debris field recorded." % world.body_name(selected))
				_save()
		"tab": ui.desk(argument)
		"perform":
			var result: String = economy.perform(ui.tab, argument)
			pilot.set_stats(economy)
			ui.desk(ui.tab, true)
			_notice(result)
			_sound("craft" if ui.tab == "craft" else "buy")
			_save()

func _input(event: InputEvent) -> void:
	if ui == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		latched = false
	if ui.screen == "chart":
		if event is InputEventMouseButton:
			var right_of_menu: bool = event.position.x > 410
			if event.button_index == MOUSE_BUTTON_LEFT:
				dragging = event.pressed and right_of_menu
			if event.pressed and right_of_menu:
				if event.button_index == MOUSE_BUTTON_WHEEL_UP:
					zoom = maxf(1.85, zoom * 0.89)
				elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
					zoom = minf(10.0, zoom * 1.12)
				_update_orbit()
		if dragging and event is InputEventMouseMotion:
			yaw -= event.relative.x * 0.009
			pitch = clampf(pitch + event.relative.y * 0.008, -1.48, 1.48)
			_update_orbit()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode
	if key == 0:
		key = event.keycode
	if ui.screen == "title" and key == KEY_ENTER:
		_play()
	elif ui.screen == "play":
		match key:
			KEY_ESCAPE: _title()
			KEY_M: _open_chart()
			KEY_TAB: _desk("craft")
			KEY_N: survey_on = not survey_on
			KEY_R: turns = (turns + 1) % 4
			KEY_E: _reclaim()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
				if pilot.mode != "foot":
					return
				slot = key - KEY_1
				turns = 0
			_: return
	elif ui.screen in ["chart", "desk"] and key in [KEY_ESCAPE, KEY_TAB, KEY_M]:
		_command("close", "")
	else:
		return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if ui == null:
		return
	strike_left = maxf(0, strike_left - delta)
	if ui.screen == "title":
		yaw += delta * 0.026
		_update_orbit()
	elif ui.screen == "chart" and overview:
		_update_orbit()
	if started and ui.screen != "title":
		autosave_left -= delta
		if autosave_left <= 0:
			autosave_left = 12.0
			_save()
	refresh_left -= delta
	if refresh_left <= 0:
		refresh_left = 0.10
		if ui.screen == "play":
			_update_instruments()
		else:
			outposts.show_preview({})

func _target() -> Dictionary:
	var reach: float = economy.stat("reach")
	if pilot.mode == "rover":
		reach += 3.0
	return pilot.target_hit(reach)

func _plan(hit: Dictionary) -> Dictionary:
	if slot < 2 or slot == 6 or pilot.mode != "foot":
		return {}
	var plan: Dictionary = outposts.layout(SLOTS[slot], hit, world.center_of(pilot.body_id), -pilot.camera.global_basis.z, turns)
	if not plan.is_empty():
		var local_player: Vector3 = plan.pose.affine_inverse() * pilot.global_position
		var depth := 1.65 if slot == 2 else 0.46
		if absf(local_player.x) < 1.65 and absf(local_player.z) < depth and local_player.y < (0.65 if slot == 2 else 2.8) and local_player.y > -0.7:
			return {}
	return plan

func _primary() -> void:
	if ui.screen != "play" or pilot.mode == "shuttle" or strike_left > 0 or (slot > 0 and latched):
		return
	var hit := _target()
	if hit.is_empty():
		_notice("Aim at nearby ground." if slot < 2 else "Aim at the ground or an existing panel.")
		return
	if slot == 6:
		if pilot.mode != "foot" or not hit.collider.has_meta("solar_body") or not extractors.deploy(hit.position, world.nearest_body(hit.position)):
			_notice("Choose clear rock at least 5 m from another bore, with a bore kit in stock.")
			return
		_notice("Automated bore deployed. Right-click its hopper to collect ore.")
		_sound("place")
	elif slot >= 2:
		var plan := _plan(hit)
		if not plan.is_empty() and economy.consume(SLOTS[slot]):
			outposts.place(plan)
			_sound("place")
			strike_left = 0.25
		else:
			_notice("Find a clear footing or fabricate another kit at the desk.")
	elif not hit.collider.has_meta("solar_body"):
		_notice("Aim at rock to excavate.")
		return
	else:
		if not economy.can_mine():
			_notice("Cargo full. Open the exchange with Tab to sell ore.")
			return
		var blast := slot == 1
		if blast and int(economy.items.get("dynamite",0)) <= 0:
			_notice("Fabricate flux dynamite at the expedition desk.")
			return
		pilot.play_strike()
		var cut: float = economy.stat("blast_radius" if blast else "radius")
		if pilot.mode == "rover" and not blast:
			cut *= 1.35
		var point: Vector3 = hit.position - hit.normal * 0.30
		var id: int = world.nearest_body(point)
		var removed: Dictionary = world.mine(id, point, cut)
		if removed.is_empty():
			return
		if blast:
			economy.consume("dynamite")
		var previous_level: int = economy.level
		var first_jobs: Array = economy.rows("contracts")
		var first_offer_before: bool = first_jobs[0].enabled
		var accepted: Dictionary = economy.collect(removed, id)
		economy.record_excavation(id, world.progress(id))
		strike_left = economy.stat("cooldown")
		_sound("split" if blast else ("drill" if pilot.mode == "rover" or "drill" in economy.tool_id() else "dig"))
		_impact(hit.position, hit.normal, blast)
		var pickup := PackedStringArray()
		for ore in accepted:
			pickup.append("+%d %s" % [accepted[ore], Catalog.ORES[ore].name])
		var message := "   ".join(pickup)
		if not first_offer_before and economy.rows("contracts")[0].enabled:
			message += "   ·   First sample ready! Tab → Contracts to claim 35 cr."
		if previous_level != economy.level:
			message += "   ·   Reached level %d" % economy.level
		if not core_seen[id] and point.distance_to(world.center_of(id)) <= cut + 4.0:
			core_seen[id] = true
			message = "%s core exposed. Breakup recorded in the orbital survey." % world.body_name(id)
		_notice(message)
	if slot > 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		latched = true
	_update_instruments()

func _reclaim() -> void:
	if pilot.mode != "foot":
		return
	var hit := _target()
	if hit.is_empty():
		return
	var kind: String = outposts.reclaim(hit.collider)
	if not kind.is_empty():
		economy.items[kind] = int(economy.items.get(kind,0)) + 1
		_sound("remove")
		_notice("Reclaimed one %s kit." % kind)

func _interact() -> void:
	if ui.screen != "play" or pilot.mode == "shuttle":
		return
	var hit: Dictionary = pilot.target_hit(economy.stat("reach") + 9.0)
	if hit.is_empty():
		_notice("Point the scanner at a nearby rock face.")
	elif outposts.operate(hit.collider):
		_sound("door")
	elif not hit.collider.has_meta("solar_body"):
		var receipt: String = extractors.interact(hit.collider)
		if not receipt.is_empty():
			_notice(receipt)
	else:
		var sample: String = world.scan(hit.position - hit.normal * 0.65)
		if Catalog.ORES.has(sample):
			var ore: Dictionary = Catalog.ORES[sample]
			_notice("%s   ·   Exchange value %d cr per unit" % [ore.name, ore.price])
			_sound("ping")

func _update_instruments() -> void:
	var id: int = pilot.body_id
	var loc: String = "%s   /   %s" % [world.body_name(id).to_upper(), str(pilot.mode).to_upper()]
	var place := "%+.0f m   ·   %.2f%% excavated" % [pilot.altitude(), world.progress(id)*100.0] if survey_on else ""
	var active_tool: String = economy.tool_name() if slot == 0 else "%s ×%d" % [SLOTS[slot].capitalize(), economy.items.get(SLOTS[slot],0)]
	if pilot.mode == "shuttle":
		active_tool = "Flight speed  %.1f m/s" % pilot.velocity.length()
	elif pilot.mode == "rover":
		active_tool = "Crawler cutter   ·   %.1f m/s" % pilot.velocity.length()
	var stock := "Lv %d   ·   %d/%d XP   ·   %d cr\nCargo  %d / %d      Jet  %d%%" % [economy.level,economy.xp,economy.xp_next(),economy.credits,economy.cargo_used(),int(economy.stat("cargo_capacity")),roundi(pilot.fuel)]
	var bindings := "1 tools   ·   2 flux dynamite   ·   3–6 construction   ·   7 automated bore\nLMB use   ·   RMB scan / interact   ·   Space jetpack   ·   F shuttle   ·   V rover"
	if slot >= 2:
		bindings = "LMB place   ·   R rotate   ·   E reclaim   ·   Aim at a deck edge to snap\n[1] Tool   [2] Dynamite   [3] Floor   [4] Wall   [5] Door   [6] Window"
	if slot == 6:
		bindings = "LMB deploy on rock   ·   RMB collect ore from the hopper\nCarry a bore kit from the Fabricate tab, then choose a mining site."
	if pilot.mode == "shuttle":
		bindings = "WASD thrust   ·   Space / Ctrl rise & descend   ·   Shift boost   ·   X brake\nM select destination and plot approach   ·   F land on nearby world"
	elif pilot.mode == "rover":
		bindings = "WASD drive   ·   LMB excavate   ·   V dismount   ·   F shuttle"
	var tip := "Tab expedition desk   ·   M orbital survey   ·   N survey readout   ·   Esc title / save"
	if pilot.mode == "foot" and economy.level == 1 and economy.cargo_used() == 0 and world.progress(id) == 0:
		tip = "Collect 8 ore for your first commission. Claim it in Tab → Contracts."
	ui.metrics(loc, place + ("\n" if not place.is_empty() else "") + active_tool, stock, bindings + "\n" + tip)
	outposts.show_preview(_plan(_target()) if slot >= 2 else {})

func _impact(point: Vector3, normal: Vector3, blast: bool) -> void:
	var particles := CPUParticles3D.new()
	particles.one_shot = true
	particles.amount = 44 if blast else 14
	particles.lifetime = 0.68
	particles.explosiveness = 0.98
	particles.direction = normal
	particles.spread = 61.0
	particles.gravity = -normal * 9.0
	particles.initial_velocity_min = 1.5
	particles.initial_velocity_max = 9.0 if blast else 4.0
	particles.scale_amount_min = 0.32
	particles.scale_amount_max = 1.0
	var chip := PrismMesh.new()
	chip.size = Vector3(0.13,0.12,0.10)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#ffc172") if blast else Color("#aeac99")
	chip.material = mat
	particles.mesh = chip
	add_child(particles)
	particles.global_position = point
	particles.emitting = true
	particles.finished.connect(particles.queue_free)

func _mode_changed(value: String) -> void:
	if value == "rover":
		slot = 0
		latched = false
	if started and value != "shuttle" and not world.is_fractured(pilot.body_id):
		economy.visit(pilot.body_id)
	refresh_left = 0

func _notice(line: String) -> void:
	if is_instance_valid(ui):
		ui.message(line)

func _sound(id: String) -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio:
		audio.play(id, -6.0)

func _fractured_count() -> int:
	var count := 0
	for id in 3:
		if world.is_fractured(id):
			count += 1
	return count

func snapshot() -> Dictionary:
	return {"version":1, "world":world.serialize(), "economy":economy.serialize(), "pilot":pilot.serialize(), "structures":outposts.serialize(), "extractors":extractors.serialize(), "cores":core_seen.duplicate(), "survey":survey_on, "slot":slot}

func _load_state(data: Dictionary) -> void:
	world.restore(data.world)
	outposts.restore(data.get("structures", []))
	economy.restore(data.economy)
	extractors.restore(data.get("extractors",[]))
	pilot.set_stats(economy)
	pilot.restore(data.pilot)
	var cores: Array = data.get("cores", [])
	for i in mini(3,cores.size()):
		core_seen[i] = bool(cores[i])
	survey_on = bool(data.get("survey",true))
	slot = clampi(int(data.get("slot",0)),0,SLOTS.size()-1)

func _read_save() -> Dictionary:
	for path in [save_path, save_path + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var data = file.get_var(false)
			if data is Dictionary and data.get("version") == 1 and data.get("world") is Dictionary and data.get("economy") is Dictionary and data.get("pilot") is Dictionary and data.get("structures",[]) is Array and data.get("cores",[]) is Array and data.get("extractors",[]) is Array:
				recovered_backup = path != save_path
				return data
	return {}

func _save() -> void:
	if not use_saves or not started:
		return
	var temp := save_path + ".new"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		_notice("Save unavailable. Check free disk space.")
		return
	file.store_var(snapshot())
	file.flush()
	var err := file.get_error()
	file.close()
	if err != OK:
		_notice("Save write failed.")
		return
	# Keep the previous completed expedition save if this write is interrupted.
	if FileAccess.file_exists(save_path) and not recovered_backup:
		err = DirAccess.rename_absolute(save_path, save_path + ".bak")
	if err == OK:
		err = DirAccess.rename_absolute(temp, save_path)
	if err == OK:
		has_save = true
		recovered_backup = false
	else:
		_notice("Could not replace the expedition save.")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and started:
		_save()

