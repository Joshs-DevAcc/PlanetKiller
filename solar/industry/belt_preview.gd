extends Node3D
const Ports = preload("res://solar/industry/belt_ports.gd")
const Fittings = preload("res://solar/industry/fittings.gd")
var shapes := {}
var visual: MeshInstance3D
var markers: Array[MeshInstance3D] = []
var far_joint := MeshInstance3D.new()
var joint := MeshInstance3D.new()
var ghost: StandardMaterial3D
var intake: StandardMaterial3D
var discharge: StandardMaterial3D

func setup() -> void:
	ghost = _paint(Color(0.28,0.87,0.78,0.31))
	intake = _paint(Color("#b6e9e4"))
	discharge = _paint(Color("#ffbc72"))
	visual = MeshInstance3D.new()
	visual.material_override = ghost
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	var collar := TorusMesh.new()
	collar.inner_radius = .26
	collar.outer_radius = .39
	collar.rings = 24
	collar.ring_segments = 8
	collar.material = discharge
	joint.mesh = collar
	joint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(joint)
	far_joint.mesh = collar
	far_joint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far_joint)
	var arrow := ArrayMesh.new()
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-.18,0,.13),Vector3(.18,0,.13),Vector3(0,0,-.24)])
	arrow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	for side in 4:
		var mark := MeshInstance3D.new()
		mark.mesh = arrow
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark)
		markers.append(mark)
	visible = false

func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat

func update_shape(builder, plan: Dictionary) -> void:
	var kind: String = plan.kind
	var bend := int(plan.get("bend", 0))
	var key := "%s/%d" % [kind, bend]
	if not shapes.has(key):
		var body := StaticBody3D.new()
		body.set_meta("bend", bend)
		Fittings.install(builder, body, kind)
		var skin := body.get_child(0) as MeshInstance3D
		shapes[key] = skin.mesh
		body.free()
	visual.mesh = shapes[key]
	visible = true
	global_transform = plan.pose
	far_joint.visible = plan.has("far_socket")
	if far_joint.visible: far_joint.position = to_local(plan.far_socket) + Vector3.UP*.12
	joint.visible = plan.has("joined_socket")
	if joint.visible: joint.position = to_local(plan.joined_socket) + Vector3.UP*.12
	var ins := Ports.sides(kind, false, bend)
	var outs := Ports.sides(kind, true, bend)
	for side in 4:
		var mark := markers[side]
		mark.visible = side in ins or side in outs
		if not mark.visible: continue
		var output := side in outs
		var dir: Vector3 = Ports.DIRECTIONS[side]
		mark.position = dir * (Ports.HALF_TILE - 0.16) + Vector3.UP * (Ports.DECK_HEIGHT + 0.08)
		mark.basis = Basis.looking_at(dir if output else -dir, Vector3.UP)
		mark.material_override = discharge if output else intake
