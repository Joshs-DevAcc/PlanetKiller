extends Control
## A true section through the current density field. The compact instrument faces
## along the pilot's heading. The chart can turn the same cutting plane freely.
const Body = preload("res://solar/world/body.gd")
const Catalog = preload("res://solar/economy/catalog.gd")
const Ink = preload("res://solar/ui/field_ink.gd")
const SECTION = preload("res://solar/ui/geological_section.gdshader")

var terrain: Body
var terrain_stamp := -1
var east := Vector3.RIGHT
var north := Vector3.UP
var extent := 1.0
var sheet := TextureRect.new()
var ink := ShaderMaterial.new()
var field: ImageTexture
var compact := true
var location := Vector3.ZERO
var forward := Vector3.ZERO
var readout: Font
var inspect := Vector2.INF
var pin := Vector3.INF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.texture = PlaceholderTexture2D.new()
	ink.shader = SECTION
	ink.set_shader_parameter("ore_ink",PackedColorArray(Body.ORE_COLORS))
	sheet.material = ink
	add_child(sheet)
	move_child(sheet,0)
	# The overlay draws the compass and location after the sampled field.
	sheet.show_behind_parent = true
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var r := _radius()
	sheet.position = size*.5 - Vector2.ONE*r
	sheet.size = Vector2.ONE*r*2.0
	ink.set_shader_parameter("pixel_m",extent/r)
	queue_redraw()


func _radius() -> float:
	return maxf(1.0,minf(size.x,size.y)*.5-11.0)


# Pack complete Z slices in square tiles to keep both texture dimensions small.
static func _atlas(side: int, values: PackedByteArray) -> Image:
	var cols := ceili(sqrt(float(side)))
	var data := PackedByteArray()
	data.resize(side*side*cols*cols)
	for z in side:
		var tile := ((z / cols) * side * cols + z % cols) * side
		for y in side:
			var dst := tile + y * side * cols
			var src := (z*side+y)*side
			for x in side:
				data[dst+x] = values[src+x]
	return Image.create_from_data(side*cols,side*cols,false,Image.FORMAT_R8,data)


func sample(body: Body, across: Vector3, up: Vector3, zoom := 1.0) -> void:
	# Ore identity stays fixed. Only upload the density again after a cut,
	# including shallow cuts that modify the surface without yielding ore.
	if terrain != body:
		terrain = body
		terrain_stamp = -1
		var ores := _atlas(body.size, body.ores)
		ink.set_shader_parameter("minerals",ImageTexture.create_from_image(ores))
		ink.set_shader_parameter("side",float(body.size))
		ink.set_shader_parameter("spacing",body.spacing)
		ink.set_shader_parameter("world_radius",body.radius)
		ink.set_shader_parameter("bed",Body.SOILS[body.index])
	if terrain_stamp != body.terrain_revision:
		terrain_stamp = body.terrain_revision
		var data := _atlas(body.size, body.density)
		if not field or field.get_width() != data.get_width():
			field = ImageTexture.create_from_image(data)
			ink.set_shader_parameter("field",field)
		else:
			field.update(data)
	east = across
	north = up
	extent = (body.radius+5.0)/zoom
	ink.set_shader_parameter("east",east)
	ink.set_shader_parameter("north",north)
	ink.set_shader_parameter("extent",extent)
	ink.set_shader_parameter("pixel_m",extent/_radius())
	queue_redraw()


func track(body: Body, feet: Vector3, aim: Basis) -> void:
	location = feet
	forward = -aim.z
	var up := feet.normalized() if feet.length_squared() > .01 else aim.y
	var along := forward.slide(up)
	if along.length_squared() < .002:
		along = aim.y.slide(up)
	sample(body,along.normalized(),up)


func section_point(cursor: Vector2) -> Vector3:
	var offset := (cursor-size*.5)*extent/_radius()
	return east*offset.x - north*offset.y


func reading(cursor: Vector2) -> String:
	var p := section_point(cursor)
	if terrain._sample(p) < Body.ISO:
		return "Open space"
	var ore := terrain.mineral_at(p)
	return "%s   ·   %d cr" % [Catalog.ORES[ore].name,Catalog.ORES[ore].price]


func _draw() -> void:
	if not is_instance_valid(terrain): return
	var c := size*.5
	var r := _radius()
	var units := r/extent
	draw_arc(c,r+1,0,TAU,128,Color(Ink.ICE,.64),1.2,true)
	for tick in 48:
		var axis := Vector2.UP.rotated(TAU*tick/48.0)
		draw_line(c+axis*(r+3),c+axis*(r+(8 if tick%6 == 0 else 5)),Color(Ink.ICE,.73),1.1,true)
	var core := 4.0*units
	if core < r:
		draw_arc(c,core,0,TAU,64,Color(Ink.SUN,.72),1.0,true)
	draw_circle(c,2.0,Ink.SUN)
	if pin.is_finite() and absf(pin.dot(east.cross(north))) < .9:
		var at := c + Vector2(pin.dot(east),-pin.dot(north))*units
		if at.distance_to(c) < r:
			draw_arc(at,7,0,TAU,32,Ink.INK,4.0,true)
			draw_arc(at,7,0,TAU,32,Ink.ICE,2.0,true)
	if compact:
		var marker := c+Vector2(0,-minf(r,location.length()*units))
		var ray := Vector2(forward.dot(east),-forward.dot(north)).normalized()
		draw_line(marker,marker+ray*13.0,Ink.INK,4.5,true)
		draw_line(marker,marker+ray*13.0,Ink.PAPER,2.0,true)
		draw_circle(marker,5,Ink.INK)
		draw_circle(marker,3.4,Ink.COPPER)
	elif inspect.distance_to(c) <= r and readout:
		var p := section_point(inspect)
		var line := "%s   /   %.1f m from core" % [reading(inspect),p.length()]
		var width := readout.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		var corner := Vector2(clampf(inspect.x+12.0,0.0,size.x-width-22),maxf(0.0,inspect.y-40.0))
		draw_arc(inspect,5,0,TAU,20,Ink.PAPER,1.4,true)
		draw_rect(Rect2(corner,Vector2(width+20,30)),Color(Ink.INK,.97))
		draw_line(corner,corner+Vector2(0,30),Ink.COPPER,2.0)
		draw_string(readout,corner+Vector2(10,20),line,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Ink.PAPER)
