extends RefCounted
## Low-poly manufactured components. Each kit bakes these into shared material
## surfaces once, preserving collision and the stockpile's moving level indicator.

static func mesh_part(body: Node3D, mesh: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	body.add_child(part)
	return part

static func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var normal := (b-a).cross(c-a).normalized()
	if normal.dot(outward) < 0.0:
		normal = -normal
		for v: Vector3 in [a,b,c]:
			s.set_normal(normal)
			s.add_vertex(v)
	else:
		for v: Vector3 in [a,c,b]:
			s.set_normal(normal)
			s.add_vertex(v)

static func plate(body: Node3D, at: Vector3, size: Vector3, cut: float, mat: Material) -> MeshInstance3D:
	var x := size.x * 0.5
	var z := size.z * 0.5
	var h := size.y * 0.5
	var chamfer := clampf(cut,0.001,minf(x,z)*0.80)
	var edge := minf(0.024,minf(h * 0.42,chamfer * 0.42))
	var outline := PackedVector3Array([
		Vector3(-x+chamfer,0,-z),Vector3(x-chamfer,0,-z),Vector3(x,0,-z+chamfer),Vector3(x,0,z-chamfer),
		Vector3(x-chamfer,0,z),Vector3(-x+chamfer,0,z),Vector3(-x,0,z-chamfer),Vector3(-x,0,-z+chamfer)])
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(mat)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		var side := (a + b).normalized()
		var corner_a := Vector3(a.x * (x-edge)/x,h,a.z * (z-edge)/z)
		var corner_b := Vector3(b.x * (x-edge)/x,h,b.z * (z-edge)/z)
		var low_a := a - Vector3.UP*h
		var low_b := b - Vector3.UP*h
		var high_a := a + Vector3.UP*(h-edge)
		var high_b := b + Vector3.UP*(h-edge)
		_face(s,low_a,low_b,high_b,side)
		_face(s,high_b,high_a,low_a,side)
		_face(s,high_a,high_b,corner_b,side + Vector3.UP)
		_face(s,corner_b,corner_a,high_a,side + Vector3.UP)
		_face(s,Vector3.UP*h,corner_a,corner_b,Vector3.UP)
		_face(s,Vector3.DOWN*h,low_b,low_a,Vector3.DOWN)
	# PrimitiveMesh uses an index buffer. Give the custom castings indices too
	# so SurfaceTool.append_from can combine both into a single surface.
	s.index()
	return mesh_part(body,s.commit(),at)

static func drum(body: Node3D, at: Vector3, radius: float, width: float, axis: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = width
	mesh.radial_segments = 12
	mesh.rings = 1
	mesh.material = mat
	var part := mesh_part(body,mesh,at)
	part.basis = Basis(Quaternion(Vector3.UP,axis.normalized()))
	return part

static func collider(body: StaticBody3D, at: Vector3, size: Vector3, forward := Vector3.FORWARD) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	node.basis = Basis.looking_at(forward,Vector3.UP)
	body.add_child(node)

static func _tex_vertex(s: SurfaceTool, pos: Vector3, uv: Vector2) -> void:
	s.set_uv(uv)
	s.set_normal(Vector3.UP)
	s.add_vertex(pos)

## The U axis spans the belt and V measures the physical distance transported.
static func ribbon(body: Node3D, points: PackedVector3Array, directions: PackedVector3Array, low: float, high: float, y: float, mat: Material) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(mat)
	var distance := 0.0
	for i in range(points.size()-1):
		var across_a := directions[i].cross(Vector3.UP)
		var across_b := directions[i+1].cross(Vector3.UP)
		var a := points[i] + Vector3.UP*y
		var b := points[i+1] + Vector3.UP*y
		var end := distance + a.distance_to(b)
		var left := a + low * across_a
		var right := a + high * across_a
		var far_left := b + low * across_b
		var far_right := b + high * across_b
		_tex_vertex(s,left,Vector2(0,distance))
		_tex_vertex(s,far_left,Vector2(0,end))
		_tex_vertex(s,right,Vector2(1,distance))
		_tex_vertex(s,right,Vector2(1,distance))
		_tex_vertex(s,far_left,Vector2(0,end))
		_tex_vertex(s,far_right,Vector2(1,end))
		distance = end
	s.index()
	mesh_part(body,s.commit())
