class_name SurveyMap
extends CanvasLayer
## The compact instrument and full survey share one camera and one set of terrain meshes.

const INK := Color("#172629")
const PAPER := Color("#f1e6ce")
const MUTED := Color("#bdc9bd")
const BRASS := Color("#e0b46a")
const GlobeRenderer := preload("res://scripts/survey_globe.gd")
enum Mode { GLOBE, CUTAWAY, SECTION }

var world: VoxelWorld
var player: Player
var _panel: PanelContainer
var _body: BoxContainer
var _side: ScrollContainer
var _summary: Label
var _clearance: ProgressBar
var _remaining: Label
var _legacy: Label
var _slice_label: Label
var _slider: HSlider
var _plot: SectionPlot
var _last_slice := -1
var _last_revision := -1
var _last_totals_revision := -1
var _screen: ColorRect
var _mode := Mode.GLOBE
var _tabs: Array[Button] = []
var _chart_title: Label
var _controls: HBoxContainer
var _orbit_controls: HBoxContainer
var _marker_key: Label
var _globe_view: TextureRect
var _globe: GlobeRenderer
var _mini: PanelContainer
var _mini_view: TextureRect
var _mini_readout: Label
var _mini_time := 0.0
var _saved_zoom := 1.0


class SectionPlot extends Control:
	var texture: ImageTexture
	var grid_size := Vector2i.ZERO
	var spacing := 0.5
	# Player coordinates in grid units. A negative X hides the marker off the current slice.
	var marker := Vector2(-1, -1)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0f1c21"))
		if texture == null or grid_size.x <= 0 or grid_size.y <= 0:
			return
		var chart := Rect2(Vector2(44, 13), size - Vector2(58, 48))
		if chart.size.x < 10 or chart.size.y < 10:
			return
		var scale_px := minf(chart.size.x / grid_size.x, chart.size.y / grid_size.y)
		var extent := Vector2(grid_size) * scale_px
		var bounds := Rect2(chart.position + (chart.size - extent) * 0.5, extent)
		draw_texture_rect(texture, bounds, false)
		draw_rect(bounds, Color("#65716c"), false, 1.0)

		# Scale the tick interval with the plot so labels stay apart on small windows.
		var interval := 20 if scale_px / spacing >= 2.0 else 40
		var rule := Color(0.85, 0.91, 0.81, 0.14)
		var text_color := Color("#bfcdc2")
		var font := get_theme_default_font()
		for meters in range(0, ceili((grid_size.y - 1) * spacing) + 1, interval):
			var y := bounds.end.y - (meters / spacing + 0.5) * scale_px
			draw_line(Vector2(bounds.position.x - 4, y), Vector2(bounds.end.x, y), rule)
			draw_string(font, Vector2(bounds.position.x - 43, y + 4), "%d" % meters, HORIZONTAL_ALIGNMENT_RIGHT, 35, 13, text_color)
		for meters in range(0, ceili((grid_size.x - 1) * spacing) + 1, interval):
			var x := bounds.position.x + (meters / spacing + 0.5) * scale_px
			draw_line(Vector2(x, bounds.position.y), Vector2(x, bounds.end.y + 4), rule)
			draw_string(font, Vector2(x - 14, bounds.end.y + 18), "%d" % meters, HORIZONTAL_ALIGNMENT_CENTER, 28, 13, text_color)
		if marker.x >= 0 and marker.x < grid_size.x and marker.y >= 0 and marker.y < grid_size.y:
			var at := bounds.position + Vector2(marker.x + 0.5, grid_size.y - marker.y - 0.5) * scale_px
			draw_circle(at, 5.6, Color("#14222b"))
			draw_arc(at, 4.3, 0.0, TAU, 20, Color.WHITE, 2.0, true)
			draw_circle(at, 1.4, Color.WHITE)


func _ready() -> void:
	layer = 18
	_build()
	_build_compact()
	_screen.hide()
	if world != null:
		_globe = GlobeRenderer.new()
		add_child(_globe)
		_globe.setup(world)
		_globe_view.texture = _globe.get_texture()
		_mini_view.texture = _globe.get_texture()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_update_compact(0.0, true)


func is_open() -> bool:
	return _screen != null and _screen.visible


