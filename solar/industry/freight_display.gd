extends Node3D
## One instanced draw per visible mineral. Every specimen corresponds to a
## current freight lot. This presentation layer never creates or moves stock.
const Sample = preload("res://solar/industry/mineral_sample.gd")
const DRAW_RANGE_SQUARED := 120.0 * 120.0
var network
var _batches := {}
var _loads := {}
var _last_distance := -1.0

func _process(_delta: float) -> void:
	if network == null: return
	var plant := get_parent()
	if plant.has_meta("tread_drive") and not is_equal_approx(_last_distance,network.belt_distance):
		_last_distance = network.belt_distance
		var drive: ShaderMaterial = plant.get_meta("tread_drive")
		drive.set_shader_parameter("belt_distance",_last_distance)
	for entries: Array in _loads.values(): entries.clear()
	var cam := get_viewport().get_camera_3d()
	var camera_pos := cam.global_position if cam else Vector3.ZERO
	for lot: Dictionary in network.lots:
		var pos: Vector3 = lot.pos
		if cam and camera_pos.distance_squared_to(pos) > DRAW_RANGE_SQUARED: continue
		var ore: String = lot.ore
		if not _loads.has(ore): _loads[ore] = []
		_loads[ore].append(lot)
	var local_frame := global_transform.affine_inverse()
	for ore: String in _loads:
		var visible_lots: Array = _loads[ore]
		var batch: MultiMesh = _batch(ore)
		if visible_lots.size() > batch.instance_count:
			batch.instance_count = maxi(8,ceili(visible_lots.size()/8.0)*8)
		for i in visible_lots.size():
			var lot: Dictionary = visible_lots[i]
			var up: Vector3 = lot.up
			var north := (Vector3.FORWARD if absf(up.z) < .85 else Vector3.RIGHT).slide(up).normalized()
			var yaw := fposmod(float(lot.id)*2.39996,TAU)
			var frame := Basis.looking_at(north,up).rotated(up,yaw)
			var width := 1.0 + .11 * mini(4,int(lot.amount)-1)
			frame = frame * Basis.from_scale(Vector3(width,1.0,width))
			batch.set_instance_transform(i,local_frame*Transform3D(frame,lot.pos))
		batch.visible_instance_count = visible_lots.size()

func _batch(ore: String) -> MultiMesh:
	if _batches.has(ore): return _batches[ore]
	var display := MultiMeshInstance3D.new()
	display.name = "Freight_" + ore
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = Sample.mesh_for(ore)
	display.multimesh = mesh
	add_child(display)
	_batches[ore] = mesh
	return mesh
