extends Control
## Interface for station departures, field instruments, research and the live orbital chart.
signal command(action: String, argument: String)
const SkillMap = preload("res://solar/ui/skill_map.gd")
const HudFx = preload("res://solar/ui/hud_fx.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Ink = preload("res://solar/ui/field_ink.gd")
const SurveyPaper = preload("res://solar/ui/survey_paper.gd")
const SurveyGlyph = preload("res://solar/ui/survey_glyph.gd")
const FieldButton = preload("res://solar/ui/field_button.gd")
const GeologicalSection = preload("res://solar/ui/geological_section.gd")
const FieldPlate = preload("res://solar/ui/field_plate.gd")
const HeadingStrip = preload("res://solar/ui/heading_strip.gd")
const Facts = preload("res://solar/ui/item_facts.gd")
const SkillIndex = preload("res://solar/ui/skill_index.gd")
const INK := Ink.INK
const CARD := Ink.PLATE
const TEXT := Ink.PAPER
const MUTED := Ink.QUIET
const MINT := Ink.ICE
const AMBER := Ink.COPPER
const BORDER := Ink.LINE
const WARN := Color("#ff8a6b")
const HOVER_PLATE := Color("#21474f")
const Settings = preload("res://solar/ui/settings.gd")
const TABS := {"research":"Skill tree", "craft":"Workshop", "market":"Market", "contracts":"Contracts"}
var eco
var world
var screen := ""
var tab := "research"
var title_face: SystemFont
var body_face: SystemFont
var readout_face: SystemFont
var caption_face: FontVariation
var page_motion: Tween
var hud_loc: Label
var hud_tool: Label
var hud_status: PanelContainer
var hud_cells: HBoxContainer
var _cell_values: Array[Label] = []
var hud_heading
var hud_suit_row: HBoxContainer
var hud_suit_caption: Label
var hud_depth_row: HBoxContainer
var _suit_share := 1.0
var _hud_clock := 0.0
var hud_use: Label
var hud_cargo: ProgressBar
var hud_integrity: ProgressBar
var hud_suit: Label
var hud_depth: Label
var hud_fx
var _cargo_shown := 0.0
var toast_label: Label
var toast_left := 0.0
var list_scroll: ScrollContainer
var orbit_tags: Array[Button] = []
var tree_map
var inspector: VBoxContainer
var branch_buttons := {}
var tree_scale: Label
var later_button: Button
var chosen_group := "Mining Tools"
var chosen_department := ""
## "tree", "ready" or "search": what the skill tree shows left of the inspector.
var research_view := "tree"
var search_text := ""
var search_box: LineEdit
var research_left: VBoxContainer
var department_buttons := {}
var skill_cards := {}
var contract_series := "Survey"
var chosen_skill := ""
var show_later := false
var tree_view := {}
var market_mode := "sell"
var work_mode := "Equipment"
var recipe_to_show := ""
var chart_sidebar: PanelContainer
var section: GeologicalSection
var clear_site: Button
var section_progress: Label
var chart_routes: Array[Button] = []
var route_hint: Label
var globe_name: Label
var globe_progress: Label
var globe_index := 0
var port_target := 0
var game_clock := 0.0
var port_progress: ProgressBar
var port_fraction: Label
var settings_values: Dictionary = Settings.DEFAULTS.duplicate()
var settings_tab := "controls"
var complete_stats: Dictionary = {}
## The row whose facts the workshop or market inspector shows, per tab.
var inspected := {"craft": "", "market": ""}
var fact_box: VBoxContainer
var catalog_fact_scroll: ScrollContainer
var row_panels := {}
var guide := {}
var guide_card: PanelContainer
var guide_label: Label
var guide_title: Label
var guide_text: Label

func configure(state, system) -> void:
	eco = state
	world = system
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_face = SystemFont.new()
	title_face.font_names = PackedStringArray(["Barlow Semi Condensed", "Bahnschrift SemiCondensed", "Bahnschrift", "Arial"])
	title_face.font_weight = 700
	body_face = SystemFont.new()
	body_face.font_names = PackedStringArray(["Inter", "Bahnschrift", "Segoe UI", "Arial"])
	var ui_theme := Theme.new()
	ui_theme.default_font = body_face
	ui_theme.default_font_size = 16
	theme = ui_theme
	readout_face = SystemFont.new()
	readout_face.font_names = PackedStringArray(["IBM Plex Mono","Consolas","DejaVu Sans Mono","monospace"])
	caption_face = FontVariation.new()
	caption_face.base_font = readout_face
	caption_face.spacing_glyph = 2
	var edit_style := _style(Ink.INK,BORDER)
	var edit_focus := _style(Ink.INK,MINT)
	ui_theme.set_stylebox("normal","LineEdit",edit_style)
	ui_theme.set_stylebox("focus","LineEdit",edit_focus)
	ui_theme.set_color("font_color","LineEdit",TEXT)
	ui_theme.set_color("font_placeholder_color","LineEdit",MUTED)
	# Sliders: a thin ruled track, ice fill and a copper grip.
	var track := _style(BORDER,BORDER,0,2)
	var track_fill := _style(MINT,MINT,0,2)
	var track_hot := _style(AMBER,AMBER,0,2)
	ui_theme.set_stylebox("slider","HSlider",track)
	ui_theme.set_stylebox("grabber_area","HSlider",track_fill)
	ui_theme.set_stylebox("grabber_area_highlight","HSlider",track_hot)
	ui_theme.set_icon("grabber","HSlider",_grip_icon(AMBER))
	ui_theme.set_icon("grabber_highlight","HSlider",_grip_icon(Ink.SUN))
	for scrollbar in ["VScrollBar","HScrollBar"]:
		ui_theme.set_stylebox("scroll",scrollbar,_style(INK,INK,3,3))
		ui_theme.set_stylebox("grabber",scrollbar,_style(BORDER,BORDER,3,3))
		ui_theme.set_stylebox("grabber_highlight",scrollbar,_style(MINT,MINT,3,3))

## A small square grip with a dark core, drawn once for the slider theme.
static func _grip_icon(tint: Color) -> ImageTexture:
	var image := Image.create(14,14,false,Image.FORMAT_RGBA8)
	for x in 14:
		for y in 14:
			var edge := x in [0,13] or y in [0,13]
			var core := absi(x-6) <= 1 and absi(y-6) <= 1 or absi(x-7) <= 1 and absi(y-7) <= 1
			image.set_pixel(x,y,Color(Ink.INK) if edge else (Color(Ink.INK) if core else tint))
	return ImageTexture.create_from_image(image)

func _clear(page: String) -> void:
	if is_instance_valid(tree_map):
		tree_view = tree_map.get_view_state()
		chosen_group = tree_map.group
		chosen_skill = tree_map.selected
		show_later = tree_map.preview_all
	tree_map = null
	search_box = null
	research_left = null
	skill_cards.clear()
	department_buttons.clear()
	hud_fx = null
	hud_cargo = null
	hud_integrity = null
	hud_heading = null
	hud_status = null
	hud_cells = null
	_cell_values.clear()
	_suit_share = 1.0
	list_scroll = null
	toast_label = null
	guide_card = null
	chart_sidebar = null
	section = null
	clear_site = null
	section_progress = null
	route_hint = null
	chart_routes.clear()
	globe_name = null
	globe_progress = null
	port_progress = null
	port_fraction = null
	fact_box = null
	catalog_fact_scroll = null
	row_panels.clear()
	orbit_tags.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var changed := page != screen
	screen = page
	if page_motion:
		page_motion.kill()
	modulate.a = 1.0
	if changed and page != "play" and is_inside_tree():
		modulate.a = 0.35
		page_motion = create_tween()
		page_motion.tween_property(self,"modulate:a",1.0,.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _style(color: Color, outline: Color, horizontal := 13, vertical := 8) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = color
	result.border_color = outline
	result.set_border_width_all(1)
	result.set_corner_radius_all(2)
	result.content_margin_left = horizontal
	result.content_margin_right = horizontal
	result.content_margin_top = vertical
	result.content_margin_bottom = vertical
	return result

func _txt(container: Control, caption: String, pt := 16, color := TEXT, bold := false, wrap := false) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_override("font",title_face if bold else body_face)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	container.add_child(label)
	return label

func _button_style(b: Button, primary := false, compact := false) -> void:
	b.set_meta("primary", primary)
	b.set_meta("compact", compact)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font",body_face)
	b.add_theme_font_size_override("font_size",15 if compact else 17)
	var x := 12 if compact else 17
	var y := 5 if compact else 9
	# One scheme for every button: hover lightens the same family and rings it,
	# pressing darkens it. Copper stays reserved for the primary action.
	var normal := _style(AMBER if primary else CARD,AMBER if primary else BORDER,x,y)
	var hover := _style(Ink.SUN if primary else HOVER_PLATE,Ink.SUN if primary else MINT,x,y)
	var pressed := _style(AMBER.darkened(.18) if primary else INK,AMBER if primary else MINT,x,y)
	if b is FieldButton and b.menu_entry:
		for state in [normal,hover,pressed]:
			state.content_margin_right = 43
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",pressed)
	b.add_theme_stylebox_override("disabled",_style(Ink.PANEL,BORDER,x,y))
	var focus := _style(Color.TRANSPARENT,MINT)
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_color_override("font_color",INK if primary else TEXT)
	b.add_theme_color_override("font_hover_color",INK if primary else TEXT)
	b.add_theme_color_override("font_pressed_color",INK if primary else MINT)
	b.add_theme_color_override("font_focus_color",INK if primary else TEXT)
	b.add_theme_color_override("font_hover_pressed_color",INK if primary else MINT)
	b.add_theme_color_override("font_disabled_color",MUTED)

func _readout(parent: Control, caption: String, pt := 13, tint := MINT) -> Label:
	var label := _txt(parent,caption,pt,tint)
	label.add_theme_font_override("font",readout_face)
	return label

func _glyph(parent: Control, kind: String, side: int, tint := MINT, bearing := -0.35) -> Control:
	var icon := SurveyGlyph.new()
	icon.kind = kind
	icon.tint = tint
	icon.bearing = bearing
	icon.custom_minimum_size = Vector2.ONE*side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(icon)
	return icon

func _entry(parent: Control, caption: String, action: String, argument := "", primary := false) -> Button:
	var button: Button = _cmd(parent,caption,action,argument,primary)
	button.set("menu_entry",true)
	_button_style(button,primary)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 43
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.tooltip_text = caption
	return button

func _act(parent: Control, caption: String, callback: Callable, primary := false, compact := false) -> Button:
	var b := FieldButton.new()
	b.text = caption
	_button_style(b,primary,compact)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _cmd(parent: Control, caption: String, action: String, argument := "", primary := false, compact := false) -> Button:
	return _act(parent,caption,func(): command.emit(action,argument),primary,compact)

func _row(parent: Control, gap := 8) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",gap)
	parent.add_child(row)
	return row

func _stack(parent: Control, gap := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation",gap)
	parent.add_child(v)
	return v

func _flex(parent: Control) -> Control:
	var pad := Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pad)
	return pad

func _spacer(height: float) -> Control:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.custom_minimum_size.y = height
	return gap

func _rule(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = BORDER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.custom_minimum_size.y = 1
	parent.add_child(line)

func _anchor(node: Control, anchors: Vector4, margins: Vector4) -> void:
	node.anchor_left=anchors.x
	node.anchor_top=anchors.y
	node.anchor_right=anchors.z
	node.anchor_bottom=anchors.w
	node.offset_left=margins.x
	node.offset_top=margins.y
	node.offset_right=margins.z
	node.offset_bottom=margins.w

func _slide_in(frame: Control) -> void:
	var left := frame.offset_left
	var right := frame.offset_right
	frame.offset_left -= 12
	frame.offset_right -= 12
	var opening := frame.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	opening.tween_property(frame,"offset_left",left,.23)
	opening.tween_property(frame,"offset_right",right,.23)

func _panel(parent: Control, opaque := true, padding := 16) -> PanelContainer:
	var panel := PanelContainer.new()
	var surface := _style(Ink.PANEL if opaque else Color(INK,.91),BORDER,padding,padding)
	surface.border_width_top = 2
	panel.add_theme_stylebox_override("panel",surface)
	parent.add_child(panel)
	return panel

func _page_parent() -> VBoxContainer:
	var backdrop := SurveyPaper.new()
	add_child(backdrop)
	var frame := _stack(self,12)
	_anchor(frame,Vector4(0,0,1,1),Vector4(36,28,-36,-28))
	return frame

func _gradient() -> void:
	var shade := TextureRect.new()
	var ramp := Gradient.new()
	ramp.set_color(0,Color(INK,.98))
	ramp.set_color(1,Color(INK,.02))
	ramp.add_point(.32,Color(INK,.95))
	ramp.add_point(.58,Color(INK,.48))
	ramp.add_point(.76,Color(INK,.06))
	var tex := GradientTexture2D.new()
	tex.gradient = ramp
	tex.fill_to = Vector2(1,0)
	shade.texture = tex
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var marks := SurveyPaper.new()
	marks.camera_view = true
	add_child(marks)

static func supports_quit() -> bool:
	return OS.get_name() in ["Windows","macOS","Linux","FreeBSD","NetBSD","OpenBSD","BSD"]

func title(has_save: bool, expedition_name := "") -> void:
	_clear("title")
	_gradient()
	var v := _stack(self,9)
	_anchor(v,Vector4(0,.5,0,.5),Vector4(62,-270 if has_save else -238,478,260))
	_slide_in(v)
	var mast := _row(v,10)
	_glyph(mast,"insignia",38)
	_readout(mast,"S O L A R   F R O N T I E R",14,MINT)
	var logo := _stack(v,-23)
	var face := FontVariation.new()
	face.base_font = title_face
	face.spacing_glyph = 3
	for word in ["PLANET","KILLER"]:
		var line := _txt(logo,word,102,TEXT if word == "PLANET" else AMBER,true)
		line.add_theme_font_override("font",face)
	v.add_child(_spacer(3))
	if has_save:
		var resume := _entry(v,"Continue · " + expedition_name if not expedition_name.is_empty() else "Continue expedition","play","",true)
		resume.custom_minimum_size.y = 48
		var status := _row(v)
		_readout(status,"LV %d   /   %s   /   %d cr" % [eco.level,_played(game_clock),eco.credits],13,MUTED)
		_flex(status)
		var save := _cmd(status,"Create manual save point","checkpoint","",false,true)
		save.tooltip_text = "Add a restore point to this expedition."
		var journeys := _row(v,8)
		for pair in [["New expedition","restart"],["Load expedition","library"]]:
			_cmd(journeys,pair[0],pair[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_entry(v,"New expedition","restart","",true)
		_entry(v,"Load expedition","library")
	v.add_child(_spacer(4))
	_rule(v)
	var modes := _row(v,8)
	var trial := _cmd(modes,"New conveyor trial","conveyor_trial")
	trial.tooltip_text = "Start beside a working bore and conveyor line on Vesper in a separate save."
	trial.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd(modes,"Original quarry","legacy").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var system := _row(v,8)
	for pair in [["Settings","settings"],["Controls","help"],["Exit game","quit"]]:
		if pair[1] == "quit" and not supports_quit(): continue
		_cmd(system,pair[0],pair[1], "",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var route := _stack(self,7)
	_anchor(route,Vector4(.71,1,.71,1),Vector4(-179,-119,179,-35))
	var strip := _row(route,11)
	var back := _cmd(strip,"‹","browse","-1")
	back.tooltip_text = "Previous world"
	var text := _stack(strip,2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	globe_name = _txt(text,"",23,TEXT,true)
	globe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	globe_progress = _readout(text,"",13,MINT)
	globe_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var next := _cmd(strip,"›","browse","1")
	next.tooltip_text = "Next world"
	for b in [back,next]:
		b.add_theme_font_size_override("font_size",24)
		b.custom_minimum_size.x = 48
	_cmd(route,"Star chart","chart","",false,true)
	show_globe(globe_index)
	var build := _readout(self,"BUILD  " + str(ProjectSettings.get_setting("application/config/version")),13,MUTED)
	_anchor(build,Vector4(0,1,0,1),Vector4(62,-34,370,-15))
	_toasts()


func show_globe(index: int) -> void:
	globe_index = posmod(index,world.body_count())
	globe_name.text = world.body_name(globe_index)
	var status := "%.1f%% excavated" % (world.progress(globe_index)*100.0)
	if world.is_fractured(globe_index):
		status = "Debris field"
	elif not world.can_land(globe_index):
		status = "Locked"
	globe_progress.text = "%02d / %02d    %s" % [globe_index+1,world.body_count(),status]


func station_home() -> void:
	_clear("station")
	_gradient()
	var v := _stack(self,10)
	_anchor(v,Vector4(0,.5,0,.5),Vector4(54,-255,488,264))
	_slide_in(v)
	var head := _row(v,9)
	_glyph(head,"insignia",34)
	_caption(head,"ORBITAL STATION",MINT)
	_flex(head)
	_readout(head,"LV %d   /   %d cr" % [eco.level,eco.credits],14,TEXT)
	port_target = 0
	for i in world.body_count():
		if world.can_land(i) and not world.is_fractured(i):
			port_target = i
	var destination: String = world.body_name(port_target)
	if world.can_land(port_target) and not world.is_fractured(port_target):
		_txt(v,destination,56,TEXT,true)
		_txt(v,world.geology(port_target),17,TEXT,false,true)
		var summary := _row(v,6)
		_caption(summary,"EXCAVATION")
		_flex(summary)
		port_fraction = _readout(summary,"",14,MINT)
		port_progress = _gauge(v,5)
		refresh_port()
		_entry(v,"Deploy to %s" % destination,"deploy",str(port_target),true)
	else:
		_txt(v,"Survey complete",36,TEXT,true)
		_txt(v,"Explore the debris fields from your shuttle.",18,MUTED,false,true)
		if _all_fractured():
			_cmd(v,"Expedition record","record","",false,true)
	var routes := _row(v,8)
	for pair in [["Board shuttle","launch"],["Star chart","chart"]]:
		_cmd(routes,pair[0],pair[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rule(v)
	var services := GridContainer.new()
	services.columns = 2
	services.add_theme_constant_override("v_separation",7)
	services.add_theme_constant_override("h_separation",8)
	v.add_child(services)
	for topic in TABS:
		_cmd(services,TABS[topic],"tab",topic).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for pair in [["Build on station","build"],["Walk the deck","close"]]:
		_cmd(services,pair[0],pair[1]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ports := _row(v,6)
	for pair in [["Expeditions","library"],["Controls","help"],["Main menu","title"]]:
		_cmd(ports,pair[0],pair[1],"",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_card()
	_toasts()


func refresh_port() -> void:
	if not is_instance_valid(port_progress): return
	var cleared: float = world.progress(port_target)
	port_progress.value = cleared
	var next := port_target+1
	var unlock := ""
	if next < world.body_count() and not world.can_land(next):
		unlock = "   /   %d%% for %s" % [roundi(world.route_threshold(port_target)*100.0), world.body_name(next)]
	port_fraction.text = "%.1f%%%s" % [cleared*100.0,unlock]


## A translucent ruled instrument card for the field HUD.
func _plate(anchors: Vector4, margins: Vector4, padding_x := 12, padding_y := 9) -> PanelContainer:
	var plate := FieldPlate.new(padding_x, padding_y)
	add_child(plate)
	_anchor(plate, anchors, margins)
	return plate

## A small spaced-caps caption in the readout face: the name of an instrument reading.
func _caption(parent: Control, caption: String, tint := MUTED) -> Label:
	var label := _txt(parent, caption, 11, tint)
	label.add_theme_font_override("font", caption_face)
	return label

func _gauge(parent: Control, height: float, width := 0.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, height)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.max_value = 1.0
	var trough := StyleBoxFlat.new()
	trough.bg_color = Color(BORDER, .55)
	trough.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = MINT
	fill.set_corner_radius_all(1)
	bar.add_theme_stylebox_override("background", trough)
	bar.add_theme_stylebox_override("fill", fill)
	parent.add_child(bar)
	return bar

func play() -> void:
	_clear("play")
	# Location card, top left: where the pilot is and what is in hand.
	var left := _plate(Vector4(0,0,0,0), Vector4(18,16,18,16), 12, 8)
	left.custom_minimum_size.x = 250
	var instrument := _row(left, 10)
	_glyph(instrument, "insignia", 30)
	var lv := _stack(instrument, 0)
	hud_loc = _txt(lv, "", 17, MINT, true)
	hud_tool = _txt(lv, "", 13, TEXT)
	section = GeologicalSection.new()
	add_child(section)
	_anchor(section,Vector4.ZERO,Vector4(16,80,166,230))
	section.hide()
	# Heading tape, top centre, while the pilot stands on (or skims over) a world.
	hud_heading = HeadingStrip.new()
	hud_heading.font = readout_face
	add_child(hud_heading)
	_anchor(hud_heading, Vector4(.5,0,.5,0), Vector4(-150,16,150,60))
	hud_heading.visible = false
	# Status card, top right: numbered cells, then the hold and suit gauges.
	hud_status = _plate(Vector4(1,0,1,0), Vector4(-18,16,-18,16), 12, 9)
	hud_status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hud_status.custom_minimum_size.x = 268
	var rv := _stack(hud_status, 6)
	hud_cells = _row(rv, 0)
	_cell_values.clear()
	hud_cargo = _gauge(rv, 4)
	_rule(rv)
	var suit_row := _row(rv, 8)
	hud_suit_row = suit_row
	hud_suit_caption = _caption(suit_row, "SUIT")
	hud_suit_caption.custom_minimum_size.x = 44
	hud_integrity = _gauge(suit_row, 6, 140)
	hud_integrity.value = 1.0
	hud_suit = _readout(suit_row, "100", 12, TEXT)
	hud_suit.custom_minimum_size.x = 30
	hud_suit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var depth_row := _row(rv, 8)
	_caption(depth_row, "DEPTH", AMBER).custom_minimum_size.x = 44
	hud_depth = _readout(depth_row, "", 12, AMBER)
	hud_depth_row = depth_row
	depth_row.visible = false
	hud_fx = HudFx.new()
	hud_fx.font = body_face
	add_child(hud_fx)
	# Prompt card, bottom left: the local action, then the standing keys.
	var bottom := _plate(Vector4(0,1,0,1), Vector4(18,-18,520,-18), 12, 9)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var prompts := _stack(bottom, 6)
	hud_use = _txt(prompts, "", 15, TEXT, false, true)
	var keys := _row(prompts, 5)
	for pair in [["TAB","Menu"],["B","Build"],["M","Chart"],["N","Survey"],["F1","Controls"]]:
		var keycap := PanelContainer.new()
		keycap.add_theme_stylebox_override("panel", _style(Color(Ink.PLATE,.8), Color(MINT,.45), 5, 0))
		keys.add_child(keycap)
		_readout(keycap, pair[0], 11, MINT)
		_txt(keys, pair[1] + "   ", 13, MUTED)
	_guide_card()
	_toasts()

func metrics(loc: String, tool: String, stats: String, use: String) -> void:
	if screen == "play":
		hud_loc.text = loc
		hud_tool.text = tool
		hud_use.text = use
		_status_cells(stats)

## Lays out the status string ("Level 3   ·   120 cr   ·   Cargo 4/120") as captioned readout cells.
func _status_cells(stats: String) -> void:
	if not is_instance_valid(hud_cells):
		return
	var cells: Array[PackedStringArray] = []
	for part in stats.split("·"):
		var piece := part.strip_edges()
		if piece.is_empty():
			continue
		var at := piece.find(" ")
		if piece.ends_with(" cr"):
			cells.append(PackedStringArray(["CREDITS", piece]))
		elif at > 0 and piece.substr(0, at).is_valid_identifier():
			cells.append(PackedStringArray([piece.substr(0, at).to_upper(), piece.substr(at + 1)]))
		else:
			cells.append(PackedStringArray(["", piece]))
	if cells.size() != _cell_values.size():
		for child in hud_cells.get_children():
			hud_cells.remove_child(child)
			child.queue_free()
		_cell_values.clear()
		for i in cells.size():
			if i > 0:
				var gap := VSeparator.new()
				var tick := StyleBoxLine.new()
				tick.color = Color(BORDER, .9)
				tick.vertical = true
				gap.add_theme_stylebox_override("separator", tick)
				gap.add_theme_constant_override("separation", 17)
				hud_cells.add_child(gap)
			var cell := _stack(hud_cells, 0)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_caption(cell, "")
			_cell_values.append(_readout(cell, "", 15, TEXT))
	for i in cells.size():
		var value: Label = _cell_values[i]
		var caption: Label = value.get_parent().get_child(0)
		caption.text = cells[i][0]
		value.text = cells[i][1]

## Cargo fill (0..1) for the status bar and jet fuel (0..1) for the reticle gauge.
func gauges(cargo: float, fuel: float, on_foot: bool) -> void:
	if screen != "play" or not is_instance_valid(hud_cargo):
		return
	hud_cargo.max_value = 1.0
	hud_cargo.value = cargo
	var fill: StyleBoxFlat = hud_cargo.get_theme_stylebox("fill")
	fill.bg_color = WARN if cargo >= .999 else (AMBER if cargo > .8 else MINT)
	hud_fx.fuel = fuel
	hud_fx.show_fuel = on_foot

## Suit integrity for the bar under cargo, and metres of rock overhead (0 hides the readout).
func vitals(integrity: float, maximum: float, depth: float) -> void:
	if screen != "play" or not is_instance_valid(hud_integrity):
		return
	var share := clampf(integrity / maxf(1.0, maximum), 0.0, 1.0)
	_suit_share = share
	hud_integrity.value = share
	var fill: StyleBoxFlat = hud_integrity.get_theme_stylebox("fill")
	fill.bg_color = WARN if share < .3 else (AMBER if share < .6 else MINT)
	hud_suit.text = "%d" % roundi(clampf(integrity, 0.0, maximum))
	hud_suit.add_theme_color_override("font_color", WARN if share < .3 else TEXT)
	hud_suit_caption.add_theme_color_override("font_color", WARN if share < .3 else MUTED)
	hud_depth_row.visible = depth > 0.0
	hud_depth.text = "%d m" % roundi(depth)

## Compass heading in degrees from the world's north pole; NAN hides the tape.
func heading(degrees: float) -> void:
	if screen != "play" or not is_instance_valid(hud_heading):
		return
	hud_heading.visible = not is_nan(degrees)
	if hud_heading.visible:
		hud_heading.heading = degrees

## A red edge vignette when the suit takes a hit. strength is 0..1.
func hurt_flash(strength := 1.0) -> void:
	if screen == "play" and is_instance_valid(hud_fx):
		hud_fx.hurt(strength)

## What the reticle is over: see HudFx.aim. The label names the ore or the action.
func aim(kind: String, label := "") -> void:
	if screen == "play" and is_instance_valid(hud_fx):
		hud_fx.aim = kind
		hud_fx.aim_label = label

func strike_feedback(pickups: Array) -> void:
	if screen != "play" or not is_instance_valid(hud_fx):
		return
	hud_fx.pulse(1.0)
	for p: Dictionary in pickups:
		hud_fx.pickup(p.text, p.color)
	if not pickups.is_empty() and is_instance_valid(hud_cargo):
		hud_cargo.pivot_offset = hud_cargo.size*0.5
		var t := hud_cargo.create_tween()
		hud_cargo.scale = Vector2(1.0,2.2)
		t.tween_property(hud_cargo,"scale",Vector2.ONE,.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _toasts() -> void:
	toast_label = _txt(self,"",17,AMBER,true,true)
	# Notices live on the left, clear of the guide card in the bottom-right corner.
	# In the field they stack above the prompt panel; on menus they sit in the bottom-left margin.
	if screen == "play":
		_anchor(toast_label,Vector4(0,1,0,1),Vector4(20,-160,528,-108))
	elif screen == "chart":
		_anchor(toast_label,Vector4(0,1,1,1),Vector4(400,-66,-26,-14))
	else:
		_anchor(toast_label,Vector4(0,1,0,1),Vector4(40,-66,560,-14))
	toast_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	# A notice strip: dark plate, copper rule, so it reads over bright copper ground too.
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color(INK,.8)
	strip.border_color = AMBER
	strip.border_width_left = 3
	strip.content_margin_left = 12
	strip.content_margin_right = 12
	strip.content_margin_top = 6
	strip.content_margin_bottom = 7
	toast_label.add_theme_stylebox_override("normal",strip)
	toast_label.add_theme_font_size_override("font_size",16)
	toast_label.visible = false

func message(line: String) -> void:
	if is_instance_valid(toast_label):
		toast_label.text = line
		toast_label.visible = not line.is_empty()
		toast_left = 4.5
		# A small lift-and-settle draws the eye without blocking the view.
		toast_label.pivot_offset = toast_label.size*0.5
		toast_label.scale = Vector2.ONE*1.08
		toast_label.create_tween().tween_property(toast_label,"scale",Vector2.ONE,.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## If the guide card has grown into the notice's corner, lift the notice above it.
func _keep_toast_clear() -> void:
	if not is_instance_valid(toast_label) or not is_instance_valid(guide_card) or not guide_card.visible:
		return
	var card := guide_card.get_global_rect()
	var notice := toast_label.get_global_rect()
	if notice.intersects(card):
		toast_label.offset_top -= notice.end.y - card.position.y + 8
		toast_label.offset_bottom -= notice.end.y - card.position.y + 8

func _process(delta: float) -> void:
	if screen == "play" and is_instance_valid(hud_integrity):
		# Under 30% the suit gauge breathes so the reading is caught at a glance.
		_hud_clock = fmod(_hud_clock + delta, TAU*10.0)
		if _suit_share < .3:
			var beat := .5 + .5*cos(_hud_clock*6.0)
			var fill: StyleBoxFlat = hud_integrity.get_theme_stylebox("fill")
			fill.bg_color = WARN.lerp(Color("#ffd2bf"), beat)
			hud_suit_row.modulate.a = .78 + .22*beat
		else:
			hud_suit_row.modulate.a = 1.0
	if toast_left > 0:
		_keep_toast_clear()
		toast_left -= delta
		if is_instance_valid(toast_label):
			toast_label.modulate.a = clampf(toast_left/0.6,0.0,1.0)
		if toast_left <= 0 and is_instance_valid(toast_label):
			toast_label.text = ""
			toast_label.visible = false

func pause() -> void:
	_clear("pause")
	# The field stays in view on the right; the left column matches the title and station.
	_gradient()
	var v := _stack(self,9)
	_anchor(v,Vector4(0,.5,0,.5),Vector4(58,-214,420,214))
	_slide_in(v)
	var head := _row(v,8)
	_glyph(head,"insignia",30)
	_readout(head,"F I E L D   P A U S E",13,MINT)
	_txt(v,"Paused",56,TEXT,true)
	_rule(v)
	_entry(v,"Resume","resume","",true)
	_entry(v,"Settings","settings")
	_entry(v,"Pilot handbook","help")
	var keep := _row(v,6)
	_cmd(keep,"Save point (F5)","checkpoint","",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd(keep,"Expeditions","library","",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rule(v)
	var leave := _row(v,6)
	_cmd(leave,"Main menu","title","",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if supports_quit():
		_cmd(leave,"Quit","quit","",false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toasts()

## A cinematic frame for a core breakup: letterbox bars and the world's name.
func breakup(world_name: String, final := false) -> void:
	_clear("breakup")
	for edge in [Vector4(0,0,1,0), Vector4(0,1,1,1)]:
		var bar := ColorRect.new()
		bar.color = INK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		var top: bool = edge.y == 0.0
		_anchor(bar,edge,Vector4(0,0,0,0))
		var reach := 74.0
		bar.create_tween().tween_property(bar,"offset_bottom" if top else "offset_top",reach if top else -reach,.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var caption := _stack(self,2)
	_anchor(caption,Vector4(0,1,0,1),Vector4(48,-196,560,-86))
	caption.modulate.a = 0.0
	caption.create_tween().tween_property(caption,"modulate:a",1.0,.8).set_delay(.4)
	var head := _row(caption,8)
	_glyph(head,"insignia",22,AMBER)
	_readout(head,"F I N A L   C O R E   B R E A K U P" if final else "C O R E   B R E A K U P",13,AMBER)
	_txt(caption,world_name,44,TEXT,true)
	var skip := _readout(self,"ESC  SKIP",11,MUTED)
	_anchor(skip,Vector4(1,1,1,1),Vector4(-130,-52,-40,-30))
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

static func _played(seconds: float) -> String:
	var minutes := floori(maxf(0.0,seconds) / 60.0)
	return "%dh %02dm" % [minutes / 60, minutes % 60]

## The campaign summary after the last world gives way, and the expedition record.
func expedition_complete(stats: Dictionary) -> void:
	complete_stats = stats.duplicate()
	_clear("complete")
	var dim := ColorRect.new()
	dim.color = Color(INK,.35)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The panel sits left so the last debris field drifts in view on the right.
	var panel := _panel(self,false,26)
	_anchor(panel,Vector4(0,.5,0,.5),Vector4(58,0,630,0))
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := _stack(panel,10)
	v.custom_minimum_size.x = 520
	var head := _row(v,8)
	_glyph(head,"insignia",28)
	_readout(head,"E X P E D I T I O N   R E C O R D",13,MINT)
	_txt(v,"Expedition complete",46,TEXT,true)
	var total := int(stats.get("world_total",world.body_count()))
	var named := str(stats.get("name",""))
	var line := "Every world in the system has been mined out and broken up."
	_txt(v,(named + "  ·  " + line) if not named.is_empty() else line,16,MUTED,false,true)
	_rule(v)
	var sheet := _stack(v,0)
	var rows := [
		["Time played", _played(float(stats.get("play_seconds",0.0)))],
		["Worlds reclaimed", "%d / %d" % [int(stats.get("worlds",0)), total]],
		["Terrain excavated", "%.1f%%  avg" % float(stats.get("terrain_removed",0.0))],
		["Credits earned", "%s cr" % _grouped(int(stats.get("credits_earned",0)))],
		["Research owned", str(int(stats.get("research",0)))],
		["Creatures repelled", str(int(stats.get("creatures",0)))],
		["Pilot level", str(int(stats.get("level",1)))],
	]
	for entry: Array in rows:
		var row := _row(sheet,12)
		row.custom_minimum_size.y = 38
		var label := _txt(row,str(entry[0]),16,TEXT)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var value := _readout(row,str(entry[1]),22,MINT)
		value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_rule(sheet)
	var actions := _row(v,8)
	actions.add_theme_constant_override("separation",8)
	var fresh := _cmd(actions,"New expedition","finale_new","",true)
	fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fresh.tooltip_text = "Save this expedition and chart a new star system."
	_cmd(actions,"Keep exploring","keep_exploring").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slide_in(panel)
	_toasts()

static func _grouped(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length()-3) + out
		digits = digits.substr(0,digits.length()-3)
	return ("-" if value < 0 else "") + digits + out

func _all_fractured() -> bool:
	for i in world.body_count():
		if not world.is_fractured(i): return false
	return true

func _setting(key: String, value: Variant, save := true) -> void:
	settings_values[key] = value
	command.emit("setting" if save else "setting_preview","%s=%s" % [key,str(value)])

## One ruled line of a settings sheet: the caption on the left, the control after it.
func _setting_line(parent: Control, caption: String) -> HBoxContainer:
	if parent.get_child_count() > 0:
		_rule(parent)
	var line := _row(parent,12)
	line.custom_minimum_size.y = 42
	var name_label := _txt(line,caption,16)
	name_label.custom_minimum_size.x = 200
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line

## `change` receives the value and whether to save it; dragging previews, releasing (or a click or key) saves.
func _slider(parent: Control, caption: String, low: float, high: float, step: float, value: float, show: Callable, change: Callable) -> void:
	var line := _setting_line(parent,caption)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 260
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	line.add_child(slider)
	var readout := _readout(line,str(show.call(value)),15,MINT)
	readout.custom_minimum_size.x = 64
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	readout.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dragging := [false]
	slider.drag_started.connect(func() -> void: dragging[0] = true)
	slider.value_changed.connect(func(next: float) -> void:
		readout.text = str(show.call(next))
		change.call(next,not dragging[0]))
	slider.drag_ended.connect(func(_moved: bool) -> void:
		dragging[0] = false
		change.call(slider.value,true))

## A row of compact choices; the current one is lit like a selected tab.
func _choice(parent: Control, caption: String, options: Array, current: Variant, pick: Callable) -> void:
	var line := _setting_line(parent,caption)
	var group := _row(line,4)
	group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for pair: Array in options:
		var value: Variant = pair[1]
		var button := _act(group,str(pair[0]),func() -> void: pick.call(value),value == current,true)
		button.custom_minimum_size.x = 58

func _toggle(parent: Control, caption: String, key: String) -> void:
	_choice(parent,caption,[["Off",false],["On",true]],bool(settings_values[key]),func(value: Variant) -> void:
		_setting(key,value)
		settings(settings_tab))

func settings(page := "controls") -> void:
	_clear("settings")
	settings_tab = page if page in ["controls","video","audio"] else "controls"
	var v := _page_parent()
	var header := _row(v,10)
	_glyph(header,"components",40,AMBER)
	var heading := _stack(header,0)
	_caption(heading,"SHIP SYSTEMS",MINT)
	_txt(heading,"Settings",38,TEXT,true)
	_flex(header)
	for pair in [["Handbook","help"],["Back","close"]]:
		_cmd(header,pair[0],pair[1],"",false,true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tabs := _row(v,5)
	for pair in [["Controls","controls"],["Video","video"],["Audio","audio"]]:
		_cmd(tabs,pair[0],"settings_tab",pair[1],settings_tab == pair[1],true)
	_rule(v)
	var sheet := _panel(v,false,18)
	sheet.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var body := _stack(sheet,0)
	body.custom_minimum_size.x = 640
	_caption(body,{"controls":"LOOK AND AIM","video":"DISPLAY AND LIGHT","audio":"MIX"}[settings_tab],AMBER).custom_minimum_size.y = 22
	var rows := _stack(body,0)
	match settings_tab:
		"controls":
			_slider(rows,"Mouse sensitivity",0.2,3.0,0.05,float(settings_values["mouse_sensitivity"]),func(x: float) -> String: return "%.2fx" % x,func(x: float,save: bool) -> void: _setting("mouse_sensitivity",snappedf(x,0.01),save))
			_toggle(rows,"Invert vertical look","invert_y")
			_slider(rows,"Field of view",60,100,1,float(settings_values["fov"]),func(x: float) -> String: return "%d°" % int(x),func(x: float,save: bool) -> void: _setting("fov",x,save))
		"video":
			var presets := []
			for q in Settings.QUALITY_NAMES.size():
				presets.append([Settings.QUALITY_NAMES[q],q])
			_choice(rows,"Graphics quality",presets,int(settings_values["quality"]),func(value: Variant) -> void:
				_setting("quality",value)
				settings("video"))
			_toggle(rows,"Fullscreen","fullscreen")
			_toggle(rows,"Vertical sync","vsync")
			_slider(rows,"Render scale",50,100,5,roundf(float(settings_values["render_scale"])*100.0),func(x: float) -> String: return "%d%%" % int(x),func(x: float,save: bool) -> void: _setting("render_scale",snappedf(x*.01,0.01),save))
			_choice(rows,"Shadows",[["Off",0],["Low",1],["High",2]],int(settings_values["shadows"]),func(value: Variant) -> void:
				_setting("shadows",value)
				settings("video"))
			_toggle(rows,"Ambient occlusion","ambient_occlusion")
			_toggle(rows,"Bounce light","bounce_light")
			_toggle(rows,"Glow","glow")
			_toggle(rows,"Cave haze","cave_fog")
			_toggle(rows,"Headlamp shadows","headlamp_shadows")
			_choice(rows,"Anti-aliasing",[["Off",0],["FXAA",1],["MSAA 2x",2]],int(settings_values["antialiasing"]),func(value: Variant) -> void:
				_setting("antialiasing",value)
				settings("video"))
		_:
			var mixer := get_node_or_null("/root/Sfx")
			if mixer != null:
				for category: String in ["Master","Tools","Machinery","Vehicles","World","Interface"]:
					_slider(rows,category,0,100,1,roundf(float(mixer.call("volume_for",category))*100.0),func(x: float) -> String: return "%d%%" % int(x),func(x: float,_save: bool) -> void: mixer.call("change_volume",category,x*.01))
			_slider(rows,"Music",0,100,1,roundf(float(settings_values["music"])*100.0),func(x: float) -> String: return "%d%%" % int(x),func(x: float,save: bool) -> void: _setting("music",snappedf(x*.01,0.01),save))
	_toasts()

func help() -> void:
	_clear("help")
	var v := _page_parent()
	var header := _row(v)
	_txt(header,"Pilot handbook",34,TEXT,true)
	_flex(header)
	_cmd(header,"Settings","settings","",false,true)
	_cmd(header,"Back","close")
	for category in [
		["On foot","Tap Space to jump. Hold Space to jet where you aim. WASD steers and X brakes. Research Hover assist to hold position with X.\nLeft click mines. Right click scans, opens doors or collects machinery."],
		["Construction","B opens all construction and industrial kits. 4–7 select starter panels. R rotates. Left click places a kit. E reclaims it.\nRight-click operates machines. 1 equips your mining tool, 2 draws the arc pistol, 3 selects a charge, and 8 deploys an automatic bore."],
		["Vehicles","V deploys or stows the Skimrunner hovercraft. WASD skims, Space rises, Ctrl descends and X brakes.\nF boards the shuttle under open sky. WASD, Space and Ctrl thrust, Shift boosts, X brakes. F lands or docks."],
		["Caves","2  Draw the arc pistol. Left click fires, hold to keep firing, R reloads. Q fires it from any slot.\nG  Fire the grapple hook at rock or a structure to be pulled there; G again or Space lets go. Fabricate the launcher in the Workshop.\nCreatures roam caves under 3 m or more of rock.\nSuit integrity shows under the cargo bar and repairs itself a few seconds after the last hit. If it fails, a recovery drone returns you to the station and 35% of the ore you carry is lost."],
		["Geological survey","N toggles a live slice through the ground. The copper dot is you, the white line is your aim and the gold circle marks the core zone. Forward is right.\nOpen M, select a world and choose Cross-section. Drag to rotate, scroll to zoom and hover over a seam for its value. Right-click a seam to mark one dig site per world. Follow the diamond and distance in the field."],
		["Navigation","Tab opens the skill tree in the field and the terminal at home. M opens the star chart.\nDrag the skill map to pan. Scroll to zoom. F5 creates a manual save point. Escape pauses the game, with settings, saving and the main menu.\nMusic follows the expedition: station, flight, surface, deep caves and the finale. Set its level under Settings · Audio · Music."],
		["Skill tree and selling","S sells your cargo at the station or in a desk tab. Leave the search field first, or use Sell cargo.\nDouble-click a skill, or select it and press Enter, to research it. Ready lists everything you can buy now. Type in Search to find any skill."]
	]:
		_rule(v)
		_txt(v,category[0],20,MINT,true)
		_txt(v,category[1],17,TEXT,false,true)
	if not guide.is_empty():
		_rule(v)
		var shift_head := _row(v)
		_txt(shift_head,"First shift",20,MINT,true)
		_flex(shift_head)
		_cmd(shift_head,"Hide guide" if not guide.hidden else "Show guide","guide","",guide.hidden,true)
		var lines := PackedStringArray()
		for step in guide.steps:
			lines.append(("✓  " if step[1] else "○  ") + str(step[0]))
		_txt(v,"   ".join(lines),16,TEXT,false,true)
		_txt(v,str(guide.get("text","")),15,MUTED,false,true)
		_txt(v,"H hides or shows the guide at any time.",14,MUTED)
	_toasts()

func chart(selected: int, flying: bool, at_title: bool, core_status := "", can_fracture := false, confirming := false, overview := false, at_station := false, sliced := false, marked := false) -> void:
	_clear("chart")
	_gradient()
	if sliced:
		var backdrop := SurveyPaper.new()
		add_child(backdrop)
		section = GeologicalSection.new()
		section.readout = readout_face
		section.compact = false
		add_child(section)
		_anchor(section,Vector4(0,0,1,1),Vector4(388,28,-20,-28))
	chart_sidebar = _panel(self,false,13)
	_anchor(chart_sidebar,Vector4(0,0,0,1),Vector4(22,25,371,-25))
	var all := _stack(chart_sidebar,8)
	var chart_head := _row(all)
	_txt(chart_head,"Star chart",30,TEXT,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if world.get("layout_version") == 3 and not at_title:
		_cmd(chart_head,"Journal","journal","",false,true).tooltip_text = "Expedition Journal"
	var orbital: bool = world.get("layout_version") in [2,3]
	var overview_hint := "Eight worlds orbit Ilyra, the crownworld. Select a world to inspect it." if orbital else "Select a world to inspect its surface."
	var hint := "Drag to rotate. Scroll to zoom."
	if sliced: hint = "Drag to rotate. Scroll to zoom. Hover over rock to identify a seam."
	_txt(all,overview_hint if overview else hint,15,MUTED,false,true)
	if not overview and not world.is_fractured(selected):
		var switch := _row(all,6)
		_cmd(switch,"Globe","globe","",not sliced,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cmd(switch,"Cross-section","section","",sliced,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if sliced:
			section_progress = _readout(all,"",14,AMBER)
			_txt(all,"Gold ring marks the inner 4 m. Dark gaps are open space.",14,MUTED,false,true)
			if not at_title:
				_txt(all,"Right-click a seam to mark it in the field.",15,TEXT,false,true)
				clear_site = _cmd(all,"Clear dig site","clear_site","",false,true)
				clear_site.visible = marked
	# Keep the selected route visible even when the planet list scrolls.
	if not overview:
		if not world.can_land(selected) and not world.is_fractured(selected):
			route_hint = _txt(all,"",16,AMBER,false,true)
		elif flying and not at_title and world.is_fractured(selected):
			_cmd(all,"Fly to debris field","transfer",str(selected),true)
		elif not at_title and not world.is_fractured(selected):
			if at_station or flying:
				var destination := ("Deploy to %s" if at_station else "Fly to %s") % world.body_name(selected)
				_cmd(all,destination,"deploy" if at_station else "transfer",str(selected),true)
			else:
				_txt(all,"Board your shuttle with F to travel.",15,MUTED,false,true)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(scroll)
	var v := _stack(scroll,6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd(v,"System overview","overview","",overview,true)
	for i in world.body_count():
		var pick := _cmd(v,"","select",str(i),i==selected and not overview,true)
		chart_routes.append(pick)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	refresh_chart(selected)
	if overview:
		for i in world.body_count():
			var b := _cmd(self,world.body_name(i),"select",str(i),false,true)
			orbit_tags.append(b)
	else:
		_rule(v)
		if orbital:
			const Orbits = preload("res://solar/world/orbits.gd")
			if selected == Orbits.CROWN:
				_txt(v,"Ilyra · Central crownworld",18,AMBER,true,true)
			else:
				_txt(v,"Orbit · %d min per revolution" % roundi(world.orbits.periods[selected]/60.0),15,MUTED,false,true)
			_txt(v,world.size_label(selected),15,MUTED,false,true)
		_txt(v,world.geology(selected),16,TEXT,true,true)
		if not core_status.is_empty() and world.can_land(selected):
			_txt(v,core_status,14,MUTED,false,true)
		if can_fracture:
			_cmd(v,"Confirm permanent breakup" if confirming else "Fracture exposed core","fracture",str(selected))
	if not at_title and _all_fractured():
		_cmd(all,"Expedition record","record","",false,true)
	if flying and not at_title:
		_cmd(all,"Fly home to the station","station","",false,true)
	_cmd(all,"Back to title" if at_title else ("Back to station" if at_station else "Return to flight" if flying else "Close chart"),"close","",false,true)
	_toasts()

# Bores keep working while the chart is open. Preserve zoom, focus and scroll.
func journal(book, selected: int) -> void:
	_clear("journal")
	_gradient()
	var page := _panel(self,true,18)
	_anchor(page,Vector4(0,0,1,1),Vector4(34,24,-34,-24))
	var col := _stack(page,10)
	var heading := _row(col)
	var accent: Color = AMBER if book.has_trim() else MINT
	_readout(heading,"FIELDWORKS    /    EXPEDITION JOURNAL",18,accent).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd(heading,"Back to chart","return_chart","",false,true)
	_txt(col,"Approach wildlife, fossils and formations to record them. Right-click ruins on foot to recover kits and blueprints.",16,MUTED,false,true)
	if book.has_blueprint():
		var plan := _row(col)
		_txt(plan,"Field shelter    /    2 decks + wall + window    ·    3 stone + 2 iron in backpack",15,accent,false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_cmd(plan,"Fabricate","salvage_plan","",true,true).disabled = not book.can_fabricate(eco)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var stream := _stack(scroll,10)
	stream.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for offset in world.body_count():
		var id: int = (selected+offset)%world.body_count()
		if not world.sites.has(id): continue
		var found: Array = book.pages(world,id)
		var entry := _stack(_panel(stream,false,12),5)
		var label := _row(entry)
		_txt(label,world.body_name(id),22,TEXT,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_readout(label,"%02d / %02d    •    %d%% removed" % [found.size(),world.sites[id].records.size()+2,roundi(world.progress(id)*100)],15,accent)
		if found.is_empty():
			_txt(entry,"No field observations yet.",15,MUTED)
		for observation in found:
			var pos: Vector3 = observation[3]
			_txt(entry,"%s    ·    %s    /    (%.1f, %.1f, %.1f) m" % [observation[0],observation[1],pos.x,pos.y,pos.z],16,accent,true,true)
			_txt(entry,observation[2],15,TEXT,false,true)

func refresh_chart(selected: int) -> void:
	if is_instance_valid(section_progress):
		section_progress.text = "%s  ·  %.1f%% cleared" % [world.body_name(selected),world.progress(selected)*100.0]
	if is_instance_valid(route_hint):
		route_hint.text = world.unlock_hint(selected)
	for i in chart_routes.size():
		var status := "%.1f%% excavated" % (world.progress(i)*100.0)
		if world.is_fractured(i):
			status = "Debris field"
		elif not world.can_land(i):
			status = "Locked"
		chart_routes[i].text = "%s    ·    %s" % [world.body_name(i),status]


func plot_labels(cam: Camera3D) -> void:
	var left := chart_sidebar.get_global_rect().end.x + 4.0
	var area := Rect2(Vector2(left,2),size-Vector2(left+2,4))
	var occupied: Array[Rect2] = []
	for i in orbit_tags.size():
		var center: Vector3 = world.center_of(i)
		var tag := orbit_tags[i]
		if cam.is_position_behind(center):
			tag.hide()
			continue
		var point := cam.unproject_position(center)
		var limb := cam.unproject_position(center + cam.global_basis.x * world.radius_of(i))
		var radius := maxf(4.0,point.distance_to(limb))
		var offsets := [Vector2(-tag.size.x*.5,radius+2),Vector2(-tag.size.x*.5,-radius-tag.size.y-2),
				Vector2(radius+3,-tag.size.y*.5),Vector2(-radius-tag.size.x-3,-tag.size.y*.5)]
		tag.hide()
		for offset: Vector2 in offsets:
			var box := Rect2(point+offset,tag.size)
			if not area.encloses(box) or occupied.any(func(other: Rect2): return other.intersects(box.grow(2))):
				continue
			tag.position = box.position
			tag.show()
			occupied.append(box)
			break

func desk(topic: String, keep_scroll := false) -> void:
	var previous := list_scroll.scroll_vertical if keep_scroll and is_instance_valid(list_scroll) and tab==topic else 0
	_clear("desk")
	tab = topic if TABS.has(topic) else "research"
	var page := _page_parent()
	if _guiding() and tab != "research":
		# Leave room for the guide card under the list.
		page.offset_bottom = -170
	var header := _row(page,10)
	_glyph(header,{"research":"insignia","craft":"components","market":"crystal","contracts":"contract"}[tab],40,AMBER)
	_txt(header,TABS[tab],38,TEXT,true)
	_flex(header)
	_readout(header,"LV %02d   /   %d cr" % [eco.level,eco.credits],16,MINT)
	var worth: int = eco.cargo_value()
	var sell := _cmd(header,"Sell cargo · %d cr  (S)" % worth,"sell_cargo","",worth > 0,true)
	sell.disabled = worth <= 0
	sell.tooltip_text = "Sell every ore in your backpack. Shortcut: S"
	_cmd(header,"Controls","help","",false,true)
	_cmd(header,"Back","close","",false,true)
	var nav := _row(page,5)
	for id in TABS:
		_cmd(nav,TABS[id],"tab",id,id==tab,true)
	_rule(page)
	if tab == "research":
		_research(page)
	else:
		_catalog_page(page,previous)
	_guide_card()
	_toasts()

## The skill tree: search, a Ready shelf and six department tabs on top; the
## department's disciplines, then either the map or a grid of skill cards, with
## the inspector on the right. Double-click (or Enter) researches.
func _research(page: VBoxContainer) -> void:
	if chosen_department.is_empty():
		chosen_department = SkillIndex.department_of(chosen_group)
	var top := _row(page,5)
	search_box = LineEdit.new()
	search_box.placeholder_text = "Search skills"
	search_box.text = search_text
	search_box.clear_button_enabled = true
	search_box.custom_minimum_size = Vector2(clampf(size.x*0.16,128,220),0)
	search_box.add_theme_font_override("font",body_face)
	search_box.add_theme_font_size_override("font_size",15)
	search_box.add_theme_stylebox_override("normal",_style(Ink.PANEL,BORDER,10,5))
	search_box.add_theme_stylebox_override("focus",_style(Ink.PANEL,MINT,10,5))
	search_box.add_theme_color_override("font_color",TEXT)
	search_box.add_theme_color_override("font_placeholder_color",MUTED)
	search_box.text_changed.connect(search_skills)
	top.add_child(search_box)
	var waiting := SkillIndex.ready_count(eco)
	department_buttons.clear()
	var ready := _act(top,"Ready  %d" % waiting,show_ready,research_view=="ready",true)
	ready.tooltip_text = "Every skill you can research right now, cheapest first"
	department_buttons["Ready"] = ready
	_flex(top).custom_minimum_size.x = 4
	for department in SkillIndex.DEPARTMENTS:
		var count := SkillIndex.ready_count(eco,department.name)
		var tab_button := _act(top,department.name + ("  ·  %d" % count if count > 0 else ""),_choose_department.bind(department.name),research_view=="tree" and department.name==chosen_department,true)
		tab_button.tooltip_text = ", ".join(department.groups)
		department_buttons[department.name] = tab_button
	var outer := _row(page,9)
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	research_left = _stack(outer,6)
	research_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := _panel(outer,true,15)
	side.custom_minimum_size.x=clampf(size.x*0.25,239,330)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	inspector = _stack(scroll,10)
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_research_body()

## Rebuilds everything left of the inspector, so typing in search keeps its focus.
func _research_body() -> void:
	if is_instance_valid(tree_map):
		tree_view = tree_map.get_view_state()
		chosen_group = tree_map.group
		chosen_skill = tree_map.selected
		show_later = tree_map.preview_all
	tree_map = null
	later_button = null
	tree_scale = null
	skill_cards.clear()
	for c in research_left.get_children():
		research_left.remove_child(c)
		c.queue_free()
	for id in department_buttons:
		var on: bool = (id == "Ready" and research_view == "ready") or (research_view == "tree" and id == chosen_department)
		_button_style(department_buttons[id],on,true)
	if research_view == "tree":
		_research_tree()
	else:
		_research_cards()
	_txt(research_left,"Double-click a skill to research it   ·   Enter researches the selection   ·   S sells cargo   ·   Drag to pan, scroll to zoom",14,MUTED,false,true)
	if _guiding():
		var room := Control.new()
		room.mouse_filter = Control.MOUSE_FILTER_IGNORE
		room.custom_minimum_size.y = 150
		research_left.add_child(room)
	_mark_buttons(research_left)

func _research_tree() -> void:
	var bar := _row(research_left,5)
	branch_buttons.clear()
	for branch in SkillIndex.groups_in(chosen_department):
		var tally := SkillIndex.counts(eco,branch)
		var button := _act(bar,"%s  %d/%d" % [SkillIndex.short_name(branch),tally.x,tally.y],_choose_group.bind(branch),branch==chosen_group,true)
		button.tooltip_text = branch + ("   ·   %d ready to research" % tally.z if tally.z > 0 else "")
		branch_buttons[branch] = button
	_flex(bar)
	later_button = _act(bar,"",func(): tree_map.show_all(not tree_map.preview_all),false,true)
	_act(bar,"−",func(): tree_map.zoom_at(tree_map.size*0.5,1.0/1.2),false,true).tooltip_text="Zoom out"
	tree_scale = _readout(bar,"100%",13)
	_act(bar,"+",func(): tree_map.zoom_at(tree_map.size*0.5,1.2),false,true).tooltip_text="Zoom in"
	_act(bar,"Fit",func(): tree_map.fit_map(),false,true)
	tree_map=SkillMap.new()
	tree_map.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tree_map.size_flags_vertical=Control.SIZE_EXPAND_FILL
	research_left.add_child(tree_map)
	tree_map.configure(eco,body_face,title_face,chosen_group,chosen_skill,show_later)
	tree_map.restore_view(tree_view)
	tree_map.chosen.connect(_describe_skill)
	tree_map.view_changed.connect(_scale_text)
	tree_map.research.connect(func(id: String): command.emit("perform",id))
	_describe_skill(tree_map.selected)
	_scale_text()

func _research_cards() -> void:
	var ids: Array = SkillIndex.shelf(eco) if research_view == "ready" else SkillIndex.search(eco,search_text)
	var bar := _row(research_left,8)
	if research_view == "ready":
		var affordable := SkillIndex.ready_count(eco)
		_readout(bar,"READY TO RESEARCH   ·   %d NOW   ·   %d OPEN" % [affordable,ids.size()],13,MINT).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_flex(bar)
		var all := _cmd(bar,"Buy all I can afford  (%d)" % affordable,"buy_all_research","",affordable > 0,true)
		all.disabled = affordable == 0
		all.tooltip_text = "Researches the cheapest open skill again and again until your credits run out"
	else:
		_readout(bar,"%d SKILLS MATCH \"%s\"" % [ids.size(),search_text.strip_edges()],13,MINT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	research_left.add_child(scroll)
	var grid := HFlowContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	if ids.is_empty():
		var hint := "Nothing to research right now. Mine and sell ore (press S), or reach the next level." if research_view == "ready" else "No skill matches. Try a word like cargo, jetpack, bore or pistol."
		_txt(grid,hint,16,MUTED,false,true).custom_minimum_size.x = 320
	var rows := {}
	for row in eco.rows("research"):
		rows[row.id] = row
	for id in ids:
		_skill_card(grid,id,rows[id])
	if not ids.has(chosen_skill):
		chosen_skill = str(ids[0]) if not ids.is_empty() else ""
	_describe_skill(chosen_skill)

func _skill_card(parent: Control, id: String, row: Dictionary) -> void:
	var entry: Dictionary = Catalog.RESEARCH[id]
	var owned: bool = row.action == "Installed"
	var card := PanelContainer.new()
	card.set_meta("skill",id)
	card.custom_minimum_size = Vector2(212,0)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = "Double-click to research" if row.enabled else str(row.detail)
	parent.add_child(card)
	var v := _stack(card,2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var head := _row(v,6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout(head,SkillIndex.short_name(SkillMap.group_for(id)).to_upper(),11,MINT)
	_flex(head)
	var price := "Installed" if owned else ("%d cr" % entry.cost)
	_readout(head,price,13,MINT if owned else (AMBER if row.enabled else MUTED))
	_txt(v,entry.name,16,TEXT,true).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var effect := _txt(v,entry.desc,13,TEXT if row.enabled else MUTED,false,true)
	effect.custom_minimum_size.x = 186
	var state := "Double-click to research" if row.enabled else ("Installed" if owned else str(row.action))
	if not owned and not row.enabled and row.action == "Research":
		var missing := 0
		for earlier in entry.get("requires",[]):
			if not eco.installed(earlier):
				missing += 1
		if missing > 0:
			state = "Needs %d earlier skill%s" % [missing,"" if missing == 1 else "s"]
		else:
			state = "Need %d more cr" % maxi(int(entry.cost) - eco.credits,0)
	_txt(v,state,12,AMBER if row.enabled else MUTED)
	for label in v.find_children("*","Control",true,false):
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.gui_input.connect(_card_input.bind(id))
	skill_cards[id] = card
	_paint_card(id)

func _paint_card(id: String) -> void:
	if not skill_cards.has(id) or not is_instance_valid(skill_cards[id]):
		return
	var ready: bool = SkillIndex.affordable(eco,id) and not eco.installed(id)
	var row_ready := false
	for row in eco.rows("research"):
		if row.id == id:
			row_ready = row.enabled
	var look := _style(Ink.PLATE if id == chosen_skill else Ink.PANEL,AMBER if id == chosen_skill else (Color(AMBER,.55) if row_ready and ready else BORDER),11,9)
	look.set_border_width_all(2 if id == chosen_skill else 1)
	look.border_width_left = 3
	skill_cards[id].add_theme_stylebox_override("panel",look)

func _card_input(event: InputEvent, id: String) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.double_click:
		var enabled := false
		for row in eco.rows("research"):
			if row.id == id:
				enabled = row.enabled
		if enabled:
			chosen_skill = id
			command.emit("perform",id)
			return
	inspect_skill(id)

## Selects a skill in the card views and shows it in the inspector.
func inspect_skill(id: String) -> void:
	if not Catalog.RESEARCH.has(id):
		return
	var previous := chosen_skill
	chosen_skill = id
	if research_view == "tree" and is_instance_valid(tree_map):
		tree_map.see_skill(id)
		return
	_paint_card(previous)
	_paint_card(id)
	_describe_skill(id)

## Enter in the Ready and search views researches the selected card. The map
## handles its own Enter; a focused text box or button consumes the key first.
func _unhandled_key_input(event: InputEvent) -> void:
	if screen != "desk" or tab != "research" or research_view == "tree" or not is_instance_valid(research_left):
		return
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		return
	if get_viewport() and get_viewport().gui_get_focus_owner() is LineEdit:
		return
	for row in eco.rows("research"):
		if row.id == chosen_skill and row.enabled:
			command.emit("perform",chosen_skill)
			break
	get_viewport().set_input_as_handled()

func show_ready() -> void:
	research_view = "ready"
	_research_body()

func search_skills(text: String) -> void:
	search_text = text
	if is_instance_valid(search_box) and search_box.text != text:
		search_box.text = text
	research_view = "tree" if text.strip_edges().is_empty() else "search"
	_research_body()

func _choose_department(department: String) -> void:
	chosen_department = department
	var groups := SkillIndex.groups_in(department)
	if not groups.has(chosen_group) and not groups.is_empty():
		chosen_group = groups[0]
		chosen_skill = ""
		tree_view = {}
	_leave_cards()
	if is_instance_valid(tree_map) and tree_map.group != chosen_group:
		tree_map.select_group(chosen_group)
	_research_body()

## Leaving Ready or search for the map clears the search text.
func _leave_cards() -> void:
	research_view = "tree"
	search_text = ""
	if is_instance_valid(search_box):
		search_box.text = ""

func _show_in_tree(id: String) -> void:
	chosen_group = SkillMap.group_for(id)
	chosen_department = SkillIndex.department_of(chosen_group)
	chosen_skill = id
	tree_view = {}
	_leave_cards()
	if is_instance_valid(tree_map):
		# Keep _research_body from saving the old discipline over the new one.
		tree_map.group = chosen_group
		tree_map.selected = id
		tree_map.fit_map()
	_research_body()
	if is_instance_valid(tree_map):
		tree_map.see_skill(id)

func _choose_group(branch: String) -> void:
	chosen_group = branch
	if is_instance_valid(tree_map):
		tree_map.select_group(branch)

func _scale_text() -> void:
	if is_instance_valid(tree_map) and is_instance_valid(tree_scale):
		tree_scale.text = "%d%%" % roundi(tree_map.scale_factor*100)

func _describe_skill(id: String) -> void:
	var rows := {}
	for row in eco.rows("research"):
		rows[row.id] = row
	if is_instance_valid(tree_map):
		chosen_group = tree_map.group
		show_later = tree_map.preview_all
		chosen_skill = id
		for branch in branch_buttons:
			if is_instance_valid(branch_buttons[branch]):
				_button_style(branch_buttons[branch],branch==chosen_group,true)
		if is_instance_valid(later_button):
			later_button.text = "Hide later" if show_later else "Preview later"
			later_button.disabled = not show_later and tree_map.hidden_count == 0
	if not is_instance_valid(inspector):
		return
	for c in inspector.get_children():
		inspector.remove_child(c)
		c.queue_free()
	if id.is_empty() or not Catalog.RESEARCH.has(id):
		return
	var item: Dictionary = Catalog.RESEARCH[id]
	var row: Dictionary = rows[id]
	_readout(inspector,SkillMap.group_for(id).to_upper(),13,MINT)
	_txt(inspector,item.name,26,TEXT,true,true)
	_txt(inspector,item.desc,17,TEXT,false,true)
	_rule(inspector)
	var price := _row(inspector,8)
	_txt(price,"Research cost",15,MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_txt(price,"%d credits" % item.cost,22,AMBER,true)
	var owns: bool = row.action == "Installed"
	# The purchase stays near the top so it is visible without scrolling at 960×540.
	var purchase := _cmd(inspector,"Installed" if owns else "Research for %d cr" % item.cost,"perform",id,row.enabled)
	purchase.disabled = not row.enabled
	if research_view != "tree":
		_act(inspector,"Show in tree",_show_in_tree.bind(id),false,true).tooltip_text = "Open this skill's discipline map"
	var shortfall: int = maxi(int(item.cost)-eco.credits,0)
	if not owns:
		if shortfall > 0:
			var worth: int = eco.cargo_value()
			_txt(inspector,"Earn %d more credits.%s" % [shortfall," Your cargo sells for %d cr (press S)." % worth if worth > 0 else ""],15,MUTED,false,true)
		if eco.level < item.level:
			_txt(inspector,"Requires level %d. Level %d · %d/%d XP." % [item.level,eco.level,eco.xp,eco.xp_next()],15,AMBER,false,true)
		if item.get("equipment","") == "hovercraft" and not eco.has_vehicle("hovercraft"):
			_txt(inspector,"A hovercraft is required.",15,AMBER,false,true)
			_act(inspector,"View hovercraft blueprint",_show_vehicle_recipe,false,true)
		var parents: Array = item.get("requires",[])
		if not parents.is_empty():
			_readout(inspector,"PREREQUISITES",12,MUTED)
		for parent in parents:
			var installed: bool = rows[parent].action=="Installed"
			var dep := _act(inspector,("✓ " if installed else "↗ ")+str(Catalog.RESEARCH[parent].name),_show_in_tree.bind(parent),false,true)
			dep.tooltip_text="Locate this prerequisite in the tree"
	_fact_sheet(inspector,Facts.describe(eco,"research",id),false)

func _show_vehicle_recipe() -> void:
	show_recipe("hovercraft")

func show_recipe(id: String) -> void:
	if not Catalog.RECIPES.has(id): return
	work_mode = _recipe_group(id)
	recipe_to_show = id
	command.emit("tab","craft")

func _catalog_page(page: VBoxContainer, previous: int) -> void:
	var intro := {"craft":"Select a row to inspect its use and costs. Fabricate spends the listed materials.","market":"Select a row to inspect its value. Use the buy or sell button to trade.","contracts":"Complete a commission, then claim its credit and XP reward."}
	_txt(page,intro[tab],15,MUTED,false,true)
	var toolbar := _row(page)
	if tab == "contracts":
		for series in ["Survey","Specialist"]:
			_act(toolbar,series+" contracts",_contract_filter.bind(series),contract_series==series,true)
	if tab == "market":
		for id in ["sell","buy"]:
			_act(toolbar,"Sell cargo" if id=="sell" else "Buy supplies",_market_filter.bind(id),market_mode==id,true)
	elif tab == "craft":
		for id in ["Equipment","Supplies","Components","Construction","Utility","Decor","Industry","Charges"]:
			_act(toolbar,id,_work_filter.bind(id),work_mode==id,true)
	if tab != "contracts":
		_txt(page,eco.inventory_text(),15,MINT,false,true)
		if tab == "craft" and work_mode == "Equipment" and eco.tool_id() != "pick":
			var starter := _cmd(toolbar,"Equip survey pick","equip","pick",false,true)
			starter.tooltip_text = "Switch to the unpowered starter tool"
			starter.focus_entered.connect(func(): _inspect("pick"))
			starter.mouse_entered.connect(func(): _inspect("pick"))
	list_scroll=ScrollContainer.new()
	list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	if inspected.has(tab):
		# Workshop and market rows explain themselves in an inspector beside the list.
		var content := _row(page,10)
		content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_child(list_scroll)
		var side := _panel(content,true,13)
		side.custom_minimum_size.x = clampf(size.x*0.3,262,372)
		catalog_fact_scroll = ScrollContainer.new()
		catalog_fact_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		side.add_child(catalog_fact_scroll)
		list_scroll.follow_focus = true
		# Keep the readings clear of the scrollbar.
		var gutter := MarginContainer.new()
		gutter.add_theme_constant_override("margin_right",12)
		gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		catalog_fact_scroll.add_child(gutter)
		fact_box = _stack(gutter,7)
		fact_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		page.add_child(list_scroll)
	var list:=_stack(list_scroll,6)
	list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var requested: Control
	for entry in eco.rows(tab):
		if tab == "contracts" and (Catalog.CONTRACTS[entry.id].get("series","") == "specialist") != (contract_series == "Specialist"):
			continue
		if tab=="market" and not str(entry.id).begins_with(market_mode+"_"):
			continue
		if tab=="craft" and _recipe_group(entry.id) != work_mode:
			continue
		var panel:=_panel(list,true,8)
		if tab == "craft" and entry.id == recipe_to_show:
			requested = panel
			inspected.craft = entry.id
		if inspected.has(tab):
			row_panels[entry.id] = panel
			panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			panel.gui_input.connect(_row_clicked.bind(entry.id))
			if not entry.enabled:
				panel.focus_mode = Control.FOCUS_ALL
				panel.focus_entered.connect(_inspect.bind(entry.id))
			panel.tooltip_text = "Select to read what %s does" % entry.title
		_row_look(panel,entry.id)
		var line:=_row(panel,10)
		var symbol := "contract" if tab == "contracts" else "crystal"
		if tab == "craft":
			symbol = {"Components":"components","Construction":"construction","Utility":"machinery","Decor":"construction","Supplies":"cargo","Industry":"machinery","Charges":"charges"}.get(work_mode,"drill")
			if work_mode == "Equipment":
				if entry.id == "extractor": symbol = "machinery"
				elif "hover" in entry.id: symbol = "vehicle"
				elif "pick" in entry.id: symbol = "mining"
				elif not Catalog.TOOLS.has(entry.id): symbol = "cargo"
		_glyph(line,symbol,40,AMBER if entry.enabled else MUTED)
		var details:=_stack(line,2)
		details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_txt(details,entry.title,18,TEXT,true)
		_txt(details,entry.detail,15,MUTED,false,true)
		if tab == "craft" and Catalog.TOOLS.has(entry.id) and eco.owns_tool(entry.id):
			var equipped: bool = eco.tool_id() == entry.id
			var change := _cmd(line, "Equipped" if equipped else "Equip", "equip", entry.id, false, true)
			change.disabled = equipped
			change.focus_entered.connect(_inspect.bind(entry.id))
			continue
		var b:=_cmd(line,entry.action,"perform",entry.id,entry.enabled,true)
		if inspected.has(tab):
			b.focus_entered.connect(_inspect.bind(entry.id))
		b.disabled=not entry.enabled
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size.x=120
	if is_instance_valid(requested):
		list_scroll.call_deferred("ensure_control_visible",requested)
		recipe_to_show = ""
	else:
		list_scroll.set_deferred("scroll_vertical",previous)
	if inspected.has(tab):
		var shown := _default_inspection()
		_inspect(shown)
		if previous == 0 and not is_instance_valid(requested) and row_panels.has(shown):
			_reveal(row_panels[shown])

## Keep the current choice when it is still listed; otherwise prefer the guide's row,
## then the first row that can be used now.
func _default_inspection() -> String:
	var keep: String = inspected.get(tab,"")
	if row_panels.has(keep) or (keep == "pick" and tab == "craft" and work_mode == "Equipment"):
		return keep
	for id in guide.get("rows",[]) if _guiding() else []:
		if row_panels.has(id):
			return id
	var first := ""
	for entry in eco.rows(tab):
		if row_panels.has(entry.id):
			if entry.enabled:
				return entry.id
			if first.is_empty():
				first = entry.id
	return first

## Scroll the list to a row once its container has laid it out.
func _reveal(panel: Control) -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(panel) and is_instance_valid(list_scroll) and panel.is_inside_tree():
		list_scroll.ensure_control_visible(panel)

func _row_clicked(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_inspect(id)

func _row_look(panel: PanelContainer, id: String) -> void:
	if _guiding() and id in guide.get("rows",[]):
		var marked := _style(CARD,AMBER,11,11)
		marked.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel",marked)
	elif inspected.get(tab,"") == id and inspected.has(tab):
		var chosen := _style(CARD,MINT,8,8)
		chosen.border_width_left = 3
		chosen.border_width_top = 2
		panel.add_theme_stylebox_override("panel",chosen)
	else:
		var surface := _style(Ink.PANEL,BORDER,8,8)
		surface.border_width_top = 2
		panel.add_theme_stylebox_override("panel",surface)

## Show what a workshop recipe or market lot does in the inspector beside the list.
func _inspect(id: String) -> void:
	if not inspected.has(tab) or not is_instance_valid(fact_box):
		return
	if inspected.get(tab, "") != id and is_instance_valid(catalog_fact_scroll):
		catalog_fact_scroll.scroll_vertical = 0
	inspected[tab] = id
	for row_id in row_panels:
		if is_instance_valid(row_panels[row_id]):
			_row_look(row_panels[row_id],row_id)
	for c in fact_box.get_children():
		fact_box.remove_child(c)
		c.queue_free()
	var facts: Dictionary = Facts.describe(eco,tab,id) if id != "" else {}
	if facts.is_empty():
		_txt(fact_box,"Select a row to see what it does.",15,MUTED,false,true)
		return
	_fact_sheet(fact_box,facts,true)

## The shared item facts layout: what changes, numbers, use, example, cost and unlocks.
func _fact_sheet(parent: Control, facts: Dictionary, header: bool) -> void:
	if facts.is_empty():
		return
	if header:
		_readout(parent,str(facts.kind).to_upper(),12,MINT)
		_txt(parent,facts.title,22,TEXT,true,true)
		if str(facts.what) != "":
			_txt(parent,facts.what,15,TEXT,false,true)
	var stats: Array = facts.stats
	if not stats.is_empty():
		_section(parent,str(facts.get("compare_label","Now → next")))
		for stat in stats:
			var line := _row(parent,6)
			var name_label := _txt(line,stat.label,14,MUTED,false,true)
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var reading: String = stat.now if stat.same else "%s → %s" % [stat.now, stat.next]
			var tint := MINT if stat.same else (AMBER if stat.better else TEXT)
			var value := _readout(line,reading,14,tint)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if str(facts.use) != "":
		_section(parent,"How to use it")
		_txt(parent,facts.use,15,TEXT,false,true)
	if str(facts.example) != "":
		_section(parent,"Example")
		var card := PanelContainer.new()
		var look := _style(INK,AMBER,10,7)
		look.set_border_width_all(0)
		look.border_width_left = 3
		card.add_theme_stylebox_override("panel",look)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(card)
		_txt(card,facts.example,15,TEXT,false,true)
	var costs: Array = facts.costs
	if not costs.is_empty():
		_section(parent,"Cost · in cargo / needed")
		for cost in costs:
			var line := _row(parent,6)
			_txt(line,("✓ " if cost.ok else "· ")+str(cost.label),14,TEXT if cost.ok else MUTED,false,true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_readout(line,"%d / %d" % [cost.have,cost.need],14,MINT if cost.ok else AMBER)
	for title_and_key in [["Needs","requires"],["Unlocks","unlocks"]]:
		var lines: Array = facts.get(title_and_key[1],[])
		if lines.is_empty():
			continue
		_section(parent,title_and_key[0])
		for line in lines:
			_txt(parent,line,14,MINT if title_and_key[1] == "unlocks" else TEXT,false,true)
	for note in facts.notes:
		_txt(parent,note,14,MUTED,false,true)

func _section(parent: Control, caption: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(gap)
	_readout(parent,caption.to_upper(),12,Ink.QUIET)

func _contract_filter(id: String) -> void:
	contract_series = id
	desk("contracts")

func _market_filter(id: String) -> void:
	market_mode=id
	desk("market")

func _work_filter(id: String) -> void:
	work_mode=id
	desk("craft")

func _recipe_group(id: String) -> String:
	if Catalog.RECIPES.has(id) and Catalog.RECIPES[id].has("group"):
		return str(Catalog.RECIPES[id].group)
	if id in ["floor","wall","door","window"]:
		return "Construction"
	if id=="dynamite":
		return "Charges"
	return "Equipment"

func _guiding() -> bool:
	return not guide.is_empty() and not guide.hidden

## One instruction at a time, in a card that stays out of the crosshair.
func _guide_card() -> void:
	var plate := FieldPlate.new(14, 10, .8 if screen == "play" else .92)
	plate.set_accent(true)
	guide_card = plate
	add_child(guide_card)
	if screen == "play":
		_anchor(guide_card,Vector4(1,1,1,1),Vector4(-420,-102,-18,-18))
	elif screen == "desk" and tab == "research":
		_anchor(guide_card,Vector4(0,1,0,1),Vector4(36,-140,600,-28))
	else:
		_anchor(guide_card,Vector4(1,1,1,1),Vector4(-440,-140,-36,-28))
	guide_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := _stack(guide_card,3)
	var head := _row(v,8)
	guide_label = _caption(head,"",AMBER)
	_flex(head)
	_caption(head,"H HIDE · F1 HELP")
	guide_title = _txt(v,"",19,TEXT,true,true)
	guide_text = _txt(v,"",14,TEXT,false,true)
	_refresh_guide()
	_mark_buttons(self)

func set_guide(next: Dictionary) -> void:
	var restyle: bool = next.get("buttons",[]) != guide.get("buttons",[]) or next.get("hidden") != guide.get("hidden")
	var rows_changed: bool = next.get("rows",[]) != guide.get("rows",[])
	guide = next
	_refresh_guide()
	if restyle:
		_mark_buttons(self)
	if (rows_changed or restyle) and screen == "desk" and tab != "research":
		desk(tab,true)
	elif restyle and screen == "desk" and tab == "research":
		# The skill tree makes room for the guide card under the map; rebuild when it shows or hides.
		desk("research")

func _refresh_guide() -> void:
	if not is_instance_valid(guide_card):
		return
	guide_card.visible = _guiding()
	if not guide_card.visible:
		return
	guide_label.text = str(guide.get("label","")).to_upper()
	guide_title.text = str(guide.get("title",""))
	guide_text.text = str(guide.get("text",""))

func _mark_buttons(node: Node) -> void:
	for child in node.get_children():
		if child is Button and child.has_meta("primary"):
			_button_style(child,child.get_meta("primary"),child.get_meta("compact"))
			if _guiding() and child.text in guide.get("buttons",[]):
				var ring := _style(Ink.SUN if child.get_meta("primary") else Ink.PLATE,AMBER,12,6 if child.get_meta("compact") else 9)
				ring.set_border_width_all(2)
				child.add_theme_stylebox_override("normal",ring)
		_mark_buttons(child)
