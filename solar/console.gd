extends Control
## Flight instruments and workbench. The orbit chart looks through a live camera at the terrain.
signal command(action: String, argument: String)
const INK := Color("#0c1922")
const CARD := Color("#142832")
const TEXT := Color("#f2ede1")
const MUTED := Color("#acbdba")
const MINT := Color("#90decb")
const AMBER := Color("#ffbb79")
const TABS := {"craft":"Fabricate", "research":"Research", "market":"Exchange", "contracts":"Contracts"}
const GEOLOGY := ["Copper shelves  /  Quartz pockets", "Cobalt icefields  /  Buried crystal", "Gold strata  /  Prismatic core"]
var eco
var world
var screen := ""
var tab := "craft"
var hud_loc: Label
var hud_tool: Label
var hud_stats: Label
var hud_use: Label
var toast_label: Label
var toast_left := 0.0
var survey_on := true
var list_scroll: ScrollContainer
var orbit_tags: Array[Button] = []
var title_face: SystemFont
var body_face: SystemFont

func configure(state, system) -> void:
	eco = state
	world = system
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_face = SystemFont.new()
	title_face.font_names = PackedStringArray(["Bahnschrift SemiCondensed", "Barlow Condensed", "Bahnschrift", "Arial"])
	title_face.font_weight = 700
	body_face = SystemFont.new()
	body_face.font_names = PackedStringArray(["Bahnschrift", "Inter", "Segoe UI", "Arial"])

func _clear(page: String) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	orbit_tags.clear()
	screen = page
	list_scroll = null
	toast_label = null

func _style(bg: Color, border: Color, inset := 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

func _label(parent: Control, caption: String, size: int, tint := TEXT, heading := false) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_override("font", title_face if heading else body_face)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", tint)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Control, caption: String, action: String, arg := "", primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", body_face)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_stylebox_override("normal", _style(MINT if primary else CARD, MINT if primary else Color("#47606a")))
	b.add_theme_stylebox_override("hover", _style(Color("#caeddd"), MINT))
	b.add_theme_stylebox_override("pressed", _style(AMBER, AMBER))
	b.add_theme_stylebox_override("disabled", _style(INK, Color("#34464b")))
	b.add_theme_color_override("font_color", INK if primary else TEXT)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_disabled_color", Color("#93a4a3"))
	b.pressed.connect(func(): command.emit(action, arg))
	parent.add_child(b)
	return b

