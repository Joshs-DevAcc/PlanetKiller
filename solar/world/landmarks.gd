extends RefCounted
## Small outcrops weather into fins, crystal blades or columnar basalt.
## Each blade takes its own footing on the excavatable volume.

enum Shape { FIN, ICE, COLUMN }

const DARK := [Color("#83452f"),Color("#397995"),Color("#463c49"),Color("#426251"),Color("#9c673d"),
	Color("#505960"),Color("#65503f"),Color("#4e3a43")]
const LIGHT := [Color("#db9363"),Color("#d6f4fa"),Color("#9a7870"),Color("#adc497"),Color("#eacb86"),
	Color("#b2b9b6"),Color("#ba985e"),Color("#ae7261")]
const SHAPES := [Shape.FIN,Shape.ICE,Shape.COLUMN,Shape.FIN,Shape.FIN,Shape.COLUMN,Shape.FIN,Shape.COLUMN]


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	for point in [a,b,c]:
		st.set_color(tint)
		st.set_normal(normal)
		st.add_vertex(point)


static func _mesh(kind: int, geological_type: int, rng: RandomNumberGenerator) -> ArrayMesh:
	# x is relative breadth, y is height. Fins have a resistant capstone above
	# a receding bed. Ice tapers to a slanted chisel and basalt splits at the crown.
	var profile := PackedVector2Array([Vector2(1.0,-.32),Vector2(.96,.12),Vector2(.79,.44),
		Vector2(.80,.50),Vector2(.62,.85),Vector2(.70,.89),Vector2(.55,1.02)])
	if kind == Shape.ICE:
		profile = PackedVector2Array([Vector2(.75,-.23),Vector2(1.0,.07),Vector2(.67,.78),Vector2(.16,1.04)])
	elif kind == Shape.COLUMN:
		profile = PackedVector2Array([Vector2(.99,-.27),Vector2(1,.10),Vector2(.89,.62),
			Vector2(.86,.65),Vector2(.91,.69),Vector2(.85,.97),Vector2(.75,1.0)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 8 if kind == Shape.FIN else 6
	var outline := PackedVector3Array()
	var low: Color = DARK[geological_type]
	var cap: Color = LIGHT[geological_type]
	for i in sides:
		var angle := TAU*float(i)/sides + rng.randf_range(-.09,.09)
		outline.append(Vector3(cos(angle),0,sin(angle))*rng.randf_range(.82,1.05))
	var rings: Array[PackedVector3Array] = []
	for level in profile:
		var ring := PackedVector3Array()
		for point in outline:
			var spread := Vector3(.86 if kind == Shape.FIN else .37,0,.18 if kind != Shape.COLUMN else .34)
			var height := level.y*(1.0-point.z*.07+point.x*(.27 if kind != Shape.COLUMN else .065))
			ring.append(point*spread*level.x + Vector3(.19*level.y,height,.03*level.y))
		rings.append(ring)
	for j in range(profile.size()-1):
		var blend := .15+.56*profile[j].y
		if kind == Shape.FIN and j in [2,5]:
			blend = .98
		for i in sides:
			var k := (i+1)%sides
			var color := low.lerp(cap,clampf(blend+rng.randf_range(-.05,.09),0,1))
			var bottom := rings[j]
			var top := rings[j+1]
			_triangle(st,bottom[i],bottom[k],top[k],color)
			_triangle(st,bottom[i],top[k],top[i],color)
	var crown := rings.back() as PackedVector3Array
	var middle := Vector3.ZERO
	for point in crown:
		middle += point
	middle /= sides
	middle.y += .06
	for i in sides:
		_triangle(st,crown[i],crown[(i+1)%sides],middle,cap)
	var result := st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .30 if kind == Shape.ICE else .82
	material.metallic = .16 if geological_type == 5 else .035
	result.surface_set_material(0,material)
	return result


static func populate(terrain: Node3D, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var catalog := {}
	var count := 44 if terrain.index == 8 else 23
	for group in count:
		var direction := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		var geology: int = terrain.index
		if geology == 8:
			var latitude: float = terrain.climate(direction)
			geology = 1 if latitude > .35 else (7 if latitude < -.32 else 3)
		var kind: int = SHAPES[geology]
		if not catalog.has(geology):
			catalog[geology] = [_mesh(kind,geology,rng),_mesh(kind,geology,rng)]
		var frame: Transform3D = terrain.surface_frame(direction,0,rng.randf()*TAU)
		var yaw := rng.randf()*TAU
		var members := rng.randi_range(3,5)
		for member in members:
			var t := float(member)/(members-1.0)
			var offset := frame.basis.x*(t-.5)*2.6 + frame.basis.z*rng.randf_range(-.34,.34)
			var pose: Transform3D = terrain.surface_frame((frame.origin+offset).normalized(),.12,yaw+rng.randf_range(-.16,.16))
			var blade := MeshInstance3D.new()
			blade.mesh = catalog[geology][member%2]
			var width := rng.randf_range(.68,1.1)
			var height := (.60+.74*sin(t*PI))*rng.randf_range(.80,1.24)
			blade.transform = pose.scaled_local(Vector3(width,height,width))
			blade.set_meta("root",pose.origin-pose.basis.y*.12)
			blade.visibility_range_end = 145.0
			terrain.add_child(blade)
			terrain.formations.append(blade)
