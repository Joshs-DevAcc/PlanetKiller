class_name InventoryMenu
extends CanvasLayer
## The inventory screen (press I or Tab). Shows what's in your backpack, what's in
## base storage, and lets you craft. Selling from storage and storing your backpack
## only work at the base.

var player: Player

var _root: Control
var _money: Label
var _bag_list: VBoxContainer
var _bag_title: Label
var _store_list: VBoxContainer
var _craft_list: VBoxContainer
var _store_button: Button
var _base_hint: Label
var _dirty := true


func _ready() -> void:
	layer = 10
	visible = false
	_build()
	Game.backpack_changed.connect(func() -> void: _dirty = true)
	Game.storage_changed.connect(func() -> void: _dirty = true)
	Game.money_changed.connect(func(_m: int) -> void: _dirty = true)


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_dirty = true


func close() -> void:
	visible = false
	Game.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		if event.is_action_pressed("inventory") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
			close()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory") and not Game.ui_open:
		if Game.building:
			return
		open()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible and _dirty:
		_dirty = false
		_refresh()


func at_base() -> bool:
	return player != null and player.near_base()


# --- Layout -----------------------------------------------------------------------------

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.12, 0.97)
	style.border_color = Color(0.45, 0.75, 0.95)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := _label("INVENTORY", 30, Color(0.55, 0.85, 1.0))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_money = _label("", 26, Color(0.55, 1.0, 0.6))
	header.add_child(_money)
	box.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	box.add_child(cols)
	_bag_list = _column(cols, "Backpack", 360)
	_bag_title = _bag_list.get_parent().get_parent().get_child(0)
	_store_list = _column(cols, "Base storage", 330)
	_craft_list = _column(cols, "Crafting", 360)

	box.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	box.add_child(footer)
	_store_button = _button("Move backpack to storage", Color(0.2, 0.45, 0.6))
	_store_button.pressed.connect(func() -> void:
		var n := Game.store_backpack()
		Game.show_toast("Stored %d items" % n)
		Sfx.play("place"))
	footer.add_child(_store_button)
	_base_hint = _label("", 14, Color(1, 1, 1, 0.6))
	_base_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_base_hint)
	footer.add_child(_label("I, Tab or Esc to close", 14, Color(1, 1, 1, 0.5)))


func _column(parent: Control, heading: String, width: float) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(width, 0)
	parent.add_child(col)
	col.add_child(_label(heading, 20, Color.WHITE))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(width, 430)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	return list


func _refresh() -> void:
	var base := at_base()
	_money.text = "$%d" % Game.money
	_bag_title.text = "Backpack  %d / %d" % [Game.backpack_count(), Game.backpack_capacity()]
	_store_button.disabled = not base or Game.backpack_count() == 0
	_base_hint.text = "At base: you can store and sell here." if base else "Go back to base (R) to store or sell. Crafting works anywhere."

	_clear(_bag_list)
	var ids := Game.backpack.keys()
	ids.sort()
	if ids.is_empty():
		_bag_list.add_child(_label("Empty. Go dig something!", 15, Color(1, 1, 1, 0.5)))
	for id in ids:
		var row := _item_row(id, "%.1f" % Game.backpack[id])
		var keep := CheckBox.new()
		keep.text = "Keep"
		keep.tooltip_text = "Kept items go to storage at the sell pad instead of being sold"
		keep.button_pressed = Game.keep.get(id, false)
		keep.toggled.connect(func(on: bool) -> void:
			Game.keep[id] = on
			_dirty = true)
		row.add_child(keep)
		_bag_list.add_child(row)

	_clear(_store_list)
	ids = Game.storage.keys()
	ids.sort()
	if ids.is_empty():
		_store_list.add_child(_label("Nothing stored yet. Logs you sell\nare kept here, and so is everything you craft.", 15, Color(1, 1, 1, 0.5)))
	for id in ids:
		var count: int = Game.storage[id]
		var row := _item_row(id, str(count))
		if Blocks.value(id) > 0:
			var sell := _button("Sell", Color(0.25, 0.5, 0.3), true)
			sell.tooltip_text = "Sell all %d for $%d" % [count, floori(count * Blocks.value(id) * Game.sell_multiplier())]
			sell.disabled = not base
			sell.pressed.connect(func() -> void:
				var earned := Game.sell_from_storage(id, count)
				Game.show_toast("Sold %d %s for $%d" % [count, Blocks.block_name(id), earned])
				Sfx.play("sell"))
			row.add_child(sell)
		_store_list.add_child(row)

	_clear(_craft_list)
	for recipe in Recipes.LIST:
		var card := PanelContainer.new()
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(1, 1, 1, 0.05)
		cs.set_corner_radius_all(6)
		cs.set_content_margin_all(8)
		card.add_theme_stylebox_override("panel", cs)
		var line := HBoxContainer.new()
		card.add_child(line)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		line.add_child(info)
		var out_text := []
		for id in recipe["outputs"]:
			out_text.append("%d %s" % [recipe["outputs"][id], Blocks.block_name(id)])
		info.add_child(_label(", ".join(out_text), 17, Color.WHITE))
		var in_text := []
		for id in recipe["inputs"]:
			in_text.append("%d %s (have %d)" % [recipe["inputs"][id], Blocks.block_name(id), Game.material_count(id)])
		info.add_child(_label("from " + ", ".join(in_text), 13, Color(0.75, 0.85, 0.95)))
		var can := Game.has_materials(recipe["inputs"])
		for times in [1, 10]:
			var b := _button("Craft" if times == 1 else "x10", Color(0.3, 0.45, 0.7), true)
			b.disabled = not can
			b.pressed.connect(func() -> void:
				var made := Game.craft(recipe, times)
				if made > 0:
					Sfx.play("craft"))
			line.add_child(b)
		_craft_list.add_child(card)


func _item_row(id: int, amount: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var swatch := ColorRect.new()
	swatch.color = Blocks.color(id)
	swatch.custom_minimum_size = Vector2(18, 18)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var name_label := _label(Blocks.block_name(id), 16, Color.WHITE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(_label(amount, 16, Color(1, 0.9, 0.6)))
	var value := _label("$%d ea" % Blocks.value(id), 13, Color(0.6, 1.0, 0.65))
	value.custom_minimum_size = Vector2(60, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	return row


func _clear(list: Control) -> void:
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()


func _button(text: String, color: Color, small := false) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 14 if small else 16)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = color.lightened(0.15) if state == "hover" else (Color(0.25, 0.25, 0.25) if state == "disabled" else color)
		s.set_corner_radius_all(6)
		s.set_content_margin_all(6)
		b.add_theme_stylebox_override(state, s)
	return b


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