func _pane(ax: float, ay: float, bx: float, by: float, l: int, t: int, r: int, b: int, tint := Color(0.03,0.076,0.10,0.89)) -> VBoxContainer:
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.anchor_left = ax
	panel.anchor_top = ay
	panel.anchor_right = bx
	panel.anchor_bottom = by
	panel.offset_left = l
	panel.offset_top = t
	panel.offset_right = r
	panel.offset_bottom = b
	panel.add_theme_stylebox_override("panel", _style(tint, Color("#39525b"), 18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	panel.add_child(v)
	return v

func _edge_label(caption: String, left: int, bottom: int) -> void:
	var l := _label(self, caption, 14, MINT, true)
	l.anchor_top = 1
	l.anchor_bottom = 1
	l.offset_top = -bottom
	l.offset_left = left

func _shade() -> void:
	var shade := TextureRect.new()
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.012,0.036,0.053,0.97))
	ramp.add_point(0.38, Color(0.012,0.036,0.053,0.70))
	ramp.set_color(ramp.get_point_count()-1, Color(0.012,0.036,0.053,0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.fill_to = Vector2(1,0)
	shade.texture = texture
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func title(has_save: bool, complete := false, restart_confirmation := false) -> void:
	_clear("title")
	_shade()
	var v := VBoxContainer.new()
	add_child(v)
	v.anchor_top = 0.5
	v.anchor_bottom = 0.5
	v.offset_left = 76
	v.offset_right = 465
	v.offset_top = -201
	v.add_theme_constant_override("separation", 5)
	_label(v, "P L A N E T   K I L L E R", 20, MINT, true)
	var logo := _label(v, "SOLAR\nFRONTIER", 72, TEXT, true)
	logo.add_theme_constant_override("line_spacing", -18)
	var sub := _label(v, "Land on three worlds. Cut through their crusts.\nBuild the fleet that takes them apart.", 19, TEXT)
	sub.custom_minimum_size.y = 72
	var launch := _button(v, "Resume expedition" if has_save else "Begin expedition", "play", "", true)
	launch.custom_minimum_size.y = 46
	var row := HBoxContainer.new()
	v.add_child(row)
	_button(row, "Orbital survey", "chart")
	_button(row, "Original quarry", "legacy")
	if complete:
		_button(v, "Archive voyage and start again" if restart_confirmation else "Start another expedition", "restart")
	_edge_label("VESPER SYSTEM     /     ORBITAL APPROACH", 76, 55)

func play() -> void:
	_clear("play")
	var left := _pane(0,0,0,0,22,20,352,20)
	hud_loc = _label(left, "", 20, MINT, true)
	hud_tool = _label(left, "", 15)
	var stats := _pane(1,0,1,0,-348,20,-22,20)
	hud_stats = _label(stats, "", 15)
	var reticle := _label(self, "+", 22, Color(0.9,1.0,0.95,0.88))
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -8
	reticle.offset_top = -15
	var bot := _pane(0,1,0,1,22,-109,620,-20)
	hud_use = _label(bot, "", 15)
	_toasts()

func metrics(loc: String, tool: String, stats: String, use: String) -> void:
	if screen == "play":
		hud_loc.text = loc
		hud_tool.text = tool
		hud_stats.text = stats
		hud_use.text = use

func _toasts() -> void:
	toast_label = _label(self, "", 18, AMBER, true)
	toast_label.anchor_left = 0.5
	toast_label.anchor_right = 0.5
	toast_label.anchor_top = 1
	toast_label.anchor_bottom = 1
	toast_label.offset_left = -420
	toast_label.offset_right = 420
	toast_label.offset_top = -160
	toast_label.offset_bottom = -128
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.add_theme_constant_override("outline_size", 5)
	toast_label.add_theme_color_override("font_outline_color", INK)

func message(line: String) -> void:
	if is_instance_valid(toast_label):
		toast_label.text = line
		toast_left = 4.2

func _process(delta: float) -> void:
	if toast_left > 0:
		toast_left -= delta
		if toast_left <= 0 and is_instance_valid(toast_label):
			toast_label.text = ""

func chart(selected: int, flying: bool, at_title: bool, core_status := "", can_fracture := false, confirming := false, overview := false) -> void:
	_clear("chart")
	_shade()
	var v := _pane(0,0.5,0,0.5,42,-192,388,192)
	_label(v, "VESPER SYSTEM", 16, MINT, true)
	_label(v, "Orbital survey", 34, TEXT, true)
	_label(v, "Select a world to examine its terrain." if overview else "Drag to orbit   ·   Scroll to zoom", 15, MUTED)
	_button(v, "System overview", "overview", "", overview)
	for i in 3:
		var b := _button(v, "%s    %.2f%% cleared" % [world.body_name(i), world.progress(i)*100.0], "select", str(i), i == selected and not overview)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if overview:
		for i in 3:
			var marker := _button(self, world.body_name(i), "select", str(i))
			marker.add_theme_font_size_override("font_size", 14)
			orbit_tags.append(marker)
	else:
		_label(v, GEOLOGY[selected], 16, AMBER)
	if not at_title and not overview:
		var action := _button(v, "Plot approach to " + world.body_name(selected) if flying else "Board shuttle to plot a route", "transfer", str(selected), flying)
		action.disabled = not flying
	if not core_status.is_empty():
		var status_line := _label(v, core_status, 15, AMBER)
		status_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if can_fracture:
		_button(v, "Confirm permanent breakup" if confirming else "Fracture exposed core", "fracture", str(selected))
	_button(v, "Back to title" if at_title else "Close survey    [M]", "close")
	_edge_label("VESPER SYSTEM    /    THREE WORLDS" if overview else "LIVE TERRAIN    /    %s" % str(world.body_name(selected)).to_upper(), 42, 53)
	_toasts()

func plot_labels(cam: Camera3D) -> void:
	for i in orbit_tags.size():
		var coord := cam.unproject_position(world.center_of(i) - cam.global_basis.y * world.radius_of(i) * 1.12)
		orbit_tags[i].position = coord - Vector2(orbit_tags[i].size.x * 0.5, 0)

func desk(topic: String, keep_scroll := false) -> void:
	var previous := list_scroll.scroll_vertical if keep_scroll and is_instance_valid(list_scroll) else 0
	_clear("desk")
	tab = topic
	var dim := ColorRect.new()
	dim.color = Color(0.013,0.028,0.039,0.84)
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := _pane(0.065,0.06,0.935,0.89,0,0,0,0,Color("#10222c"))
	var head := HBoxContainer.new()
	v.add_child(head)
	var title_label := _label(head, "Expedition desk", 34, TEXT, true)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(head, "%d cr     /     Level %d     " % [eco.credits, eco.level], 18, AMBER, true)
	_button(head, "Return    [Tab]", "close")
	var tabs := HBoxContainer.new()
	v.add_child(tabs)
	for id in TABS:
		var b := _button(tabs, TABS[id], "tab", id, tab == id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inventory := _label(v, eco.inventory_text(), 15, MINT)
	inventory.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_scroll = ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(list_scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.add_child(list)
	for entry in eco.rows(tab):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(CARD, Color("#324953")))
		list.add_child(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		_label(details, entry.title, 18, TEXT, true)
		var info := _label(details, entry.detail, 15, MUTED)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var action := _button(row, entry.action, "perform", entry.id, entry.enabled)
		action.disabled = not entry.enabled
		action.custom_minimum_size.x = 108
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	list_scroll.set_deferred("scroll_vertical", previous)
	_toasts()

