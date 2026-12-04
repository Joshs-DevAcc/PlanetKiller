extends Control
## Field overlay drawn over the play HUD: a reticle that says what a click will do,
## floating pickups, the jetpack gauge and screen fades between scenes.

# Night Observatory finder: silver over rock, brass over ore, starlight cyan over
# anything that can be used or built. The colour meanings match the original HUD.
const MINT := Color("#9fe3ff")
const AMBER := Color("#f6c27c")
const TEXT := Color("#e6e9f5")
const INK := Color("#070a1d")
const VIOLET := Color("#a796ff")

## "none" (nothing in reach), "rock", "ore", "build", "use" (a terminal or hopper) or "vehicle".
var aim := "none"
var aim_label := ""
var fuel := 1.0
var show_fuel := false
var font: Font
var _pulse := 0.0
var _aim_blend := 0.0
var _fuel_alpha := 0.0
var _pickups: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if font == null:
		font = get_theme_default_font()

## A short kick of the reticle when a strike lands.
func pulse(strength := 1.0) -> void:
	_pulse = maxf(_pulse, strength)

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
	return Color(TEXT, .45)

func _draw() -> void:
	var c := size*0.5
	var color := _aim_color()
	# A telescope finder: four fine ticks around a faint circle. The ticks open
	# when something is in reach and spring out on each hit.
	var gap := lerpf(4.0, 8.0, _aim_blend) + _pulse*7.0
	var length := lerpf(5.0, 8.0, _aim_blend)
	draw_arc(c, gap+length*0.5, 0, TAU, 40, Color(INK, .35*color.a), 3.0, true)
	draw_arc(c, gap+length*0.5, 0, TAU, 40, Color(color, .22 + .18*_aim_blend), 1.0, true)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var a := c + dir*gap
		var b := c + dir*(gap+length)
		draw_line(a, b, Color(INK, .6*color.a), 3.5, true)
		draw_line(a, b, color, 1.6, true)
	draw_circle(c, 2.4, Color(INK, .5*color.a))
	draw_circle(c, 1.4, color)
	if aim in ["ore", "use"] and _aim_blend > .05:
		# Ore and usable targets get an outer graduated ring, like a setting circle.
		var ring := gap+length+6.0
		draw_arc(c, ring, 0, TAU, 48, Color(color, .5*_aim_blend), 1.4, true)
		for k in 8:
			var angle := TAU*k/8.0 + PI/8.0
			draw_line(c+Vector2.from_angle(angle)*ring, c+Vector2.from_angle(angle)*(ring+3.5), Color(color, .7*_aim_blend), 1.2, true)
	if not aim_label.is_empty() and _aim_blend > .05 and font:
		_text(aim_label, c + Vector2(0, 38), 15, Color(color, _aim_blend))
	# Jet fuel: a thin arc left of the reticle, only while it is being used or refilling.
	if _fuel_alpha > .02:
		var radius := 34.0
		var start := PI*0.70
		var sweep := PI*0.60
		draw_arc(c, radius, start, start+sweep, 24, Color(INK, .5*_fuel_alpha), 6.0, true)
		var tint := VIOLET.lightened(.25) if fuel > .25 else Color("#ff8a6b")
		draw_arc(c, radius, start+sweep*(1.0-fuel), start+sweep, 24, Color(tint, .9*_fuel_alpha), 3.0, true)
	for p in _pickups:
		var t: float = p.age/1.5
		var alpha := 1.0 - t*t
		var rise := 70.0*ease(t, .4)
		var pop := 1.0 + .25*maxf(0.0, 1.0 - p.age*8.0)
		_text(p.text, c + Vector2(0, -40.0 - rise - p.y), int(19*pop), Color(p.color, alpha))

func _text(line: String, at: Vector2, pt: int, color: Color) -> void:
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
	var origin := at - Vector2(width*0.5, 0)
	draw_string_outline(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, 5, Color(INK, .8*color.a))
	draw_string(font, origin, line, HORIZONTAL_ALIGNMENT_LEFT, -1, pt, color)
