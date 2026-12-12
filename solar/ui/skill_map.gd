extends Control
## A live projection of the research dependency graph. Coordinates below are in map units.
signal chosen(id: String)
## Double-click or Enter on a skill that can be bought now.
signal research(id: String)
signal view_changed
const Catalog = preload("res://solar/economy/catalog.gd")
const GROUPS := ["Weapons", "Mining Tools", "Weapons and Destruction", "Cargo and Inventory", "Character Mobility", "Jetpack Technology", "Industrial Equipment", "Automation and Logistics", "Base Construction", "Flight and Space Travel", "Hovercraft", "Advanced Technology", "Trade and Commerce", "Geology and Prospecting", "Power Systems"]
const SHORT_NAMES := ["Sidearm", "Mining", "Destruction", "Cargo", "Mobility", "Jetpack", "Machinery", "Logistics", "Construction", "Flight", "Hovercraft", "Advanced", "Trade", "Geology", "Power"]
const DEPARTMENTS := {
	"Excavation": "Mining Tools", "Demolition": "Weapons and Destruction",
	"Automation": "Industrial Equipment", "Logistics": "Cargo and Inventory", "Trade": "Trade and Commerce",
	"Flight": "Jetpack Technology", "Vehicles": "Flight and Space Travel",
	# The arc pistol tree. Shown with Destruction until the Weapons tab lands.
	"Weapons": "Weapons and Destruction"
}
const Ink = preload("res://solar/ui/field_ink.gd")
const BLUE := Ink.INK
const EDGE := Ink.LINE
const TEXT := Ink.PAPER
const MINT := Ink.ICE
const GOLD := Ink.COPPER
const MUTED := Ink.QUIET
const CARD := Vector2(176,62)
const STEP := Vector2(206,80)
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
			if event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
				_grab = false
				var hit := _node_at(event.position)
				if not hit.is_empty():
					select_node(hit)
					try_research(hit)
			elif event.pressed:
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
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: try_research(selected)
			KEY_LEFT: _next_node(Vector2.LEFT)
			KEY_RIGHT: _next_node(Vector2.RIGHT)
			KEY_UP: _next_node(Vector2.UP)
			KEY_DOWN: _next_node(Vector2.DOWN)
			_: return
		accept_event()

## Asks to research a skill only when it can be bought now.
func try_research(id: String) -> bool:
	if not rows.has(id) or not rows[id].enabled:
		return false
	research.emit(id)
	return true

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
	var spacing := 42.0 * scale_factor
	if spacing < 14: spacing *= 3
	var offset := Vector2(fposmod(translation.x,spacing),fposmod(translation.y,spacing))
	for x in range(ceili(size.x/spacing)+1):
		var col := offset.x+x*spacing
		draw_line(Vector2(col,0),Vector2(col,size.y),Color(MINT,.065),1)
	for y in range(ceili(size.y/spacing)+1):
		var row := offset.y+y*spacing
		draw_line(Vector2(0,row),Vector2(size.x,row),Color(MINT,.065),1)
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
	draw_circle(origin,20,Ink.PLATE)
	draw_arc(origin,19,0,TAU,32,MINT,2,true)
	_icon(origin, group, MINT)
	for id in centers:
		_node(id)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO,size), Color("#3a555f"),false,1)

