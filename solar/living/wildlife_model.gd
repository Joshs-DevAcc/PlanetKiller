extends Node3D
const LivingArt := preload("res://solar/living/art/collection.gd")
## Four meshes shared by all members of one species, with joints at the neck
## and paired limbs. Local -Z points forward. No physics layers or pickups.
enum Family { GRAZER, RUNNER, CRAB, RAY, BEETLE, LIZARD, MOTH, BURROWER }
# Family, coat, markings, scale. Index = world * 2 + journal species.
const STYLES := [
	[Family.GRAZER,"925638","f9e59a",1.00], [Family.RUNNER,"4e3045","fe9f4a",0.82],
	[Family.CRAB,"31628a","9bf7fc",0.93], [Family.RAY,"598ccc","effcff",0.83],
	[Family.BEETLE,"632938","ff8738",0.79], [Family.LIZARD,"5e4154","f9c156",1.1],
	[Family.GRAZER,"227165","e5e589",1.13], [Family.MOTH,"6d3070","ffc875",0.58],
	[Family.BURROWER,"bc573c","fff1bb",0.92], [Family.LIZARD,"576b64","fead37",1.4],
	[Family.RUNNER,"3a5063","f9cc77",0.93], [Family.BEETLE,"375767","69ebe5",0.88],
	[Family.LIZARD,"2b7270","ff8874",0.94], [Family.MOTH,"42495e","84fad9",0.77],
	[Family.CRAB,"342954","ff925a",1.19], [Family.RAY,"603c52","ffb978",1.04],
	[Family.GRAZER,"544873","91f9e4",2.05], [Family.RAY,"44678a","b8ffcf",2.13],
]
const FOOT_HEIGHT := [0.53,0.46,0.26,0.0,0.20,0.19,0.0,0.12]
const NECK := [
	Vector3(0,0.13,-0.29), Vector3(0,0.14,-0.15), Vector3(0,0,-0.18), Vector3(0,0,-0.32),
	Vector3(0,0,-0.25), Vector3(0,0,-0.35), Vector3(0,0,-0.15), Vector3(0,0,-0.24)
]
var _parts: Array[MeshInstance3D] = []
var _rig: Node3D
var _family := 0
var _stride := 0.0
var _speed := 0.0
var _size := 1.0
var _dip := 0.0

static func altitude(style: int) -> float:
	match STYLES[style][0]:
		Family.RAY: return 3.0 if style == 17 else 1.8
		Family.MOTH: return 1.25
	return 0.0

func configure(style: int, meshes: Array, size_factor: float, quality := "Medium") -> void:
	_family = STYLES[style][0]
	_size = size_factor * STYLES[style][3]
	_speed = 0
	_dip = 0
	position = Vector3.ZERO
	if style < 2:
		for part in _parts:
			part.hide()
		_size = size_factor
		_stride = fposmod(size_factor * 19.0,1.0)
		set_rig_quality(style,quality)
		_rig.instant = true
		_rig.pose(_stride,"rest",0.0)
		_rig.instant = false
		return
	if _rig != null:
		_rig.free()
		_rig = null
	while _parts.size() < 4:
		var part := MeshInstance3D.new()
		part.visibility_range_end = 37.0
		add_child(part)
		_parts.append(part)
	for i in 4:
		_parts[i].show()
		_parts[i].mesh = meshes[i]
		_parts[i].scale = Vector3.ONE * _size
		_parts[i].rotation = Vector3.ZERO

func set_rig_quality(species: int, quality: String) -> void:
	var preset := LivingArt.Bestiary.quality_name(quality)
	if _rig == null or _rig.species != species or _rig.quality != preset:
		if _rig != null:
			_rig.free()
		_rig = LivingArt.specimen(0,species,preset)
		add_child(_rig)
	_rig.scale = Vector3.ONE * _size

