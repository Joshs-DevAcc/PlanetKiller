extends Control
## Interface for station departures, field instruments, research and the live orbital chart.
signal command(action: String, argument: String)
const SkillMap = preload("res://solar/ui/skill_map.gd")
const HudFx = preload("res://solar/ui/hud_fx.gd")
const Chrome = preload("res://solar/ui/observatory_chrome.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
# Night Observatory: indigo enamel, silver plates and starlight accents.
# MINT is the cool "information" accent and AMBER the brass used for ore and guidance.
const INK := Color("#080b1f")
const CARD := Color("#161a39")
const TEXT := Color("#eceef7")
const MUTED := Color("#a5aad0")
const MINT := Color("#b8c6ff")
const AMBER := Color("#f3c886")
const BORDER := Color("#383d6b")
const SILVER := Color("#dde0ee")
const VIOLET := Color("#a796ff")
const PLATE := Color("#0e1230")
const TABS := {"research":"Skill tree", "craft":"Workshop", "market":"Market", "contracts":"Contracts"}
var eco
var world
var screen := ""
var tab := "research"
var title_face: SystemFont
var body_face: SystemFont
var hud_loc: Label
var hud_tool: Label
var hud_stats: Label
var hud_use: Label
var hud_cargo: ProgressBar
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
var contract_series := "Survey"
var chosen_skill := ""
var show_later := false
var tree_view := {}
var market_mode := "sell"
var work_mode := "Equipment"
var recipe_to_show := ""
var chart_sidebar: PanelContainer
var guide := {}
var guide_card: PanelContainer
var guide_label: Label
var guide_title: Label
var guide_text: Label
var mono_face: SystemFont
var plate_face: SystemFont

func configure(state, system) -> void:
	eco = state
	world = system
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_face = SystemFont.new()
	# Engraved serif headings, a plain sans for reading and tabular figures for readouts.
	title_face.font_names = PackedStringArray(["Palatino Linotype", "Book Antiqua", "Bitstream Charter", "Georgia", "DejaVu Serif", "serif"])
	title_face.font_weight = 600
	body_face = SystemFont.new()
	body_face.font_names = PackedStringArray(["Segoe UI", "Inter", "Bahnschrift", "Arial", "sans-serif"])
	plate_face = SystemFont.new()
	plate_face.font_names = body_face.font_names
	plate_face.font_weight = 600
	mono_face = SystemFont.new()
	mono_face.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "JetBrains Mono", "DejaVu Sans Mono", "monospace"])
	var ui_theme := Theme.new()
	ui_theme.default_font = body_face
	ui_theme.default_font_size = 16
	# Dialogs, sliders and line edits share the enamel plates.
	ui_theme.set_stylebox("panel","AcceptDialog",_style(PLATE,BORDER,16,14))
	ui_theme.set_stylebox("panel","ConfirmationDialog",_style(PLATE,BORDER,16,14))
	ui_theme.set_stylebox("normal","LineEdit",_style(INK,BORDER,10,7))
	ui_theme.set_stylebox("focus","LineEdit",_style(Color.TRANSPARENT,VIOLET,10,7))
	ui_theme.set_color("font_color","LineEdit",TEXT)
	ui_theme.set_color("caret_color","LineEdit",VIOLET)
	ui_theme.set_stylebox("slider","HSlider",_style(BORDER,BORDER,0,2))
	ui_theme.set_stylebox("grabber_area","HSlider",_style(VIOLET,VIOLET,0,2))
	ui_theme.set_stylebox("grabber_area_highlight","HSlider",_style(SILVER,SILVER,0,2))
	ui_theme.set_stylebox("scroll","VScrollBar",_style(Color(BORDER,.35),Color.TRANSPARENT,3,0))
	ui_theme.set_stylebox("grabber","VScrollBar",_style(Color(MUTED,.5),Color.TRANSPARENT,3,0))
	ui_theme.set_stylebox("grabber_highlight","VScrollBar",_style(VIOLET,Color.TRANSPARENT,3,0))
	ui_theme.set_stylebox("grabber_pressed","VScrollBar",_style(SILVER,Color.TRANSPARENT,3,0))
	ui_theme.set_color("font_color","Label",TEXT)
	theme = ui_theme