func _link(from: Vector2, to: Vector2, owned: bool) -> void:
	var sine := signf(to.y-from.y)
	var turn := minf(13.0,absf(to.y-from.y)*.5)
	var mid := (from.x+to.x)*.5
	var points := PackedVector2Array([from,Vector2(mid-turn,from.y),Vector2(mid,from.y+turn*sine),
		Vector2(mid,to.y-turn*sine),Vector2(mid+turn,to.y),to])
	draw_polyline(points,Color(MINT,.82) if owned else EDGE,1.8,true)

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
	var accent := MINT if installed else (GOLD if row.enabled else MUTED)
	var bg := Ink.PLATE if installed or id == selected else Ink.PANEL
	var tl := box.position
	var br := box.end
	var outline := PackedVector2Array([tl,Vector2(br.x-10,tl.y),Vector2(br.x,tl.y+10),br,Vector2(tl.x,br.y)])
	if row.enabled:
		# Buyable now: a warm halo so the next purchase is visible at any zoom.
		var halo := PackedVector2Array([tl-Vector2(4,4),Vector2(br.x-8,tl.y-4),Vector2(br.x+4,tl.y+8),br+Vector2(4,4),Vector2(tl.x-4,br.y+4),tl-Vector2(4,4)])
		draw_polyline(halo,Color(GOLD,.45),3.0,true)
	draw_colored_polygon(outline,bg)
	outline.append(tl)
	draw_polyline(outline,GOLD if id == selected else EDGE,2.0 if id == selected else 1.0,true)
	draw_line(tl+Vector2(0,8),tl+Vector2(0,CARD.y-8),accent,3)
	var txt := tl+Vector2(12,25)
	draw_string(strong,txt,_trim(row.title,CARD.x-24,strong,17),HORIZONTAL_ALIGNMENT_LEFT,-1,17,TEXT)
	var entry: Dictionary = Catalog.RESEARCH[id]
	var status := "%d cr" % entry.cost
	if installed:
		status = "Installed"
	elif int(entry.level) > eco.level:
		status += "   ·   Lv %d" % entry.level
	elif row.enabled:
		status += "   ·   Double-click"
	draw_string(font,txt+Vector2(0,22),status,HORIZONTAL_ALIGNMENT_LEFT,-1,15,accent)
	draw_circle(Vector2(box.position.x,box.get_center().y),3,accent)
	if installed:
		draw_polyline(PackedVector2Array([br-Vector2(21,15),br-Vector2(17,11),br-Vector2(10,19)]),MINT,1.7,true)

func _icon(at: Vector2, branch: String, color: Color) -> void:
	match branch:
		"Mining Tools", "Weapons and Destruction":
			draw_line(at+Vector2(-5,7),at+Vector2(4,-6),color,2.5,true)
			draw_polyline(PackedVector2Array([at+Vector2(-5,-6),at+Vector2(4,-6),at+Vector2(8,0)]),color,2.5,true)
		"Industrial Equipment", "Automation and Logistics", "Base Construction", "Cargo and Inventory":
			for i in 3:
				draw_line(at+Vector2(-6+i*6,7),at+Vector2(-6+i*6,-1-i*3),color,3,true)
		"Trade and Commerce":
			draw_arc(at,8,0,TAU,24,color,2,true)
			draw_line(at+Vector2(0,-5),at+Vector2(0,5),color,2,true)
			draw_line(at+Vector2(-3,-2),at+Vector2(3,-2),color,2,true)
			draw_line(at+Vector2(-3,2),at+Vector2(3,2),color,2,true)
		"Geology and Prospecting":
			var gem := PackedVector2Array([at+Vector2(-8,-2),at+Vector2(-4,-7),at+Vector2(4,-7),at+Vector2(8,-2),at+Vector2(0,8),at+Vector2(-8,-2)])
			draw_polyline(gem,color,2,true)
			draw_line(at+Vector2(-8,-2),at+Vector2(8,-2),color,1.5,true)
		"Power Systems":
			draw_polyline(PackedVector2Array([at+Vector2(2,-9),at+Vector2(-5,1),at+Vector2(1,1),at+Vector2(-2,9),at+Vector2(5,-2),at+Vector2(-1,-2),at+Vector2(2,-9)]),color,2,true)
		"Hovercraft":
			draw_polyline(PackedVector2Array([at+Vector2(-9,0),at+Vector2(-5,-5),at+Vector2(5,-5),at+Vector2(9,0),at+Vector2(-9,0)]),color,2,true)
			draw_line(at+Vector2(-5,5),at+Vector2(5,5),color,2)
		_:
			draw_polyline(PackedVector2Array([at+Vector2(-8,6),at+Vector2(0,-8),at+Vector2(8,6),at,at+Vector2(-8,6)]),color,2,true)
