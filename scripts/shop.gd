class_name Shop
extends Node3D
## The shop counter at the base. Walk up to it and press E to buy upgrades.

const USE_DISTANCE := 3.5
const ROWS := [
	{"kind": "tool", "title": "Mining Tool", "stat": "tool"},
	{"kind": "dig", "title": "Dig Size", "stat": "dig"},
	{"kind": "backpack", "title": "Backpack", "stat": "backpack"},
	{"kind": "weapon", "title": "Weapon", "stat": "weapon"},
	{"kind": "armor", "title": "Armor", "stat": "armor"},
	{"kind": "jetpack", "title": "Jetpack", "stat": "jetpack"},
	{"kind": "jet_recharge", "title": "Jetpack Recharge", "stat": "jet_recharge"},
	{"kind": "spike", "title": "Gadget: Listening Spike (G)", "stat": "spike"},
	{"kind": "splitter", "title": "Gadget: Seam Splitter (V)", "stat": "splitter"},
	{"kind": "hauler", "title": "Robot: Hauler Bot (H)", "stat": "hauler"},
	{"kind": "tank", "title": "Vehicle: Drill Tank (F)", "stat": "tank"},
	{"kind": "refinery", "title": "Base: Refinery", "stat": "refinery"},
	{"kind": "medbay", "title": "Base: Med Bay", "stat": "medbay"},
]

## Asks main to wipe the save and start a fresh planet.
signal start_over_requested

var player: Player

var _ui: CanvasLayer
var _money_label: Label
var _rows := {} # kind -> {"current": Label, "next": Label, "button": Button}


func _ready() -> void:
	_build_counter()
	_build_ui()
	Game.money_changed.connect(func(_m: int) -> void: _refresh())
	Game.upgraded.connect(func(_k: String) -> void: _refresh())
	Game.storage_changed.connect(func() -> void: if is_open(): _refresh())


func is_player_near() -> bool:
	return player != null and player.global_position.distance_to(global_position) < USE_DISTANCE


func is_open() -> bool:
	return _ui.visible


func open() -> void:
	_ui.visible = true
	Game.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func close() -> void:
	_ui.visible = false
	Game.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if is_open():
		if event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
			close()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and not Game.ui_open and is_player_near():
		open()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open() and not is_player_near():
		close()


# --- 3D counter -------------------------------------------------------------------