func _clear(page: String) -> void:
	if is_instance_valid(tree_map):
		tree_view = tree_map.get_view_state()
		chosen_group = tree_map.group
		chosen_skill = tree_map.selected
		show_later = tree_map.preview_all
	tree_map = null
	hud_fx = null
	hud_cargo = null
	list_scroll = null
	toast_label = null
	guide_card = null
	chart_sidebar = null
	orbit_tags.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var changed := page != screen
	screen = page
	# Menus ease in instead of popping; the field HUD appears at once.
	# Menus fade up like a dome light coming on; the field HUD appears at once.
	if changed and page != "play" and is_inside_tree():
		modulate = Color(0.82,0.84,1.0,0.0)
		var ease_in := create_tween().set_parallel()
		ease_in.tween_property(self,"modulate",Color.WHITE,.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		modulate = Color.WHITE

func _style(color: Color, outline: Color, horizontal := 13, vertical := 8) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = color
	result.border_color = outline
	result.set_border_width_all(1)
	result.set_corner_radius_all(2)
	result.anti_aliasing = true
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
	var pad := 6 if compact else 10
	# The primary action is the one bright silver plate on the screen; the rest are
	# indigo enamel with a darker lower lip, like keys on an instrument panel.
	var normal := _style(SILVER if primary else CARD,Color.WHITE if primary else BORDER,14,pad)
	normal.border_width_bottom = 3
	normal.border_color = Color("#9ea3c9") if primary else Color("#262a50")
	var hover := _style(Color("#f2f0ff") if primary else Color("#252a55"),VIOLET,14,pad)
	hover.border_width_bottom = 3
	var pressed := _style(VIOLET,VIOLET,14,pad)
	pressed.border_width_top = 3
	pressed.border_width_bottom = 1
	var disabled := _style(Color("#11142c"),Color("#25294a"),14,pad)
	disabled.border_width_bottom = 3
	b.add_theme_stylebox_override("normal",normal)
	b.add_theme_stylebox_override("hover",hover)
	b.add_theme_stylebox_override("pressed",pressed)
	b.add_theme_stylebox_override("disabled",disabled)
	var focus := _style(Color.TRANSPARENT,AMBER)
	focus.set_border_width_all(2)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_color_override("font_color",INK if primary else TEXT)
	b.add_theme_color_override("font_hover_color",INK if primary else Color.WHITE)
	b.add_theme_color_override("font_focus_color",INK if primary else TEXT)
	b.add_theme_color_override("font_pressed_color",INK)
	b.add_theme_color_override("font_disabled_color", Color(MUTED,.62))
	if not b.mouse_entered.is_connected(_hover_button):
		b.mouse_entered.connect(_hover_button.bind(b,true))
		b.mouse_exited.connect(_hover_button.bind(b,false))
		b.resized.connect(func(): b.pivot_offset = b.size*0.5)

func _hover_button(b: Button, over: bool) -> void:
	if b.disabled and over:
		return
	b.create_tween().tween_property(b,"scale",Vector2.ONE*(1.025 if over else 1.0),.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _act(parent: Control, caption: String, callback: Callable, primary := false, compact := false) -> Button:
	var b := Button.new()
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

func _rule(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color(VIOLET,.34)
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

func _panel(parent: Control, opaque := true, padding := 16) -> PanelContainer:
	var panel := PanelContainer.new()
	var plate := _style(PLATE if opaque else Color(0.03,0.035,0.10,0.86),BORDER,padding,padding)
	# A silver hairline along the top edge reads as a polished instrument bezel.
	plate.border_width_top = 2
	plate.border_color = Color("#4a4f80")
	panel.add_theme_stylebox_override("panel",plate)
	parent.add_child(panel)
	return panel

func _page_parent() -> VBoxContainer:
	var backdrop := Chrome.new("page")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := _stack(self,12)
	_anchor(frame,Vector4(0,0,1,1),Vector4(30,20,-30,-24))
	return frame

func _gradient() -> void:
	var shade := Chrome.new("veil")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## A tracked small-caps caption with the astrolabe mark, used above page titles.
func _caption(parent: Control, caption: String, color := MINT) -> HBoxContainer:
	var line := _row(parent,10)
	var mark := Chrome.new("emblem")
	mark.custom_minimum_size = Vector2(26,26)
	line.add_child(mark)
	var label := _txt(line," ".join(caption.to_upper().split("")).replace("   ","     "),14,color,true)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line

static func supports_quit() -> bool:
	return OS.get_name() in ["Windows","macOS","Linux","FreeBSD","NetBSD","OpenBSD","BSD"]

func title(has_save: bool, expedition_name := "") -> void:
	_clear("title")
	_gradient()
	var v := _stack(self,8)
	_anchor(v,Vector4(0,0.5,0,0.5),Vector4(52,-224,485,224))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_caption(v,"Planet Killer")
	var heading := _txt(v,"Solar Frontier",54,TEXT,true)
	heading.add_theme_constant_override("line_spacing",-6)
	_txt(v,"An expedition of the night observatory",16,MUTED)
	_rule(v)
	if has_save:
		var resume_button := _cmd(v,"Continue · " + expedition_name if not expedition_name.is_empty() else "Continue expedition","play","",true)
		resume_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		resume_button.tooltip_text = expedition_name
	_cmd(v,"New expedition","restart","",not has_save)
	_cmd(v,"Load expedition","library")
	if has_save:
		_cmd(v,"Create manual save point","checkpoint","",false,true)
	var other := _row(v,6)
	_cmd(other,"Star chart","chart","",false,true)
	_act(other,"Audio settings",show_audio_settings,false,true)
	_cmd(other,"Original quarry","legacy","",false,true)
	if supports_quit():
		_cmd(v,"Exit game","quit","",false,true)
	_toasts()

func station_home() -> void:
	_clear("station")
	_gradient()
	var v := _stack(self,10)
	_anchor(v,Vector4(0,0.5,0,0.5),Vector4(54,-226,470,226))
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_caption(v,"Home port")
	_txt(v,"Orbital station",43,TEXT,true)
	var target := 0
	for i in world.body_count():
		if world.can_land(i) and not world.is_fractured(i):
			target = i
	var destination: String = world.body_name(target)
	var active: bool = world.can_land(target) and not world.is_fractured(target)
	if active:
		_txt(v,"Ready to descend to %s." % destination,19,TEXT,false,true)
		_cmd(v,"Deploy to %s" % destination,"deploy",str(target),true)
		for next in world.body_count():
			if not world.can_land(next) and not world.is_fractured(next):
				_txt(v,"%s route   ·   %s" % [world.body_name(next),world.unlock_hint(next)],15,MUTED,false,true)
				break
	else:
		_txt(v,"Survey complete. Explore the debris fields from your shuttle.",18,MUTED,false,true)
	_rule(v)
	var deck_actions := _row(v)
	_cmd(deck_actions,"Build on station","build")
	_cmd(deck_actions,"Walk the deck","close")
	var tabs := _row(v)
	_cmd(tabs,"Skill tree","tab","research")
	_cmd(tabs,"Workshop","tab","craft")
	_cmd(tabs,"Star chart","chart")
	var ports := _row(v)
	_cmd(ports,"Board shuttle","launch")
	_cmd(ports,"Expeditions","library")
	_cmd(ports,"Main menu","title","",false,true)
	_guide_card()
	_toasts()

func play() -> void:
	_clear("play")
	var left := _panel(self,false,10)
	_anchor(left,Vector4(0,0,0,0),Vector4(18,17,306,18))
	var lv := _stack(left,1)
	hud_loc = _txt(lv,"",18,MINT,true)
	hud_tool = _txt(lv,"",15,TEXT)
	# The status card grows leftwards so long readouts never run off the screen.
	var right := _panel(self,false,10)
	_anchor(right,Vector4(1,0,1,0),Vector4(-18,17,-18,18))
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var rv := _stack(right,6)
	hud_stats = _txt(rv,"",15)
	hud_stats.add_theme_font_override("font",mono_face)
	hud_stats.add_theme_font_size_override("font_size",14)
	hud_cargo = ProgressBar.new()
	hud_cargo.show_percentage = false
	hud_cargo.custom_minimum_size = Vector2(220,6)
	hud_cargo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var trough := StyleBoxFlat.new()
	trough.bg_color = Color(BORDER,.7)
	trough.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = SILVER
	fill.set_corner_radius_all(1)
	hud_cargo.add_theme_stylebox_override("background",trough)
	hud_cargo.add_theme_stylebox_override("fill",fill)
	rv.add_child(hud_cargo)
	hud_fx = HudFx.new()
	hud_fx.font = body_face
	add_child(hud_fx)
	var bottom := _panel(self,false,12)
	_anchor(bottom,Vector4(0,1,0,1),Vector4(18,-90,548,-18))
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var prompts := _stack(bottom,2)
	hud_use = _txt(prompts,"",16,TEXT,false,true)
	_txt(prompts,"Tab  Menu     B  Build     M  Star chart     F1  Controls",14,MUTED)
	_guide_card()
	_toasts()

func metrics(loc: String, tool: String, stats: String, use: String) -> void:
	if screen == "play":
		hud_loc.text = loc
		hud_tool.text = tool
		hud_stats.text = stats
		hud_use.text = use

## Cargo fill (0..1) for the status bar and jet fuel (0..1) for the reticle gauge.
func gauges(cargo: float, fuel: float, on_foot: bool) -> void:
	if screen != "play" or not is_instance_valid(hud_cargo):
		return
	hud_cargo.max_value = 1.0
	hud_cargo.value = cargo
	var fill: StyleBoxFlat = hud_cargo.get_theme_stylebox("fill")
	fill.bg_color = Color("#ff8a6b") if cargo >= .999 else (AMBER if cargo > .8 else SILVER)
	hud_fx.fuel = fuel
	hud_fx.show_fuel = on_foot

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
	_anchor(toast_label,Vector4(0.5,1,0.5,1),Vector4(-380,-143,380,-98))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_constant_override("outline_size",6)
	toast_label.add_theme_color_override("font_outline_color",INK)

func message(line: String) -> void:
	if is_instance_valid(toast_label):
		toast_label.text = line
		toast_left = 4.5
		# A small lift-and-settle draws the eye without blocking the view.
		toast_label.pivot_offset = toast_label.size*0.5
		toast_label.scale = Vector2.ONE*1.08
		toast_label.create_tween().tween_property(toast_label,"scale",Vector2.ONE,.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if toast_left > 0:
		toast_left -= delta
		if is_instance_valid(toast_label):
			toast_label.modulate.a = clampf(toast_left/0.6,0.0,1.0)
		if toast_left <= 0 and is_instance_valid(toast_label):
			toast_label.text = ""

func show_audio_settings() -> void:
	var mixer := get_node_or_null("/root/Sfx")
	if mixer == null:
		return
	var dialog := AcceptDialog.new()
	dialog.title = "Audio settings"
	dialog.exclusive = true
	dialog.ok_button_text = "Done"
	add_child(dialog)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	dialog.add_child(box)
	for category: String in ["Master", "Tools", "Machinery", "Vehicles", "World", "Interface"]:
		var line := _row(box)
		var name_label := _txt(line, category, 16)
		name_label.custom_minimum_size.x = 95
		var slider := HSlider.new()
		slider.custom_minimum_size.x = 164
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.value = roundf(float(mixer.call("volume_for", category)) * 100.0)
		line.add_child(slider)
		var percent := _txt(line, "%d%%" % int(slider.value), 16, MINT)
		percent.custom_minimum_size.x = 50
		slider.value_changed.connect(func(value: float) -> void:
			mixer.call("change_volume", category, value * .01)
			percent.text = "%d%%" % int(value))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(420, 310))

func help() -> void:
	_clear("help")
	var v := _page_parent()
	var header := _row(v)
	_txt(header,"Pilot handbook",34,TEXT,true)
	_flex(header)
	_act(header,"Audio settings",show_audio_settings,false,true)
	_cmd(header,"Back","close")
	for category in [
		["On foot","Tap Space to jump. Hold Space to jet where you aim. WASD steers and X brakes. Research Hover assist to hold position with X.\nLeft click mines. Right click scans, opens doors or collects machinery."],
		["Construction","B opens all construction and industrial kits. 3–6 select starter panels. R rotates. Left click places a kit. E reclaims it.\nRight-click operates machines. 1 equips your mining tool, 2 selects a charge, and 7 deploys an automatic bore."],
		["Vehicles","V deploys or stows the Skimrunner hovercraft. WASD skims, Space rises, Ctrl descends and X brakes.\nF boards the shuttle under open sky. WASD, Space and Ctrl thrust, Shift boosts, X brakes. F lands or docks."],
		["Navigation","Tab opens the skill tree in the field and the terminal at home. M opens the star chart.\nDrag the skill map to pan. Scroll to zoom. F5 creates a manual save point. Escape returns from field play to the main menu."]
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

func chart(selected: int, flying: bool, at_title: bool, core_status := "", can_fracture := false, confirming := false, overview := false, at_station := false) -> void:
	_clear("chart")
	_gradient()
	chart_sidebar = _panel(self,false,13)
	_anchor(chart_sidebar,Vector4(0,0,0,1),Vector4(22,25,371,-25))
	var all := _stack(chart_sidebar,8)
	_caption(all,"Orrery")
	_txt(all,"Star chart",34,TEXT,true)
	_txt(all,"Select a world to inspect its surface." if overview else "Drag the globe to rotate. Scroll to zoom.",15,MUTED,false,true)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(scroll)
	var v := _stack(scroll,6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cmd(v,"System overview","overview","",overview,true)
	for i in world.body_count():
		var status := "%.1f%% excavated" % (world.progress(i)*100.0)
		if world.is_fractured(i):
			status = "Debris field"
		elif not world.can_land(i):
			status = "Locked"
		var pick := _cmd(v,"%s    ·    %s" % [world.body_name(i),status],"select",str(i),i==selected and not overview,true)
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if overview:
		for i in world.body_count():
			var b := _cmd(self,world.body_name(i),"select",str(i),false,true)
			orbit_tags.append(b)
	else:
		_rule(v)
		_txt(v,world.geology(selected),16,TEXT,true,true)
		if not world.can_land(selected) and not world.is_fractured(selected):
			_txt(v,world.unlock_hint(selected),16,AMBER,false,true)
		elif flying and not at_title and world.is_fractured(selected):
			_cmd(v,"Fly to debris field","transfer",str(selected),true)
		elif not at_title and not world.is_fractured(selected):
			if at_station or flying:
				_cmd(v,"Deploy to %s" % world.body_name(selected) if at_station else "Fly to %s" % world.body_name(selected),"deploy" if at_station else "transfer",str(selected),true)
			else:
				_txt(v,"Board your shuttle with F to travel.",15,MUTED,false,true)
		if not core_status.is_empty() and world.can_land(selected):
			_txt(v,core_status,14,MUTED,false,true)
		if can_fracture:
			_cmd(v,"Confirm permanent breakup" if confirming else "Fracture exposed core","fracture",str(selected))
	if flying and not at_title:
		_cmd(all,"Fly home to the station","station","",false,true)
	_cmd(all,"Back to title" if at_title else ("Back to station" if at_station else "Return to flight" if flying else "Close chart"),"close","",false,true)
	if not at_title:
		_guide_card()
	_toasts()

func plot_labels(cam: Camera3D) -> void:
	for i in orbit_tags.size():
		var target: Vector3 = world.center_of(i) - cam.global_basis.y * world.radius_of(i)*1.1
		var tag := orbit_tags[i]
		var coord := cam.unproject_position(target) - Vector2(tag.size.x*0.5,0)
		tag.position = coord
		tag.visible = not cam.is_position_behind(target) and coord.x > chart_sidebar.get_global_rect().end.x and Rect2(Vector2.ZERO,size).encloses(Rect2(coord,tag.size))

func desk(topic: String, keep_scroll := false) -> void:
	var previous := list_scroll.scroll_vertical if keep_scroll and is_instance_valid(list_scroll) and tab==topic else 0
	_clear("desk")
	tab = topic if TABS.has(topic) else "research"
	var page := _page_parent()
	if _guiding():
		# Leave room for the guide card under the list.
		page.offset_bottom = -170
	var nav := _row(page)
	for id in TABS:
		_cmd(nav,TABS[id],"tab",id,id==tab,true)
	_flex(nav)
	_cmd(nav,"Controls","help","",false,true)
	_cmd(nav,"Back","close","",false,true)
	_rule(page)
	var header := _row(page)
	_txt(header,TABS[tab],33,TEXT,true)
	_flex(header)
	var purse := _txt(header,"Level %d    ·    %d cr" % [eco.level,eco.credits],18,AMBER)
	purse.add_theme_font_override("font",mono_face)
	purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if tab == "research":
		_research(page)
	else:
		_catalog_page(page,previous)
	_guide_card()
	_toasts()

func _research(page: VBoxContainer) -> void:
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 4)
	tabs.add_theme_constant_override("v_separation", 4)
	page.add_child(tabs)
	branch_buttons.clear()
	for i in SkillMap.GROUPS.size():
		var branch: String = SkillMap.GROUPS[i]
		var button := _act(tabs,SkillMap.SHORT_NAMES[i],_choose_group.bind(branch),branch==chosen_group,true)
		button.tooltip_text = branch
		branch_buttons[branch] = button
	var bar := _row(page,7)
	later_button = _act(bar,"",func(): tree_map.show_all(not tree_map.preview_all),false,true)
	_flex(bar)
	_act(bar,"−",func(): tree_map.zoom_at(tree_map.size*0.5,1.0/1.2),false,true).tooltip_text="Zoom out"
	tree_scale = _txt(bar,"100%",15,MUTED)
	_act(bar,"+",func(): tree_map.zoom_at(tree_map.size*0.5,1.2),false,true).tooltip_text="Zoom in"
	_act(bar,"Fit",func(): tree_map.fit_map(),false,true)
	var content := _row(page,12)
	content.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tree_map=SkillMap.new()
	tree_map.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tree_map.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content.add_child(tree_map)
	var side := _panel(content,true,15)
	side.custom_minimum_size.x=clampf(size.x*0.25,239,330)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	inspector = _stack(scroll,10)
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree_map.configure(eco,body_face,plate_face,chosen_group,chosen_skill,show_later)
	tree_map.restore_view(tree_view)
	tree_map.chosen.connect(_describe_skill)
	tree_map.view_changed.connect(_scale_text)
	_describe_skill(tree_map.selected)
	_scale_text()
	_txt(page,"Drag to pan   ·   Scroll to zoom   ·   Select a skill to inspect its upgrades",15,MUTED)

func _choose_group(branch: String) -> void:
	tree_map.select_group(branch)

func _scale_text() -> void:
	if is_instance_valid(tree_map) and is_instance_valid(tree_scale):
		tree_scale.text = "%d%%" % roundi(tree_map.scale_factor*100)

func _describe_skill(id: String) -> void:
	chosen_group = tree_map.group
	chosen_skill = id
	show_later = tree_map.preview_all
	for branch in branch_buttons:
		_button_style(branch_buttons[branch],branch==chosen_group,true)
	later_button.text = "Hide later skills" if show_later else "Preview later skills"
	later_button.disabled = not show_later and tree_map.hidden_count == 0
	for c in inspector.get_children():
		inspector.remove_child(c)
		c.queue_free()
	if id.is_empty():
		return
	var item: Dictionary = Catalog.RESEARCH[id]
	var row: Dictionary = tree_map.rows[id]
	_txt(inspector,SkillMap.group_for(id).to_upper(),14,MINT,true)
	_txt(inspector,item.name,28,TEXT,true,true)
	_txt(inspector,item.desc,18,TEXT,false,true)
	_rule(inspector)
	_txt(inspector,"Research cost",15,MUTED)
	_txt(inspector,"%d credits" % item.cost,25,AMBER,true)
	var owns: bool = row.action == "Installed"
	var shortfall: int = maxi(int(item.cost)-eco.credits,0)
	if not owns:
		if shortfall > 0:
			_txt(inspector,"Earn %d more credits." % shortfall,16,MUTED,false,true)
		if eco.level < item.level:
			_txt(inspector,"Reach level %d (current level %d)." % [item.level,eco.level],16,AMBER,false,true)
		if item.get("equipment","") == "hovercraft" and not eco.has_vehicle("hovercraft"):
			_txt(inspector,"A hovercraft is required.",16,AMBER,false,true)
			_act(inspector,"View hovercraft blueprint",_show_vehicle_recipe,false,true)
		if item.has("sample") and eco.metric(item.sample) == 0:
			_txt(inspector,"Recover a sample of %s." % Catalog.ORES[item.sample].name,16,AMBER,false,true)
		var parents: Array = item.get("requires",[])
		if not parents.is_empty():
			_txt(inspector,"PREREQUISITES",13,MUTED,true)
		for parent in parents:
			var installed: bool = tree_map.rows[parent].action=="Installed"
			var dep := _act(inspector,("✓ " if installed else "↗ ")+str(Catalog.RESEARCH[parent].name),tree_map.see_skill.bind(parent),false,true)
			dep.tooltip_text="Locate this prerequisite in the tree"
	var purchase := _cmd(inspector,"Installed" if owns else "Research for %d cr" % item.cost,"perform",id,row.enabled)
	purchase.disabled = not row.enabled

func _show_vehicle_recipe() -> void:
	work_mode = "Equipment"
	recipe_to_show = "hovercraft"
	command.emit("tab","craft")

func _catalog_page(page: VBoxContainer, previous: int) -> void:
	var intro := {"craft":"Use ore from your cargo to fabricate equipment and building kits.","market":"Sell ore for credits or spend credits on supplies.","contracts":"Complete a commission, then claim its credit and XP reward."}
	_txt(page,intro[tab],17,MUTED,false,true)
	var toolbar := _row(page)
	if tab == "contracts":
		for series in ["Survey","Specialist"]:
			_act(toolbar,series+" contracts",_contract_filter.bind(series),contract_series==series,true)
	if tab == "market":
		for id in ["sell","buy"]:
			_act(toolbar,"Sell cargo" if id=="sell" else "Buy supplies",_market_filter.bind(id),market_mode==id,true)
	elif tab == "craft":
		for id in ["Equipment","Components","Construction","Industry","Charges"]:
			_act(toolbar,id,_work_filter.bind(id),work_mode==id,true)
	if tab != "contracts":
		_txt(page,eco.inventory_text(),15,MINT,false,true)
		if tab == "craft" and work_mode == "Equipment" and eco.tool_id() != "pick":
			_cmd(toolbar,"Equip survey pick","equip","pick",false,true).tooltip_text = "Switch to the unpowered starter tool"
	list_scroll=ScrollContainer.new()
	list_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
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
		var panel:=_panel(list,true,11)
		if tab == "craft" and entry.id == recipe_to_show:
			requested = panel
			panel.add_theme_stylebox_override("panel",_style(CARD,MINT,11,11))
		elif _guiding() and entry.id in guide.get("rows",[]):
			var marked := _style(CARD,AMBER,11,11)
			marked.set_border_width_all(2)
			panel.add_theme_stylebox_override("panel",marked)
		elif tab == "craft" and Catalog.TOOLS.has(entry.id):
			# Tool tiers carry a violet spine so they stand apart from kits.
			var tier := _style(PLATE,BORDER,11,11)
			tier.border_width_left = 3
			tier.border_color = VIOLET if eco.owns_tool(entry.id) else Color(VIOLET,.45)
			panel.add_theme_stylebox_override("panel",tier)
		var line:=_row(panel,10)
		var details:=_stack(line,2)
		details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_txt(details,entry.title,18,TEXT,true)
		_txt(details,entry.detail,15,MUTED,false,true)
		if tab == "craft" and Catalog.TOOLS.has(entry.id) and eco.owns_tool(entry.id):
			var equipped: bool = eco.tool_id() == entry.id
			var change := _cmd(line, "Equipped" if equipped else "Equip", "equip", entry.id, false, true)
			change.disabled = equipped
			continue
		var b:=_cmd(line,entry.action,"perform",entry.id,entry.enabled,true)
		b.disabled=not entry.enabled
		b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		b.custom_minimum_size.x=120
	if is_instance_valid(requested):
		list_scroll.call_deferred("ensure_control_visible",requested)
		recipe_to_show = ""
	else:
		list_scroll.set_deferred("scroll_vertical",previous)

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
	guide_card = PanelContainer.new()
	var look := _style(Color(0.03,0.035,0.10,0.92),AMBER,14,10)
	look.set_border_width_all(0)
	look.border_width_left = 3
	guide_card.add_theme_stylebox_override("panel",look)
	guide_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(guide_card)
	if screen == "play":
		# Below the location card, so the status readout and the reticle stay clear.
		_anchor(guide_card,Vector4(0,0,0,0),Vector4(18,92,430,93))
	else:
		_anchor(guide_card,Vector4(1,1,1,1),Vector4(-440,-150,-24,-24))
		guide_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := _stack(guide_card,2)
	guide_label = _txt(v,"",13,AMBER,true)
	guide_title = _txt(v,"",20,TEXT,true,true)
	guide_text = _txt(v,"",15,TEXT,false,true)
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

func _refresh_guide() -> void:
	if not is_instance_valid(guide_card):
		return
	guide_card.visible = _guiding()
	if not guide_card.visible:
		return
	guide_label.text = str(guide.get("label","")) + "      H hide  ·  F1 handbook"
	guide_title.text = str(guide.get("title",""))
	guide_text.text = str(guide.get("text",""))

func _mark_buttons(node: Node) -> void:
	for child in node.get_children():
		if child is Button and child.has_meta("primary"):
			_button_style(child,child.get_meta("primary"),child.get_meta("compact"))
			if _guiding() and child.text in guide.get("buttons",[]):
				var ring := _style(SILVER if child.get_meta("primary") else CARD,AMBER,14,6 if child.get_meta("compact") else 10)
				ring.set_border_width_all(2)
				ring.border_width_bottom = 3
				child.add_theme_stylebox_override("normal",ring)
		_mark_buttons(child)
