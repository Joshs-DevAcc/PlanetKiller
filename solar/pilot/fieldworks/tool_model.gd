extends RefCounted
## Handheld survey hardware, in metres. Each tool has a static housing and a
## separate spindle, sharing one finish and two draw calls for the complete tool.
const FINISH = preload("res://solar/pilot/fieldworks/tool_finish.gdshader")
enum { INK, STEEL, IVORY, COPPER, RUBBER, LAMP, GLASS, EDGE, CERAMIC, HOT }
const COLORS := ["#33414b","#98a5ac","#ded3ab","#e8793c","#202b32",
	"#95e5e4","#344e67","#dbddca","#718995","#ffad65"]
const METAL := [.52,.77,.18,.54,.06,.12,.38,.87,.40,.20]
const ROUGH := [.46,.36,.54,.36,.80,.32,.24,.26,.37,.35]
const OCTAGON := [Vector2(-.72,1),Vector2(.72,1),Vector2(1,.62),Vector2(1,-.62),
	Vector2(.72,-1),Vector2(-.72,-1),Vector2(-1,-.62),Vector2(-1,.62)]
static var finish: ShaderMaterial
var brush: SurfaceTool
var colors: Array[Color] = []

func assemble(id: String) -> Node3D:
	if finish == null:
		finish = ShaderMaterial.new()
		finish.shader = FINISH
	for hex in COLORS:
		colors.append(Color(hex).srgb_to_linear())
	var model := Node3D.new()
	model.name = id
	var spindle := Node3D.new()
	spindle.name = "Spindle"
	model.add_child(spindle)
	_begin()
	if id == "pick" or id == "alloy_pick":
		_pick(id == "alloy_pick")
		_bake(model,"Forging")
	else:
		_power_unit(id)
		_bake(model,"Housing")
		_begin()
		_cutter(id)
		_bake(spindle,"WorkingHead")
	return model

func _begin() -> void:
	brush = SurfaceTool.new()
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	brush.set_material(finish)

func _bake(parent: Node3D, label: String) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = brush.commit()
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)

func _vertex(p: Vector3, n: Vector3, metal: int) -> void:
	brush.set_color(colors[metal])
	brush.set_uv(Vector2(METAL[metal],ROUGH[metal]))
	brush.set_uv2(Vector2(1.0 if metal in [LAMP,HOT] else 0.0,1.0 if metal in [IVORY,COPPER] else 0.0))
	brush.set_normal(n)
	brush.add_vertex(p)

func _triangle(a: Vector3,b: Vector3,c: Vector3,normal: Vector3,finish_id: int) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.dot(normal) < 0.0:
		_vertex(a,-n,finish_id)
		_vertex(c,-n,finish_id)
		_vertex(b,-n,finish_id)
	else:
		_vertex(a,n,finish_id)
		_vertex(b,n,finish_id)
		_vertex(c,n,finish_id)

func _loft(rings: Array[PackedVector3Array], centers: PackedVector3Array, material: int) -> void:
	var count := rings[0].size()
	for k in range(rings.size()-1):
		for i in count:
			var j := (i+1)%count
			var p := rings[k][i]
			var q := rings[k][j]
			var r := rings[k+1][j]
			var s := rings[k+1][i]
			var outward := (p+q+r+s)*.25 - (centers[k]+centers[k+1])*.5
			_triangle(p,q,r,outward,material)
			_triangle(p,r,s,outward,material)
	var end := rings.size()-1
	for i in range(1,count-1):
		_triangle(rings[0][0],rings[0][i],rings[0][i+1],centers[0]-centers[1],material)
		_triangle(rings[end][0],rings[end][i],rings[end][i+1],centers[end]-centers[end-1],material)

