extends Control
## Small, vector-drawn instrument symbols. Globe meridians are clipped at the limb.
const Ink = preload("res://solar/ui/field_ink.gd")
var kind := "globe"
var tint := Ink.ICE
var bearing := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _stroke(points: Array, color: Color, width := 1.4) -> void:
	draw_polyline(PackedVector2Array(points),color,width,true)

func _draw() -> void:
	var scale_factor := minf(size.x,size.y)/48.0
	if scale_factor <= 0: return
	draw_set_transform(size*0.5,0,Vector2.ONE*scale_factor)
	var dark := Color(tint,.42)
	match kind:
		"globe", "insignia":
			draw_circle(Vector2.ZERO,15,Color(Ink.ICE,.055))
			draw_arc(Vector2.ZERO,15,0,TAU,64,tint,1.45,true)
			for deg in [-50,0,50]:
				var meridian := []
				var lat := []
				var angle := deg_to_rad(float(deg))
				for i in 25:
					var a := -PI*.5+PI*i/24.0
					meridian.append(Vector2(sin(angle)*cos(a),sin(a)).rotated(bearing)*15.0)
					lat.append(Vector2(sin(a)*cos(angle),sin(angle)).rotated(bearing)*15.0)
				_stroke(meridian,dark,1)
				_stroke(lat,dark,1)
			if kind=="insignia":
				_stroke([Vector2(-22,12),Vector2(-15,10),Vector2(5,-2),Vector2(21,-12)],Ink.COPPER,2.2)
				draw_circle(Vector2(20,-12),2.4,Ink.COPPER)
			else:
				draw_line(Vector2(-21,0),Vector2(-17,0),tint,1)
				draw_line(Vector2(17,0),Vector2(21,0),tint,1)
		"mining":
			_stroke([Vector2(-12,14),Vector2(7,-9),Vector2(11,-6),Vector2(-9,17),Vector2(-12,14)],tint)
			_stroke([Vector2(-12,-10),Vector2(4,-11),Vector2(10,-9),Vector2(16,0),Vector2(6,-5),Vector2(-12,-10)],Ink.COPPER)
		"drill":
			_stroke([Vector2(-15,-8),Vector2(4,-8),Vector2(7,-4),Vector2(7,4),Vector2(3,8),Vector2(-15,8),Vector2(-15,-8)],tint)
			_stroke([Vector2(7,-4),Vector2(19,0),Vector2(7,4)],Ink.COPPER)
			_stroke([Vector2(-9,8),Vector2(-11,15),Vector2(-7,15),Vector2(-4,8)],tint)
			for i in 3: draw_line(Vector2(-11+4*i,-4),Vector2(-11+4*i,2),dark,1.5)
		"machinery":
			_stroke([Vector2(-16,13),Vector2(-12,8),Vector2(12,8),Vector2(15,13),Vector2(-16,13)],tint)
			_stroke([Vector2(-9,8),Vector2(-7,-6),Vector2(7,-6),Vector2(9,8)],tint)
			_stroke([Vector2(0,-6),Vector2(0,-15),Vector2(10,-15)],Ink.COPPER)
		"construction", "cargo":
			_stroke([Vector2(-14,-5),Vector2(0,-13),Vector2(14,-5),Vector2(14,9),Vector2(0,16),Vector2(-14,9),Vector2(-14,-5),Vector2(0,2),Vector2(14,-5)],tint)
			draw_line(Vector2(0,2),Vector2(0,16),Ink.COPPER,1.4,true)
		"components":
			draw_arc(Vector2.ZERO,10,0,TAU,24,tint,2,true)
			draw_arc(Vector2.ZERO,4,0,TAU,16,Ink.COPPER,1.6,true)
			for i in 8:
				var radial := Vector2.RIGHT.rotated(TAU*i/8.0)
				draw_line(radial*12,radial*16,tint,3,true)
		"charges":
			_stroke([Vector2(-8,-5),Vector2(8,-5),Vector2(8,13),Vector2(-8,13),Vector2(-8,-5)],tint)
			_stroke([Vector2(0,-5),Vector2(0,-11),Vector2(6,-15)],Ink.COPPER)
		"contract":
			_stroke([Vector2(-11,-14),Vector2(10,-14),Vector2(10,14),Vector2(-11,14),Vector2(-11,-14)],tint)
			for y in [-6,0,6]:
				draw_line(Vector2(-6,y),Vector2(5,y),Ink.COPPER,1.5)
		"vehicle":
			_stroke([Vector2(-16,6),Vector2(-9,-4),Vector2(7,-4),Vector2(15,3),Vector2(12,8),Vector2(-14,8),Vector2(-16,6)],tint)
			draw_line(Vector2(-11,12),Vector2(-4,12),Ink.COPPER,1.6)
			draw_line(Vector2(4,12),Vector2(11,12),Ink.COPPER,1.6)
		"crystal":
			_stroke([Vector2(-11,-3),Vector2(-2,-13),Vector2(11,-6),Vector2(5,10),Vector2(-3,15),Vector2(-11,-3),Vector2(11,-6)],tint)
			_stroke([Vector2(-2,-13),Vector2(0,-4),Vector2(-3,15)],Ink.COPPER)

