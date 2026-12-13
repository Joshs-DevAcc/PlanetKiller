extends Node3D
const System = preload("res://solar/world/system.gd")
const Station = preload("res://solar/station/station.gd")
const Pilot = preload("res://solar/pilot/pilot.gd")
const Progression = preload("res://solar/economy/progression.gd")
const Outposts = preload("res://solar/outposts.gd")
const Extractor = preload("res://solar/economy/extractor.gd")
const Spoil = preload("res://solar/industry/spoil_piles.gd")
var spoil := Spoil.new()
const Console = preload("res://solar/console.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const SkillIndex = preload("res://solar/ui/skill_index.gd")
const Body = preload("res://solar/world/body.gd")
const FirstShift = preload("res://solar/guide/first_shift.gd")
const SAVE := "user://solar-frontier-v1.save"
const Settings = preload("res://solar/ui/settings.gd")
const Industry = preload("res://solar/industry/operations.gd")
const Plans = preload("res://solar/industry/blueprints.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
const Fauna = preload("res://solar/fauna/fauna.gd")
const Suit = preload("res://solar/fauna/suit.gd")
const Score = preload("res://solar/audio/score.gd")
const Breakup = preload("res://solar/world/breakup.gd")
## Share of each carried ore the recovery drone leaves behind when the suit fails.
const KNOCKOUT_LOSS := 0.35
const SLOTS := ["tool","dynamite","floor","wall","door","window","extractor","grate","platform","stairs","support","ceiling","roof","bulkhead","mount","inlet","belt","splitter","merger","junction","filter","outlet","collector","depot","workbench","charger","teleporter","foundation","glass_wall","archway","shutter","railing","skylight","ramp","lamp_post","floodlight","beacon","locker","medbay","jump_pad","turret","crusher","flag","planter","crates","mess_table","bench","antenna","wall_lamp","wall_shelf","banner","wall_screen","potted_fern","toolbox","lantern"]
var industry := Industry.new()
static var use_saves := true
static var settings_path := Settings.PATH
var settings: Dictionary = {}
var wildlife := preload("res://solar/living/wildlife.gd").new()
var journal := preload("res://solar/living/journal.gd").new()
var settings_origin := "title"
var save_path := SAVE
const Library = preload("res://solar/saves/expeditions.gd")
const SaveBrowser = preload("res://solar/saves/browser.gd")
var library := Library.new()
var expedition_id := ""
var play_seconds := 0.0
## Screens where the expedition clock does not run.
const CLOCK_STOPPED := ["journal", "pause", "settings", "library", "complete", "breakup"]
## Underground music starts past DEEP_MUSIC_ENTER metres and ends above DEEP_MUSIC_LEAVE.
const DEEP_MUSIC_ENTER := 3.5
const DEEP_MUSIC_LEAVE := 2.0
var deep_music := false
var library_archived := false
var library_selected := ""
var library_origin := "title"

var world
var station
var pilot
var economy
var shift
var outposts
var extractors
var ui
var orbit: Camera3D
var chart_tracks := MeshInstance3D.new()
var track_seed := -1
var selected := 0
var slot := 0
var turns := 0
var survey_on := true
var started := false
var has_save := false
var fresh_system := true
var station_introduction := false
var chart_from_title := false
var overview := false
var dig_sites := {}
var section_view := false
var section_zoom := 1.0
var menu_origin := "play"
var help_origin := "play"
var core_seen: Array[bool] = []
var known_routes: Array[bool] = []
var confirm_core := false
## The core breakup sequence now playing, if any. State changes never wait for it.
var breakup: Node3D
## Set once the expedition summary has been shown (saved as "finale_seen").
var finale_seen := false
var finale_pending := false
var record_origin := "play"
## Share of each world dug out before its breakup, or -1 when not recorded.
var excavated: Array[float] = []

var yaw := 0.24
var pitch := 0.29
var zoom := 3.35
var dragging := false
var refresh_left := 0.0
var autosave_left := 12.0
var fuse_marker: MeshInstance3D
var fuse_motion: Tween
var pick_contact: SceneTreeTimer
var strike_left := 0.0
var latched := false
var fader: ColorRect
var fauna
var score
var suit := Suit.new()
var pistol_left := 0.0
## True while the arc pistol is drawn (key 2). Only meaningful with slot 0 on foot.
var armed := false
var magazine := preload("res://solar/fauna/magazine.gd").new()
var manages_window_quit := false
var previous_quit_policy := true

func _ready() -> void:
	if get_parent() == get_tree().root and Console.supports_quit():
		manages_window_quit = true
		previous_quit_policy = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false
	var saved := {}
	if use_saves:
		library.legacy = save_path
		if save_path != SAVE:
			library.root = save_path + ".slots"
		library.open_library()
		expedition_id = library.most_recent()
		var loaded := library.read_state(expedition_id)
		if loaded.is_empty() and not expedition_id.is_empty():
			for row in library.list_slots(false):
				if row.id == expedition_id or not row.can_resume: continue
				loaded = library.read_state(row.id)
				if not loaded.is_empty():
					expedition_id = row.id
					break
		if not loaded.is_empty():
			saved = loaded.data
			play_seconds = loaded.preview.seconds
		else:
			expedition_id = ""
	economy = Progression.new()
	shift = FirstShift.new()
	world = System.new()
	world.expedition_seed = int(saved.world.get("seed",0)) if not saved.is_empty() else randi_range(1, 2000000000)
	world.layout_version = int(saved.world.get("layout",0)) if not saved.is_empty() else System.CURRENT_LAYOUT
	world.size_scheme = int(saved.world.get("sizes",0)) if not saved.is_empty() else System.CURRENT_SIZES
	add_child(world)
	economy.set_world_count(world.body_count())
	economy.set_layout(world.layout_version)
	core_seen.resize(world.body_count())
	core_seen.fill(false)
	excavated.resize(world.body_count())
	excavated.fill(-1.0)
	station = Station.new()
	add_child(station)
	outposts = Outposts.new()
	add_child(outposts)
	outposts.world = world
	extractors = Extractor.new()
	extractors.spoil_ejected.connect(func(body, outlet, ore): spoil.deposit(world,body,outlet,ore))
	extractors.outposts = outposts
	outposts.bores = extractors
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
	fauna = Fauna.new()
	fauna.name = "CaveFauna"
	add_child(fauna)
	fauna.setup(world, pilot)
	add_child(wildlife)
	wildlife.setup(world, pilot, extractors)
	wildlife.observed.connect(journal.observe)
	fauna.pilot_hurt.connect(_pilot_hurt)
	fauna.creature_killed.connect(_creature_killed)
	suit.tick(0.0, economy)
	orbit = Camera3D.new()
	orbit.fov = 46.0
	orbit.near = 0.08
	orbit.far = 9000.0
	add_child(orbit)
	chart_tracks.hide()
	chart_tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chart_tracks)
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Console.new()
	layer.add_child(ui)
	ui.configure(economy, world)
	ui.command.connect(_command)
	settings = Settings.read(settings_path)
	ui.settings_values = settings
	score = Score.new()
	score.name = "Score"
	add_child(score)
	_apply_settings()
	# Autoloads queue their own deferred settings at boot; apply ours again after them.
	_apply_settings.call_deferred()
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
		fresh_system = false
		_load_state(saved)
		if not saved.has("shift"):
			shift.adopt_existing_save()
		has_save = true
	_remember_routes()
	_title()

func _cancel_fuse() -> void:
	if is_instance_valid(fuse_marker):
		fuse_marker.queue_free()
	fuse_marker = null
	fuse_motion = null

func _title() -> void:
	section_view = false
	pick_contact = null
	_stop_breakup()
	_cancel_fuse()
	if started and not _save():
		return
	started = false
	extractors.set_active(false)
	fauna.set_active(false)
	wildlife.clear_all()
	fauna.clear_all()
	chart_from_title = true
	pilot.set_active(false)
	selected = 0
	yaw = 0.15
	pitch = 0.39
	zoom = 2.65
	orbit.fov = 62
	orbit.make_current()

	ui.game_clock = play_seconds
	ui.globe_index = System.Orbits.CROWN if not has_save or pilot.at_station() else clampi(pilot.body_id,0,world.body_count()-1)
	ui.title(has_save,library.display_name(expedition_id))
	_update_orbit()

func _resume() -> void:
	fresh_system = false
	if pilot.at_station():
		_home()
	else:
		_play()
		if station_introduction:
			_notice("Your station is in orbit. Board the shuttle with F, then choose Fly home in the star chart.")
	station_introduction = false
	if _fractured_count() == world.body_count() and not finale_seen:
		_show_expedition_complete()
	_save()

func _home() -> void:
	section_view = false
	started = true
	chart_from_title = false
	menu_origin = "station"
	extractors.set_active(true)
	pilot.set_active(false)
	orbit.make_current()
	yaw = 0.0
	ui.station_home()
	_update_orbit()

func _play() -> void:
	section_view = false
	chart_from_title = false
	menu_origin = "play"
	started = true
	extractors.set_active(true)
	if fuse_motion and fuse_motion.is_valid() and not fuse_motion.is_running():
		fuse_motion.play()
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
	section_view = false
	section_zoom = 1.0
	dragging = false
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
	dragging = false
	var status := ""
	var cleared := _fractured_count()
	var possible: bool = not chart_from_title and pilot.mode == "shuttle" and economy.atlas_complete() and core_seen[selected] and not world.is_fractured(selected)
	if cleared == world.body_count():
		status = "Expedition complete  ·  All worlds fractured."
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
	if possible:
		# Synthesize the long breakup rumble now, not as the cinematic starts.
		var audio := get_node_or_null("/root/Sfx")
		if audio:
			audio.prewarm("breakup")
	section_view = section_view and not overview and not world.is_fractured(selected)
	ui.chart(selected, pilot.mode == "shuttle", chart_from_title, "" if overview else status, possible and not overview, confirm_core, overview, pilot.at_station() and not chart_from_title, section_view, dig_sites.has(selected))
	_update_orbit()

# A low angle works best until another orbit crosses the title shot. Pick a
# minimum elevation for the whole sweep so the camera never jumps mid-pan.
func _title_elevation(target: int, reach: float, lateral: float) -> float:
	var floor_angle := 0.0
	for i in world.body_count():
		if i == target or world.is_fractured(i): continue
		var offset: Vector3 = world.center_of(i)-world.center_of(target)
		var dist := offset.length()
		var limb: float = world.radius_of(i)*(2.15 if i == 2 else 1.0)+7.5
		if dist > reach+limb: continue
		var margin: float = limb + world.radius_of(target)*maxf(0.0,1.0-dist/reach)
		var angle := asin(minf(1.0,margin/dist))
		var side := wrapf(atan2(offset.x,offset.z)+.03+lateral,-PI,PI)
		if absf(side) > .64+angle: continue
		floor_angle = maxf(floor_angle,asin(offset.y/dist)+angle+.10)
	return minf(floor_angle,1.28)


func _update_orbit() -> void:
	if ui.screen == "station":
		orbit.fov = 60.0
		orbit.global_position = station.to_global(Vector3(14.0+sin(yaw)*3.0,12.0,35.0))
		orbit.look_at(station.global_position,station.deck_up())
		orbit.look_at(station.global_position-orbit.global_basis.x*7.5-orbit.global_basis.y*2.3,station.deck_up())
		return
	if ui.screen == "title":
		var target: int = ui.globe_index
		var radius: float = world.radius_of(target)
		var center: Vector3 = world.center_of(target)
		var bearing := -.03 + sin(yaw)*.54
		var view := get_viewport().get_visible_rect().size
		var span := minf(view.y*.565,(view.x-510.0)*.75)
		if target == 2: span *= .68
		orbit.fov = 33.0
		var height := 2.0*radius*view.y/maxf(140.0,span)
		var distance := height*.5/tan(deg_to_rad(orbit.fov*.5))
		var lateral := atan2(height*view.aspect()*.21,distance)
		var lift := _title_elevation(target,distance/cos(lateral),lateral)
		var axis := Basis(Vector3.UP,bearing) * Basis(Vector3.RIGHT,-maxf(.22,lift+.11)-.11*sin(yaw*.83))
		var focus := center - axis.x*height*view.aspect()*.21 - axis.y*height*.066
		orbit.global_transform = Transform3D(axis,focus+axis.z*distance)
		return
	if ui.screen == "chart" and section_view and is_instance_valid(ui.section):
		var basis := Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-pitch)
		ui.section.pin = _dig_site(selected)
		ui.section.inspect = ui.section.get_local_mouse_position()
		ui.section.sample(world.bodies[selected],basis.x,basis.y,section_zoom)
		return
	if ui.screen == "chart" and overview and world.layout_version >= 2:
		var track_key := hash([world.expedition_seed, world.size_scheme])
		if DisplayServer.get_name() != "headless" and track_seed != track_key:
			chart_tracks.mesh = world.orbits.chart_mesh()
			track_seed = track_key
		var crown: Vector3 = world.center_of(System.Orbits.CROWN)
		chart_tracks.position = crown
		chart_tracks.show()
		var plane := Basis.looking_at(Vector3(0,-0.86,-0.51).normalized(),Vector3.UP)
		var size := get_viewport().get_visible_rect().size
		var sidebar: float = ui.chart_sidebar.get_global_rect().end.x + 15.0
		var width: float = world.orbits.outer_radius()*2.20
		var height := maxf(width, width*size.y/maxf(size.x-sidebar-20.0,1.0))
		var focus := crown - plane.x * (sidebar*0.5/size.y)*height
		orbit.fov = 12.0
		orbit.far = maxf(9000.0,height*7.0)
		orbit.global_transform = Transform3D(plane,focus + plane.z*(height*.5/tan(deg_to_rad(6.0))))
		ui.plot_labels(orbit)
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
	orbit.global_position = focus + eye * rad * (zoom if ui.screen == "chart" else maxf(zoom, 5.2))
	orbit.look_at(focus, Vector3.UP)
	if ui.screen != "chart" and ui.screen != "complete": return
	var width: float = get_viewport().get_visible_rect().size.aspect()
	var offset := orbit.global_position.distance_to(focus) * tan(deg_to_rad(orbit.fov * 0.5)) * width * (0.32 if ui.screen == "chart" else 0.36)
	orbit.look_at(focus - orbit.global_basis.x * offset, Vector3.UP)

