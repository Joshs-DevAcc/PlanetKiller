extends RefCounted
## Machinery status language. Every fitting and bore can carry a small upright
## beacon: a dark disc with a ring and a symbol, so state reads by shape as well
## as by colour. Healthy belts stay clean; machines always show their state.
##
##   Operating     green-cyan  ▶ chevron
##   Idle          soft white  ● dot
##   Storage full  amber       ≡ stacked bars
##   Obstructed    red         ✕ cross, pulsing
##   Unpowered     dim grey    ϟ bolt
##   Disconnected  orange      ⊘ slashed ring, pulsing

enum { OPERATING, IDLE, FULL, OBSTRUCTED, UNPOWERED, DISCONNECTED }
const NAMES := ["Operating","Idle","Storage full","Obstructed","Unpowered","Disconnected"]
const TINTS := [Color("#4ff0b8"),Color("#e6eef0"),Color("#ffb648"),Color("#ff5546"),Color("#7d8a94"),Color("#ff8a3a")]
const PULSE := [0.0,0.0,0.0,1.0,0.0,.8]
const SIZE := .30
const LIFT := .30
## Beacons are culled by the renderer beyond this range.
const RANGE := 30.0
const CELL := 64

static var _mesh: QuadMesh
static var _material: ShaderMaterial
static var _strobe_mesh: CylinderMesh


## Adds a revolving amber warning lamp that sweeps while the machine works.
static func attach_strobe(body: Node3D, anchor: Vector3) -> MeshInstance3D:
	if _strobe_mesh == null:
		_strobe_mesh = CylinderMesh.new()
		_strobe_mesh.top_radius = .055
		_strobe_mesh.bottom_radius = .07
		_strobe_mesh.height = .12
		_strobe_mesh.radial_segments = 14
		_strobe_mesh.rings = 1
		var lamp := ShaderMaterial.new()
		lamp.shader = preload("res://solar/industry/status_strobe.gdshader")
		_strobe_mesh.material = lamp
	var strobe := MeshInstance3D.new()
	strobe.name = "WarningStrobe"
	strobe.mesh = _strobe_mesh
	strobe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strobe.position = anchor
	strobe.visibility_range_end = 60.0
	body.add_child(strobe)
	body.set_meta(&"status_strobe",strobe)
	return strobe


## Adds a beacon above `anchor` (local to the body). Returns the beacon node.
static func attach(body: Node3D, anchor: Vector3, always := true) -> MeshInstance3D:
	var beacon := MeshInstance3D.new()
	beacon.name = "StatusBeacon"
	beacon.mesh = _quad()
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.visibility_range_end = RANGE
	beacon.visibility_range_end_margin = 4.0
	beacon.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	beacon.position = anchor + Vector3.UP*LIFT
	beacon.set_meta(&"always",always)
	body.add_child(beacon)
	body.set_meta(&"status_beacon",beacon)
	show_state(body,IDLE)
	return beacon


## Updates a body's beacon. Bodies without a beacon are ignored.
static func show_state(body: Node3D, state: int) -> void:
	if not body.has_meta(&"status_beacon"):
		return
	var beacon := body.get_meta(&"status_beacon") as MeshInstance3D
	if not is_instance_valid(beacon):
		return
	body.set_meta(&"status_state",state)
	beacon.visible = bool(beacon.get_meta(&"always",true)) or state in [FULL,OBSTRUCTED,UNPOWERED,DISCONNECTED]
	beacon.set_instance_shader_parameter(&"glyph",float(state))
	beacon.set_instance_shader_parameter(&"tint",TINTS[state])
	beacon.set_instance_shader_parameter(&"pulse",PULSE[state])
	if body.has_meta(&"status_strobe"):
		var strobe := body.get_meta(&"status_strobe") as MeshInstance3D
		if is_instance_valid(strobe):
			strobe.set_instance_shader_parameter(&"spin",1.0 if state == OPERATING else 0.0)


static func state_of(body: Node3D) -> int:
	return int(body.get_meta(&"status_state",IDLE))


static func _quad() -> QuadMesh:
	if _mesh:
		return _mesh
	_mesh = QuadMesh.new()
	_mesh.size = Vector2(SIZE,SIZE)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://solar/industry/status_beacon.gdshader")
	_material.set_shader_parameter("glyphs",_atlas())
	_material.render_priority = 1
	_mesh.material = _material
	return _mesh


## Draws the six glyph cells. R = backing disc, G = symbol, B = ring.
static func _atlas() -> ImageTexture:
	var image := Image.create(CELL*6,CELL,false,Image.FORMAT_RGBA8)
	for state in 6:
		for y in CELL:
			for x in CELL:
				var p := (Vector2(x,y)+Vector2(.5,.5))/CELL*2.0 - Vector2.ONE
				var r := p.length()
				var disc := clampf((.98-r)*CELL*.5,0,1)
				var ring := clampf(1.0-absf(r-.86)*CELL*.5/1.6,0,1)
				var mark := clampf(_glyph(state,p)*CELL*.5,0,1)
				image.set_pixel(state*CELL+x,y,Color(disc,mark,ring,1))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## Signed coverage (positive inside) for each symbol in a -1..1 cell.
static func _glyph(state: int, p: Vector2) -> float:
	match state:
		OPERATING:
			# A forward chevron: two thick strokes meeting at the right.
			var q := Vector2(p.x,absf(p.y))
			return .12-_segment(q,Vector2(-.22,.40),Vector2(.24,0))
		IDLE:
			return .26-p.length()
		FULL:
			var best := -1.0
			for row: float in [-.32,0.0,.32]:
				best = maxf(best,minf(.10-absf(p.y-row),.42-absf(p.x)))
			return best
		OBSTRUCTED:
			var a := absf(p.x-p.y)*.7071
			var b := absf(p.x+p.y)*.7071
			return minf(.11-minf(a,b),.46-maxf(absf(p.x),absf(p.y)))
		UNPOWERED:
			# A zigzag bolt built from two slanted bars.
			var top := minf(.10-absf((p.x-.04) + (p.y+.22)*.55),.30-absf(p.y+.22))
			var bottom := minf(.10-absf((p.x+.04) + (p.y-.22)*.55),.30-absf(p.y-.22))
			return maxf(top,bottom)
		DISCONNECTED:
			var circle := .10-absf(p.length()-.40)
			var slash := minf(.09-absf(p.x+p.y)*.7071,.46-p.length())
			return maxf(circle,slash)
	return -1.0


static func _segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b-a
	var t := clampf((p-a).dot(ab)/ab.length_squared(),0.0,1.0)
	return p.distance_to(a+ab*t)
