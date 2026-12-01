class_name ContractBoard
extends Node3D
## The contract board at the base. Walk up and press E to see three offered side jobs,
## take one, check on it, abandon it, or hand over materials for a delivery job.
## The jobs themselves are made in Contracts and tracked in Game.

const USE_DISTANCE := 3.0

var player: Player

var _ui: CanvasLayer
var _active_box: VBoxContainer
var _offers_box: VBoxContainer
var _sign: Label3D
var _pin_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	_build_board()
	_build_ui()
	Game.contract_changed.connect(func() -> void:
		_update_board()
		if is_open():
			_refresh())
	Game.storage_changed.connect(func() -> void: if is_open(): _refresh())
	_update_board()


func is_player_near() -> bool:
	return player != null and not player.driving and player.global_position.distance_to(global_position) < USE_DISTANCE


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
	elif event.is_action_pressed("interact") and is_player_near() and not Game.ui_open:
		open()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open() and not is_player_near():
		close()


## Text for the HUD: the job you're on and how far along it is.
static func progress_text(c: Dictionary) -> String:
	if c.is_empty():
		return ""
	match c["kind"]:
		"cave":
			return "Find one"
		"split":
			return "Best strike %.1f / %d" % [c["progress"], c["target"]]
		"deliver":
			return "You have %d / %d" % [Game.material_count(c["id"]), c["target"]]
	return "%d / %d" % [floori(c["progress"]), c["target"]]


# --- The board in the world -----------------------------------------------------------

func _build_board() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("6b4a2e")
	wood.roughness = 0.85
	var cork := StandardMaterial3D.new()
	cork.albedo_color = Color("b48a5a")
	cork.roughness = 0.95
	var body := StaticBody3D.new()
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.2, 2.4, 0.3)
	shape.shape = box
	shape.position.y = 1.2
	body.add_child(shape)
	for x: float in [-1.0, 1.0]:
		_box(Vector3(x, 1.15, 0), Vector3(0.12, 2.3, 0.12), wood)
	_box(Vector3(0, 1.55, 0), Vector3(2.0, 1.2, 0.08), cork)
	_box(Vector3(0, 2.25, 0.02), Vector3(2.2, 0.12, 0.2), wood)
	# Three paper slips, one per offer; they light up when there's an offer.
	for i in 3:
		var paper := StandardMaterial3D.new()
		paper.albedo_color = Color("efe6d0")
		paper.roughness = 0.9
		var slip := _box(Vector3(-0.6 + i * 0.6, 1.5, 0.05), Vector3(0.42, 0.56, 0.01), paper)
		slip.rotation.z = deg_to_rad([-4.0, 2.0, 5.0][i])
		var pin := StandardMaterial3D.new()
		pin.albedo_color = Color(0.85, 0.2, 0.15)
		pin.emission_enabled = true
		pin.emission = Color(1.0, 0.3, 0.2)
		_box(Vector3(-0.6 + i * 0.6, 1.74, 0.07), Vector3(0.05, 0.05, 0.04), pin)
		_pin_mats.append(pin)
	_sign = Label3D.new()
	_sign.text = "CONTRACTS"
	_sign.font_size = 72
	_sign.pixel_size = 0.0035
	_sign.modulate = Color("f5dfb2")
	_sign.outline_size = 8
	_sign.position = Vector3(0, 2.25, 0.12)
	add_child(_sign)


func _update_board() -> void:
	for i in _pin_mats.size():
		_pin_mats[i].emission_energy_multiplier = 1.5 if i < Game.contract_offers.size() and Game.contract.is_empty() else 0.0
	_sign.text = "CONTRACTS" if Game.contract.is_empty() else "CONTRACT TAKEN"


func _box(at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	m.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	add_child(mi)
	return mi


# --- Menu -----------------------------------------------------------------------------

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
	style.bg_color = Color(0.1, 0.09, 0.08, 0.96)
	style.border_color = Color(0.95, 0.75, 0.3)
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_text("CONTRACTS", 32, Color(0.95, 0.75, 0.3)))
	box.add_child(_text("Side jobs that pay cash. Take one at a time.", 15, Color(1, 1, 1, 0.65)))
	box.add_child(HSeparator.new())
	_active_box = VBoxContainer.new()
	_active_box.add_theme_constant_override("separation", 8)
	box.add_child(_active_box)
	_offers_box = VBoxContainer.new()
	_offers_box.add_theme_constant_override("separation", 8)
	box.add_child(_offers_box)
	box.add_child(HSeparator.new())
	box.add_child(_text("Press E or Esc to close.", 14, Color(1, 1, 1, 0.6)))


func _refresh() -> void:
	for c in _active_box.get_children():
		c.queue_free()
	for c in _offers_box.get_children():
		c.queue_free()
	var active := Game.contract
	if not active.is_empty():
		_active_box.add_child(_text("Your contract", 18, Color(0.55, 1.0, 0.6)))
		var buttons: Array[Button] = []
		if active["kind"] == "deliver":
			var hand := _button("Hand over", Color(0.2, 0.55, 0.3))
			hand.disabled = Game.material_count(active["id"]) < int(active["target"])
			hand.pressed.connect(func() -> void:
				if Game.turn_in_contract():
					_refresh())
			buttons.append(hand)
		var drop := _button("Abandon", Color(0.5, 0.2, 0.18))
		drop.pressed.connect(func() -> void: Game.abandon_contract())
		buttons.append(drop)
		_active_box.add_child(_card(active, progress_text(active), buttons))
		_offers_box.add_child(_text("Finish or abandon it to take another.", 14, Color(1, 1, 1, 0.5)))
		return
	_offers_box.add_child(_text("Offers", 18, Color.WHITE))
	for i in Game.contract_offers.size():
		var c: Dictionary = Game.contract_offers[i]
		var take := _button("Take", Color(0.2, 0.55, 0.3))
		take.pressed.connect(func() -> void:
			Sfx.play("buy", -6.0)
			Game.accept_contract(i))
		_offers_box.add_child(_card(c, _describe(c), [take]))


func _describe(c: Dictionary) -> String:
	match c["kind"]:
		"sell": return "Mine it and sell it at the weighbridge."
		"deliver": return "Bring it here (from storage or your backpack). You have %d." % Game.material_count(c["id"])
		"cave": return "Find an open cave you didn't dig. A Listening Spike (G) helps."
		"kill": return "Monsters live underground."
		"split": return "Use the Seam Splitter (V) on a big vein."
	return ""


func _card(c: Dictionary, sub: String, buttons: Array[Button]) -> PanelContainer:
	var card := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(1, 1, 1, 0.05)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", s)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	card.add_child(line)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	line.add_child(info)
	info.add_child(_text(c["text"], 19, Color.WHITE))
	info.add_child(_text(sub, 14, Color(0.75, 0.75, 0.75)))
	var pay := _text("+$%d" % c["reward"], 20, Color(0.55, 1.0, 0.6))
	pay.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(pay)
	for b in buttons:
		line.add_child(b)
	return card


func _button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(8)
		match state:
			"normal": st.bg_color = color
			"hover": st.bg_color = color.lightened(0.15)
			"pressed": st.bg_color = color.darkened(0.2)
			"disabled": st.bg_color = Color(0.25, 0.25, 0.25)
		b.add_theme_stylebox_override(state, st)
	return b


func _text(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l
