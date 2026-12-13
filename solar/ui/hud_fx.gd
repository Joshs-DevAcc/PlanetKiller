extends Control
## Field overlay drawn over the play HUD: a reticle that says what a click will do,
## floating pickups, the jetpack gauge and screen fades between scenes.

const Ink = preload("res://solar/ui/field_ink.gd")
const MINT := Ink.ICE
const AMBER := Ink.COPPER
const TEXT := Ink.PAPER
const INK := Ink.INK

## "none" (nothing in reach), "rock", "ore", "build", "use" (a terminal or hopper),
## "vehicle" or "creature" (a cave creature in arc pistol range).
var pin_camera: Camera3D
var pin_target := Vector3.INF
var pin_name := ""
var aim := "none"
var aim_label := ""
var fuel := 1.0
var show_fuel := false
var font: Font
var _pulse := 0.0
var _aim_blend := 0.0
var _fuel_alpha := 0.0
var _pickups: Array[Dictionary] = []
var _hurt := 0.0
const HURT := Color("#ff4a3a")
## Target ring for a creature under the reticle: copper running to red.
const PREY := Color("#ff6a3d")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if font == null:
		font = get_theme_default_font()

## A short kick of the reticle when a strike lands.
func pulse(strength := 1.0) -> void:
	_pulse = maxf(_pulse, strength)

## A red vignette at the screen edges when the suit takes a hit.
func hurt(strength := 1.0) -> void:
	_hurt = clampf(maxf(_hurt, strength), 0.0, 1.0)

## Rising "+3 Iron" labels that drift up from the reticle and fade.
func pickup(text: String, color: Color) -> void:
	# Pickups from the same strike stack in a column instead of overlapping.
	var row := 0
	for p in _pickups:
		if p.age < .05:
			row += 1
	_pickups.append({"text":text, "color":color, "age":0.0, "y":row*24.0})
	if _pickups.size() > 6:
		_pickups.pop_front()

func _process(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta*5.5)
	_hurt = maxf(0.0, _hurt - delta*2.2)
	_aim_blend = lerpf(_aim_blend, 0.0 if aim == "none" else 1.0, 1.0-exp(-delta*14.0))
	_fuel_alpha = lerpf(_fuel_alpha, 1.0 if show_fuel and fuel < .995 else 0.0, 1.0-exp(-delta*6.0))
	for p in _pickups:
		p.age += delta
	_pickups = _pickups.filter(func(p): return p.age < 1.5)
	queue_redraw()

func _aim_color() -> Color:
	match aim:
		"ore": return AMBER
		"rock", "vehicle": return TEXT
		"build", "use": return MINT
		"creature": return PREY
	return Color(TEXT, .45)

func _draw_destination() -> void:
	var c := size*.5
	var at := pin_camera.to_local(pin_target)
	var direction := Vector2(at.x,-at.y)
	if direction.is_zero_approx(): direction = Vector2.DOWN
	direction = direction.normalized()
	var distance := pin_camera.global_position.distance_to(pin_target)
	var marker := c
	var limit := size*.5-Vector2(128,145)
	var outside := at.z >= -.01
	if not outside:
		marker = pin_camera.unproject_position(pin_target)
		var offset := marker-c
		outside = absf(offset.x)>limit.x or absf(offset.y)>limit.y
	if outside:
		var edge := minf(limit.x/maxf(.001,absf(direction.x)),limit.y/maxf(.001,absf(direction.y)))
		marker = c+direction*edge
		var tip := marker+direction*12.0
		var wing := direction.orthogonal()*5.0
		draw_colored_polygon(PackedVector2Array([tip+direction*8.0,tip-wing,tip+wing]),MINT)
	var near_sight := marker.distance_to(c) < 49.0
	if not near_sight:
		var corners := PackedVector2Array()
		for i in 5: corners.append(marker+Vector2.UP.rotated(i*PI*.5)*8)
		draw_polyline(corners,INK,4,true)
		draw_polyline(corners,MINT,2,true)
	var label_at := c-Vector2(0,53) if near_sight else marker+Vector2(0,-16)
	_text("%s  ·  %.1f m" % [pin_name,distance],label_at,14,MINT)


