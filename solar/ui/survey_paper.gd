extends Control
## Quiet engraved grid on full-screen instruments; registration marks on a live view.
const Ink = preload("res://solar/ui/field_ink.gd")
var camera_view := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)

func _draw() -> void:
	if not camera_view:
		draw_rect(Rect2(Vector2.ZERO,size),Ink.INK)
		for x in range(0,ceili(size.x),48):
			draw_line(Vector2(x,0),Vector2(x,size.y),Color(Ink.ICE,.045),1)
		for y in range(0,ceili(size.y),48):
			draw_line(Vector2(0,y),Vector2(size.x,y),Color(Ink.ICE,.045),1)
	# On the live camera only, the upper and lower index marks frame the scene.
	var line := Color(Ink.ICE,.32 if camera_view else .15)
	for x in range(20,maxi(20,int(size.x)-19),24):
		var long_mark := (x-20) % 120 == 0
		var length := 7.0 if long_mark else 3.0
		draw_line(Vector2(x,12),Vector2(x,12+length),line,1)
		draw_line(Vector2(x,size.y-12),Vector2(x,size.y-12-length),line,1)
	var pad := Vector2(13,12)
	for pair in [Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
		var direction := Vector2.ONE-2.0*Vector2(pair)
		var at := Vector2(pair)*size+direction*pad
		draw_line(at,at+Vector2(direction.x*17,0),Ink.COPPER,1)
		draw_line(at,at+Vector2(0,direction.y*10),Ink.COPPER,1)