func _desk(topic: String) -> void:
	if ui.screen != "desk":
		menu_origin = "station" if pilot.at_station() else "play"
	pilot.set_active(false)
	ui.desk(topic)

func _apply_settings() -> void:
	pilot.configure_view(float(settings["mouse_sensitivity"]),bool(settings["invert_y"]),float(settings["fov"]))
	world.set_quality(int(settings.quality))
	pilot.set_weather_quality(int(settings.quality))
	Settings.apply(settings,get_viewport(),world.environment,world.sun)
	if score != null: score.set_volume(float(settings["music"]))

func _pause() -> void:
	pick_contact = null
	pilot.set_active(false)
	fauna.set_active(false)
	extractors.set_active(false)
	if fuse_motion and fuse_motion.is_valid():
		fuse_motion.pause()
	ui.pause()

func _close_menu() -> void:
	if ui.screen == "journal":
		_draw_chart()
	elif ui.screen == "pause":
		_play()
	elif ui.screen == "settings":
		match settings_origin:
			"pause": _pause()
			"help": ui.help()
			_: ui.title(has_save,library.display_name(expedition_id))
	elif ui.screen == "help":
		match help_origin:
			"pause": _pause()
			"title": _title()
			"station": _home()
			"desk": ui.desk(ui.tab, true)
			"chart": _draw_chart()
			"settings": ui.settings(ui.settings_tab)
			"complete": _show_record(record_origin)
			_:
				if started: _play()
				else: _title()
	elif ui.screen == "station":
		_play()
	elif chart_from_title:
		_title()
	elif menu_origin == "station" and pilot.at_station():
		_home()
	else:
		_play()

