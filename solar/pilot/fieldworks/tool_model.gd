extends RefCounted
## Handheld survey hardware, in metres. Each tool has a static housing and a
## separate spindle, sharing one finish and two draw calls for the complete tool.
const FINISH = preload("res://solar/pilot/fieldworks/tool_finish.gdshader")
enum { INK, STEEL, IVORY, COPPER, RUBBER, LAMP, GLASS, EDGE, CERAMIC, HOT, CLOTH }
const COLORS := ["#33414b","#98a5ac","#ded3ab","#e8793c","#202b32",
	"#95e5e4","#344e67","#dbddca","#718995","#ffad65","#586b74"]
const METAL := [.52,.77,.18,.54,.06,.12,.38,.87,.40,.20,.02]
const ROUGH := [.46,.36,.54,.36,.80,.32,.24,.26,.37,.35,.87]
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
		_glove(_grip(id))
		_bake(model,"Forging")
	else:
		_power_unit(id)
		_glove(_grip(id))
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
	# Render layer 2 keeps fracture scar decals (layer 1 only) off the tool.
	part.layers = 2
	parent.add_child(part)

func _vertex(p: Vector3, n: Vector3, metal: int) -> void:
	brush.set_color(colors[metal])
	brush.set_uv(Vector2(METAL[metal],ROUGH[metal]))
	brush.set_uv2(Vector2(1.0 if metal in [LAMP,HOT] else 0.0,-1.0 if metal == CLOTH else float(metal in [IVORY,COPPER])))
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

# The tip is shared with the wrist animation; local -Z faces the rock.
const PICK_EYE := Vector3(-.085,.16,-.155)
const PICK_TIP := PICK_EYE + Vector3(-.085,-.076,-.295)

static func _grip(id: String) -> Vector3:
	return Vector3(.041,-.130,.098) if "drill" in id else Vector3(.051,-.160,.073)

static func wrist(id: String) -> Vector3:
	return _grip(id) + Vector3(.061,-.045,.051)

func _glove(grip: Vector3) -> void:
	# The right palm sits outside the haft. Bent fingers cross the near face
	# and curl around the side the pilot can see.
	_case(grip+Vector3(.037,0,.018),[Vector3(.030,.044,-.040),
		Vector3(.041,.057,-.018),Vector3(.043,.052,.029),Vector3(.032,.043,.047)],RUBBER)
	for i in 4:
		var y := .037 - i*.025
		var knuckle := grip+Vector3(.041-i*.002,y,.047-i*.001)
		var bend := grip+Vector3(-.004,y-.002,.045-i*.001)
		var end := grip+Vector3(-.028,y-.005,.010)
		_tube(knuckle,bend,.0135,.0125,INK,8)
		_tube(bend,end,.0125,.0105,RUBBER,8)
		_block(knuckle-Vector3(.010,0,0),Vector3(.028,.017,.012),CERAMIC)
	var thumb := grip+Vector3(.042,.034,-.029)
	var joint := grip+Vector3(.011,.060,-.025)
	_tube(thumb,joint,.021,.019,INK,8)
	_tube(joint,grip+Vector3(-.018,.050,.001),.019,.016,RUBBER,8)

func make_sleeve() -> Node3D:
	# Local +Z spans wrist to elbow. The rig sets its length each frame so the
	# wrist stays seated in the cuff through both draw and recoil.
	var sleeve := Node3D.new()
	_begin()
	_case(Vector3.ZERO,[Vector3(.042,.039,0),Vector3(.053,.048,.10),
		Vector3(.052,.049,.28),Vector3(.063,.058,.36),Vector3(.086,.075,1.0)],CLOTH)
	_case(Vector3.ZERO,[Vector3(.053,.049,.035),Vector3(.057,.053,.07),
		Vector3(.057,.053,.145),Vector3(.052,.049,.17)],INK)
	_case(Vector3.ZERO,[Vector3(.056,.052,.17),Vector3(.058,.054,.19),
		Vector3(.058,.054,.21),Vector3(.054,.050,.23)],COPPER)
	# Pleats open behind the locking cuff, leading into the suit forearm.
	for z: float in [.34,.43,.55]:
		var width := .055 + z*.032
		_case(Vector3.ZERO,[Vector3(width-.003,width*.85,z-.032),
			Vector3(width,width*.91,z),Vector3(width-.002,width*.85,z+.023)],CLOTH)
	_bake(sleeve,"SuitSleeve")
	return sleeve