func animate(delta: float, time: float, behavior: String, speed := 0.0) -> void:
	if _rig != null:
		# Phase is measured in strides, independent of the presentation FPS.
		var pace := speed / _size
		var state := "walk" if behavior == "wander" else behavior
		if state == "walk" and is_zero_approx(pace):
			state = "rest"
		_stride = _rig.advance(_stride,delta,pace)
		_rig.blend_rate = minf(1.0,delta*5.4)
		_rig.pose(_stride,state,pace)
		return
	var target := 1.0 if behavior == "flee" else (0.48 if behavior == "wander" else 0.0)
	_speed = move_toward(_speed,target,delta*4.0)
	_stride += delta * (3.1 + 10.0 * _speed) / sqrt(_size)
	_dip = move_toward(_dip,1.0 if behavior == "graze" else 0.0,delta*2.8)
	var gait := sin(_stride)
	var height: float = FOOT_HEIGHT[_family] + 0.007 * sin(3.8*time)
	height += 0.039 * absf(gait) * _speed
	var flying := _family in [Family.RAY,Family.MOTH]
	if flying:
		height += 0.18 * sin(2.6*time) - 0.32 * _dip
	elif _family == Family.BURROWER:
		height -= _dip * 0.12
	var torso := Vector3.UP * height
	_parts[0].position = torso * _size
	_parts[0].rotation.z = gait * _speed * 0.065
	_parts[1].position = (torso + NECK[_family]) * _size
	_parts[1].rotation.x = -_dip * (1.06 if _family in [Family.GRAZER,Family.RUNNER] else 0.23) + 0.04 * sin(time*4.1)
	_parts[1].rotation.y = 0.22 * sin(1.8*time) * (1.0-_speed)
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var part := _parts[2+i]
		part.position = torso * _size
		if flying:
			var flap := sin(time * (17.0 if _family == Family.MOTH else 3.2))
			part.rotation.z = sign_x * (0.55 + 0.74*flap if _family == Family.MOTH else 0.18 + 0.43*flap)
		elif _family == Family.BURROWER:
			part.rotation.y = sign_x * (0.07 + 0.25 * sin(_stride + i))
		else:
			part.position.y += 0.06 * _size * _speed * maxf(0.0,cos(_stride)*sign_x)
			part.rotation.x = gait * sign_x * _speed * 0.55

static func build(style: int) -> Array:
	var family: int = STYLES[style][0]
	var coat := Color(STYLES[style][1])
	var mark := Color(STYLES[style][2])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.43 if family in [Family.CRAB, Family.BEETLE] else 0.77
	mat.metallic = 0.3 if style in [10,11,14] else 0.04
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var meshes := []
	for part in 4:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(mat)
		match part:
			0: _torso(st,family,style,coat,mark)
			1: _head(st,family,style,coat,mark)
			_: _limbs(st,family,style,coat,mark,-1.0 if part == 2 else 1.0)
		st.index()
		meshes.append(st.commit())
	return meshes

