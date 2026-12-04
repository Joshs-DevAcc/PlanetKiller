extends Control
## A live projection of the research dependency graph. Coordinates below are in map units.
signal chosen(id: String)
signal view_changed
const Catalog = preload("res://solar/economy/catalog.gd")
const GROUPS := ["Mining Tools", "Weapons and Destruction", "Cargo and Inventory", "Character Mobility", "Jetpack Technology", "Industrial Equipment", "Automation and Logistics", "Base Construction", "Flight and Space Travel", "Hovercraft", "Advanced Technology"]
const SHORT_NAMES := ["Mining", "Destruction", "Cargo", "Mobility", "Jetpack", "Machinery", "Logistics", "Construction", "Flight", "Hovercraft", "Advanced"]
const DEPARTMENTS := {
	"Excavation": "Mining Tools", "Demolition": "Weapons and Destruction",
	"Automation": "Industrial Equipment", "Logistics": "Cargo and Inventory", "Trade": "Cargo and Inventory",
	"Flight": "Jetpack Technology", "Vehicles": "Flight and Space Travel"
}
# The research graph is drawn as a star atlas: plates on an indigo sky, silver
# links for owned paths and violet for the ones that can be researched next.
const BLUE := Color("#0a0d25")
const EDGE := Color("#3e4374")
const TEXT := Color("#eef0f8")
const MINT := Color("#c2b8ff")
const GOLD := Color("#f3c886")
const MUTED := Color("#9da2c8")
const SILVER := Color("#dde0ee")
const CARD := Vector2(176,64)
const STEP := Vector2(223,91)
var eco
var font: Font
var strong: Font
var group := "Mining Tools"
var selected := ""
var preview_all := false
var centers := {}
var rows := {}
var rank := {}
var scale_factor := 1.0
var translation := Vector2.ZERO
var origin := Vector2.ZERO
var boundary := Rect2()
var hidden_count := 0
var _want_fit := true
var _grab := false
var _moved := false
var _press_pos := Vector2.ZERO

static func group_for(id: String) -> String:
	var branch: String = Catalog.RESEARCH.get(id, {}).get("branch", "")
	return str(DEPARTMENTS.get(branch, branch))

func configure(state, normal: Font, bold: Font, branch: String, selection: String, preview: bool) -> void:
	eco = state
	font = normal
	strong = bold
	group = branch
	selected = selection
	preview_all = preview
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	custom_minimum_size = Vector2(168,166)
	resized.connect(_resized)
	rebuild()

func _layer(id: String) -> int:
	if rank.has(id):
		return rank[id]
	var layer := 0
	for parent in Catalog.RESEARCH[id].get("requires", []):
		if group_for(parent) == group:
			layer = maxi(layer, _layer(parent) + 1)
	rank[id] = layer
	return layer

func _installed(id: String) -> bool:
	return rows.has(id) and rows[id].action == "Installed"

func _show_node(id: String) -> bool:
	if preview_all or _installed(id) or _layer(id) <= 1:
		return true
	# Reveal the next fork as soon as a same-branch predecessor becomes available.
	for parent in Catalog.RESEARCH[id].get("requires", []):
		if group_for(parent) != group:
			continue
		if _installed(parent):
			return true
		var opened := true
		for predecessor in Catalog.RESEARCH[parent].get("requires", []):
			if not _installed(predecessor):
				opened = false
		if opened:
			return true
	return false

func rebuild() -> void:
	centers.clear()
	rows.clear()
	rank.clear()
	hidden_count = 0
	var columns := {}
	for row in eco.rows("research"):
		rows[row.id] = row
	for id in Catalog.RESEARCH:
		if group_for(id) != group:
			continue
		if not _show_node(id):
			hidden_count += 1
			continue
		var layer := _layer(id)
		if not columns.has(layer):
			columns[layer] = []
		columns[layer].append(id)
	boundary = Rect2(origin - Vector2(30,30), Vector2(60,60))
	for col in columns:
		var ids: Array = columns[col]
		for i in ids.size():
			var pos := Vector2(133 + int(col) * STEP.x, (i - (ids.size() - 1) * 0.5) * STEP.y)
			centers[ids[i]] = pos
			boundary = boundary.merge(Rect2(pos - CARD * 0.5, CARD))
	if not centers.has(selected):
		selected = str(centers.keys()[0]) if not centers.is_empty() else ""
	queue_redraw()

func select_group(branch: String) -> void:
	if not GROUPS.has(branch):
		return
	group = branch
	selected = ""
	rebuild()
	fit_map()
	chosen.emit(selected)

func see_skill(id: String) -> void:
	if not Catalog.RESEARCH.has(id):
		return
	group = group_for(id)
	selected = id
	rebuild()
	if not centers.has(id):
		preview_all = true
		selected = id
		rebuild()
	select_node(id, true)

func select_node(id: String, center := false) -> void:
	if not centers.has(id):
		return
	selected = id
	if center:
		scale_factor = maxf(scale_factor, 0.85)
		translation = size * 0.5 - Vector2(centers[id]) * scale_factor
	chosen.emit(selected)
	queue_redraw()