func _pick(alloy: bool) -> void:
	var heel := Vector3(.083,-.235,.122)
	var eye := PICK_EYE
	var haft := IVORY if alloy else COPPER
	_tube(heel,eye,.032,.025,haft,12)
	_tube(heel,heel.lerp(eye,.39),.034,.032,RUBBER,12)
	for i in 6:
		var grip := .035 + i*.058
		_tube(heel.lerp(eye,grip),heel.lerp(eye,grip+.015),.035,.034,INK)
	_tube(heel.lerp(eye,.40),heel.lerp(eye,.425),.034,.032,STEEL)
	# A replaceable knurled impact guard protects the haft. The copper
	# ferrule and the relief cuts catch the light on the return stroke.
	_tube(heel.lerp(eye,.63),heel.lerp(eye,.735),.029,.036,RUBBER,10)
	_tube(heel.lerp(eye,.655),heel.lerp(eye,.681),.034,.034,COPPER,10)
	_tube(heel.lerp(eye,.73),eye,.034,.034,INK,10)
	for t: float in [.735,.785,.86]:
		_tube(heel.lerp(eye,t),heel.lerp(eye,t+.017),.036,.036,STEEL,10)
	# Cast socket, wedged haft and a pair of peened cross-pins.
	_case(eye,[Vector3(.035,.042,.080),Vector3(.045,.046,.052),
		Vector3(.043,.046,-.046),Vector3(.033,.032,-.085)],INK)
	_block(eye+Vector3(0,.044,.006),Vector3(.049,.018,.062),haft)
	_block(eye+Vector3(-.005,.055,.004),Vector3(.012,.007,.051),STEEL)
	# Recessed steel cheek, serial notches and the two locking rivets.
	_block(eye+Vector3(-.042,-.005,0),Vector3(.008,.046,.087),CERAMIC)
	for tick in 3:
		_block(eye+Vector3(-.047,-.003,(tick-1)*.010),Vector3(.003,.019,.004),IVORY if alloy else INK)
	for z: float in [-.028,.030]:
		var face := eye + Vector3(-.047,-.003,z)
		_tube(face,face+Vector3.LEFT*.004,.010,.009,EDGE,8)
	# The long curved beak points into the strike. A lighter insert makes the
	# last few centimetres legible against dark terrain.
	var shoulder := eye+Vector3(-.022,.012,-.115)
	var bevel := eye+Vector3(-.060,-.024,-.230)
	_beak([eye,shoulder,bevel],[Vector2(.037,.040),Vector2(.029,.030),Vector2(.015,.021)],STEEL)
	_beak([bevel,PICK_TIP],[Vector2(.015,.021),Vector2(.001,.001)],EDGE)
	if alloy:
		# A wide cutting adze and bolted cheek plates distinguish the alloy tool.
		_beak([eye,eye+Vector3(.019,.003,.102),eye+Vector3(.036,-.030,.158)],
			[Vector2(.030,.031),Vector2(.046,.023),Vector2(.066,.006)],STEEL)
		_beak([eye+Vector3(.036,-.030,.158),eye+Vector3(.040,-.039,.172)],
			[Vector2(.066,.006),Vector2(.067,.0015)],EDGE)
		_block(eye+Vector3(-.044,.013,-.008),Vector3(.012,.015,.093),COPPER)
	else:
		# A flared rock hammer counterbalances the starter survey pick.
		_beak([eye,eye+Vector3(.020,0,.105),eye+Vector3(.027,-.007,.135)],
			[Vector2(.030,.032),Vector2(.024,.024),Vector2(.036,.037)],STEEL)
		_block(eye+Vector3(.028,-.007,.139),Vector3(.070,.072,.012),EDGE)

func _beak(path: Array, sections: Array, material: int) -> void:
	var rings: Array[PackedVector3Array] = []
	var centers := PackedVector3Array()
	for i in path.size():
		var center: Vector3 = path[i]
		var section: Vector2 = sections[i]
		var ring := PackedVector3Array()
		for xy: Vector2 in OCTAGON:
			ring.append(center+Vector3(xy.x*section.x,xy.y*section.y,0.0))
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
	# Three inlaid segments pick up drive load as the spindle winds up.
	for i in 3:
		_block(Vector3(-width*.37,height+.020,.041-i*.017), Vector3(.030,.006,.012),LAMP)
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
	# One bright witness on a dark segmented chuck makes rotation readable even
	# when the cutting head is optically or mechanically symmetrical.
	_collar(-.221,.028,.066,.063,INK,12)
	for i in 3:
		var angle := TAU*i/3.0
		_arc(-.234,.066,angle,angle+.67,EDGE if i == 0 else COPPER,.006)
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

