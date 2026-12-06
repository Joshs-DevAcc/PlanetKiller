extends Button
const Ink = preload("res://solar/ui/field_ink.gd")
var menu_entry := false
var response := 0.0:
	set(value):
		response = value
		queue_redraw()
var motion: Tween

func _ready() -> void:
	mouse_entered.connect(_engage)
	mouse_exited.connect(_engage)
	focus_entered.connect(_engage)
	focus_exited.connect(_engage)

func _engage() -> void:
	if motion: motion.kill()
	motion = create_tween()
	var lit := not disabled and (is_hovered() or has_focus())
	motion.tween_property(self,"response",1.0 if lit else 0.0,.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	if not menu_entry:
		# Secondary buttons answer the cursor with a copper rule that opens from the centre.
		if response > .01 and not get_meta("primary",false):
			var half := size.x*.5*response
			draw_line(Vector2(size.x*.5-half,size.y-1.5),Vector2(size.x*.5+half,size.y-1.5),Ink.COPPER,2.0)
		return
	var dark: bool = get_meta("primary",false) or is_hovered()
	var color := Ink.INK if dark else Ink.ICE
	var point := Vector2(size.x-28.0+response*4.0,size.y*.5)
	draw_line(point-Vector2(7,0),point+Vector2(5,0),color,1.5,true)
	draw_polyline(PackedVector2Array([point+Vector2(1,-4),point+Vector2(5,0),point+Vector2(1,4)]),color,1.5,true)

