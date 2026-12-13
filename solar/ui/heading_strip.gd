extends Control
## A short compass tape at the top of the field view. Ticks every 15 degrees,
## cardinals relative to the world's north pole, and a copper caret at the centre.
const Ink = preload("res://solar/ui/field_ink.gd")
## Heading in degrees, 0 = toward the north pole, 90 = east.
var heading := 0.0:
	set(value):
		if not is_equal_approx(value, heading):
			heading = value
			queue_redraw()
var font: Font
const SPAN := 120.0
const CARDINALS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font == null:
		font = get_theme_default_font()

func _draw() -> void:
	var w := size.x
	var mid := w*.5
	var base := 21.0
	var px_per_deg := w/SPAN
	# A faint plate so the ticks read against bright sky.
	draw_rect(Rect2(0, 0, w, size.y), Color(Ink.INK, .55))
	draw_rect(Rect2(0, 0, w, size.y), Color(Ink.LINE, .85), false, 1.0)
	draw_line(Vector2(6, base), Vector2(w-6, base), Color(Ink.LINE, .9), 1.0)
	for end: float in [0.0, w]:
		var dir := 1.0 if end == 0.0 else -1.0
		draw_line(Vector2(end - dir*3.0, -3.0), Vector2(end + dir*4.0, -3.0), Ink.COPPER, 1.0)
		draw_line(Vector2(end - dir*3.0, -3.0), Vector2(end - dir*3.0, 4.0), Ink.COPPER, 1.0)
		draw_line(Vector2(end - dir*3.0, size.y+3.0), Vector2(end + dir*4.0, size.y+3.0), Ink.COPPER, 1.0)
		draw_line(Vector2(end - dir*3.0, size.y+3.0), Vector2(end - dir*3.0, size.y-4.0), Ink.COPPER, 1.0)
	var first := int(floor((heading - SPAN*.5)/15.0))*15
	var last := int(ceil((heading + SPAN*.5)/15.0))*15
	for deg in range(first, last+1, 15):
		var x := mid + (float(deg) - heading)*px_per_deg
		if x < 2.0 or x > w-2.0:
			continue
		var edge := 1.0 - clampf(absf(x-mid)/(w*.5), 0.0, 1.0)
		var fade := smoothstep(0.0, .35, edge)
		var wrapped := posmod(deg, 360)
		var cardinal: bool = CARDINALS.has(wrapped)
		var major := wrapped % 90 == 0
		var length := 7.0 if major else (5.0 if cardinal else 3.0)
		draw_line(Vector2(x, base), Vector2(x, base-length), Color(Ink.QUIET, .9*fade), 1.0)
		if cardinal and font:
			var text: String = CARDINALS[wrapped]
			var pt := 12 if major else 10
			var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
			var tint := Ink.PAPER if major else Ink.QUIET
			if wrapped == 0:
				tint = Ink.ICE
			draw_string(font, Vector2(x - width*.5, base-8.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, Color(tint, fade))
	# The caret: where the pilot is looking.
	draw_colored_polygon(PackedVector2Array([Vector2(mid, base+1), Vector2(mid-5, base+8), Vector2(mid+5, base+8)]), Ink.COPPER)
	if font:
		var text := "%03d" % posmod(roundi(heading), 360)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(font, Vector2(mid - width*.5, base+19.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Ink.PAPER, .9))