func open() -> void:
	if is_open() or Game.ui_open or Game.building or Game.driving or world == null or player == null or world.size.z <= 0:
		return
	_screen.show()
	_mini.hide()
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_slider.max_value = maxi(0, world.size.z - 1)
	_slider.set_value_no_signal(clampi(roundi(player.global_position.z / world.voxel_size), 0, world.size.z - 1))
	_globe.zoom = _saved_zoom
	set_view_mode(Mode.GLOBE)


func close() -> void:
	if not is_open():
		return
	_screen.hide()
	_saved_zoom = _globe.zoom
	_globe.zoom = 1.0
	_globe.set_cut(false, -1, null)
	Game.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_compact(0.0, true)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.echo:
		return
	var toggle := event.is_action_pressed("survey_map")
	if is_open():
		if toggle or event.is_action_pressed("ui_cancel"):
			close()
			get_viewport().set_input_as_handled()
	elif toggle:
		open()
		if is_open():
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("survey_compact") and not Game.ui_open and not Game.building:
		set_compact_enabled(not bool(Game.settings["compact_survey"]))
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if is_open():
		_refresh()
	else:
		_update_compact(delta)


func set_compact_enabled(enabled: bool, persist := true) -> void:
	Game.settings["compact_survey"] = enabled
	if persist:
		Game.save_settings()
	_update_compact(0.0, true)


func _update_compact(delta: float, force := false) -> void:
	if _globe == null or player == null:
		_mini.hide()
		return
	var show_mini := bool(Game.settings.get("compact_survey", true)) and not Game.ui_open and not Game.building
	var just_shown := show_mini and not _mini.visible
	_mini.visible = show_mini
	_globe.active = show_mini
	if not show_mini:
		return
	_mini_time -= delta
	if _mini_time > 0.0 and not force and not just_shown:
		return
	_mini_time = 0.18
	_globe.set_resolution(Vector2i(_mini_view.size))
	var here := world.to_local(player.global_position)
	_globe.keep_near_side(here)
	_globe.set_marker(here)
	_globe.request_redraw(force or just_shown)
	if _last_totals_revision != world.survey_revision:
		_update_totals()


func set_view_mode(mode: Mode) -> void:
	_mode = mode
	for index in _tabs.size():
		_tabs[index].set_pressed_no_signal(index == mode)
	_plot.visible = mode == Mode.SECTION
	_globe_view.visible = mode != Mode.SECTION
	_controls.visible = mode != Mode.GLOBE
	_orbit_controls.visible = mode == Mode.GLOBE
	_marker_key.text = "◎  You on this slice" if mode == Mode.SECTION else "◎  Projected position"
	_globe.active = mode != Mode.SECTION
	match mode:
		Mode.GLOBE:
			_chart_title.text = "Drag to orbit   ·   Scroll to zoom"
			_globe.set_cut(false, -1, null)
		Mode.CUTAWAY:
			_chart_title.text = "Drag to orbit   ·   Move Z to cut through the planet"
			_globe.cut_angle()
		Mode.SECTION:
			_chart_title.text = "X position →     Y elevation ↑     (metres)"
	_refresh()
	_globe.request_redraw(true)


func _center_on_player() -> void:
	_slider.set_value_no_signal(clampi(roundi(player.global_position.z / world.voxel_size), 0, world.size.z - 1))
	_refresh()


func _refresh() -> void:
	if not is_open():
		return
	var slice_index := roundi(_slider.value)
	var new_section := _mode != Mode.GLOBE and (slice_index != _last_slice or _last_revision != world.survey_revision)
	if new_section:
		var section := world.survey_slice(slice_index)
		if section.is_empty():
			return
		if _plot.texture != null and _plot.grid_size == section.get_size():
			_plot.texture.update(section)
		else:
			_plot.texture = ImageTexture.create_from_image(section)
		_plot.grid_size = section.get_size()
		_plot.spacing = world.voxel_size
		_slice_label.text = "Z   %.1f m" % (slice_index * world.voxel_size)
		_last_slice = slice_index
		_last_revision = world.survey_revision
		_plot.queue_redraw()
	if _last_totals_revision != world.survey_revision:
		_update_totals()
	if _mode != Mode.SECTION:
		_globe.set_resolution(Vector2i(_globe_view.size))
		_globe.set_marker(world.to_local(player.global_position))
		if _mode == Mode.CUTAWAY:
			_globe.set_cut(true, slice_index, _plot.texture)
		_globe.request_redraw(new_section)
	var grid_position := player.global_position / world.voxel_size
	var marker := Vector2(grid_position.x, grid_position.y) if roundi(grid_position.z) == slice_index else Vector2(-1, -1)
	if not marker.is_equal_approx(_plot.marker):
		_plot.marker = marker
		_plot.queue_redraw()