func show_all(value: bool) -> void:
	preview_all = value
	rebuild()
	fit_map()
	chosen.emit(selected)

func _resized() -> void:
	if _want_fit and size.x > 32 and size.y > 32:
		fit_map()
	queue_redraw()

func fit_map() -> void:
	if size.x < 32 or size.y < 32:
		_want_fit = true
		return
	var available := (size - Vector2(54,56)).max(Vector2(32,32))
	scale_factor = clampf(minf(available.x / boundary.size.x, available.y / boundary.size.y), 0.20, 1.17)
	translation = size * 0.5 - boundary.get_center() * scale_factor
	_want_fit = true
	view_changed.emit()
	queue_redraw()

func zoom_at(point: Vector2, multiplier: float) -> void:
	var map_point := (point - translation) / scale_factor
	scale_factor = clampf(scale_factor * multiplier, 0.20, 2.25)
	translation = point - map_point * scale_factor
	_want_fit = false
	view_changed.emit()
	queue_redraw()

func get_view_state() -> Dictionary:
	return {"scale":scale_factor, "translation":translation, "fit":_want_fit}

func restore_view(state: Dictionary) -> void:
	if not state.is_empty() and not state.get("fit", true):
		scale_factor = state.scale
		translation = state.translation
		_want_fit = false
		queue_redraw()

func _node_at(point: Vector2) -> String:
	var map_point := (point - translation) / scale_factor
	for id in centers:
		if Rect2(Vector2(centers[id])-CARD*0.5, CARD).has_point(map_point):
			return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			zoom_at(event.position, 1.16 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.16)
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				grab_focus()
				_press_pos = event.position
				_moved = false
				_grab = true
			elif _grab:
				_grab = false
				if not _moved and event.button_index == MOUSE_BUTTON_LEFT:
					select_node(_node_at(event.position))
			accept_event()
	elif event is InputEventMouseMotion:
		if _grab:
			var distance: Vector2 = event.position - _press_pos
			if _moved or distance.length() > 4.0:
				translation += event.relative if _moved else distance
				_moved = true
				_want_fit = false
				queue_redraw()
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _grab and not _node_at(event.position).is_empty() else Control.CURSOR_DRAG
	elif event is InputEventMagnifyGesture:
		zoom_at(event.position, event.factor)
		accept_event()
	elif event is InputEventPanGesture:
		translation -= event.delta * 14
		_want_fit = false
		queue_redraw()
		accept_event()
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: zoom_at(size*0.5, 1.2)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom_at(size*0.5, 1.0/1.2)
			KEY_HOME, KEY_0: fit_map()
			KEY_LEFT: _next_node(Vector2.LEFT)
			KEY_RIGHT: _next_node(Vector2.RIGHT)
			KEY_UP: _next_node(Vector2.UP)
			KEY_DOWN: _next_node(Vector2.DOWN)
			_: return
		accept_event()

func _next_node(direction: Vector2) -> void:
	if selected.is_empty():
		return
	var best := INF
	var next := ""
	for id in centers:
		var delta: Vector2 = centers[id] - centers[selected]
		if delta.normalized().dot(direction) > 0.36:
			var score := delta.length() / pow(delta.normalized().dot(direction), 2)
			if score < best:
				best = score
				next = id
	if not next.is_empty():
		select_node(next, true)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size), BLUE)
	if font == null:
		return
	var spacing := 30.0 * scale_factor
	if spacing < 12:
		spacing *= 3
	var offset := Vector2(fposmod(translation.x,spacing),fposmod(translation.y,spacing))
	var columns := ceili(size.x/spacing)+1
	var lines := ceili(size.y/spacing)+1
	# Coordinate grid every fourth step and a fixed field of faint stars that pans with the map.
	var major := spacing*4.0
	var major_offset := Vector2(fposmod(translation.x,major),fposmod(translation.y,major))
	for x in range(ceili(size.x/major)+1):
		draw_line(Vector2(major_offset.x+x*major,0),Vector2(major_offset.x+x*major,size.y),Color("#171b3c"),1.0)
	for y in range(ceili(size.y/major)+1):
		draw_line(Vector2(0,major_offset.y+y*major),Vector2(size.x,major_offset.y+y*major),Color("#171b3c"),1.0)
	var cell := Vector2(floor(-translation.x/spacing),floor(-translation.y/spacing))
	for x in range(columns):
		for y in range(lines):
			var key := int(cell.x+x)*7919 + int(cell.y+y)*104729
			var twinkle := fposmod(sin(float(key))*43758.5453,1.0)
			if twinkle > .82:
				draw_circle(offset+Vector2(x,y)*spacing+Vector2(twinkle*9.0,-twinkle*5.0),.6+(twinkle-.82)*6.0,Color(SILVER,.20+(twinkle-.82)*2.0))
			else:
				draw_circle(offset+Vector2(x,y)*spacing,.8,Color("#1f2448"))
	draw_set_transform(translation,0,Vector2.ONE*scale_factor)
	for id in centers:
		var parents: Array = Catalog.RESEARCH[id].get("requires", [])
		var direct := false
		for parent in parents:
			if centers.has(parent):
				_link(Vector2(centers[parent])+Vector2(CARD.x*0.5,0),Vector2(centers[id])-Vector2(CARD.x*0.5,0),_installed(parent))
				direct = true
		if not direct:
			_link(origin + Vector2(18,0), Vector2(centers[id])-Vector2(CARD.x*0.5,0),true)
	# The branch origin is an eclipsed disc with a silver corona.
	draw_circle(origin,23,Color(MINT,.08))
	draw_circle(origin,19,Color("#151a3f"))
	draw_arc(origin,19,0,TAU,40,SILVER,1.6,true)
	draw_arc(origin,23,-PI*0.15,PI*0.85,24,Color(MINT,.6),1.0,true)
	_icon(origin, group, SILVER)
	for id in centers:
		_node(id)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO,size), Color("#383d6b"),false,1)