func _draw() -> void:
	var c := size*0.5
	if _hurt > .01:
		_vignette(_hurt)
	if pin_target.is_finite() and is_instance_valid(pin_camera):
		_draw_destination()
	var color := _aim_color()
	# Four ticks open up when something is in reach and spring out on each hit.
	var gap := lerpf(3.0, 7.0, _aim_blend) + _pulse*7.0
	var length := lerpf(4.0, 7.0, _aim_blend)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + dir*gap
		var b := c + dir*(gap+length)
		draw_line(a, b, Color(INK, .55*color.a), 4.0, true)
		draw_line(a, b, color, 2.0, true)
	draw_circle(c, 1.6, color)
	if aim in ["ore", "use","build"] and _aim_blend > .05:
		var r := gap+length+4.0
		for corner in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var elbow := c + Vector2(corner)*r
			draw_polyline(PackedVector2Array([elbow-Vector2(corner.x*4,0),elbow,elbow-Vector2(0,corner.y*4)]), Color(color,.86*_aim_blend),1.5,true)
	if aim == "creature" and _aim_blend > .05:
		var ring := gap+length+6.0
		draw_arc(c, ring, 0.0, TAU, 40, Color(INK, .5*_aim_blend), 4.0, true)
		draw_arc(c, ring, 0.0, TAU, 40, Color(color, .9*_aim_blend), 2.0, true)
	if not aim_label.is_empty() and _aim_blend > .05 and font:
		_text(aim_label, c + Vector2(0, 38), 15, Color(color, _aim_blend))
	# Jet fuel: a thin arc left of the reticle, only while it is being used or refilling.
	if _fuel_alpha > .02:
		var radius := 34.0
		var start := PI*0.70
		var sweep := PI*0.60
		draw_arc(c, radius, start, start+sweep, 24, Color(INK, .5*_fuel_alpha), 6.0, true)
		var tint := MINT if fuel > .25 else Color("#ff8a6b")
		for i in 6:
			var a := start + sweep*i/6.0
			var level := clampf(fuel*6.0 - float(5-i),0,1)
			if level > .01:
				draw_arc(c,radius,a+.02,a+.02+(sweep/6.0-.04)*level,6,Color(tint,.95*_fuel_alpha),3,true)
	for p in _pickups:
		var t: float = p.age/1.5
		var alpha := 1.0 - t*t
		var rise := 70.0*ease(t, .4)
		var pop := 1.0 + .25*maxf(0.0, 1.0 - p.age*8.0)
		_text(p.text, c + Vector2(0, -40.0 - rise - p.y), int(19*pop), Color(p.color, alpha))

func _vignette(strength: float) -> void:
	# Four bands that fade from red at each edge to clear toward the middle.
	var band := minf(size.x, size.y) * .16
	var edge := Color(HURT, .55*strength)
	var clear := Color(HURT, 0.0)
	var w := size.x
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0,0), Vector2(w,0), Vector2(w-band,band), Vector2(band,band)]), PackedColorArray([edge,edge,clear,clear]))
	draw_polygon(PackedVector2Array([Vector2(0,h), Vector2(band,h-band), Vector2(w-band,h-band), Vector2(w,h)]), PackedColorArray([edge,clear,clear,edge]))
	draw_polygon(PackedVector2Array([Vector2(0,0), Vector2(band,band), Vector2(band,h-band), Vector2(0,h)]), PackedColorArray([edge,clear,clear,edge]))
	draw_polygon(PackedVector2Array([Vector2(w,0), Vector2(w,h), Vector2(w-band,h-band), Vector2(w-band,band)]), PackedColorArray([edge,edge,clear,clear]))

func _text(line: String, at: Vector2, pt: int, color: Color) -> void:
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
	var origin := at - Vector2(width*0.5, 0)
	draw_string_outline(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, 5, Color(INK, .8*color.a))
	draw_string(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, color)
