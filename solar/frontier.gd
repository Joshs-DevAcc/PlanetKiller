extends Node3D
const System = preload("res://solar/world/system.gd")
const Station = preload("res://solar/station/station.gd")
const Pilot = preload("res://solar/pilot/pilot.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Outposts = preload("res://solar/outposts.gd")
const Extractor = preload("res://solar/economy/extractor.gd")
const Console = preload("res://solar/console.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Body = preload("res://solar/world/body.gd")
const FirstShift = preload("res://solar/guide/first_shift.gd")
const SAVE := "user://solar-frontier-v1.save"
const SLOTS := ["tool", "dynamite", "floor", "wall", "door", "window", "extractor"]
static var use_saves := true
var save_path := SAVE

var world
var station
var pilot
var economy
var shift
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
var station_introduction := false
var chart_from_title := false
var overview := false
var menu_origin := "play"
var help_origin := "play"
var core_seen: Array[bool] = []
var known_routes: Array[bool] = []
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
var fader: ColorRect

func _ready() -> void:
	var saved := _read_save() if use_saves else {}
	economy = Progression.new()
	shift = FirstShift.new()
	world = System.new()
	world.expedition_seed = int(saved.world.get("seed",0)) if not saved.is_empty() else randi_range(1, 2000000000)
	world.layout_version = int(saved.world.get("layout",0)) if not saved.is_empty() else 1
	add_child(world)
	economy.set_world_count(world.body_count())
	core_seen.resize(world.body_count())
	core_seen.fill(false)
	station = Station.new()
	add_child(station)
	outposts = Outposts.new()
	add_child(outposts)
	outposts.world = world
	extractors = Extractor.new()
	add_child(extractors)
	extractors.setup(world,economy)
	pilot = Pilot.new()
	add_child(pilot)
	pilot.configure(world)
	pilot.set_station(station)
	pilot.dock_station()
	pilot.set_stats(economy)
	pilot.primary_pressed.connect(_primary)
	pilot.secondary_pressed.connect(_interact)
	pilot.notice.connect(_notice)
	pilot.mode_changed.connect(_mode_changed)
	orbit = Camera3D.new()
	orbit.fov = 46.0
	orbit.near = 0.08
	orbit.far = 9000.0
	add_child(orbit)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Console.new()
	layer.add_child(ui)
	ui.configure(economy, world)
	ui.command.connect(_command)
	# A black veil above every menu covers the cut between station, orbit and surface.
	var veil := CanvasLayer.new()
	veil.layer = 20
	add_child(veil)
	fader = ColorRect.new()
	fader.color = Color("#05090d")
	fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fader.modulate.a = 0.0
	veil.add_child(fader)
	pilot.mode_changed.connect(_veil_on_mode)
	if not saved.is_empty():
		station_introduction = int(saved.get("version",1)) == 1
		_load_state(saved)
		if not saved.has("shift"):
			shift.adopt_existing_save()
		has_save = true
	_remember_routes()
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
	ui.title(has_save, _fractured_count() == world.body_count())
	_update_orbit()

func _resume() -> void:
	if pilot.at_station():
		_home()
	else:
		_play()
		if station_introduction:
			_notice("Your station is in orbit. Board the shuttle with F, then choose Fly home in the star chart.")
	station_introduction = false
	_save()

func _home() -> void:
	started = true
	chart_from_title = false
	menu_origin = "station"
	extractors.set_active(true)
	pilot.set_active(false)
	pilot.camera.make_current()
	ui.station_home()

func _play() -> void:
	chart_from_title = false
	menu_origin = "play"
	started = true
	extractors.set_active(true)
	ui.play()
	pilot.camera.make_current()
	pilot.set_active(true)
	if not pilot.at_station() and pilot.mode != "shuttle" and not world.is_fractured(pilot.body_id):
		economy.visit(pilot.body_id)
	refresh_left = 0.0
	_update_instruments()

func _open_chart() -> void:
	chart_from_title = ui.screen == "title"
	menu_origin = ui.screen
	overview = chart_from_title or pilot.at_station()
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
	if cleared == world.body_count():
		status = "Expedition complete  ·  All five worlds fractured."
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
	ui.chart(selected, pilot.mode == "shuttle", chart_from_title, "" if overview else status, possible and not overview, confirm_core, overview, pilot.at_station() and not chart_from_title)
	_update_orbit()

func _update_orbit() -> void:
	if ui.screen == "title":
		orbit.fov = 65.0
		orbit.global_position = station.to_global(Vector3(16.0 + sin(yaw)*5.0,10.5,32.0))
		orbit.look_at(station.global_position,station.deck_up())
		orbit.look_at(station.global_position - orbit.global_basis.x*6.5,station.deck_up())
		return
	if ui.screen == "chart" and overview:
		var view := Basis.looking_at(Vector3(0,-0.86,-0.51).normalized(),Vector3.UP)
		var bounds := Rect2()
		for i in world.body_count():
			var p: Vector3 = view.inverse() * world.center_of(i)
			var radius: float = world.radius_of(i) * (2.3 if i == 2 else 1.3)
			var box := Rect2(Vector2(p.x-radius,p.y-radius),Vector2.ONE*radius*2.0)
			bounds = box if i == 0 else bounds.merge(box)
		var aspect: float = get_viewport().get_visible_rect().size.aspect()
		# A long lens frames a near-plan view while preserving the sky's angular projection.
		orbit.fov = 12.0
		var height := maxf(bounds.size.y*1.36, bounds.size.x/(aspect*0.55))
		var mid := bounds.get_center()
		var focus := view * Vector3(mid.x - height*aspect*0.16, mid.y, 0)
		var distance := height * 0.5 / tan(deg_to_rad(orbit.fov * 0.5))
		orbit.global_transform = Transform3D(view, focus + view.z*distance)
		ui.plot_labels(orbit)
		return
	orbit.fov = 46
	var focus: Vector3 = world.center_of(selected)
	var rad: float = world.radius_of(selected)
	var eye := Vector3(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))
	orbit.global_position = focus + eye * rad * zoom
	orbit.look_at(focus, Vector3.UP)
	var width: float = get_viewport().get_visible_rect().size.aspect()
	var offset := rad * zoom * tan(deg_to_rad(orbit.fov * 0.5)) * width * 0.32
	orbit.look_at(focus - orbit.global_basis.x * offset, Vector3.UP)

func _desk(topic: String) -> void:
	if ui.screen != "desk":
		menu_origin = "station" if pilot.at_station() else "play"
	pilot.set_active(false)
	ui.desk(topic)

func _close_menu() -> void:
	if ui.screen == "help":
		match help_origin:
			"title": _title()
			"station": _home()
			"desk": ui.desk(ui.tab, true)
			"chart": _draw_chart()
			_: _play()
	elif ui.screen == "station":
		_play()
	elif chart_from_title:
		_title()
	elif menu_origin == "station" and pilot.at_station():
		_home()
	else:
		_play()

func _command(action: String, argument: String) -> void:
	match action:
		"play": _resume()
		"home":
			if pilot.at_station(): _home()
		"help":
			help_origin = ui.screen
			pilot.set_active(false)
			ui.help()
		"research": _desk("research")
		"build":
			slot = 2
			_play()
			_notice("Aim at the workshop deck to place a floor. Press R to rotate.")
		"deploy":
			var id := argument.to_int()
			if pilot.at_station() and world.can_land(id) and pilot.deploy_from_station(id):
				_cut_in(.6)
				_play()
				_save()
			else:
				_notice(world.unlock_hint(id) if not world.can_land(id) else "No safe landing site remains.")
		"launch":
			if pilot.at_station() and pilot.launch_shuttle(): _play()
		"station":
			if pilot.at_station(): _home()
			elif pilot.dispatch_station(): _play()
		"restart":
			if ui.screen != "title" or (not has_save and _fractured_count() != world.body_count()):
				return
			if not restart_confirmation:
				restart_confirmation = true
				ui.title(has_save, true, true)
				return
			if use_saves:
				var archive := FileAccess.open("user://solar-voyage-%d-%d.save" % [int(Time.get_unix_time_from_system()),Time.get_ticks_msec()], FileAccess.WRITE)
				if not archive:
					_notice("Could not archive the current expedition. Check available storage.")
					return
				archive.store_var(snapshot())
				archive.flush()
				if archive.get_error() != OK:
					_notice("Archive write failed. Your current expedition is still open.")
					return
				archive.close()
			var next_seed := randi_range(1, 999999)
			started = false
			world.regenerate(next_seed if next_seed != world.expedition_seed else next_seed + 1)
			outposts.restore([])
			economy = Progression.new()
			var veteran: bool = shift.status == "complete" or shift.hidden
			shift = FirstShift.new()
			shift.hidden = veteran
			extractors.restore([])
			extractors.setup(world,economy)
			economy.set_world_count(world.body_count())
			ui.eco = economy
			pilot.set_stats(economy)
			pilot.configure(world)
			pilot.dock_station()
			core_seen.fill(false)
			_remember_routes()
			slot = 0
			restart_confirmation = false
			_home()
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
			selected = clampi(argument.to_int(), 0, world.body_count()-1)
			confirm_core = false
			_draw_chart()
		"close": _close_menu()
		"transfer":
			if not world.can_land(selected):
				_notice(world.unlock_hint(selected))
				return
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
				_notice("Expedition complete. Five worlds reclaimed." if _fractured_count() == world.body_count() else "%s fractured. Debris field recorded." % world.body_name(selected))
				_save()
		"tab": _desk(argument)
		"perform":
			var result: String = economy.perform(ui.tab, argument)
			shift.note_action(ui.tab, argument, result)
			pilot.set_stats(economy)
			ui.desk(ui.tab, true)
			_notice(result)
			_sound("craft" if ui.tab == "craft" else "buy")
			_update_shift()
			_save()
		"guide":
			_toggle_guide()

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
	if key == KEY_F1:
		_command("close" if ui.screen == "help" else "help","")
	elif key == KEY_H and ui.screen != "title":
		_toggle_guide()
	elif ui.screen == "title" and key == KEY_ENTER:
		_resume()
	elif ui.screen == "play":
		match key:
			KEY_ESCAPE: _title()
			KEY_M: _open_chart()
			KEY_TAB:
				if pilot.at_station(): _home()
				else: _desk("research")
			KEY_N: survey_on = not survey_on
			KEY_R: turns = (turns + 1) % 4
			KEY_E:
				if not _station_terminal(): _reclaim()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
				if pilot.mode != "foot":
					return
				slot = key - KEY_1
				turns = 0
			_: return
	elif ui.screen in ["chart", "desk", "station", "help"] and key in [KEY_ESCAPE, KEY_TAB, KEY_M]:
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
		if started and ui.screen != "title":
			_check_routes()
			_update_shift()
		if ui.screen == "play":
			_update_instruments()
		else:
			outposts.show_preview({})

func _target() -> Dictionary:
	var reach: float = economy.stat("reach")
	if pilot.mode == "hovercraft":
		reach = economy.stat("hover_reach")
	return pilot.target_hit(reach)

func _plan(hit: Dictionary) -> Dictionary:
	if slot < 2 or slot == 6 or pilot.mode != "foot":
		return {}
	if hit.is_empty():
		return {}
	var home := bool(pilot.at_station())
	var panel: bool = hit.collider.has_meta("kit")
	if home and not (station.buildable_hit(hit) or (panel and hit.collider.get_meta("home_body",-2) == -1)):
		return {}
	if not home and not (hit.collider.has_meta("solar_body") or panel):
		return {}
	var up: Vector3 = station.up_axis() if home else Vector3.ZERO
	var plan: Dictionary = outposts.layout(SLOTS[slot], hit, world.center_of(pilot.body_id), -pilot.camera.global_basis.z, turns, up)
	if home and not plan.is_empty():
		if not station.can_build_at(plan.pose.origin):
			return {}
		plan.body = -1
	if not plan.is_empty():
		var local_player: Vector3 = plan.pose.affine_inverse() * pilot.global_position
		var depth := 1.65 if slot == 2 else 0.46
		if absf(local_player.x) < 1.65 and absf(local_player.z) < depth and local_player.y < (0.65 if slot == 2 else 2.8) and local_player.y > -0.7:
			return {}
	return plan

func _primary() -> void:
	if ui.screen != "play" or pilot.mode == "shuttle" or strike_left > 0 or (slot > 0 and latched):
		return
	if slot == 0 and _station_terminal():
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
		var empty_spoil: bool = pilot.mode == "hovercraft" and economy.installed("hover_discharge")
		if not economy.can_mine() and not empty_spoil:
			_notice("Cargo full. Open the exchange with Tab to sell ore.")
			return
		var blast := slot == 1
		if blast and int(economy.items.get("dynamite",0)) <= 0:
			_notice("Fabricate flux dynamite at the expedition desk.")
			return
		pilot.play_strike(blast)
		var cut: float = economy.stat("blast_radius" if blast else "radius")
		if pilot.mode == "hovercraft":
			cut = economy.stat("hover_radius")
		var point: Vector3 = hit.position - hit.normal * 0.30
		var id: int = world.nearest_body(point)
		if not world.can_land(id):
			_notice(world.unlock_hint(id))
			return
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
		strike_left = economy.stat("hover_cycle" if pilot.mode == "hovercraft" else "cooldown")
		_sound("split" if blast else ("drill" if pilot.mode == "hovercraft" or "drill" in economy.tool_id() else "dig"))
		_impact(hit.position, hit.normal, blast, removed, id)
		var pickup := PackedStringArray()
		var floating: Array = []
		for ore in accepted:
			pickup.append("+%d %s" % [accepted[ore], Catalog.ORES[ore].name])
			floating.append({"text":"+%d %s" % [accepted[ore], Catalog.ORES[ore].name], "color":_ore_color(ore, id).lightened(.25)})
		ui.strike_feedback(floating)
		var message := "Clearing spoil · cargo full" if pickup.is_empty() else "   ".join(pickup)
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

func _station_terminal() -> bool:
	if not pilot.at_station():
		return false
	var hit: Dictionary = pilot.target_hit(5.0)
	if hit.is_empty(): return false
	match station.terminal_kind(hit.collider):
		"deploy": _home()
		"research": _desk("research")
		"build": _command("build","")
		_: return false
	return true

func _interact() -> void:
	if ui.screen != "play" or pilot.mode == "shuttle" or _station_terminal():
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
	var loc: String = "Orbital station" if pilot.at_station() else world.body_name(id)
	var tool: String = economy.tool_name() if slot == 0 else "%s ×%d" % [SLOTS[slot].capitalize(), economy.items.get(SLOTS[slot],0)]
	var cue := "Mine with left click   ·   Tab opens skills"
	if pilot.mode == "shuttle":
		tool = "Shuttle   ·   %.1f m/s" % pilot.velocity.length()
		cue = "M to plot a route or return to the station"
	elif pilot.mode == "hovercraft":
		tool = "Hovercraft   ·   %.1f m/s" % pilot.velocity.length()
		cue = "Left click to cut   ·   V to dismount"
	elif slot in [2,3,4,5]:
		cue = "Left click to build   ·   R rotate   ·   E reclaim"
	elif slot == 6:
		cue = "Left click to place a bore   ·   Right click to collect"
	elif pilot.at_station():
		cue = "Tab for station services   ·   3–6 to build in a workshop bay"
	elif economy.level == 1 and economy.cargo_used() == 0 and (shift.hidden or shift.status == "complete"):
		cue = "Mine 8 ore, then claim First sample in Contracts"
	if pilot.at_station():
		var hit: Dictionary = pilot.target_hit(5.0)
		if not hit.is_empty():
			match station.terminal_kind(hit.collider):
				"deploy": cue = "E to open the deployment console"
				"research": cue = "E to open the skill tree"
				"build": cue = "E to start building in a workshop bay"
	elif survey_on:
		loc += "   ·   %.1f%% cleared" % (world.progress(id)*100.0)
	var stock := "Level %d   ·   %d cr   ·   Cargo %d/%d" % [economy.level,economy.credits,economy.cargo_used(),int(economy.stat("cargo_capacity"))]
	if pilot.mode == "foot" and not pilot.at_station():
		stock += "   ·   Jet %d%%" % roundi(pilot.fuel)
	ui.metrics(loc, tool, stock, cue)
	ui.gauges(float(economy.cargo_used())/maxf(1.0,economy.stat("cargo_capacity")), pilot.fuel*.01, pilot.mode == "foot" and not pilot.at_station())
	_update_aim()
	outposts.show_preview(_plan(_target()) if slot in [2,3,4,5] else {})

func _ore_color(ore: String, body: int) -> Color:
	var index := Body.MATERIALS.find(ore)
	if index <= 0:
		return System.STONE_TINTS[clampi(body,0,System.STONE_TINTS.size()-1)]
	return Body.ORE_COLORS[index]

var _veil_mode := "foot"
func _veil_on_mode(next: String) -> void:
	# Landing, launching and docking jump the camera; the hovercraft toggle does not.
	if (next == "shuttle") != (_veil_mode == "shuttle"):
		_cut_in(.4)
	_veil_mode = next

## Fades in from black over the given time. Used when the view jumps to a new place.
func _cut_in(duration: float) -> void:
	if not is_instance_valid(fader) or not is_inside_tree():
		return
	fader.modulate.a = 1.0
	var t := create_tween()
	t.tween_interval(.05)
	t.tween_property(fader,"modulate:a",0.0,duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

## Tells the reticle what the next click does, so the player never clicks blind.
func _update_aim() -> void:
	if pilot.mode == "shuttle":
		ui.aim("none")
		return
	if pilot.at_station():
		var near: Dictionary = pilot.target_hit(5.0)
		var kind: String = "" if near.is_empty() else station.terminal_kind(near.collider)
		var names := {"deploy":"Deployment console", "research":"Skill tree", "build":"Workshop bay"}
		if names.has(kind):
			ui.aim("use", names[kind])
		elif slot in [2,3,4,5]:
			ui.aim("build" if not _plan(_target()).is_empty() else "none")
		else:
			ui.aim("none")
		return
	var hit := _target()
	if hit.is_empty():
		ui.aim("none")
		return
	if slot in [2,3,4,5]:
		ui.aim("build" if not _plan(hit).is_empty() else "none")
		return
	if not hit.collider.has_meta("solar_body"):
		ui.aim("use" if hit.collider.has_meta("solar_bore") or hit.collider.get_meta("kit","") == "door" else "none")
		return
	if slot == 6:
		ui.aim("build")
		return
	var sample: String = world.scan(Vector3(hit.position) - Vector3(hit.normal)*0.65)
	if Catalog.ORES.has(sample) and sample != "stone":
		ui.aim("ore", "%s  ·  %d cr" % [Catalog.ORES[sample].name, Catalog.ORES[sample].price])
	else:
		ui.aim("vehicle" if pilot.mode == "hovercraft" else "rock")

func _impact(point: Vector3, normal: Vector3, blast: bool, removed := {}, body := 0) -> void:
	# Chips take the colour of what was actually cut, with ore picked out first.
	var tint := Color("#ffc172") if blast else _ore_color("stone", body)
	var best := 0
	for ore in removed:
		if ore != "stone" and int(removed[ore]) > best:
			best = int(removed[ore])
			tint = _ore_color(ore, body)
	if not blast or best > 0:
		_dust(point, normal, _ore_color("stone", body), 1.6 if blast else 1.0)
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
	mat.albedo_color = tint
	if best > 0:
		# Ore chips catch the light so a good strike reads at a glance.
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = .6
	chip.material = mat
	particles.mesh = chip
	add_child(particles)
	particles.global_position = point
	particles.emitting = true
	particles.finished.connect(particles.queue_free)

func _dust(point: Vector3, normal: Vector3, tint: Color, size_scale: float) -> void:
	# A slow puff of rock flour that hangs in low gravity after the chips fly.
	var puff := CPUParticles3D.new()
	puff.one_shot = true
	puff.amount = 10
	puff.lifetime = 1.3
	puff.explosiveness = .9
	puff.direction = normal
	puff.spread = 75.0
	puff.gravity = Vector3.ZERO
	puff.initial_velocity_min = .3
	puff.initial_velocity_max = 1.3
	puff.damping_min = .8
	puff.damping_max = 1.6
	puff.scale_amount_min = .5*size_scale
	puff.scale_amount_max = 1.1*size_scale
	var fade := Curve.new()
	fade.add_point(Vector2(0,.4))
	fade.add_point(Vector2(.25,1))
	fade.add_point(Vector2(1,1.6))
	puff.scale_amount_curve = fade
	var ramp := Gradient.new()
	ramp.set_color(0,Color(tint.lightened(.2),.55))
	ramp.set_color(1,Color(tint,0))
	puff.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(.45,.45)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	quad.material = mat
	puff.mesh = quad
	add_child(puff)
	puff.global_position = point + normal*.15
	puff.emitting = true
	puff.finished.connect(puff.queue_free)

var _dot_texture: GradientTexture2D
func _soft_dot() -> GradientTexture2D:
	if _dot_texture == null:
		var g := Gradient.new()
		g.set_color(0,Color.WHITE)
		g.set_color(1,Color(1,1,1,0))
		_dot_texture = GradientTexture2D.new()
		_dot_texture.gradient = g
		_dot_texture.fill = GradientTexture2D.FILL_RADIAL
		_dot_texture.fill_from = Vector2(.5,.5)
		_dot_texture.fill_to = Vector2(.5,0)
		_dot_texture.width = 32
		_dot_texture.height = 32
	return _dot_texture

func _mode_changed(value: String) -> void:
	if value == "hovercraft":
		slot = 0
		latched = false
	if started and value != "shuttle" and not pilot.at_station() and not world.is_fractured(pilot.body_id):
		economy.visit(pilot.body_id)
	refresh_left = 0

func _notice(line: String) -> void:
	if is_instance_valid(ui):
		ui.message(line)

func _sound(id: String) -> void:
	var audio := get_node_or_null("/root/Sfx")
	if audio:
		audio.play(id, -6.0)

func _remember_routes() -> void:
	known_routes.clear()
	for i in world.body_count():
		known_routes.append(world.can_land(i))

func _check_routes() -> void:
	for i in known_routes.size():
		if not known_routes[i] and world.can_land(i):
			known_routes[i] = true
			_sound("goal")
			_notice("New route unlocked · " + world.body_name(i))
			if ui.screen == "chart": _draw_chart()
			elif ui.screen == "station": ui.station_home()

func _fractured_count() -> int:
	var count := 0
	for id in world.body_count():
		if world.is_fractured(id):
			count += 1
	return count

func snapshot() -> Dictionary:
	return {"version":2, "shift":shift.serialize(), "world":world.serialize(), "economy":economy.serialize(), "pilot":pilot.serialize(), "structures":outposts.serialize(), "extractors":extractors.serialize(), "cores":core_seen.duplicate(), "survey":survey_on, "slot":slot}

func _load_state(data: Dictionary) -> void:
	world.restore(data.world)
	if int(data.get("version",1)) == 1:
		var visited: Dictionary = data.economy.get("landings",{})
		for key in visited:
			if visited[key] and str(key).is_valid_int(): world.inherit_landing(int(key))
		if data.pilot.get("mode","foot") != "shuttle":
			world.inherit_landing(int(data.pilot.get("body",0)))
		for i in mini(3, world.body_count()):
			if data.world.has(str(i)): world.inherit_landing(i)
	outposts.restore(data.get("structures", []))
	economy.restore(data.economy)
	extractors.restore(data.get("extractors",[]))
	pilot.set_stats(economy)
	pilot.restore(data.pilot)
	_remember_routes()
	shift = FirstShift.new()
	if data.has("shift"):
		shift.restore(data.shift)
	else:
		shift.adopt_existing_save()
	var cores: Array = data.get("cores", [])
	core_seen.fill(false)
	for i in mini(world.body_count(),cores.size()):
		core_seen[i] = bool(cores[i])
	survey_on = bool(data.get("survey",true))
	slot = 0 if pilot.mode == "hovercraft" else clampi(int(data.get("slot",0)),0,SLOTS.size()-1)

func _read_save() -> Dictionary:
	for path in [save_path, save_path + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var data = file.get_var(false)
			if data is Dictionary and data.get("version") in [1,2] and data.get("world") is Dictionary and data.get("economy") is Dictionary and data.get("pilot") is Dictionary and data.get("structures",[]) is Array and data.get("cores",[]) is Array and data.get("extractors",[]) is Array and data.get("shift",{}) is Dictionary:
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

func _shift_place() -> String:
	if pilot.at_station():
		return "station" if ui.screen == "station" else "deck"
	return "shuttle" if pilot.mode == "shuttle" else "surface"

## Advance the First Shift from what the pilot has actually done, then show the next instruction.
func _update_shift() -> void:
	if shift == null or ui == null:
		return
	var was: String = shift.status
	var finished: Array = shift.observe(economy, pilot.at_station(), pilot.mode, pilot.body_id)
	if shift.status == "complete" and was != "complete":
		_sound("goal")
		_notice("First shift complete! Your next goal is on the guide card.")
		_save()
	elif not finished.is_empty() and not shift.hidden:
		_sound("goal")
		_notice("✓  " + "   ✓  ".join(finished))
	ui.set_guide(shift.guide(economy, _shift_place(), world.progress(0)))

func _toggle_guide() -> void:
	shift.show(shift.hidden)
	_update_shift()
	if ui.screen == "help":
		ui.help()
	_notice("Guide hidden. F1 opens the handbook to bring it back." if shift.hidden else "Guide shown.")