func _link(from: Vector2, to: Vector2, owned: bool) -> void:
	var bend := maxf(16.0, (to.x - from.x)*0.48)
	var line := PackedVector2Array()
	for i in 16:
		line.append(from.bezier_interpolate(from+Vector2(bend,0),to-Vector2(bend,0),to,i/15.0))
	if owned:
		draw_polyline(line, Color(MINT,.25), 5.0,true)
	draw_polyline(line, SILVER if owned else EDGE, 1.6 if owned else 1.4,true)

func _trim(value: String, max_width: float, typeface: Font, pt: int) -> String:
	if typeface.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x <= max_width:
		return value
	var s := value
	while s.length() > 1 and typeface.get_string_size(s+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > max_width:
		s = s.left(-1)
	return s+"…"

func _node(id: String) -> void:
	var box := Rect2(Vector2(centers[id])-CARD*0.5,CARD)
	var row: Dictionary = rows[id]
	var installed := _installed(id)
	var accent := SILVER if installed else (MINT if row.enabled else MUTED)
	var bg := Color("#221f4d") if installed else (Color("#171b3e") if row.enabled else Color("#10132e"))
	draw_rect(box, bg)
	# A brighter upper lip makes each node read as an enamel plate.
	draw_line(box.position+Vector2(1,1), box.position+Vector2(CARD.x-1,1), Color(accent,.35), 1.0)
	draw_rect(box, GOLD if id == selected else accent.darkened(0.35), false, 2.5 if id == selected else 1)
	draw_line(box.position+Vector2(0,6), box.position+Vector2(0,CARD.y-6),accent,3)
	var txt := box.position+Vector2(12,25)
	draw_string(strong,txt,_trim(row.title,CARD.x-24,strong,17),HORIZONTAL_ALIGNMENT_LEFT,-1,17,TEXT)
	var entry: Dictionary = Catalog.RESEARCH[id]
	var status := "%d cr" % entry.cost
	if installed:
		status = "Installed"
	elif int(entry.level) > eco.level:
		status += "   ·   Lv %d" % entry.level
	elif row.enabled:
		status += "   ·   Available"
	draw_string(font,txt+Vector2(0,22),status,HORIZONTAL_ALIGNMENT_LEFT,-1,15,accent)
	draw_circle(Vector2(box.position.x,box.get_center().y),4,BLUE)
	draw_circle(Vector2(box.position.x,box.get_center().y),2.6,accent)
	if installed:
		# Owned plates carry a small four-point star in the corner.
		var star := box.position+Vector2(CARD.x-13,13)
		draw_line(star+Vector2(-5,0),star+Vector2(5,0),SILVER,1.2,true)
		draw_line(star+Vector2(0,-5),star+Vector2(0,5),SILVER,1.2,true)
		draw_circle(star,1.6,SILVER)

func _icon(at: Vector2, branch: String, color: Color) -> void:
	match branch:
		"Mining Tools", "Weapons and Destruction":
			draw_line(at+Vector2(-5,7),at+Vector2(4,-6),color,2.5,true)
			draw_polyline(PackedVector2Array([at+Vector2(-5,-6),at+Vector2(4,-6),at+Vector2(8,0)]),color,2.5,true)
		"Industrial Equipment", "Automation and Logistics", "Base Construction", "Cargo and Inventory":
			for i in 3:
				draw_line(at+Vector2(-6+i*6,7),at+Vector2(-6+i*6,-1-i*3),color,3,true)
		"Hovercraft":
			draw_polyline(PackedVector2Array([at+Vector2(-9,0),at+Vector2(-5,-5),at+Vector2(5,-5),at+Vector2(9,0),at+Vector2(-9,0)]),color,2,true)
			draw_line(at+Vector2(-5,5),at+Vector2(5,5),color,2)
		_:
			draw_polyline(PackedVector2Array([at+Vector2(-8,6),at+Vector2(0,-8),at+Vector2(8,6),at,at+Vector2(-8,6)]),color,2,true)