func _command(action: String, argument: String) -> void:
	if ui.screen == "industry" and industry.command(self,action,argument): return
	match action:
		"play":
			if has_save or not use_saves: _resume()
			else: _new_expedition()
		"home":
			if pilot.at_station(): _home()
		"help":
			# Settings opened from the handbook goes back to it without forgetting where the handbook came from.
			if not (ui.screen == "settings" and settings_origin == "help"):
				help_origin = ui.screen
			pilot.set_active(false)
			ui.help()
		"research": _desk("research")
		"build":
			if pilot.mode == "foot": industry.palette(self)
		"deploy":
			var id := argument.to_int()
			if pilot.at_station() and world.can_land(id) and pilot.deploy_from_station(id):
				wildlife.clear_all()
				fauna.clear_all()
				_cut_in(.6)
				_play()
				_save()
			else:
				_notice(world.unlock_hint(id) if not world.can_land(id) else "No safe landing site remains.")
		"launch":
			if pilot.at_station() and pilot.launch_shuttle(): _play()
		"station":
			if pilot.at_station(): _home()
			elif pilot.mode == "shuttle" and pilot.transfer_active(): _notice("Transfer in progress. Plot the next route after arrival.")
			elif pilot.dispatch_station(): _play()
		"conveyor_trial":
			if ui.screen == "title": _conveyor_trial()
		"restart":
			if ui.screen == "title":
				_new_expedition()
		"finale_new":
			if ui.screen == "complete" and _save():
				_new_expedition()
		"keep_exploring":
			if ui.screen != "complete": return
			match record_origin:
				"station": _home()
				"chart": _draw_chart()
				_: _play()
		"record":
			if started and _fractured_count() == world.body_count() and ui.screen != "complete":
				_show_record(ui.screen if ui.screen in ["station", "chart"] else "play")
		"title": _title()
		"pause":
			if ui.screen == "play": _pause()
		"resume":
			if ui.screen == "pause": _play()
		"settings":
			if ui.screen != "settings" and not (ui.screen == "help" and help_origin == "settings"):
				settings_origin = ui.screen
			pilot.set_active(false)
			ui.settings(argument if not argument.is_empty() else "controls")
		"settings_tab":
			if ui.screen == "settings": ui.settings(argument)
		"setting","setting_preview":
			var change := Settings.parse(argument)
			if change.is_empty(): return
			var clean := Settings.change(settings,change)
			for key: String in clean: settings[key] = clean[key]
			if action == "setting": Settings.write(settings,settings_path)
			_apply_settings()
		"quit":
			if Console.supports_quit() and _save():
				get_tree().quit()
		"library":
			library_origin = ui.screen
			if started and not _save(): return
			library_archived = false
			library_selected = expedition_id
			_show_library()
		"library_back":
			if library_origin == "station" and started: _home()
			elif library_origin == "pause" and started: _pause()
			else: _title()
		"library_tab":
			library_archived = argument == "archive"
			library_selected = ""
			_show_library()
		"library_select":
			library_selected = argument
			_show_library()
		"load_slot": _open_expedition(argument)
		"load_point": _open_expedition(library_selected,argument)
		"rename_slot":
			if library.rename(library_selected,argument): _show_library()
			else: _notice("Enter a name and check that storage is writable.")
		"archive_slot", "delete_slot":
			if argument != library_selected or ui.screen != "library": return
			var changed := library.erase(argument) if action == "delete_slot" else library.archive(argument,not library_archived)
			if not changed:
				_notice("The expedition could not be changed.")
				return
			if argument == expedition_id:
				started = false
				extractors.set_active(false)
				has_save = false
				expedition_id = ""
				var recent := library.most_recent()
				if not recent.is_empty(): _switch_state(recent)
			library_selected = ""
			_show_library()
		"checkpoint":
			if expedition_id.is_empty() or not use_saves: return
			if library.save(expedition_id,snapshot(),play_seconds,true):
				if ui.screen == "library": _show_library()
				_notice("Manual save point created.")
			else: _notice("Save point failed. Check available storage.")
		"legacy":
			if _save(): get_tree().change_scene_to_file("res://scenes/main.tscn")
		"browse":
			if ui.screen == "title":
				ui.show_globe(ui.globe_index + argument.to_int())
				_update_orbit()
		"journal":
			if ui.screen == "chart" and world.layout_version == 3 and not chart_from_title:
				ui.journal(journal, selected)
		"return_chart":
			if ui.screen == "journal": _draw_chart()
		"salvage_plan":
			if ui.screen == "journal" and not chart_from_title and journal.fabricate(economy):
				ui.journal(journal,selected)
		"chart": _open_chart()
		"clear_site":
			if ui.screen == "chart" and section_view:
				dig_sites.erase(selected)
				if is_instance_valid(ui.clear_site): ui.clear_site.hide()
				_update_orbit()
		"section", "globe":
			if ui.screen != "chart" or overview or world.is_fractured(selected): return
			section_view = action == "section"
			section_zoom = 1.0
			_draw_chart()
		"overview":
			overview = true
			confirm_core = false
			_draw_chart()
		"select":
			section_zoom = 1.0
			overview = false
			selected = clampi(argument.to_int(), 0, world.body_count()-1)
			confirm_core = false
			_draw_chart()
		"close": _close_menu()
		"transfer":
			if not world.can_land(selected):
				_notice(world.unlock_hint(selected))
				return
			if pilot.mode == "shuttle" and pilot.transfer_active():
				_notice("Transfer in progress. Plot the next route after arrival.")
			elif pilot.mode == "shuttle" and pilot.dispatch_to(selected):
				_play()
			elif pilot.mode != "shuttle":
				_notice("Board the shuttle with F to start a transfer.")
		"fracture":
			if not confirm_core:
				confirm_core = true
				_draw_chart()
			elif pilot.mode == "shuttle" and economy.atlas_complete() and core_seen[selected] and not world.is_fractured(selected):
				# Every state change happens now; the sequence that follows is only a picture.
				var dug: float = world.progress(selected)
				if not world.fracture(selected): return
				excavated[selected] = dug
				dig_sites.erase(selected)
				outposts.retire_body(selected)
				wildlife.clear_all()
				fauna.clear_body(selected)
				outposts.network.retire_body(selected)
				extractors.retire_body(selected)
				spoil.retire_body(selected)
				confirm_core = false
				if _fractured_count() == world.body_count():
					_begin_finale()
				_play_breakup(selected)
				_save()
		"tab": _desk(argument)
		"equip":
			if economy.equip(argument):
				pilot.set_stats(economy)
				ui.desk("craft", true)
				_notice("Equipped %s" % economy.tool_name())
				_save()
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
		"sell_cargo":
			_sell_cargo()
		"buy_all_research":
			var bought: Array = SkillIndex.buy_all(economy)
			for id in bought:
				shift.note_action("research", id, "Installed")
			pilot.set_stats(economy)
			ui.desk("research", true)
			_notice("Researched %d skill%s." % [bought.size(), "" if bought.size() == 1 else "s"] if not bought.is_empty() else "Nothing affordable to research.")
			if not bought.is_empty():
				_sound("buy")
			_update_shift()
			_save()

## The station and desk share the market transaction, including an accessible cargo pod.
func _sell_cargo() -> void:
	if economy.cargo_used() == 0 or economy.cargo_value() <= 0:
		_notice("Nothing to sell. Your backpack is empty." if economy.cargo_used() == 0 else "Nothing in your backpack is worth credits.")
		return
	var result: String = economy.perform("market", "sell_all")
	shift.note_action("market", "sell_all", result)
	if ui.screen == "desk":
		ui.desk(ui.tab, true)
	elif ui.screen == "station":
		ui.station_home()
	_notice(result)
	_sound("buy")
	_update_shift()
	_save()

func _dig_site(id: int) -> Vector3:
	var point: Vector3 = dig_sites.get(id,Vector3.INF)
	if point.is_finite() and (world.is_fractured(id) or world.bodies[id]._sample(point) < Body.ISO):
		dig_sites.erase(id)
		if ui.screen == "chart" and selected == id and is_instance_valid(ui.clear_site):
			ui.clear_site.hide()
		_notice("Marked seam excavated on %s." % world.body_name(id))
		return Vector3.INF
	return point


func _mark_site(cursor: Vector2) -> void:
	if chart_from_title or not section_view or not is_instance_valid(ui.section): return
	var section: Console.GeologicalSection = ui.section
	var point := section.section_point(cursor-section.global_position)
	var body: Body = world.bodies[selected]
	if point.length() > section.extent or body._sample(point) < Body.ISO:
		_notice("Choose solid rock in the section to mark a dig site.")
		return
	dig_sites[selected] = point
	survey_on = true
	ui.clear_site.show()
	_update_orbit()
	_notice("Marked %s on %s." % [Catalog.ORES[body.mineral_at(point)].name,world.body_name(selected)])


