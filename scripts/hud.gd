class_name Hud
extends CanvasLayer
## On-screen info: money, backpack, depth, what you are aiming at, mining progress.

var player: Player
var shop: Shop
var builder: BaseBuilder
var tank: DrillTank
var board: ContractBoard
var _build_label: RichTextLabel
var _help: Label
var _show_controls := false

var _money: Label
var _bag: Label
var _depth: Label
var _tool: Label
var _prompt: Label
var _contract_panel: Panel
var _contract: Label
var _target: Label
var _progress: ProgressBar
var _toast: Label
var _toast_time := 0.0
var _health_bar: ProgressBar
var _health_label: Label
var _hurt_overlay: ColorRect
var _hurt := 0.0
var _fuel_bar: ProgressBar
var _goal: Label


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Red flash at the screen edges when hurt.
	_hurt_overlay = ColorRect.new()
	_hurt_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vignette := ShaderMaterial.new()
	vignette.shader = Shader.new()
	vignette.shader.code = """shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(0.8, 0.0, 0.0, smoothstep(0.25, 0.75, d) * strength);
}"""
	_hurt_overlay.material = vignette
	root.add_child(_hurt_overlay)

	var gauge := _instrument_panel(root)
	gauge.position = Vector2(16, 16)
	gauge.size = Vector2(224, 110)
	_money = _label(gauge, 23, Color("#d8e9c6"))
	_money.position = Vector2(12, 5)
	_depth = _label(gauge, 15, Color("#e6ca96"))
	_depth.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_depth.position = Vector2(116, 12)
	_depth.size.x = 96
	_bag = _label(gauge, 16)
	_bag.position = Vector2(12, 39)
	_tool = _label(root, 15, Color("#e6ddcb"))
	_tool.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_tool.position += Vector2(20, -54)

	_health_bar = ProgressBar.new()
	_health_bar.show_percentage = false
	_health_bar.position = Vector2(12, 70)
	_health_bar.size = Vector2(200, 17)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.5)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#985047")
	fill.set_corner_radius_all(4)
	_health_bar.add_theme_stylebox_override("background", bg)
	_health_bar.add_theme_stylebox_override("fill", fill)
	gauge.add_child(_health_bar)
	_health_label = _label(gauge, 13)
	_health_label.position = Vector2(17, 69)

	_fuel_bar = ProgressBar.new()
	_fuel_bar.show_percentage = false
	_fuel_bar.position = Vector2(12, 94)
	_fuel_bar.size = Vector2(200, 6)
	var fuel_fill := StyleBoxFlat.new()
	fuel_fill.bg_color = Color(1.0, 0.6, 0.15)
	fuel_fill.set_corner_radius_all(3)
	_fuel_bar.add_theme_stylebox_override("background", bg)
	_fuel_bar.add_theme_stylebox_override("fill", fuel_fill)
	gauge.add_child(_fuel_bar)

	var orders := _instrument_panel(root)
	orders.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	orders.offset_left = -282
	orders.offset_right = -16
	orders.offset_top = 16
	orders.offset_bottom = 88
	_goal = _label(orders, 15, Color("#f5dfb2"))
	_goal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_goal.offset_left = 10
	_goal.offset_right = -10
	_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_goal.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_contract_panel = _instrument_panel(root)
	_contract_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_contract_panel.offset_left = -282
	_contract_panel.offset_right = -16
	_contract_panel.offset_top = 96
	_contract_panel.offset_bottom = 152
	_contract = _label(_contract_panel, 14, Color("#bfe8c4"))
	_contract.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_contract.offset_left = 10
	_contract.offset_right = -10
	_contract.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_contract.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_contract.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Game.player_hurt.connect(func(amount: float) -> void: _hurt = clampf(_hurt + amount / 25.0, 0.4, 1.0))

	_prompt = _label(root, 22, Color(1.0, 0.85, 0.4))
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.custom_minimum_size = Vector2(400, 0)
	_prompt.position += Vector2(-200, 90)

	var reticle := Panel.new()
	var dot := StyleBoxFlat.new()
	dot.bg_color = Color("#fff4d9")
	dot.border_color = Color("#393c3a")
	dot.set_border_width_all(1)
	dot.set_corner_radius_all(3)
	reticle.add_theme_stylebox_override("panel", dot)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	reticle.offset_left = -3
	reticle.offset_top = -3
	reticle.offset_right = 3
	reticle.offset_bottom = 3

	_target = _label(root, 18)
	_target.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target.custom_minimum_size = Vector2(400, 0)
	_target.position += Vector2(-200, 28)

	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(160, 10)
	_progress.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_progress.position += Vector2(-80, 56)
	_progress.max_value = 1.0
	root.add_child(_progress)

	_toast = _label(root, 17, Color("#ffe6aa"))
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.custom_minimum_size = Vector2(700, 0)
	_toast.position += Vector2(-350, -146)

	_help = _label(root, 14, Color(1, 1, 1, 0.7))
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_help.position += Vector2(20, -31)
	_help.text = "M   Survey map     N   Mini map     F1   Controls"

	_build_label = RichTextLabel.new()
	_build_label.bbcode_enabled = true
	_build_label.fit_content = true
	_build_label.scroll_active = false
	_build_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_label.add_theme_font_size_override("normal_font_size", 16)
	_build_label.add_theme_constant_override("outline_size", 6)
	_build_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_build_label.custom_minimum_size = Vector2(1300, 0)
	_build_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_build_label.position += Vector2(-650, -100)
	root.add_child(_build_label)

	Game.toast.connect(_on_toast)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_F1 and event.pressed and not event.echo and not Game.ui_open:
		_show_controls = not _show_controls
		_help.text = "WASD move    Shift sprint    Space jump / jetpack    LMB mine    RMB shoot\nI inventory    M survey map    N mini map    E interact    B build    T beacon    R base    Esc menu    F1 hide" if _show_controls else "M   Survey map     N   Mini map     F1   Controls"
		_help.offset_top = -52 if _show_controls else -31
		_tool.offset_top = -76 if _show_controls else -54
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_money.text = "$%d" % Game.money
	var bag_text := "Backpack %d / %d" % [Game.backpack_count(), Game.backpack_capacity()]
	if Game.backpack_count() > 0:
		bag_text += "   $%d" % Game.backpack_value()
	if Game.is_backpack_full():
		bag_text += "   FULL"
	_bag.text = bag_text

	_tool.text = "%s   Dig size %.1f   %s" % [Game.tool()["name"], Game.dig_radius(), Game.weapon()["name"]]
	_build_label.visible = (Game.building and builder != null) or Game.driving
	_help.visible = not _build_label.visible
	_tool.visible = not _build_label.visible
	if Game.driving:
		var t := Game.tank()
		var full: bool = Game.tank_cargo_amount() >= t["hopper"] - 0.01
		var hopper := "Hopper %d / %d   $%d" % [floori(Game.tank_cargo_amount()), t["hopper"], Game.tank_cargo_value()]
		_build_label.text = "[center][color=#ffd060]%s[/color]   [color=%s]%s%s[/color]   %s" % [t["name"], "#ff7a6a" if full else "#dddddd", hopper, "  FULL" if full else "", "[color=#ff9a4a]CLEAR PASSAGE: spoil is thrown away[/color]" if Game.tank_discard else "[color=#999999]C clear passage[/color]"] \
			+ "\n[color=#bbbbbb]W/S drive   A/D turn   Mouse aim drill   Hold left click drill   Drive onto the sell pad to sell   R garage   F get out[/color][/center]"
	elif _build_label.visible:
		var parts := []
		for i in Buildables.PIECES.size():
			var p: Dictionary = Buildables.PIECES[i]
			var text := "%d %s" % [(i + 1) % 10, p["name"]]
			parts.append("[color=#7dffa0][b][ %s ][/b][/color]" % text if i == builder.selected else "[color=#dddddd]%s[/color]" % text)
		var sel := builder.selected_piece()
		var have := []
		var mats: Dictionary = sel.get("materials", {})
		for id in mats:
			have.append("%d %s" % [Game.material_count(id), Blocks.block_name(id)])
		var cost_color := "#7dffa0" if builder.can_afford(sel) else "#ff7a6a"
		_build_label.text = "[center][color=#ffd060]BUILD[/color]  " + "  ".join(parts) \
			+ "\n[color=%s]%s costs %s[/color]   [color=#999999](you have %s)[/color]" % [cost_color, sel["name"], BaseBuilder.cost_text(sel), ", ".join(have) if have.size() > 0 else "$%d" % Game.money] \
			+ "\n[color=#bbbbbb]Q rotate   Left click place   Right click remove (materials back)   B or Esc exit[/color][/center]"
	var jp := Game.jetpack()
	_fuel_bar.visible = jp["fuel"] > 0.0
	if _fuel_bar.visible:
		_fuel_bar.max_value = jp["fuel"]
		_fuel_bar.value = Game.jet_fuel
	var goal := Game.current_goal()
	if goal.is_empty():
		_goal.text = "All goals done. Now strip the planet bare!"
	else:
		var prog := Game.goal_progress(goal)
		_goal.text = "%s\n%s / %s    +$%d" % [goal["text"], _short(mini(prog, goal["target"])), _short(goal["target"]), goal["reward"]]
	_contract_panel.visible = not Game.contract.is_empty()
	if _contract_panel.visible:
		_contract.text = "Contract: %s\n%s    +$%d" % [Game.contract["text"], ContractBoard.progress_text(Game.contract), Game.contract["reward"]]
	_health_bar.max_value = Game.max_health()
	_health_bar.value = Game.health
	_health_label.text = "Health %d / %d" % [ceili(Game.health), Game.max_health()]
	_hurt = maxf(_hurt - delta * 1.5, 0.0)
	(_hurt_overlay.material as ShaderMaterial).set_shader_parameter("strength", _hurt)
	_prompt.text = "Press E to shop" if shop and shop.is_player_near() and not shop.is_open() else ""
	if board and board.is_player_near() and not Game.ui_open:
		_prompt.text = "Press E for contracts"
	if tank and tank.is_player_near():
		_prompt.text = "Press F to drive the %s" % Game.tank()["name"]

	if player:
		var feet := player.global_position - player.world.up_at(player.global_position) * 0.85
		var depth := roundi(player.world.depth_at(feet))
		var maximum := WorldConfig.LEGACY_SURFACE_Y if player.world.legacy_quarry else WorldConfig.PLANET_RADIUS
		_depth.modulate = Color.WHITE.lerp(Color("#ffa587"), clampf(depth / maxf(maximum, 1.0), 0.0, 1.0))
		_depth.text = "Depth %dm" % depth if depth > 0 else "Surface"
		if player.target["hit"] and not Game.building:
			var id: int = player.target["id"]
			var value := Blocks.value(id)
			var extra := ""
			if Blocks.hardness(id) < 0.0:
				extra = "  (unbreakable)"
			elif value > 0:
				extra = "  $%d" % value
			_target.text = Blocks.block_name(id) + extra
		else:
			_target.text = ""
		_progress.value = player.mine_progress
		_progress.visible = player.mine_progress > 0.0

	_toast_time = maxf(_toast_time - delta, 0.0)
	_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)


func _short(n: int) -> String:
	if n >= 10000:
		return "%dk" % (n / 1000)
	return str(n)


func _on_toast(text: String) -> void:
	_toast.text = text
	_toast_time = 3.0


func _instrument_panel(parent: Control) -> Panel:
	var panel := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.083, 0.09, 0.80)
	style.border_width_top = 2
	style.border_color = Color("#b89863")
	style.set_corner_radius_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


func _label(parent: Control, font_size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l