func _case(at: Vector3, profiles: Array, material: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	for profile: Vector3 in profiles:
		var center := at + Vector3.BACK*profile.z
		centers.append(center)
		var ring := PackedVector3Array()
		for cross_section: Vector2 in OCTAGON:
			ring.append(center + Vector3(cross_section.x*profile.x,cross_section.y*profile.y,0))
		rings.append(ring)
	_loft(rings,centers,material)

func _block(at: Vector3, size: Vector3, material: int) -> void:
	var h := size*.5
	var bevel := minf(h.z*.18,minf(h.x,h.y)*.18)
	_case(at,[Vector3(h.x-bevel,h.y-bevel,-h.z),Vector3(h.x,h.y,-h.z+bevel),
		Vector3(h.x,h.y,h.z-bevel),Vector3(h.x-bevel,h.y-bevel,h.z)],material)

func _tube(a: Vector3,b: Vector3,radius_a: float,radius_b: float,material: int,sides := 12) -> void:
	var axis := a.direction_to(b)
	var across := axis.cross(Vector3.UP if absf(axis.y)<.9 else Vector3.RIGHT).normalized()
	var around := axis.cross(across)
	var first := PackedVector3Array()
	var last := PackedVector3Array()
	for i in sides:
		var angle := TAU * i / sides
		var edge := across*cos(angle) + around*sin(angle)
		first.append(a+edge*radius_a)
		last.append(b+edge*radius_b)
	_loft([first,last],PackedVector3Array([a,b]),material)

func _collar(z: float,length: float,r1: float,r2: float,material: int,sides := 14) -> void:
	_tube(Vector3.BACK*z,Vector3.BACK*(z-length),r1,r2,material,sides)

func _pick(alloy: bool) -> void:
	var heel := Vector3(.082,-.195,.13)
	var eye := Vector3(-.092,.163,-.19)
	_tube(heel,eye,.030,.025,STEEL,10)
	_tube(heel.lerp(eye,.10),heel.lerp(eye,.67),.032,.027,IVORY,10)
	for i in 5:
		var t := .14 + i*.064
		_tube(heel.lerp(eye,t),heel.lerp(eye,t+.012),.033-i*.00055,.033-i*.00055,RUBBER,10)
	_tube(heel.lerp(eye,.68),heel.lerp(eye,.82),.033,.026,INK,10)
	_tube(heel.lerp(eye,.80),heel.lerp(eye,.83),.030,.030,COPPER)
	_tube(heel,heel.lerp(eye,.07),.026,.034,INK)
	var face_axis := Vector3(0.0,-.62,.78)
	for i in 5:
		var measure := heel.lerp(eye,.44+i*.043) + face_axis*.027
		_tube(measure,measure+Vector3.RIGHT*(.012 if i%2==0 else .007),.0017,.0017,INK,5)
	_tube(heel.lerp(eye,.59),heel.lerp(eye,.603),.031,.031,COPPER)
	_tube(heel.lerp(eye,.852),heel.lerp(eye,.927),.036,.035,STEEL,10)
	_block(eye,Vector3(.107,.081,.083),INK)
	_block(eye + Vector3(0,.037,.003),Vector3(.067,.018,.06),COPPER)
	_tube(eye+Vector3(0,0,.040),eye+Vector3(0,0,.045),.024,.021,COPPER,10)
	_tube(eye+Vector3(0,0,.045),eye+Vector3(0,0,.050),.016,.014,STEEL,8)
	_block(eye+Vector3(0,0,.050),Vector3(.018,.004,.004),INK)
	# These rectangular forgings curve towards an adze on one side and a
	# tapered point on the other. The alloy variant has a broad replaceable lip.
	_blade(eye,[Vector3(-.033,0,0),Vector3(-.118,.002,-.014),Vector3(-.194,-.029,-.023),Vector3(-.245,-.080,-.025)],
		[Vector2(.034,.034),Vector2(.027,.023),Vector2(.020,.016),Vector2(.002,.003)],STEEL)
	if alloy:
		_blade(eye,[Vector3(.032,0,0),Vector3(.113,.006,0),Vector3(.182,-.016,-.007),Vector3(.211,-.051,-.012)],
			[Vector2(.034,.040),Vector2(.039,.020),Vector2(.068,.019),Vector2(.071,.003)],EDGE)
		_block(eye+Vector3(.067,.018,.011),Vector3(.048,.040,.068),COPPER)
		_block(eye+Vector3(-.074,.021,.022),Vector3(.046,.014,.032),CERAMIC)
	else:
		_block(eye+Vector3(.075,-.005,.002),Vector3(.103,.048,.062),STEEL)
		_block(eye+Vector3(.134,-.005,.002),Vector3(.033,.067,.071),EDGE)

func _blade(base: Vector3,path: Array,sections: Array,material: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	for i in path.size():
		var center: Vector3 = base + path[i]
		var section: Vector2 = sections[i]
		var ring := PackedVector3Array()
		for xy: Vector2 in OCTAGON:
			ring.append(center+Vector3(0,xy.y*section.y,xy.x*section.x))
		rings.append(ring)
		centers.append(center)
	_loft(rings,centers,material)

func _power_unit(id: String) -> void:
	var heavy := id in ["industrial_drill","plasma_drill","resonance_drill"]
	var optics := id in ["prism_drill","laser_drill","resonance_drill"]
	var width := .103 if heavy else (.072 if optics else .081)
	var height := .072 if heavy else .058
	_case(Vector3.ZERO,[Vector3(width*.63,height*.68,.162),Vector3(width,height,.107),
		Vector3(width,height,-.106),Vector3(width*.79,height*.76,-.194)],INK)
	# Raised cast panels leave a dark gasket visible around the battery.
	_case(Vector3(0,.018,.002),[Vector3(width*.68,height*.68,.126),Vector3(width*.98,height*.78,.084),
		Vector3(width*.94,height*.78,-.070),Vector3(width*.77,height*.60,-.100)],IVORY)
	_block(Vector3(0,-.025,.118),Vector3(width*1.55,.065,.073),RUBBER)
	# Recessed rear intake faces the viewer when the cutting tip is in rock.
	_tube(Vector3(0,.001,.158),Vector3(0,.001,.168),.041,.039,STEEL,18)
	_tube(Vector3(0,.001,.168),Vector3(0,.001,.170),.033,.032,RUBBER,18)
	for i in range(-2,3):
		var slat_width := .056 if absi(i)<2 else .042
		_block(Vector3(0,.001+i*.010,.173),Vector3(slat_width,.003,.008),CERAMIC)
	_block(Vector3(0,.045,.109),Vector3(width*1.65,.015,.034),STEEL)
	_block(Vector3(-width*.68,-.013,.136),Vector3(.035,.032,.064),COPPER)
	_tube(Vector3(.012,-.041,.040),Vector3(.042,-.173,.123),.035,.041,RUBBER,8)
	_tube(Vector3(.039,-.163,.114),Vector3(.046,-.186,.131),.044,.041,IVORY,8)
	# Service plate with an inset indicator, physical cooling slots and an
	# indexed scale on the upper face. The pilot sees the left side of the tool.
	_block(Vector3(-width*.985,.001,.00),Vector3(.012,.042,.135),INK)
	for i in 4:
		_block(Vector3(-width-.003,.007,.048-i*.028),Vector3(.009,.025,.009),STEEL)
	_block(Vector3(-width*.37,height+.012,.017),Vector3(.045,.012,.071),INK)
	_block(Vector3(-width*.37,height+.020,.024),Vector3(.027,.006,.036),LAMP)
	for i in 5:
		_block(Vector3(width*.31,height+.012,.049-i*.017),Vector3(.013 if i%2 else .022,.005,.004),INK)
	for z in [-.060,.060]:
		var start := Vector3(-width*.68,height*.88+.013,z)
		_tube(start,start+Vector3.UP*.005,.009,.008,STEEL,8)
		_block(start+Vector3.UP*.006,Vector3(.009,.002,.0025),INK)
	_block(Vector3(0,.002,-.151),Vector3(width*1.92,height*1.50,.043),COPPER)
	_collar(-.177,.051,width*.79,width*.70,STEEL)
	_collar(-.203,.013,width*.76,width*.76,INK)
	match id:
		"industrial_drill","resonance_drill":
			for side in [-1.0,1.0]:
				var front := Vector3(side*(width-.010),.044,-.15)
				var back := Vector3(side*(width-.010),.081,.074)
				_tube(front,back,.012,.012,STEEL,8)
				_tube(back,back+Vector3(0,-.04,.014),.013,.016,INK,8)
		"plasma_drill":
			for i in 4:
				_block(Vector3(0,.059,-.065-i*.027),Vector3(.19,.035,.011),STEEL)
		"prism_drill","laser_drill":
			_case(Vector3(.018,.068,-.069),[Vector3(.018,.017,.070),Vector3(.022,.022,.057),
				Vector3(.017,.017,-.07)],CERAMIC)
			_block(Vector3(.018,.070,.003),Vector3(.028,.020,.006),GLASS)

func _cutter(id: String) -> void:
	match id:
		"auger_drill":
			_collar(-.208,.330,.023,.006,STEEL)
			_flight(-.215,.316,.070,.020,2.3,0.0,COPPER)
		"bore_drill":
			_collar(-.210,.162,.066,.050,INK)
			for i in 3:
				_collar(-.223-i*.043,.024,.073-i*.005,.065-i*.005,STEEL,10)
			_collar(-.352,.100,.051,.015,STEEL,7)
			for i in 3:
				var rim := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/3.0)*.042
				_tube(rim + Vector3.BACK*-.347, rim*.68+Vector3.BACK*-.428,.018,.010,EDGE,5)
		"industrial_drill":
			_collar(-.214,.093,.075,.097,INK,10)
			_collar(-.273,.024,.096,.095,COPPER,12)
			for i in 3:
				var axis := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/3.0)*.057
				_tube(axis+Vector3.BACK*-.297,axis*.64+Vector3.BACK*-.450,.053,.008,STEEL,7)
				for j in 3:
					var p := axis*(1.0-j*.11)+Vector3.BACK*(-.327-j*.036)
					_tube(p,p+Vector3.FORWARD*.012,.048-j*.009,.037-j*.008,EDGE,7)
		"prism_drill":
			_collar(-.214,.147,.035,.034,GLASS,6)
			_collar(-.238,.132,.030,.029,LAMP,5)
			_collar(-.344,.12,.038,.003,LAMP,5)
			for i in 3:
				var radial := Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/3.0)
				_tube(radial*.062 + Vector3.BACK*-.214,radial*.053+Vector3.BACK*-.347,.014,.010,STEEL,6)
				_tube(radial*.053+Vector3.BACK*-.347,radial*.029+Vector3.BACK*-.368,.011,.009,COPPER,6)
		"laser_drill":
			_collar(-.213,.195,.042,.037,GLASS)
			for i in 6:
				_collar(-.230-i*.029,.012,.058-i*.002,.056-i*.002,CERAMIC)
			_collar(-.402,.097,.041,.056,INK)
			_collar(-.468,.024,.056,.058,STEEL)
			_collar(-.501,.006,.044,.041,LAMP)
		"plasma_drill":
			_collar(-.208,.096,.064,.060,INK,10)
			_collar(-.280,.032,.059,.039,HOT)
			for side in [-1.0,1.0]:
				var root := Vector3(side*.046,0,-.256)
				_tube(root,Vector3(side*.101,0,-.337),.029,.035,COPPER,6)
				_tube(Vector3(side*.101,0,-.337),Vector3(side*.101,0,-.450),.035,.026,STEEL,6)
				_tube(Vector3(side*.101,0,-.450),Vector3(side*.075,0,-.478),.026,.016,HOT,6)
		"resonance_drill":
			_collar(-.209,.305,.028,.012,STEEL,8)
			for j in 3:
				var z := -.251-j*.075
				var radius := .105-j*.015
				for i in 3:
					var angle := TAU*i/3.0+j*.20
					var dir := Vector3.RIGHT.rotated(Vector3.BACK,angle)
					_tube(dir*.019 + Vector3.BACK*z,dir*radius+Vector3.BACK*z,.010,.012,COPPER,6)
					_arc(z,radius,angle-.72,angle+.72,INK,.014)
					_arc(z-.012,radius,angle-.63,angle+.63,LAMP,.007)
			_collar(-.478,.060,.030,.003,LAMP,6)

func _arc(z: float,radius: float,start: float,end: float,material: int,thickness: float) -> void:
	var a := Vector3.RIGHT.rotated(Vector3.BACK,start)*radius+Vector3.BACK*z
	for i in range(1,7):
		var b := Vector3.RIGHT.rotated(Vector3.BACK,lerpf(start,end,i/6.0))*radius+Vector3.BACK*z
		_tube(a,b,thickness,thickness,material,6)
		a = b

func _flight(z: float,length: float,outer: float,tip: float,turns: float,angle: float,material: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	for i in 37:
		var t := i/36.0
		var radial := Vector3.RIGHT.rotated(Vector3.BACK,angle+TAU*turns*t)
		var axis := Vector3.BACK*(z-length*t)
		var inner := axis+radial*.018
		var rim := axis+radial*lerpf(outer,tip,t)
		rings.append(PackedVector3Array([inner,rim,rim+Vector3.FORWARD*.012,inner+Vector3.FORWARD*.012]))
		centers.append((rim+inner)*.5+Vector3.FORWARD*.006)
	_loft(rings,centers,material)