func _update_totals() -> void:
	_last_totals_revision = world.survey_revision
	var original := world.survey_original_m3
	var remaining := world.survey_remaining_m3
	_remaining.text = _format_volume(remaining) + " m³ remaining"
	_mini_readout.text = _format_volume(roundf(remaining)) + " m³ left"
	_legacy.visible = original < 0.0
	_summary.visible = original >= 0.0
	_clearance.visible = original >= 0.0
	if original >= 0.0:
		var percent := clampf((original - remaining) * 100.0 / original, 0.0, 100.0) if original > 0.0 else 0.0
		_clearance.value = percent
		var amount := "%.2f%%" % percent
		if percent > 0.0 and percent < 0.01:
			amount = "<0.0001%" if percent < 0.0001 else "%.4f%%" % percent
		elif percent > 99.99 and remaining > 0.0:
			amount = ">99.99%"
		_summary.text = amount + " cleared"
		_mini_readout.text = _summary.text


func _format_volume(volume: float) -> String:
	var decimal := "%.3f" % volume
	var whole := decimal.get_slice(".", 0)
	var fraction := decimal.get_slice(".", 1).rstrip("0")
	for index in range(whole.length() - 3, 0, -3):
		whole = whole.insert(index, ",")
	return whole if fraction.is_empty() else whole + "." + fraction


func _build() -> void:
	_screen = ColorRect.new()
	_screen.color = Color(0.025, 0.047, 0.054, 0.82)
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = INK
	style.border_color = Color("#776b50")
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	_screen.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)
	var header := HBoxContainer.new()
	stack.add_child(header)
	var title := _label(header, "Excavation survey", 25, PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header, "Close", close)
	var tabs := HBoxContainer.new()
	stack.add_child(tabs)
	var names := ["Quarry" if world != null and world.legacy_quarry else "Globe", "Cutaway", "Section"]
	for index in names.size():
		var tab := _button(tabs, names[index], set_view_mode.bind(index))
		tab.toggle_mode = true
		_tabs.append(tab)
	_body = BoxContainer.new()
	_body.add_theme_constant_override("separation", 16)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_body)

	var chart := VBoxContainer.new()
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(chart)
	_chart_title = _label(chart, "", 14, MUTED)
	_globe_view = TextureRect.new()
	_globe_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_globe_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_globe_view.gui_input.connect(_globe_input)
	chart.add_child(_globe_view)
	_plot = SectionPlot.new()
	_plot.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_plot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.add_child(_plot)

	_side = ScrollContainer.new()
	_side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_side)
	var notes := VBoxContainer.new()
	notes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_theme_constant_override("separation", 5)
	_side.add_child(notes)
	_label(notes, "Mineable terrain", 16, BRASS)
	var totals := HBoxContainer.new()
	totals.add_theme_constant_override("separation", 6)
	notes.add_child(totals)
	_summary = _label(totals, "", 18, PAPER)
	_clearance = ProgressBar.new()
	_clearance.show_percentage = false
	_clearance.step = 0.0
	_clearance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clearance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clearance.custom_minimum_size = Vector2(32, 7)
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#0e1b1e")
	track.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = VoxelWorld.SURVEY_EXCAVATED
	fill.set_corner_radius_all(2)
	_clearance.add_theme_stylebox_override("background", track)
	_clearance.add_theme_stylebox_override("fill", fill)
	totals.add_child(_clearance)
	_remaining = _label(notes, "", 16, PAPER)
	_legacy = _label(notes, "Earlier cuts appear as open space.", 14, MUTED)
	_legacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.add_child(HSeparator.new())
	_label(notes, "Survey key", 16, BRASS)
	for entry: Array in [
		["Excavated", VoxelWorld.SURVEY_EXCAVATED], ["Open space", VoxelWorld.SURVEY_AIR],
		["Vegetation", VoxelWorld.SURVEY_VEGETATION], ["Soil", VoxelWorld.SURVEY_SOIL],
		["Stone", VoxelWorld.SURVEY_STONE], ["Basalt", VoxelWorld.SURVEY_BASALT],
		["Magma rock", VoxelWorld.SURVEY_MAGMA], ["Protected", VoxelWorld.SURVEY_PROTECTED]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 9)
		notes.add_child(row)
		var chip := Panel.new()
		chip.custom_minimum_size = Vector2(16, 12)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var swatch := StyleBoxFlat.new()
		swatch.bg_color = entry[1]
		swatch.border_color = Color("#819288")
		swatch.set_border_width_all(1)
		chip.add_theme_stylebox_override("panel", swatch)
		row.add_child(chip)
		_label(row, entry[0], 14, MUTED)
	_marker_key = _label(notes, "", 14, PAPER)

	_controls = HBoxContainer.new()
	_controls.add_theme_constant_override("separation", 10)
	stack.add_child(_controls)
	_slice_label = _label(_controls, "", 16, BRASS)
	_slice_label.custom_minimum_size.x = 76
	_slider = HSlider.new()
	_slider.step = 1.0
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.tooltip_text = "Move the vertical section along Z"
	_slider.value_changed.connect(func(_value: float) -> void: _refresh())
	_controls.add_child(_slider)
	_button(_controls, "My slice", _center_on_player)
	_orbit_controls = HBoxContainer.new()
	stack.add_child(_orbit_controls)
	_button(_orbit_controls, "Face my position", func() -> void:
		_globe.face_position(world.to_local(player.global_position))
		_globe.request_redraw())