static func _torso(st: SurfaceTool, f: int, style: int, coat: Color, mark: Color) -> void:
	var belly := coat.lerp(mark,0.4)
	match f:
		Family.GRAZER:
			_oval(st,Vector3.ZERO,Vector3(.232,.239,.418),coat)
			_oval(st,Vector3(0,-.09,0),Vector3(.198,.183,.338),belly)
			for side in [-1.0,1.0]:
				for k in 3:
					_oval(st,Vector3(side*.177,.133,-.12+k*.12),Vector3(.035,.06,.028),mark)
			_limb(st,Vector3(0,.066,.315),Vector3(0,-.185,.435),.036,coat)
		Family.RUNNER:
			_oval(st,Vector3.ZERO,Vector3(.148,.202,.292),coat)
			for k in 3:
				_limb(st,Vector3(0,0,.16),Vector3((k-1)*.085,.27,.50-k*.05),.046,mark)
			_oval(st,Vector3(0,-.047,-.116),Vector3(.129,.16,.185),belly)
		Family.BEETLE, Family.CRAB:
			var size := Vector3(.39,.196,.28) if f == Family.CRAB else Vector3(.29,.225,.36)
			_oval(st,Vector3.ZERO,size,coat)
			_oval(st,Vector3(0,.057,0),size*Vector3(.96,.9,.97),belly)
			for side in [-1.0,1.0]:
				_oval(st,Vector3(side*size.x*.41,.098,0),size*Vector3(.52,.75,.90),coat)
			for k in 4:
				_oval(st,Vector3(0,.24 if k in [1,2] else .19,(k-1.5)*.11),Vector3(.047,.035,.042),mark)
			if style == 11:
				_limb(st,Vector3(0,.16,.18),Vector3(0,.31,-.12),.033,mark)
		Family.MOTH:
			_oval(st,Vector3.ZERO,Vector3(.099,.093,.235),coat)
			_oval(st,Vector3(0,0,.179),Vector3(.074,.081,.095),mark)
		Family.RAY, Family.LIZARD:
			_oval(st,Vector3.ZERO,Vector3(.21,.117,.462),coat)
			_oval(st,Vector3(0,-.034,-.04),Vector3(.153,.099,.352),belly)
			_limb(st,Vector3(0,0,.15),Vector3(0,.01,.75),.091,coat)
			_limb(st,Vector3(0,.008,.62),Vector3(.061,-.023,1.044),.04,mark)
			for i in 5:
				var height := .24 * sin(PI*(i+1)/6.0) if style == 9 else .039
				_oval(st,Vector3(0,.11,(i-2)*.119),Vector3(.044,height,.066),mark)
		Family.BURROWER:
			for i in 5:
				var width := .226 - .027 * i
				_oval(st,Vector3(0,0,-.17+i*.155),Vector3(width,width*.93,.145),coat if i%2 else belly)
				_oval(st,Vector3(0,width*.87,-.17+i*.155),Vector3(.07,.045,.068),mark)

static func _head(st: SurfaceTool, f: int, style: int, coat: Color, mark: Color) -> void:
	var at := Vector3(0,.02,-.092)
	var size := Vector3(.145,.121,.167)
	if f in [Family.GRAZER, Family.RUNNER]:
		at = Vector3(0,.23,-.29) if f == Family.GRAZER else Vector3(0,.283,-.143)
		_limb(st,Vector3(0,-.072,.055),at,.13 if f == Family.GRAZER else .077,coat)
		if f == Family.RUNNER:
			size *= .84
			_oval(st,at+Vector3(0,-.02,-.164),Vector3(.074,.064,.131),mark)
		else:
			_oval(st,at+Vector3(0,-.064,-.113),Vector3(.119,.091,.105),coat.darkened(.23))
	elif f == Family.MOTH:
		size = Vector3(.107,.105,.108)
	elif f in [Family.LIZARD,Family.RAY,Family.CRAB]:
		size = Vector3(.187,.089,.186)
	_oval(st,at,size,coat)
	for side in [-1.0,1.0]:
		var eye := at + Vector3(side*size.x*.76,size.y*.24,-size.z*.56)
		_oval(st,eye,Vector3(.042,.044,.038),mark)
		_oval(st,eye+Vector3(side*.014,.006,-.012),Vector3(.03,.031,.029),Color("#141f2c"))
		_oval(st,eye+Vector3(side*.031,.017,-.026),Vector3.ONE*.009,Color.WHITE)
		var root := at+Vector3(side*size.x*.48,size.y*.56,0)
		if f == Family.GRAZER:
			_limb(st,root,at+Vector3(side*.252,.18,.036),.044,mark)
			if style == 16:
				_limb(st,at+Vector3(side*.211,.147,.036),at+Vector3(side*.36,.41,.113),.023,mark)
				_limb(st,at+Vector3(side*.239,.193,.036),at+Vector3(side*.225,.381,-.036),.02,mark)
		elif f in [Family.BEETLE, Family.MOTH]:
			_limb(st,root,root+Vector3(side*.094,.18,-.125),.013,mark)
		elif f == Family.RUNNER:
			_limb(st,root,root+Vector3(side*.04,.218,.16),.039,mark)