func _build_counter() -> void:
	var steel := _paint("384845", 0.41)
	var enamel := _paint("c88444", 0.22)
	var rubber := _paint("233031", 0.05)
	var bare_metal := _paint("9ea79a", 0.58)
	var lamp_glass := _paint("ffd595", 0.05)
	lamp_glass.emission_enabled = true
	lamp_glass.emission = Color("ffc784")
	lamp_glass.emission_energy_multiplier = 0.85

	# A weather hood shelters the bench and its sample press. Both posts stand
	# inside the footprint of the original counter collider.
	var body := StaticBody3D.new()
	add_child(body)
	var collider := CollisionShape3D.new()
	var cabinet_shape := BoxShape3D.new()
	cabinet_shape.size = Vector3(2.4, 1.1, 0.9)
	collider.shape = cabinet_shape
	collider.position.y = 0.55
	body.add_child(collider)

	_panel(Vector3(0, 0.10, 0), Vector3(2.22, 0.20, 0.80), rubber)
	_panel(Vector3(0, 0.62, -0.02), Vector3(2.38, 0.84, 0.84), steel)
	_panel(Vector3(0, 1.065, 0), Vector3(2.54, 0.09, 0.99), bare_metal)
	_panel(Vector3(-0.30, 0.62, 0.415), Vector3(1.60, 0.62, 0.04), enamel)
	for i in 4:
		_panel(Vector3(0.85, 0.41 + 0.12 * i, 0.42), Vector3(0.41, 0.043, 0.045), rubber)
	_panel(Vector3(-0.91, 0.67, 0.45), Vector3(0.05, 0.20, 0.055), rubber)

	for x: float in [-1.07, 1.07]:
		_panel(Vector3(x, 1.69, -0.34), Vector3(0.09, 1.26, 0.11), bare_metal)
	var hood := _panel(Vector3(0, 2.39, -0.02), Vector3(2.78, 0.10, 1.12), steel)
	hood.rotation.x = deg_to_rad(-5.0)
	_panel(Vector3(0, 2.30, 0.52), Vector3(2.80, 0.33, 0.08), enamel)
	_panel(Vector3(0, 2.13, 0.44), Vector3(2.38, 0.035, 0.10), lamp_glass)

	var sign := Label3D.new()
	sign.text = "ASSAY  /  UPGRADES"
	sign.font_size = 80
	sign.pixel_size = 0.0029
	sign.outline_size = 0
	sign.modulate = Color("19282a")
	sign.position = Vector3(0, 2.305, 0.569)
	add_child(sign)

	# Silhouette of a small sample press, with the anvil directly beneath its ram.
	_panel(Vector3(-0.71, 1.15, 0.02), Vector3(0.55, 0.08, 0.41), rubber)
	_panel(Vector3(-0.88, 1.42, -0.13), Vector3(0.13, 0.56, 0.13), bare_metal)
	_panel(Vector3(-0.70, 1.71, -0.10), Vector3(0.52, 0.15, 0.24), enamel)
	_panel(Vector3(-0.53, 1.56, -0.09), Vector3(0.10, 0.17, 0.10), bare_metal)
	var tray := _panel(Vector3(0.59, 1.17, 0.08), Vector3(0.68, 0.13, 0.35), rubber)
	tray.rotation.x = deg_to_rad(12.0)
	var scale_readout := _panel(Vector3(0.59, 1.245, 0.075), Vector3(0.45, 0.012, 0.16), lamp_glass)
	scale_readout.rotation.x = tray.rotation.x

	var work_light := OmniLight3D.new()
	work_light.light_color = Color("ffcc87")
	work_light.omni_range = 3.4
	work_light.light_energy = 0.65
	work_light.position = Vector3(0, 2.03, 0.32)
	add_child(work_light)


func _paint(hex: String, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(hex)
	material.metallic = metal
	material.roughness = 0.72
	return material


func _panel(at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var panel_mesh := BoxMesh.new()
	panel_mesh.size = dimensions
	panel_mesh.material = material
	var panel := MeshInstance3D.new()
	panel.mesh = panel_mesh
	panel.position = at
	add_child(panel)
	return panel


# --- Menu -------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 10
	_ui.visible = false
	add_child(_ui)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.1, 0.09, 0.96)
	style.border_color = Color(0.95, 0.7, 0.2)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var title := _label("SHOP", 32, Color(0.95, 0.75, 0.3))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_money_label = _label("", 28, Color(0.55, 1.0, 0.6))
	header.add_child(_money_label)

	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	# The list scrolls once it is taller than the screen allows (mouse wheel).
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, minf(500.0, get_viewport().get_visible_rect().size.y - 330.0))
	box.add_child(scroll)
	scroll.add_child(grid)
	for row in ROWS:
		var card := PanelContainer.new()
		var card_style := StyleBoxFlat.new()
		card_style.bg_color = Color(1, 1, 1, 0.04)
		card_style.set_corner_radius_all(8)
		card_style.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", card_style)
		grid.add_child(card)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		card.add_child(line)
		var info := VBoxContainer.new()
		info.custom_minimum_size = Vector2(330, 0)
		info.add_theme_constant_override("separation", 0)
		line.add_child(info)
		info.add_child(_label(row["title"], 19, Color.WHITE))
		var current := _label("", 14, Color(0.8, 0.8, 0.8))
		info.add_child(current)
		var next := _label("", 14, Color(0.6, 0.9, 1.0))
		info.add_child(next)
		var button := Button.new()
		button.add_theme_stylebox_override("normal", _button_style(Color(0.2, 0.55, 0.3)))
		button.add_theme_stylebox_override("hover", _button_style(Color(0.25, 0.68, 0.36)))
		button.add_theme_stylebox_override("pressed", _button_style(Color(0.15, 0.45, 0.25)))
		button.add_theme_stylebox_override("disabled", _button_style(Color(0.25, 0.25, 0.25)))
		button.custom_minimum_size = Vector2(100, 44)
		button.add_theme_font_size_override("font_size", 18)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var kind: String = row["kind"]
		button.pressed.connect(func() -> void: _buy(kind))
		line.add_child(button)
		_rows[kind] = {"current": current, "next": next, "button": button}

	box.add_child(HSeparator.new())
	var footer := HBoxContainer.new()
	box.add_child(footer)
	var hint := _label("Press E or Esc to close.  Some upgrades need crafted bars or bricks: make them in your inventory (I).", 14, Color(1, 1, 1, 0.6))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	var restart := Button.new()
	restart.text = "Start over"
	restart.add_theme_font_size_override("font_size", 14)
	restart.add_theme_stylebox_override("normal", _button_style(Color(0.45, 0.15, 0.12)))
	restart.add_theme_stylebox_override("hover", _button_style(Color(0.6, 0.2, 0.15)))
	restart.pressed.connect(func() -> void:
		if restart.text == "Start over":
			restart.text = "Click again to wipe your save"
		else:
			restart.text = "Start over"
			close()
			start_over_requested.emit())
	footer.add_child(restart)