func _globe_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_globe.orbit(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_globe.change_zoom(1.17)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_globe.change_zoom(1.0 / 1.17)
		else:
			return
	else:
		return
	_globe_view.accept_event()
	_globe.request_redraw()


func _build_compact() -> void:
	_mini = PanelContainer.new()
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bezel := StyleBoxFlat.new()
	bezel.bg_color = INK
	bezel.border_color = Color("#a28f6d")
	bezel.border_width_top = 2
	bezel.set_content_margin_all(6)
	_mini.add_theme_stylebox_override("panel", bezel)
	add_child(_mini)
	_mini.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 2)
	_mini.add_child(stack)
	_mini_view = TextureRect.new()
	_mini_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mini_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mini_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_mini_view)
	_mini_readout = _label(stack, "", 13, PAPER)
	_mini_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var margin_x := maxf(8.0, (view.x - 980.0) * 0.5)
	var margin_y := maxf(8.0, (view.y - 650.0) * 0.5)
	_panel.offset_left = margin_x
	_panel.offset_right = -margin_x
	_panel.offset_top = margin_y
	_panel.offset_bottom = -margin_y
	var narrow := view.x < 640.0
	var mini_width := clampf(view.x * 0.14, 100.0, 164.0)
	_mini.offset_right = -16
	_mini.offset_left = -16 - mini_width
	_mini.offset_bottom = -72 if view.y > 460 else -42
	_mini.offset_top = _mini.offset_bottom - mini_width * 0.91
	_body.vertical = narrow
	_side.custom_minimum_size = Vector2(0, clampf(view.y * 0.22, 52.0, 130.0)) if narrow else Vector2(225.0, 0)
	_side.size_flags_vertical = Control.SIZE_FILL if narrow else Control.SIZE_EXPAND_FILL
	_plot.queue_redraw()


func _label(parent: Control, caption: String, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _button(parent: Control, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 32.0
	for state: String in ["normal", "hover", "pressed"]:
		var finish := StyleBoxFlat.new()
		finish.bg_color = Color("#455b56") if state != "normal" else Color("#2c4140")
		finish.border_color = Color("#7c8471")
		finish.set_border_width_all(1)
		if state == "pressed":
			finish.border_color = BRASS
			finish.border_width_bottom = 2
		finish.content_margin_left = 12
		finish.content_margin_right = 12
		button.add_theme_stylebox_override(state, finish)
	button.add_theme_color_override("font_color", PAPER)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
