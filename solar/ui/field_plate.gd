extends PanelContainer
## A translucent instrument plate for the field HUD: a dark ruled card the world
## shows through, with thin copper corner ticks like the title frame.
const Ink = preload("res://solar/ui/field_ink.gd")
## Length of the copper ticks at each corner; 0 hides them.
var tick := 7.0
## A copper rule down the left edge marks a card that asks for action (the guide).
var accent := false

func _init(padding_x := 12, padding_y := 9, opacity := .74) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := StyleBoxFlat.new()
	look.bg_color = Color(Ink.INK, opacity)
	look.border_color = Color(Ink.LINE, .85)
	look.set_border_width_all(1)
	look.set_corner_radius_all(1)
	look.content_margin_left = padding_x
	look.content_margin_right = padding_x
	look.content_margin_top = padding_y
	look.content_margin_bottom = padding_y
	add_theme_stylebox_override("panel", look)

func set_accent(on: bool) -> void:
	accent = on
	var look: StyleBoxFlat = get_theme_stylebox("panel")
	look.border_width_left = 3 if on else 1
	look.border_color = Color(Ink.COPPER, .95) if on else Color(Ink.LINE, .85)
	look.border_width_top = 0 if on else 1
	look.border_width_right = 0 if on else 1
	look.border_width_bottom = 0 if on else 1
	queue_redraw()

func _draw() -> void:
	if tick <= 0.0:
		return
	var w := size.x
	var h := size.y
	var ink := Color(Ink.COPPER, .9)
	for corner: Vector2 in [Vector2(0,0), Vector2(1,0), Vector2(0,1), Vector2(1,1)]:
		if accent and corner.x == 0.0:
			continue
		var dir := Vector2(1.0-2.0*corner.x, 1.0-2.0*corner.y)
		# The ticks sit just outside the plate, like registration marks.
		var at := Vector2(corner.x*w, corner.y*h) - dir*3.0
		draw_line(at, at + Vector2(dir.x*tick, 0), ink, 1.0)
		draw_line(at, at + Vector2(0, dir.y*tick), ink, 1.0)