static func _limbs(st: SurfaceTool, f: int, style: int, coat: Color, mark: Color, side: float) -> void:
	if f == Family.RAY or f == Family.MOTH:
		var tip := Vector3(side*.95,0,.215)
		if f == Family.MOTH:
			tip = Vector3(side*.655,.041,-.366)
		var root := Vector3(0,0,-.2)
		var rear := Vector3(side*.154,0,.353)
		var ridge := Vector3(side*.402,.083,.01)
		_panel(st,root,ridge,tip,mark)
		_panel(st,tip,ridge,rear,coat.lerp(mark,.35))
		_panel(st,root,rear,ridge,coat)
		_limb(st,root,tip,.018,mark)
		if f == Family.MOTH:
			_panel(st,rear,ridge,Vector3(side*.511,0,.442),mark)
			_oval(st,Vector3(side*.456,.072,-.115),Vector3(.082,.024,.073),coat)
		elif style == 17:
			_panel(st,rear,Vector3(side*.624,.013,.182),Vector3(side*.538,.04,.744),mark)
		return
	if f == Family.BURROWER:
		_limb(st,Vector3(side*.17,0,-.03),Vector3(side*.355,-.064,-.24),.096,mark)
		return
	var insect := f in [Family.BEETLE,Family.CRAB]
	var pairs := 3 if insect else (1 if f == Family.RUNNER else 2)
	var width := .32 if insect else .152
	var height: float = FOOT_HEIGHT[f]
	for i in pairs:
		# Alternating pairs share one animation phase across opposite sides.
		var x := side*width*(1.0 if i%2 == 0 else -1.0)
		var z := (i-(pairs-1)*.5) * (.19 if insect else .39)
		var hip := Vector3(x*.67,0,z)
		var knee := Vector3(x*(1.32 if insect or f == Family.LIZARD else 1.0),.023 if insect else -height*.48,z+.06)
		var foot := Vector3(x*(1.5 if insect or f == Family.LIZARD else 1.0),-height+.034,z-.012)
		_limb(st,hip,knee,.043 if insect else .072,coat)
		_limb(st,knee,foot,.031 if insect else .043,coat.darkened(.21))
		_oval(st,foot,Vector3(.043,.037,.069),mark if insect else coat.darkened(.39))

static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var axis := b-a
	_oval(st,(a+b)*.5,Vector3(radius,radius,axis.length()*.5+radius*.65),color,
		Basis.looking_at(axis.normalized(),Vector3.RIGHT if absf(axis.normalized().y)>.96 else Vector3.UP))

static func _panel(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.y < 0.0:
		normal = -normal
	st.set_normal(normal)
	st.set_color(tint)
	for p in [a,b,c]:
		st.add_vertex(p)

static func _oval(st: SurfaceTool, at: Vector3, radius: Vector3, tint: Color, axes := Basis.IDENTITY) -> void:
	var ring := PackedVector3Array()
	const SIDES := 8
	const ROWS := 5
	for row in ROWS+1:
		var phi := PI*row/ROWS
		for i in SIDES:
			var theta := TAU*i/SIDES
			ring.append(Vector3(sin(phi)*cos(theta),cos(phi),sin(phi)*sin(theta)))
	for row in ROWS:
		for i in SIDES:
			var a := row*SIDES + i
			var b := row*SIDES + (i+1)%SIDES
			for triangle in 2:
				if (row == 0 and triangle == 0) or (row == ROWS-1 and triangle == 1):
					continue
				var indices := [a,a+SIDES,b] if triangle == 0 else [b,a+SIDES,b+SIDES]
				for j in indices:
					var v := ring[j]
					var normal := axes * (v/radius).normalized()
					st.set_normal(normal)
					st.set_color(tint.darkened(.17 * maxf(0.0,-normal.y)))
					st.add_vertex(at + axes * (v*radius))
