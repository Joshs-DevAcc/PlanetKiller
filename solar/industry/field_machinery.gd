extends RefCounted
const Geo = preload("res://solar/industry/factory_geometry.gd")
const Track = preload("res://solar/industry/conveyor_path.gd")
const TREAD_SHADER = preload("res://solar/industry/belt_tread.gdshader")
static var _treads := {}
static var _enamel: StandardMaterial3D
static var _brass: StandardMaterial3D

static func tread(distance: float) -> ShaderMaterial:
	# At rest, surfaces share phase samples spaced two centimetres apart.
	var key := posmod(roundi(fposmod(distance,0.8)*50.0),40)
	if not _treads.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = TREAD_SHADER
		mat.set_shader_parameter("belt_distance",float(key) * 0.02)
		_treads[key] = mat
	return _treads[key]

static func _finish(tint: Color, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metal
	mat.roughness = 0.52
	return mat

static func furnish(builder, body: StaticBody3D, kind: String, bend: int) -> void:
	if not _enamel:
		_enamel = _finish(Color("#e0d5b8"),0.18)
		_brass = _finish(Color("#c68b52"),0.52)
	if kind == "belt":
		var points := PackedVector3Array()
		var dirs := PackedVector3Array()
		var spans := 8 if bend else 1
		for i in range(spans + 1):
			var t := float(i)/spans
			points.append(Track.point(bend,t))
			dirs.append(Track.tangent(bend,t))
		_track(builder,body,points,dirs)
		for t in [0.09,0.91]:
			_roller(builder,body,Track.point(bend,t),Track.tangent(bend,t))
	elif kind in ["inlet","filter"]:
		_straight(builder,body,Vector3.BACK*Track.HALF_LENGTH,Vector3.FORWARD*Track.HALF_LENGTH)
		for end in [-1.18,1.18]:
			_roller(builder,body,Vector3(0,0,end),Vector3.FORWARD)
		if kind == "filter": _assay_gate(builder,body)
		else: _intake(builder,body)
	elif kind in ["merger","splitter","junction","outlet","collector","depot"]:
		var ports := [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]
		for dir: Vector3 in ports:
			var inner := dir * 0.49
			var outer := dir * Track.HALF_LENGTH
			var inlet: bool = kind == "depot" or dir == Vector3.BACK or (kind == "merger" and dir != Vector3.FORWARD)
			_straight(builder,body,outer if inlet else inner,inner if inlet else outer)
			_roller(builder,body,dir*1.25,-dir if inlet else dir)
		Geo.plate(body,Vector3(0,.21,0),Vector3(1.19,.34,1.19),.15,builder.trim)
		Geo.plate(body,Vector3(0,.35,0),Vector3(1.13,.06,1.13),.13,builder.steel)
		Geo.collider(body,Vector3(0,.18,0),Vector3(1.12,.36,1.12))
		if kind == "collector": _collector(builder,body)
		elif kind == "depot": _stockpile(builder,body)
		else: _selector(builder,body,kind)
	elif kind == "workbench":
		_bench(builder,body)
	else:
		_charger(builder,body)
	var lamp_pos := Vector3(.45,.48,-.22)
	if kind == "belt":
		lamp_pos = Track.point(bend,.24) + Track.tangent(bend,.24).cross(Vector3.UP)*.49 + Vector3.UP*.45
	elif kind == "depot": lamp_pos = Vector3(-.72,1.51,-.77)
	elif kind == "collector": lamp_pos = Vector3(0,1.24,0)
	elif kind == "filter": lamp_pos = Vector3(.37,1.02,0)
	elif kind == "inlet": lamp_pos = Vector3(.51,.74,.71)
	elif kind == "workbench": lamp_pos = Vector3(-.57,1.49,-.33)
	elif kind == "charger": lamp_pos = Vector3(0,1.14,0)
	var lamp: MeshInstance3D = builder._box(body,Vector3(.18,.04,.10),lamp_pos,builder.standby,false)
	body.set_meta("signal_lamp",lamp)

static func _straight(builder,body: StaticBody3D,a: Vector3,b: Vector3) -> void:
	var dir := a.direction_to(b)
	_track(builder,body,PackedVector3Array([a,b]),PackedVector3Array([dir,dir]))

static func _track(builder,body: StaticBody3D,points: PackedVector3Array,dirs: PackedVector3Array) -> void:
	Geo.ribbon(body,points,dirs,-.411,.411,Track.SURFACE_Y,tread(0))
	for i in range(points.size()-1):
		var a := points[i]
		var b := points[i+1]
		var heading := a.direction_to(b)
		var n0 := dirs[i].cross(Vector3.UP)
		var n1 := dirs[i+1].cross(Vector3.UP)
		var middle := (a+b)*.5
		var length := a.distance_to(b)
		Geo.collider(body,middle+Vector3.UP*.185,Vector3(.94,.37,length),heading)
		var bed: MeshInstance3D = builder._box(body,Vector3(.91,.16,length+.012),middle+Vector3.UP*.282,builder.trim,false)
		bed.basis = Basis.looking_at(heading,Vector3.UP)
		for side in [-1,1]:
			var ra: Vector3 = a+n0*.453*side
			var rb: Vector3 = b+n1*.453*side
			var center := (ra+rb)*.5
			var side_len := ra.distance_to(rb)
			var rail: MeshInstance3D = builder._box(body,Vector3(.083,.110,side_len+.014),center+Vector3.UP*.347,_brass,false)
			rail.basis = Basis.looking_at(ra.direction_to(rb),Vector3.UP)
			var cap: MeshInstance3D = builder._box(body,Vector3(.069,.019,side_len+.009),center+Vector3.UP*.412,_enamel,false)
			cap.basis = rail.basis

static func _roller(builder,body: StaticBody3D,p: Vector3,dir: Vector3) -> void:
	var across := dir.cross(Vector3.UP)
	Geo.drum(body,p+Vector3.UP*.25,.12,1.04,across,builder.steel)
	for side in [-1,1]:
		var bearing: Vector3 = p+across*.526*side
		Geo.drum(body,bearing+Vector3.UP*.25,.113,.075,across,_brass)
		Geo.drum(body,bearing+across*.04*side+Vector3.UP*.25,.054,.035,across,builder.trim)
		var foot := Geo.plate(body,bearing+Vector3.UP*.055,Vector3(.22,.09,.36),.045,builder.steel)
		foot.basis = Basis.looking_at(dir,Vector3.UP)
		var leg: MeshInstance3D = builder._box(body,Vector3(.105,.17,.15),bearing+Vector3.UP*.15,builder.trim,false)
		leg.basis = foot.basis

static func _intake(builder,body: StaticBody3D) -> void:
	# Wide feed mouth narrows into the open belt. A cut sample remains visible.
	for side in [-1,1]:
		var funnel: MeshInstance3D = Geo.plate(body,Vector3(side*.478,.57,.76),Vector3(.09,.36,.72),.03,_enamel)
		funnel.rotation.z = -side*.28
		var axle := Vector3(side*.50,.59,.47)
		Geo.drum(body,axle,.125,.14,Vector3.RIGHT,_brass)
	Geo.plate(body,Vector3(0,.24,.86),Vector3(1.13,.19,.76),.09,builder.steel)

static func _assay_gate(builder,body: StaticBody3D) -> void:
	for side in [-1,1]:
		Geo.plate(body,Vector3(side*.50,.64,0),Vector3(.19,.61,.39),.05,_enamel)
		builder._box(body,Vector3(.042,.22,.105),Vector3(side*.394,.63,0),builder.online,false)
	Geo.plate(body,Vector3(0,.962,0),Vector3(1.16,.14,.41),.06,builder.steel)
	Geo.plate(body,Vector3(0,1.031,0),Vector3(.62,.035,.29),.045,_brass)
	for side in [-1,1]:
		builder._box(body,Vector3(.14,.11,.024),Vector3(side*.50,.75,.211),builder.trim,false)
		for i in 2:
			builder._box(body,Vector3(.094,.022,.025),Vector3(side*.50,.55+i*.052,.211),_brass,false)
	Geo.collider(body,Vector3(0,.96,0),Vector3(1.15,.15,.39))

static func _selector(builder,body: StaticBody3D,kind: String) -> void:
	# Visual identity survives at thumbnail scale: split ports wear copper,
	# mergers pale enamel and the four-way coupling a numbered-plate shape.
	var tone: Material = _enamel if kind == "merger" else _brass
	Geo.drum(body,Vector3(0,.379,0),.38,.033,Vector3.UP,builder.trim)
	Geo.drum(body,Vector3(0,.397,0),.18,.031,Vector3.UP,tone)
	for side in [-1,1]:
		for end in [-1,1]:
			var island := Geo.plate(body,Vector3(side*.52,.29,end*.52),Vector3(.24,.34,.24),.054,tone)
			island.rotation.y = PI/4.0

static func _collector(builder,body: StaticBody3D) -> void:
	for side in [-1,1]:
		for end in [-1,1]:
			var p := Vector3(side*.51,.70,end*.51)
			Geo.plate(body,p,Vector3(.16,.81,.16),.035,builder.steel)
			Geo.plate(body,p+Vector3.UP*.27,Vector3(.19,.13,.19),.035,_brass)
	Geo.plate(body,Vector3(0,1.10,0),Vector3(1.34,.16,1.34),.19,_enamel)
	Geo.plate(body,Vector3(0,1.20,0),Vector3(.82,.06,.82),.12,builder.trim)
	Geo.collider(body,Vector3(0,1.10,0),Vector3(1.25,.15,1.25))

static func _stockpile(builder,body: StaticBody3D) -> void:
	for side in [-1,1]:
		for end in [-1,1]:
			var p := Vector3(side*.72,.79,end*.72)
			Geo.plate(body,p,Vector3(.20,1.42,.20),.035,builder.steel)
			Geo.plate(body,p+Vector3.UP*.49,Vector3(.23,.15,.23),.045,_brass)
		Geo.plate(body,Vector3(side*.76,1.105,0),Vector3(.14,.67,1.55),.04,_enamel)
		Geo.plate(body,Vector3(0,1.105,side*.76),Vector3(1.55,.67,.14),.04,_enamel)
		Geo.plate(body,Vector3(side*.76,1.46,0),Vector3(.18,.08,1.66),.045,builder.steel)
		Geo.plate(body,Vector3(0,1.46,side*.76),Vector3(1.66,.08,.18),.045,builder.steel)
	# Inspection windows expose the wall height. Four raised tick marks keep
	# their reading distinct from the amber inlet and the teal activity lamp.
	for dir: Vector3 in [Vector3.BACK,Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD]:
		var across := dir.cross(Vector3.UP)
		var normal := Basis.looking_at(dir,Vector3.UP)
		var stripe := Geo.plate(body,dir*.844+Vector3.UP*1.29,Vector3(1.28,.070,.034),.016,builder.steel)
		stripe.basis = normal
		var plate := Geo.plate(body,dir*.852+across*.36+Vector3.UP*1.07,Vector3(.36,.25,.036),.023,builder.trim)
		plate.basis = normal
		for i in 3:
			var tick: MeshInstance3D = builder._box(body,Vector3(.065,.10,.029),dir*.878+across*(.246+i*.099)+Vector3.UP*1.07,_brass,false)
			tick.basis = normal
		for i in 3:
			var vent: MeshInstance3D = builder._box(body,Vector3(.46,.028,.030),dir*.837-across*.34+Vector3.UP*(.98+i*.074),builder.steel,false)
			vent.basis = normal
	Geo.plate(body,Vector3(0,.73,0),Vector3(1.52,.12,1.52),.10,builder.trim)
	Geo.collider(body,Vector3(0,1.11,0),Vector3(1.6,.83,1.6))
	var load_surface := Geo.plate(body,Vector3(0,.79,0),Vector3(1.36,.07,1.36),.11,_brass)
	body.set_meta("fill_gauge",load_surface)

static func _bench(builder,body: StaticBody3D) -> void:
	for side in [-1,1]:
		Geo.plate(body,Vector3(side*.56,.49,0),Vector3(.25,.92,.84),.065,builder.steel)
	Geo.plate(body,Vector3(0,.94,0),Vector3(1.68,.16,1.12),.09,_enamel)
	Geo.plate(body,Vector3(0,1.04,0),Vector3(1.33,.06,.85),.06,builder.trim)
	Geo.plate(body,Vector3(0,1.23,-.40),Vector3(1.37,.47,.13),.04,builder.steel)
	for i in 4:
		builder._box(body,Vector3(.08,.21,.07),Vector3(-.29+.18*i,1.28,-.307),_brass,false)
	Geo.drum(body,Vector3(.39,1.11,.13),.14,.11,Vector3.UP,builder.steel)
	Geo.collider(body,Vector3(0,.52,0),Vector3(1.58,1.04,1.03))

static func _charger(builder,body: StaticBody3D) -> void:
	Geo.plate(body,Vector3(0,.08,0),Vector3(1.45,.16,1.02),.16,builder.trim)
	Geo.plate(body,Vector3(0,.52,0),Vector3(.73,.84,.68),.12,_enamel)
	Geo.plate(body,Vector3(0,1.01,0),Vector3(1.02,.22,.83),.15,builder.steel)
	for side in [-1,1]:
		for i in 4:
			Geo.plate(body,Vector3(side*.40,.36+i*.14,0),Vector3(.17,.05,.46),.065,_brass)
	Geo.collider(body,Vector3(0,.56,0),Vector3(1.04,1.12,.84))