func _buy(kind: String) -> void:
	var next := Game.next_upgrade(kind)
	if Game.buy(kind):
		Game.show_toast("Upgraded!")
		Sfx.play("buy")
	else:
		Sfx.play("deny")
		if not next.is_empty() and not Game.has_materials(next.get("materials", {})):
			Game.show_toast("Missing materials. Craft them in your inventory (I)")
		else:
			Game.show_toast("Not enough money")


func _refresh() -> void:
	_money_label.text = "$%d" % Game.money
	for kind in _rows:
		var r: Dictionary = _rows[kind]
		var ladder := Game.ladder(kind)
		var cur: Dictionary = ladder[Game.level(kind)]
		var next := Game.next_upgrade(kind)
		r["current"].text = "Now: " + _describe(kind, cur)
		var button: Button = r["button"]
		if next.is_empty():
			r["next"].text = "Maxed out"
			button.text = "MAX"
			button.disabled = true
		else:
			var mats: Dictionary = next.get("materials", {})
			var need := ""
			for id in mats:
				need += "  + %d %s (%d)" % [mats[id], Blocks.block_name(id), Game.material_count(id)]
			r["next"].text = "Next: " + _describe(kind, next) + need
			button.text = "$%d" % next["cost"]
			button.disabled = Game.money < next["cost"] or not Game.has_materials(mats)


func _describe(kind: String, entry: Dictionary) -> String:
	match kind:
		"tool":
			return "%s  (power %.1f)" % [entry["name"], entry["power"]]
		"dig":
			return "%.1f block radius" % entry["radius"]
		"backpack":
			return "holds %d blocks" % entry["capacity"]
		"weapon":
			return "%s  (%d damage, %.0f shots/s)" % [entry["name"], entry["damage"], entry["shots_per_second"]]
		"armor":
			return "%s  (%d health)" % [entry["name"], entry["health"]]
		"refinery":
			return "%s  (+%d%% sell price)" % [entry["name"], roundi(entry["sell_bonus"] * 100.0)]
		"medbay":
			return "%s  (heal %d/s)" % [entry["name"], entry["regen"]]
		"jetpack":
			return entry["name"] if entry["fuel"] <= 0.0 else "%s  (%.1fs of fuel)" % [entry["name"], entry["fuel"]]
		"jet_recharge":
			return "%s  (%.2f fuel/s)" % [entry["name"], entry["recharge"]]
		"spike":
			if entry["range"] <= 0.0:
				return entry["name"]
			return "%s  (%dm, finds caves%s)" % [entry["name"], entry["range"], " and ore" if entry["ore"] else ""]
		"splitter":
			return entry["name"] if entry["cells"] <= 0 else "%s  (peels up to %d blocks of ore)" % [entry["name"], entry["cells"] / 8]
		"hauler":
			return entry["name"] if entry["capacity"] <= 0 else "%s  (carries %d, %.0f m/s)" % [entry["name"], entry["capacity"], entry["speed"]]
		"tank":
			return entry["name"] if entry["bore"] <= 0.0 else "%s  (%.1fm bore, holds %d)" % [entry["name"], entry["bore"], entry["hopper"]]
	return ""


func _button_style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	return s


func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
