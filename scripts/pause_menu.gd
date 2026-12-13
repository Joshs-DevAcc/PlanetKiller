class_name PauseMenu
extends CanvasLayer
## Esc menu: pauses the game, with settings (mouse speed, field of view, volume,
## fullscreen), save and quit. Settings are kept in user://settings.cfg.

signal save_requested(quit_after: bool)
signal switch_world_requested

var _volume: HSlider
var _sens: HSlider
var _fov: HSlider
var _full: CheckBox
var _saved_label: Label
var _world_button: Button


func _ready() -> void:
	layer = 20
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func is_open() -> bool:
	return visible


func set_world_button(caption: String) -> void:
	_world_button.text = caption
	_world_button.visible = not caption.is_empty()


func show_status(message: String) -> void:
	_saved_label.text = message


func open() -> void:
	visible = true
	Game.ui_open = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_saved_label.text = ""
	_volume.set_value_no_signal(Game.settings["volume"])
	_sens.set_value_no_signal(Game.settings["mouse_sensitivity"])
	_fov.set_value_no_signal(Game.settings["fov"])
	_full.set_pressed_no_signal(Game.settings["fullscreen"])


func close() -> void:
	visible = false
	Game.ui_open = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Game.save_settings()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	if is_open():
		close()
		get_viewport().set_input_as_handled()
	elif not Game.ui_open:
		if Game.building:
			return # Esc leaves build mode first (handled by the builder)
		open()
		get_viewport().set_input_as_handled()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.11, 0.97)
	style.border_color = Color(0.85, 0.85, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	box.add_child(_label("PAUSED", 32))

	box.add_child(_big_button("Resume", Color(0.2, 0.55, 0.3), close))
	box.add_child(HSeparator.new())
	_volume = _slider(box, "Volume", 0.0, 1.0, 0.05, func(v: float) -> void:
		Game.settings["volume"] = v
		Game.apply_settings())
	_sens = _slider(box, "Mouse speed", 0.2, 3.0, 0.05, func(v: float) -> void:
		Game.settings["mouse_sensitivity"] = v)
	_fov = _slider(box, "Field of view", 60.0, 100.0, 1.0, func(v: float) -> void:
		Game.settings["fov"] = v
		Game.apply_settings())
	_full = CheckBox.new()
	_full.text = "Fullscreen"
	_full.add_theme_font_size_override("font_size", 18)
	_full.toggled.connect(func(on: bool) -> void:
		Game.settings["fullscreen"] = on
		Game.apply_settings())
	box.add_child(_full)
	box.add_child(HSeparator.new())
	_world_button = _big_button("", Color(0.22, 0.40, 0.36), func() -> void: switch_world_requested.emit())
	_world_button.name = "SwitchWorld"
	_world_button.visible = false
	box.add_child(_world_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var save := _big_button("Save game", Color(0.2, 0.4, 0.6), func() -> void: save_requested.emit(false))
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(save)
	var quit := _big_button("Save and quit", Color(0.5, 0.2, 0.15), func() -> void: save_requested.emit(true))
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(quit)
	_saved_label = _label("", 14)
	box.add_child(_saved_label)


func _slider(parent: Control, text: String, lo: float, hi: float, step: float, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := _label(text, 18)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(on_change)
	row.add_child(s)
	return s


func _big_button(text: String, color: Color, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color.lightened(0.15) if state == "hover" else color
		s.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l