func _input(event: InputEvent) -> void:
	if ui == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		latched = false
	# While holding a build kit, the wheel steps through the other kits you own.
	if ui.screen == "play" and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and pilot.mode == "foot" and slot >= 2 and slot != 6:
		var next: int = industry.cycle_kit(SLOTS, slot, economy.items, -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		if next != slot:
			pilot.cancel_primary()
			slot = next
			turns = 0
			_update_instruments()
		get_viewport().set_input_as_handled()
		return
	if ui.screen == "chart":
		if event is InputEventMouseButton:
			var right_of_menu: bool = not overview and event.position.x > ui.chart_sidebar.get_global_rect().end.x
			if event.button_index == MOUSE_BUTTON_LEFT:
				dragging = event.pressed and right_of_menu
			if event.pressed and right_of_menu:
				if section_view:
					if event.button_index == MOUSE_BUTTON_RIGHT:
						_mark_site(event.position)
						get_viewport().set_input_as_handled()
						return
					if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
						section_zoom = clampf(section_zoom*(1.13 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.13),1.0,3.0)
				elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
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
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		if key == KEY_ESCAPE: focus.release_focus()
		return
	if ui.screen == "breakup":
		# The sequence holds every key; Esc skips to its end.
		if key == KEY_ESCAPE and is_instance_valid(breakup): breakup.skip()
	elif ui.screen == "complete" and key == KEY_ESCAPE:
		_command("keep_exploring","")
	elif ui.screen == "library":
		if key != KEY_ESCAPE: return
		_command("library_back","")
	elif key == KEY_F1:
		_command("close" if ui.screen == "help" else "help","")
	elif key == KEY_H and ui.screen != "title":
		_toggle_guide()
	elif ui.screen == "title" and key == KEY_ENTER and not focus is BaseButton:
		_command("play","")
	elif key == KEY_F5 and started:
		_command("checkpoint","")
	elif ui.screen == "play":
		match key:
			KEY_ESCAPE: _pause()
			KEY_M: _open_chart()
			KEY_TAB:
				if pilot.at_station(): _home()
				else: _desk("research")
			KEY_N:
				survey_on = not survey_on
				_update_instruments()
			KEY_B:
				if pilot.mode == "foot": industry.palette(self)
			KEY_R:
				if _gun_drawn(): _reload()
				else: turns += 1
			KEY_G: _grapple()
			KEY_E:
				if not _station_terminal(): _reclaim()
			KEY_Q:
				if pilot.mode != "foot" or pilot.at_station(): return
				if pistol_left <= 0.0: _fire_pistol()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				if pilot.mode != "foot":
					return
				_select_key(key)
			_: return
	elif ui.screen in ["desk", "station"] and key == KEY_S:
		_command("sell_cargo", "")
	elif ui.screen in ["chart", "journal", "desk", "station", "help","industry","pause","settings"] and key in [KEY_ESCAPE, KEY_TAB, KEY_M]:
		_command("close", "")
	else:
		return
	get_viewport().set_input_as_handled()

func _clock_stopped() -> bool:
	return ui.screen in CLOCK_STOPPED or (ui.screen == "help" and help_origin in CLOCK_STOPPED)


func _physics_process(delta: float) -> void:
	if ui == null: return
	var running := started and not _clock_stopped()
	if started and extractors.is_physics_processing() != running:
		extractors.set_active(running)
	if world.layout_version < 2 or (not running and ui.screen != "chart"):
		return
	var previous: Array[Vector3] = world.centers.duplicate()
	world.advance_orbits(delta)
	outposts.follow_worlds(previous)
	extractors.follow_worlds(previous)
	outposts.network.follow_worlds(previous,world.centers,extractors._sites)
	pilot.follow_worlds(previous)
	fauna.follow_worlds(previous)
	if running and world.layout_version >= 3:
		wildlife.tick(delta,Settings.QUALITY_NAMES[int(settings.quality)])
		if ui.screen == "play" and pilot.mode in ["foot","hovercraft"] and not pilot.at_station():
			journal.survey(world,pilot.body_id,pilot.global_position,delta)


func _process(delta: float) -> void:
	if ui == null:
		return
	if ui.screen != "chart" or not overview or world.layout_version < 2:
		chart_tracks.hide()
	var running := started and not _clock_stopped()
	if running:
		strike_left = maxf(0, strike_left - delta)
		pistol_left = maxf(0.0, pistol_left - delta)
	var in_field: bool = started and ui.screen == "play" and pilot.active
	if in_field:
		magazine.tick(delta, economy)
	fauna.set_active(in_field)
	if in_field:
		ui.heading(_heading())
		suit.tick(delta, economy)
		var trigger := Input.is_physical_key_pressed(KEY_Q) or (_gun_drawn() and latched and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
		if pistol_left <= 0.0 and pilot.mode == "foot" and not pilot.at_station() and trigger:
			_fire_pistol()
	if ui.screen in ["title","station"]:
		yaw += delta * 0.055
		_update_orbit()
	elif ui.screen == "chart" or ui.screen == "complete":
		_update_orbit()
	if running:
		economy.recharge(delta)
		play_seconds += delta
		autosave_left -= delta
		if autosave_left <= 0:
			autosave_left = 12.0
			_save()
	refresh_left -= delta
	if refresh_left <= 0:
		refresh_left = 0.10
		_update_music()
		if running:
			_check_routes()
			if ui.screen == "station": ui.refresh_port()
			elif ui.screen == "chart": ui.refresh_chart(selected)
			for id in dig_sites.keys(): _dig_site(id)
			_update_shift()
		if ui.screen == "play":
			_update_instruments()
		else:
			outposts.show_preview({})

## Compass heading of the view in degrees from the world's north pole, or NAN
## when there is no ground to take a bearing on (station, shuttle, the poles).
func _heading() -> float:
	if pilot.at_station() or pilot.mode == "shuttle":
		return NAN
	var up: Vector3 = (pilot.camera.global_position - world.center_of(pilot.body_id)).normalized()
	var north := Vector3.UP.slide(up)
	if north.length() < .05:
		return NAN
	north = north.normalized()
	var east := north.cross(up)
	var ahead: Vector3 = (-pilot.camera.global_basis.z).slide(up)
	if ahead.length() < .01:
		ahead = pilot.camera.global_basis.y.slide(up)
	return fposmod(rad_to_deg(atan2(ahead.dot(east), ahead.dot(north))), 360.0)

func _target() -> Dictionary:
	var reach: float = economy.stat("reach")
	if pilot.mode == "hovercraft":
		reach = economy.stat("hover_reach")
	return pilot.target_hit(reach)

func _plan(hit: Dictionary, assist_ground := true) -> Dictionary:
	if slot < 2 or pilot.mode != "foot":
		return {}
	var home := bool(pilot.at_station())
	var link: bool = SLOTS[slot] in Plans.LINKS or slot == 6
	if slot == 6 and home: return {}
	if hit.is_empty():
		if not link: return {}
		hit = {"collider":null,"normal":Vector3.UP,"position":pilot.camera.global_position-pilot.camera.global_basis.z*economy.stat("reach"),"aim_only":true}
	var host: Object = hit.collider
	var panel := host != null and host.has_meta("kit")
	if host and home and not (station.buildable_hit(hit) or (panel and host.get_meta("home_body",-2) == -1)):
		return {}
	if host and not home and not (host.has_meta("solar_body") or panel or (link and host.has_meta("solar_bore"))):
		return {}
	if link:
		hit = hit.duplicate()
		hit.ray_origin = pilot.camera.global_position
		hit.ray_dir = -pilot.camera.global_basis.z
		hit.ray_length = pilot.camera.global_position.distance_to(hit.position)
		hit.aim_body = pilot.body_id
		hit.builder_position = pilot.global_position
	var up: Vector3 = station.up_axis() if home else Vector3.ZERO
	var heading: Vector3 = -pilot.camera.global_basis.z
	if home and host and not panel:
		var socket: Vector3 = station.to_local(hit.position)
		socket.x = snappedf(socket.x,Outposts.BAY)
		socket.z = snappedf(socket.z,Outposts.BAY)
		hit = hit.duplicate()
		hit.aim_position = hit.position
		hit.position = station.to_global(socket)
		heading = -station.global_basis.z
	var plan: Dictionary
	if slot == 6:
		var route: int = extractors.route_for(turns)
		plan = outposts.BeltSnap.bore_layout(outposts,hit,pilot.body_id,route)
		if plan.is_empty() and host and host.has_meta("solar_body"):
			plan = extractors.deployment(hit.position,pilot.body_id,route)
	else:
		plan = outposts.layout(SLOTS[slot],hit,world.center_of(pilot.body_id),heading,turns,up)
	if plan.is_empty() and assist_ground and hit.get("aim_only",false):
		# When the crosshair skims a shelf, try the ground just below the
		# visible ray. Keep the normal reach, deck and footprint checks.
		var reach: float = economy.stat("reach")
		for fraction in [.95,.75,.55]:
			var sample: Vector3 = hit.ray_origin + hit.ray_dir * (reach*float(fraction))
			var radial: Vector3 = up if home else (sample-world.center_of(pilot.body_id)).normalized()
			var footing: Dictionary = pilot._ray(sample+radial*.12,sample-radial*1.15)
			if footing.is_empty() or pilot.camera.global_position.distance_to(footing.position) > reach: continue
			if not footing.collider.has_meta("solar_body") and not (home and station.buildable_hit(footing)): continue
			var grounded := _plan(footing,false)
			if not grounded.is_empty(): return grounded
	if plan.get("fit_intake",false):
		plan.snap_hint += " · 1 intake kit" if economy.items.get("inlet",0) > 0 else " · Needs 1 intake kit"
	if home and not plan.is_empty():
		if plan.kind == "teleporter" or not station.can_build_at(plan.pose.origin):
			return {}
		plan.body = -1
	if not plan.is_empty() and plan.kind not in outposts.Kits.WALL_MOUNTS:
		var local_player: Vector3 = plan.pose.affine_inverse() * pilot.global_position
		var bounds := Fittings.dimensions(plan.kind)
		if absf(local_player.x) < bounds.x*.5+.24 and absf(local_player.z) < bounds.z*.5+.24 and local_player.y < bounds.y+.54 and local_player.y > -.7:
			return {}
	return plan

const ExcavationHead = preload("res://solar/economy/excavation_head.gd")

func _primary(at_contact := false) -> void:
	if ui.screen != "play" or pilot.mode == "shuttle" or (strike_left > 0 and not at_contact) or (slot > 0 and latched):
		return
	if pick_contact != null and not at_contact:
		return
	if slot == 0 and not at_contact and _station_terminal():
		return
	if _gun_drawn():
		latched = true
		if pistol_left <= 0.0: _fire_pistol()
		return
	var hit := _target()
	if hit.is_empty() and slot != 6 and SLOTS[slot] not in Plans.LINKS:
		_notice("Aim at nearby ground." if slot < 2 else "Aim at the ground or an existing panel.")
		return
	if slot == 6:
		var plan := _plan(hit)
		if plan.get("fit_intake",false) and economy.items.get("inlet",0) <= 0:
			_notice("Fabricate one drill intake to couple this belt to the bore.")
			return
		if plan.is_empty() or not extractors.deploy(plan.pose.origin,plan.body,plan.route,plan.front,plan.get("anchor")):
			_notice("Choose clear rock at least 5 m from another bore and outside its pit, with a bore kit in stock.")
			return
		if plan.get("fit_intake",false):
			economy.consume("inlet")
			plan.anchor.set_meta("coupled",true)
		_notice("Bore deployed. Snap a belt or intake to its discharge, or right-click to collect ore.")
		_sound("place")
	elif slot >= 2:
		var plan := _plan(hit)
		if plan.get("fit_intake",false) and economy.items.get("inlet",0) <= 0:
			_notice("Fabricate one drill intake to couple this belt to the bore.")
			return
		if not plan.is_empty() and economy.consume(SLOTS[slot]):
			if plan.get("fit_intake",false): economy.consume("inlet")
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
		var eject: bool = slot == 0 and pilot.mode == "foot" and economy.tool_energy_cost() > 0 and economy.installed("spoil_ejector")
		if not economy.can_mine() and not (empty_spoil or eject):
			_notice("Cargo full. Open the exchange with Tab to sell ore.")
			return
		var blast := slot == 1
		if blast and int(economy.items.get("dynamite",0)) <= 0:
			_notice("Fabricate flux dynamite at the expedition desk.")
			return
		if not blast and pilot.mode == "foot" and economy.tool_energy < economy.tool_energy_cost():
			_notice("Cutter recharging. Equip the survey pick in the workshop for an unpowered cut.")
			strike_left = 0.45
			return
		var tool_id: String = economy.tool_id()
		if not blast and pilot.mode == "foot" and tool_id in ["pick","alloy_pick"]:
			if not at_contact:
				pilot.begin_swing(pilot.camera.global_position.distance_to(Vector3(hit.position)))
				strike_left = economy.stat("cooldown")
				var delay := preload("res://solar/pilot/fieldworks/tool_motion.gd").contact_time(tool_id)
				var timer := get_tree().create_timer(delay,false,true)
				pick_contact = timer
				await timer.timeout
				if pick_contact == timer:
					pick_contact = null
					if slot == 0 and not armed and pilot.mode == "foot" and economy.tool_id() == tool_id:
						_primary(true)
				return
			pilot.strike_feedback()
		elif not blast:
			pilot.play_strike()
		var point: Vector3 = hit.position - hit.normal * 0.30
		var id: int = world.nearest_body(point)
		if not world.can_land(id):
			_notice(world.unlock_hint(id))
			return
		var mounted: bool = pilot.mode == "hovercraft"
		var side: Vector3 = pilot.camera.global_basis.x
		if blast:
			if is_instance_valid(fuse_marker):
				return
			var charge: MeshInstance3D = preload("res://solar/pilot/fieldworks/flux_charge.tscn").instantiate()
			var paint: StandardMaterial3D = charge.get_node("Indicator").material_override
			world.bodies[id].add_child(charge)
			charge.global_transform = pilot.charge_pose()
			pilot.show_charge(true,false)
			var final_rotation := Quaternion(Vector3.UP,Vector3(hit.normal).normalized())
			var local_hit: Vector3 = hit.position - world.center_of(id)
			var planted := local_hit + Vector3(hit.normal)*.13
			var pulse := charge.create_tween()
			pulse.tween_property(charge,"position",planted,.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			pulse.parallel().tween_property(charge,"quaternion",final_rotation,.08)
			for flash in 3:
				pulse.tween_property(paint,"emission_energy_multiplier",3.0,.08)
				pulse.tween_property(paint,"emission_energy_multiplier",.2,.08)
			fuse_marker = charge
			fuse_motion = pulse
			_sound("place")
			latched = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			await pulse.finished
			if not is_instance_valid(charge) or charge != fuse_marker:
				return
			hit.position = world.center_of(id) + local_hit
			_cancel_fuse()
			if world.is_fractured(id) or int(economy.items.get("dynamite",0)) <= 0:
				return
			pilot.add_shake(.65)
		var report := {}
		var removed: Dictionary = ExcavationHead.excavate(world, economy, id, hit.position, hit.normal, side, blast, mounted, report)
		if removed.is_empty() and not report.get("removed_samples",0):
			return
		if blast:
			economy.consume("dynamite")
		var previous_level: int = economy.level
		var first_jobs: Array = economy.rows("contracts")
		var first_offer_before: bool = first_jobs[0].enabled
		var accepted: Dictionary = economy.collect(removed, id)
		var excess := Spoil.remainder(removed,accepted) if eject else {}
		if not excess.is_empty():
			spoil.deposit(world,id,pilot.global_position + side * .7,excess)
		economy.record_excavation(id, world.progress(id))
		if not at_contact:
			strike_left = economy.stat("hover_cycle" if pilot.mode == "hovercraft" else "cooldown")
		_sound("split" if blast else pilot.cutter_sound())
		_impact(hit.position, hit.normal, blast, removed, id)
		var pickup := PackedStringArray()
		var floating: Array = []
		for ore in accepted:
			pickup.append("+%d %s" % [accepted[ore], Catalog.ORES[ore].name])
			floating.append({"text":"+%d %s" % [accepted[ore], Catalog.ORES[ore].name], "color":_ore_color(ore, id).lightened(.25)})
		ui.strike_feedback(floating)
		var message := "Clearing spoil · cargo full" if pickup.is_empty() else "   ".join(pickup)
		if not excess.is_empty():
			var dropped := "%d loose ore dropped" % Spoil.units(excess)
			message = dropped if pickup.is_empty() else message + "   ·   " + dropped
		if removed.is_empty():
			message = "Sample collected · partial unit"
		if not first_offer_before and economy.rows("contracts")[0].enabled:
			message += "   ·   First core sample ready! Tab → Contracts to claim %d cr." % economy.contract_pay("first_cut")
		if previous_level != economy.level:
			message += "   ·   Reached level %d" % economy.level
		if not core_seen[id] and report.get("core",false):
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
	var problem: String = outposts.reclaim_hint(hit.collider)
	if not problem.is_empty():
		_notice(problem)
		return
	var coupled: bool = hit.collider.get_meta("coupled",false)
	var kind: String = outposts.reclaim(hit.collider)
	if not kind.is_empty():
		economy.items[kind] = int(economy.items.get(kind,0)) + 1
		_sound("remove")
		if coupled: economy.items["inlet"] = int(economy.items.get("inlet",0))+1
		_notice("Reclaimed belt and intake kits." if coupled else "Reclaimed one %s kit." % kind)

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

## Key 1 holds the mining tool, 2 draws the arc pistol, 3 the flux charge,
## 4–7 the starter panels and 8 the automatic bore (SLOTS 1–6).
func _select_key(key: Key) -> void:
	pick_contact = null
	pilot.cancel_primary()
	armed = key == KEY_2
	slot = 0 if key <= KEY_2 else key - KEY_2
	turns = 0
	latched = false

func _gun_drawn() -> bool:
	return armed and slot == 0 and pilot.mode == "foot"

func _reload() -> void:
	if magazine.reload(economy):
		_sound("reload")

## G fires the grapple hook, or lets go of it.
func _grapple() -> void:
	if pilot.grapple.attached:
		pilot.grapple.release()
		_sound("grapple_release")
		return
	var problem: String = pilot.grapple.fire()
	if problem.is_empty():
		_sound("grapple")
	else:
		_notice(problem)

## One arc pistol shot along the view. Q fires from any slot; with the pistol
## drawn (key 2) the left button fires too. Holding either repeats at pistol_rate.
func _fire_pistol() -> void:
	if ui.screen != "play" or pilot.mode != "foot" or pilot.at_station() or not pilot.active:
		return
	var was_reloading: bool = magazine.reloading()
	if not magazine.fire(economy):
		pistol_left = 0.25
		if not was_reloading: _sound("dry_fire")
		return
	pistol_left = 1.0 / maxf(0.2, economy.stat("pistol_rate"))
	var origin: Vector3 = pilot.camera.global_position
	var aim: Vector3 = -pilot.camera.global_basis.z
	var shot: Dictionary = fauna.fire(origin, aim, economy.stat("pistol_damage"), economy.stat("pistol_range"), int(economy.stat("pistol_chain")), economy.stat("pistol_stun"))
	var muzzle: Vector3 = origin + pilot.camera.global_basis * Vector3(.2,-.17,-.66)
	_tracer(muzzle, shot.position, bool(shot.hit))
	for jump in shot.chained:
		_tracer(shot.position, jump, true)
	_sound("shoot")
	pilot.add_shake(.06)
	if _gun_drawn(): pilot.pistol_kick()
	if magazine.reloading():
		_sound("reload")
	if shot.hit:
		ui.strike_feedback([])
	elif shot.rock and economy.stat("pistol_bore") > 0.0:
		_split_rock(shot.position, shot.normal)
	_update_instruments()

## Rock-splitter rounds: blast a small pocket where the shot struck and keep its ore.
func _split_rock(point: Vector3, normal: Vector3) -> void:
	var id: int = world.nearest_body(point)
	if not world.can_land(id) or world.is_fractured(id):
		return
	var report := {}
	var removed: Dictionary = world.mine_stroke(id, PackedVector3Array([point - normal * 0.25]), economy.stat("pistol_bore"), report)
	if removed.is_empty() and not report.get("removed_samples",0):
		return
	var previous_level: int = economy.level
	var accepted: Dictionary = economy.collect(removed, id) if economy.can_mine() else {}
	economy.record_excavation(id, world.progress(id))
	_impact(point, normal, false, removed, id)
	var floating: Array = []
	for ore in accepted:
		floating.append({"text":"+%d %s" % [accepted[ore], Catalog.ORES[ore].name], "color":_ore_color(ore, id).lightened(.25)})
	ui.strike_feedback(floating)
	if not core_seen[id] and report.get("core", false):
		core_seen[id] = true
		_notice("%s core exposed. Breakup recorded in the orbital survey." % world.body_name(id))
	elif previous_level != economy.level:
		_notice("Reached level %d" % economy.level)
	elif accepted.is_empty() and not removed.is_empty():
		_notice("Cargo full. Rock-splitter rounds still blast rock, but the ore is lost.")

## A brief arc of light from the muzzle to whatever the shot struck.
func _tracer(from: Vector3, to: Vector3, struck: bool) -> void:
	var length := from.distance_to(to)
	if length < .05 or not is_inside_tree():
		return
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = .018
	mesh.bottom_radius = .018
	mesh.height = length
	mesh.radial_segments = 6
	mesh.rings = 1
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(Console.MINT, .9)
	glow.emission_enabled = true
	glow.emission = Console.MINT
	glow.emission_energy_multiplier = 3.0
	mesh.material = glow
	beam.mesh = mesh
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var axis := (to - from) / length
	var side := axis.cross(Vector3.UP if absf(axis.y) < .95 else Vector3.RIGHT).normalized()
	beam.global_transform = Transform3D(Basis(side, axis, side.cross(axis)), (from + to) * .5)
	var spark := OmniLight3D.new()
	spark.light_color = Color("#ff9a6b") if struck else Console.MINT
	spark.light_energy = 2.2
	spark.omni_range = 3.5
	add_child(spark)
	spark.global_position = to - axis * .2
	var fade := beam.create_tween()
	fade.tween_property(glow, "albedo_color:a", 0.0, .09)
	fade.parallel().tween_property(spark, "light_energy", 0.0, .12)
	fade.tween_callback(beam.queue_free)
	fade.tween_callback(spark.queue_free)

func _pilot_hurt(amount: float) -> void:
	if not started or ui.screen != "play" or pilot.at_station() or suit.is_down():
		return
	var taken := suit.hurt(amount, economy)
	if taken <= 0.0:
		return
	ui.hurt_flash(clampf(taken / 20.0, .35, 1.0))
	pilot.add_shake(clampf(taken / 40.0, .12, .45))
	_sound("hurt")
	if suit.is_down():
		_knockout()
	else:
		ui.vitals(suit.integrity, suit.max_integrity(economy), fauna.underground_depth())

## The suit failed: a recovery drone carries the pilot home, and the hold loses
## a share of every carried ore. Credits, kits and the Skimrunner pod are kept.
func _knockout() -> void:
	wildlife.clear_all()
	fauna.clear_all()
	pick_contact = null
	_cancel_fuse()
	var lost := 0
	for ore in economy.cargo.keys():
		var carried := int(economy.cargo[ore])
		var dropped := floori(carried * KNOCKOUT_LOSS)
		lost += dropped
		if carried - dropped > 0:
			economy.cargo[ore] = carried - dropped
		else:
			economy.cargo.erase(ore)
	pilot.dock_station()
	_cut_in(1.2)
	_home()
	suit.repair(economy)
	_sound("deny")
	_notice("Suit failure. Recovery drone returned you to the station. " + ("Lost %d ore." % lost if lost > 0 else "Your cargo came through intact."))
	_save()

func _creature_killed(kind: String, base_bounty: int) -> void:
	var previous_level: int = economy.level
	var bounty := roundi(base_bounty * (1.0 + economy.stat("pistol_bounty")))
	economy.credits += bounty
	economy.lifetime_credits += bounty
	economy.gain_xp(bounty * 2)
	var line := "+%d cr · %s repelled" % [bounty, str(Fauna.KINDS[kind].name) if Fauna.KINDS.has(kind) else "Creature"]
	if previous_level != economy.level:
		line += "   ·   Reached level %d" % economy.level
	_notice(line)
	_sound("goal" if previous_level != economy.level else "sell")
	_update_instruments()

func _interact() -> void:
	if ui.screen != "play" or pilot.mode == "shuttle" or _station_terminal():
		return
	var mask := 1 | Spoil.LAYER if pilot.mode == "foot" else 1
	var hit: Dictionary = pilot.target_hit(economy.stat("reach") + 9.0,mask)
	if not hit.is_empty() and spoil.amount(hit.collider) > 0:
		_notice(spoil.collect(hit.collider,economy))
		_update_instruments()
		return
	if hit.is_empty():
		_notice("Point the scanner at a nearby rock face.")
	elif hit.collider.has_meta("site_id") and pilot.mode == "foot":
		_notice(journal.salvage(world,pilot.body_id,hit.collider,economy))
		_update_instruments()
	elif pilot.mode == "foot" and hit.collider is StaticBody3D and industry.open(self,hit.collider):
		return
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
	pilot.show_charge(slot == 1, not is_instance_valid(fuse_marker) and int(economy.items.get("dynamite",0)) > 0)
	pilot.show_pistol(_gun_drawn())
	var id: int = pilot.body_id
	var loc: String = "Orbital station" if pilot.at_station() else world.body_name(id)
	var tool: String = economy.tool_name() if slot == 0 else "%s ×%d" % [Plans.label(SLOTS[slot]) if slot >= 2 else SLOTS[slot].capitalize(), economy.items.get(SLOTS[slot],0)]
	var cue := "Mine with left click   ·   Tab opens skills"
	var building: bool = pilot.mode == "foot" and slot >= 2
	var plan := _plan(_target()) if building else {}
	if pilot.mode == "shuttle":
		tool = "Shuttle   ·   %.1f m/s" % pilot.velocity.length()
		cue = "M to plot a route or return to the station"
	elif pilot.mode == "hovercraft":
		tool = "Hovercraft   ·   %.1f m/s" % pilot.velocity.length()
		cue = "Space rise   ·   Ctrl descend   ·   X brake   ·   Click to cut   ·   V stow"
	elif pilot.grapple.attached:
		cue = "G release   ·   Space let go and jump"
	elif _gun_drawn():
		cue = "Left click fire   ·   R reload   ·   1 back to the pick"
		if pilot.at_station(): cue = "The arc pistol is locked on the station deck   ·   1 back to the pick"
	elif slot >= 2 and slot != 6:
		cue = "Aim at an open socket or clear footing   ·   Wheel switches kit" if plan.is_empty() else str(plan.get("snap_hint","Click to place   ·   R rotate   ·   E reclaim   ·   Wheel switches kit"))
	elif slot == 6:
		var route: int = extractors.route_for(turns)
		cue = "%s bore   ·   R change path   ·   Click to place" % extractors.ROUTES[route]
		if route == extractors.PIT:
			cue = "Open pit bore · %.0f m wide, ramps down behind the rig   ·   R change path   ·   Click to place" % (extractors.pit_width()*2.0)
		if plan.has("joined_socket"): cue = "%s · %s · Click to place" % [extractors.ROUTES[route],plan.snap_hint]
	elif pilot.at_station():
		cue = "Tab for station services   ·   B for construction kits"
	elif economy.level == 1 and economy.cargo_used() == 0 and (shift.hidden or shift.status == "complete"):
		cue = "Mine 8 ore, then claim First core sample in Contracts"
	if pilot.at_station():
		var hit: Dictionary = pilot.target_hit(5.0)
		if not hit.is_empty():
			match station.terminal_kind(hit.collider):
				"deploy": cue = "E to open the deployment console"
				"research": cue = "E to open the skill tree"
				"build": cue = "E to start building in a workshop bay"
	elif survey_on:
		loc += "   ·   %.1f%% cleared" % (world.progress(id)*100.0)
	var stock := "Level %d   ·   %d cr   ·   Cargo %d/%d" % [economy.level,economy.credits,economy.cargo_used(),economy.hold_capacity()]
	if _gun_drawn():
		tool = "Arc pistol   ·   reloading" if magazine.reloading() else "Arc pistol   ·   %d/%d" % [maxi(0, magazine.rounds), magazine.capacity(economy)]
	elif pilot.mode == "foot" and slot == 0 and economy.tool_energy_cost() > 0.0:
		tool += "   ·   Cell %d%%" % roundi(100.0 * economy.tool_energy / economy.stat("tool_capacity"))
	elif pilot.mode == "hovercraft" and economy.vehicle_load() > 0:
		tool += "   ·   Pod %d" % economy.vehicle_load()
	if pilot.mode == "foot" and not pilot.at_station():
		stock += "   ·   Jet %d%%" % roundi(pilot.fuel)
	if is_instance_valid(ui.section):
		ui.hud_fx.pin_target = Vector3.INF
		ui.section.visible = survey_on and not pilot.at_station() and pilot.mode != "shuttle" and not world.is_fractured(id)
		if ui.section.visible:
			var target := _dig_site(id)
			if target.is_finite():
				ui.hud_fx.pin_camera = pilot.camera
				ui.hud_fx.pin_target = world.center_of(id)+target
				ui.hud_fx.pin_name = Catalog.ORES[world.bodies[id].mineral_at(target)].name
			ui.section.pin = target
			ui.section.track(world.bodies[id],pilot.global_position-world.center_of(id),pilot.camera.global_basis)
	ui.metrics(loc, tool, stock, cue)
	ui.gauges(float(economy.cargo_used())/maxf(1.0,economy.hold_capacity()), pilot.fuel*.01, pilot.mode == "foot" and not pilot.at_station())
	var depth: float = fauna.underground_depth()
	ui.vitals(suit.integrity, suit.max_integrity(economy), depth)
	pilot.set_surroundings(depth,world.environment)
	_update_aim(plan)
	outposts.show_preview(plan)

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
func _update_aim(plan: Dictionary = {}) -> void:
	if pilot.mode == "shuttle":
		ui.aim("none")
		return
	if pilot.at_station():
		var near: Dictionary = pilot.target_hit(5.0)
		var kind: String = "" if near.is_empty() else station.terminal_kind(near.collider)
		var names := {"deploy":"Deployment console", "research":"Skill tree", "build":"Workshop bay"}
		if names.has(kind):
			ui.aim("use", names[kind])
		elif slot >= 2 and slot != 6:
			ui.aim("build" if not plan.is_empty() else "none")
		else:
			ui.aim("none")
		return
	if pilot.mode == "foot":
		var prey = fauna.aimed_creature(pilot.camera.global_position, -pilot.camera.global_basis.z, economy.stat("pistol_range"))
		if prey != null:
			ui.aim("creature", str(fauna.KINDS[prey.kind].name))
			return
	if _gun_drawn():
		ui.aim("none")
		return
	if pilot.mode == "foot" and spoil.has_piles():
		var near: Dictionary = pilot.target_hit(economy.stat("reach") + 9.0,1 | Spoil.LAYER)
		if not near.is_empty() and spoil.amount(near.collider) > 0:
			ui.aim("use","Right-click · collect %d loose ore" % spoil.amount(near.collider))
			return
	if slot >= 2:
		ui.aim("build" if not plan.is_empty() else "none")
		return
	var hit := _target()
	if hit.is_empty():
		ui.aim("none")
		return
	if not hit.collider.has_meta("solar_body"):
		if hit.collider.has_meta("site_id"):
			ui.aim("use","Right click · Survey site")
			return
		var kit := str(hit.collider.get_meta("kit",""))
		if kit in Plans.MACHINES or kit in Plans.SERVICES:
			ui.aim("use","Right click · "+Plans.label(kit))
		else:
			ui.aim("use" if hit.collider.has_meta("solar_bore") or kit in ["door","shutter"] else "none")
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
	if DisplayServer.get_name() == "headless":
		return
	var terrain: Body = world.bodies[body]
	var stone := _ore_color("stone",body)
	var gravity: Vector3 = world.gravity_at(point)
	var fx := preload("res://solar/pilot/fieldworks/impact_fx.gd")
	var breaks: Dictionary = fx.profile(body,removed)
	var fragments := preload("res://solar/pilot/fieldworks/cut_debris.gd").new()
	fragments.scatter(terrain,point,normal,gravity,removed,stone,blast,breaks)
	_dust(terrain,point,normal,breaks.get("tint",stone),(1.65 if blast else .82)*float(breaks.dust))
	var pick: bool = pilot.mode == "foot" and economy.tool_id() in ["pick","alloy_pick"]
	if breaks.sparks and (pick or blast):
		fx.sparks(terrain,point,normal,gravity,blast)
	fx.scar(terrain,point,normal,float(economy.stat("radius")),stone)
	if blast or "drill" in economy.tool_id():
		var flash := OmniLight3D.new()
		flash.light_color = Color("#ffac56") if blast else Color("#ffe2a2")
		flash.light_energy = 6.0 if blast else .76
		flash.omni_range = 7.0 if blast else 3.2
		terrain.add_child(flash)
		flash.global_position = point + normal*.24
		var decay := flash.create_tween()
		decay.tween_property(flash,"light_energy",0.0,.23 if blast else .095).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		decay.tween_callback(flash.queue_free)

func _dust(terrain: Body, point: Vector3, normal: Vector3, tint: Color, size_scale: float) -> void:
	# A slow puff of rock flour that hangs in low gravity after the chips fly.
	var puff := CPUParticles3D.new()
	puff.emitting = false
	puff.one_shot = true
	puff.amount = 14
	puff.local_coords = true
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.emission_sphere_radius = .19*size_scale
	puff.angle_min = 0.0
	puff.angle_max = 360.0
	puff.angular_velocity_min = -65.0
	puff.angular_velocity_max = 65.0
	puff.lifetime = 1.17
	puff.explosiveness = 1.0
	puff.preprocess = .035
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
	fade.max_value = 2.0
	fade.add_point(Vector2(0,.32))
	fade.add_point(Vector2(.25,1))
	fade.add_point(Vector2(1,1.6))
	puff.scale_amount_curve = fade
	var ramp := Gradient.new()
	ramp.set_color(0,Color(tint.lightened(.08),.23))
	ramp.add_point(.24,Color(tint,.16))
	ramp.set_color(1,Color(tint,0))
	puff.color_ramp = ramp
	puff.mesh = _dust_billboard()
	terrain.add_child(puff)
	puff.global_position = point + normal*.15
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


var _dust_quad: QuadMesh
func _dust_billboard() -> QuadMesh:
	if _dust_quad:
		return _dust_quad
	# Ink the grain into a shared radial alpha mask. Each puff rotates it
	# independently, leaving space between the chips to see the next cut.
	var mask := Image.create(64,64,false,Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = .085
	noise.fractal_octaves = 3
	for y in 64:
		for x in 64:
			var edge := Vector2(x-31.5,y-31.5).length()/31.5
			var grain := noise.get_noise_2d(x,y)
			var opacity := (1.0-smoothstep(.08,1.0,edge))*clampf(.64+grain*.93,0.0,1.0)
			mask.set_pixel(x,y,Color(1,1,1,opacity))
	mask.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(.86,.80,.75,.72)
	mat.albedo_texture = ImageTexture.create_from_image(mask)
	_dust_quad = QuadMesh.new()
	_dust_quad.size = Vector2(.49,.49)
	_dust_quad.material = mat
	return _dust_quad

func _mode_changed(value: String) -> void:
	economy.vehicle_access = value == "hovercraft"
	if value == "shuttle":
		wildlife.clear_all()
		fauna.clear_all()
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

## The last world has given way: the campaign's ending starts here. Later
## systems (music) hook in at this one place.
func _begin_finale() -> void:
	finale_pending = true
	score.set_context("finale")

## The soundtrack follows the screen and where the pilot is. Overlays (pause,
## settings, handbook, library) keep whatever was playing.
func _update_music() -> void:
	score.set_world(pilot.body_id)
	score.set_threat(fauna.threat() if ui.screen == "play" else 0.0)
	score.set_context(_music_place())

func _music_place() -> String:
	if not started:
		return "title"
	match ui.screen:
		"complete": return "finale"
		"breakup": return "finale" if finale_pending else "flight"
		"station": return "station"
		# Desk and industry menus opened in the field keep the field music.
		"desk", "industry": return "station" if pilot.at_station() else ""
		"chart": return "station" if pilot.at_station() else "flight"
		"play":
			if pilot.at_station(): return "station"
			if pilot.mode == "shuttle": return "flight"
			# Hysteresis keeps the score from flapping at a cave mouth.
			var depth: float = fauna.underground_depth()
			if deep_music and depth < DEEP_MUSIC_LEAVE:
				deep_music = false
			elif not deep_music and depth > DEEP_MUSIC_ENTER:
				deep_music = true
			return "deep" if deep_music else "surface"
	return ""

func _play_breakup(id: int) -> void:
	_stop_breakup()
	pilot.set_active(false)
	ui.breakup(world.body_name(id), finale_pending)
	orbit.make_current()
	var sequence := Breakup.new()
	sequence.name = "CoreBreakup"
	breakup = sequence
	add_child(sequence)
	sequence.finished.connect(_breakup_done.bind(sequence, id))
	sequence.play(world, id, orbit)

## End a running sequence without its follow-up page (leaving the chart, loading).
func _stop_breakup() -> void:
	var running := breakup
	breakup = null
	if is_instance_valid(running):
		running.skip()

func _breakup_done(sequence: Node3D, id: int) -> void:
	if sequence != breakup:
		return
	breakup = null
	if ui.screen != "breakup":
		return
	if finale_pending:
		_show_expedition_complete()
	else:
		_draw_chart()
		_notice("%s fractured. Debris field recorded." % world.body_name(id))

## The once-per-expedition summary after the last breakup.
func _show_expedition_complete() -> void:
	finale_pending = false
	finale_seen = true
	_show_record("station" if pilot.at_station() else "play")
	_sound("goal")
	_save()

func _show_record(origin: String) -> void:
	record_origin = origin
	pilot.set_active(false)
	orbit.make_current()
	ui.expedition_complete(_expedition_stats())
	_update_orbit()

func _expedition_stats() -> Dictionary:
	var total := 0.0
	for i in world.body_count():
		total += excavated[i] if excavated[i] >= 0.0 else float(world.progress(i))
	return {"name": library.display_name(expedition_id) if not expedition_id.is_empty() else "",
		"play_seconds": play_seconds, "worlds": _fractured_count(), "world_total": world.body_count(),
		"terrain_removed": total / maxf(1.0, float(world.body_count())) * 100.0,
		"credits_earned": int(economy.lifetime_credits), "credits": int(economy.credits),
		"research": int(economy.research_count()), "creatures": int(fauna.kills), "level": int(economy.level)}

func snapshot() -> Dictionary:
	return {"version":4 if world.layout_version >= 3 else 3, "shift":shift.serialize(), "world":world.serialize(), "economy":economy.serialize(), "pilot":pilot.serialize(),
		"structures":outposts.serialize(), "extractors":extractors.serialize(), "freight":outposts.network.serialize(),
		"spoil":spoil.serialize(), "cores":core_seen.duplicate(), "survey":survey_on, "dig_sites":dig_sites.duplicate(), "slot_kind":SLOTS[slot],
		"journal":journal.serialize(), "suit":suit.serialize(), "fauna_kills":fauna.kills, "finale_seen":finale_seen, "excavated":excavated.duplicate()}

func _load_state(data: Dictionary) -> void:
	pick_contact = null
	_stop_breakup()
	_cancel_fuse()
	wildlife.clear_all()
	world.restore(data.world)
	journal.restore(data.get("journal",{}),world)
	economy.set_layout(world.layout_version)
	dig_sites.clear()
	var marks: Variant = data.get("dig_sites",{})
	if marks is Dictionary:
		for id in marks:
			if not id is int or id < 0 or id >= world.body_count() or world.is_fractured(id): continue
			var p: Variant = marks[id]
			if p is Vector3 and p.is_finite() and p.length() <= world.radius_of(id)+5.0 and world.bodies[id]._sample(p) >= Body.ISO:
				dig_sites[id] = p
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
	outposts.network.restore(data.get("freight",{}))
	spoil.restore(world,data.get("spoil",[]))
	pilot.set_stats(economy)
	pilot.restore(data.pilot)
	economy.vehicle_access = pilot.mode == "hovercraft"
	wildlife.clear_all()
	fauna.clear_all()
	var killed: Variant = data.get("fauna_kills", 0)
	fauna.kills = maxi(0, int(killed)) if (killed is int or killed is float) else 0
	var worn: Variant = data.get("suit", {})
	suit.restore(worn if worn is Dictionary else {})
	suit.tick(0.0, economy)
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
	finale_seen = data.get("finale_seen",false) == true
	finale_pending = false
	excavated.fill(-1.0)
	var dug: Variant = data.get("excavated",[])
	if dug is Array:
		for i in mini(excavated.size(),dug.size()):
			# Only a breakup freezes this value. Intact planets must keep reading
			# the live density, including saves where -1 was clamped to zero.
			if not world.is_fractured(i): continue
			var share: Variant = dug[i]
			if share is float or share is int: excavated[i] = clampf(float(share),0.0,1.0)
	if data.has("slot_kind"):
		slot = maxi(0,SLOTS.find(data.slot_kind))
	else:
		# The former pipe slot followed the belt. Older later slots shift down by one.
		var old_slot := int(data.get("slot",0))
		slot = clampi(old_slot - int(old_slot > SLOTS.find("belt")), 0, SLOTS.size()-1)
	if pilot.mode == "hovercraft": slot = 0
	_reset_equipment()

func _reset_equipment() -> void:
	armed = false
	pistol_left = 0.0
	magazine.rounds = -1
	magazine.reload_left = 0.0

func _conveyor_trial() -> void:
	var data: Dictionary = preload("res://solar/industry/conveyor_trial.gd").expedition()
	var id := ""
	if use_saves:
		id = library.create("Vesper conveyor trial", data)
		if id.is_empty() or not library.select(id):
			_notice("Could not open the conveyor trial. Check available save storage.")
			return
	_load_state(data)
	expedition_id = id
	play_seconds = 0.0
	autosave_left = 12.0
	has_save = use_saves
	fresh_system = false
	station_introduction = false
	turns = 0
	strike_left = 0.0
	latched = false
	_play()
	_notice("Follow a rock from the bore to the stockpile. Right-click the stockpile to collect it.")

func _new_expedition() -> void:
	_stop_breakup()
	var previous := snapshot()
	dig_sites.clear()
	spoil.restore(world,[])
	journal.clear()
	var veteran: bool = shift.status == "complete" or shift.hidden
	wildlife.clear_all()
	fauna.clear_all()
	if not fresh_system:
		var next_seed := randi_range(1,2000000000)
		world.regenerate(next_seed if next_seed != world.expedition_seed else next_seed + 1)
	fresh_system = false
	outposts.restore([])
	economy = Progression.new()
	shift = FirstShift.new()
	shift.hidden = veteran
	extractors.restore([])
	outposts.network.restore({})
	extractors.setup(world,economy)
	economy.set_world_count(world.body_count())
	economy.set_layout(world.layout_version)
	ui.eco = economy
	fauna.kills = 0
	suit.restore({})
	suit.tick(0.0, economy)
	pilot.set_stats(economy)
	pilot.configure(world)
	pilot.dock_station()
	core_seen.fill(false)
	excavated.fill(-1.0)
	finale_seen = false
	finale_pending = false
	slot = 0
	_reset_equipment()
	survey_on = true
	turns = 0
	strike_left = 0
	latched = false
	_remember_routes()
	var id := library.create("",snapshot()) if use_saves else ""
	if use_saves and id.is_empty():
		_load_state(previous)
		_notice("Could not create the expedition. Check available storage.")
		return
	expedition_id = id
	play_seconds = 0.0
	autosave_left = 12.0
	if use_saves: library.select(id)
	has_save = use_saves
	_home()

func _show_library() -> void:
	pilot.set_active(false)
	extractors.set_active(false)
	SaveBrowser.show(ui,library,library_archived,library_selected,expedition_id)

func _switch_state(id: String, point := "") -> bool:
	var previous := library.read_state(id) if not point.is_empty() else {}
	var loaded := library.read_state(id,point)
	if loaded.is_empty():
		return false
	if not previous.is_empty() and previous.data != loaded.data:
		if not library.save(id,previous.data,previous.preview.seconds,true,"Before checkpoint restore"):
			return false
	if not library.select(id): return false
	_load_state(loaded.data)
	expedition_id = id
	play_seconds = loaded.preview.seconds
	autosave_left = 12.0
	has_save = true
	turns = 0
	latched = false
	strike_left = 0.0
	return true

func _open_expedition(id: String, point := "") -> void:
	if not _switch_state(id,point):
		_notice("This save could not be opened. Other expeditions are available.")
		return
	_resume()

func _save() -> bool:
	if not use_saves or not started:
		return true
	if expedition_id.is_empty():
		expedition_id = library.create("",snapshot())
		if not expedition_id.is_empty(): library.select(expedition_id)
	if expedition_id.is_empty() or not library.save(expedition_id,snapshot(),play_seconds):
		_notice("Could not save this expedition. Check available storage.")
		return false
	has_save = true
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and manages_window_quit:
		if _save(): get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED and started:
		_save()

func _exit_tree() -> void:
	if manages_window_quit:
		get_tree().auto_accept_quit = previous_quit_policy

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
