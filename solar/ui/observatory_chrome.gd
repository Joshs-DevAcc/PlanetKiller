extends Control
## Night Observatory menu chrome: an indigo dome with a fixed star field, faint
## right-ascension arcs and an eclipsed disc. It is drawn, not loaded, so it scales
## with the window and costs nothing to keep. "page" covers the screen; "veil" darkens
## the left side over a live 3D view; "emblem" is the small astrolabe beside a title.

const INDIGO := Color("#070a1d")
const DOME := Color("#111536")
const SILVER := Color("#dfe2ee")
const VIOLET := Color("#a594ff")
const LINE := Color("#2a2f5a")

var mode := "page"
var _stars := PackedVector3Array()

func _init(kind := "page") -> void:
	mode = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 15731
	for i in 150:
		_stars.append(Vector3(rng.randf(), rng.randf(), pow(rng.randf(), 3.0)))

func _ready() -> void:
	resized.connect(queue_redraw)
	if mode == "emblem":
		custom_minimum_size = Vector2(34, 34)

func _draw() -> void:
	match mode:
		"emblem": _emblem(size*0.5, minf(size.x, size.y)*0.46)
		"veil": _veil()
		_: _page()

func _page() -> void:
	# Two flat bands imitate a dome lit from below without a texture.
	draw_rect(Rect2(Vector2.ZERO, size), INDIGO)
	var top := Color(DOME, 0.0)
	var low := Color(DOME, 0.7)
	draw_polygon(PackedVector2Array([Vector2(0, size.y*0.45), Vector2(size.x, size.y*0.45), Vector2(size.x, size.y), Vector2(0, size.y)]), PackedColorArray([top, top, low, low]))
	_starfield(1.0)
	var pivot := Vector2(size.x*1.02, size.y*1.18)
	for i in 5:
		draw_arc(pivot, size.y*(0.55+0.17*i), PI*1.02, PI*1.48, 72, Color(LINE, .55-.07*i), 1.0, true)
	for k in 9:
		var a := PI*1.04 + k*PI*0.052
		draw_line(pivot+Vector2.from_angle(a)*size.y*0.52, pivot+Vector2.from_angle(a)*size.y*1.25, Color(LINE, .28), 1.0, true)
	_eclipse(Vector2(size.x*0.885, size.y*0.83), size.y*0.11, .55)

func _veil() -> void:
	# Opaque behind the menu column, clear over the scene on the right. Vertex colours
	# interpolate smoothly, so the falloff has no visible bands.
	var stops: Array[float] = [0.0, 0.30, 0.42, 0.54, 0.68, 1.0]
	var alphas: Array[float] = [0.95, 0.93, 0.78, 0.42, 0.0, 0.0]
	for i in stops.size() - 1:
		var x0: float = size.x*stops[i]
		var x1: float = size.x*stops[i+1]
		var c0 := Color(INDIGO, alphas[i])
		var c1 := Color(INDIGO, alphas[i+1])
		draw_polygon(PackedVector2Array([Vector2(x0,0), Vector2(x1,0), Vector2(x1,size.y), Vector2(x0,size.y)]), PackedColorArray([c0,c1,c1,c0]))
	_starfield(0.5)

func _starfield(strength: float) -> void:
	for s in _stars:
		var at := Vector2(s.x*size.x, s.y*size.y)
		if mode == "veil" and s.x > 0.42:
			continue
		draw_circle(at, 0.6 + s.z*1.4, Color(SILVER, (0.18 + 0.6*s.z)*strength))

func _eclipse(at: Vector2, r: float, alpha: float) -> void:
	# A dark planetary silhouette eclipsing a silver corona.
	for i in 6:
		draw_circle(at, r*(1.0 + 0.07*i), Color(VIOLET, alpha*0.045))
	draw_arc(at, r*1.015, 0, TAU, 96, Color(SILVER, alpha*0.85), 1.6, true)
	draw_circle(at + Vector2(-r*0.06, r*0.04), r, INDIGO)

func _emblem(at: Vector2, r: float) -> void:
	draw_arc(at, r, 0, TAU, 48, Color(SILVER, .8), 1.2, true)
	draw_arc(at, r*0.62, 0, TAU, 40, Color(VIOLET, .7), 1.0, true)
	for k in 12:
		var a := TAU*k/12.0
		var inner := r*(0.80 if k % 3 == 0 else 0.88)
		draw_line(at+Vector2.from_angle(a)*inner, at+Vector2.from_angle(a)*r, Color(SILVER, .8), 1.0, true)
	draw_line(at+Vector2(-r*0.9, r*0.35), at+Vector2(r*0.9, -r*0.35), Color(SILVER, .9), 1.4, true)
	draw_circle(at, r*0.30, SILVER)
	draw_circle(at+Vector2(r*0.11, -r*0.07), r*0.27, INDIGO)
