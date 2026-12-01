class_name SellPad
extends Area3D
## Walk onto the weighbridge to sell or store the contents of your backpack.


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.0, 3.0)
	shape.shape = box
	shape.position = Vector3(0, 1.0, 0)
	add_child(shape)
	_build_weighbridge()
	body_entered.connect(_on_body_entered)


func _build_weighbridge() -> void:
	var steel := _finish("536563", 0.45)
	var frame := _finish("273638", 0.24)
	var paint := _finish("d6aa66", 0.10)
	var ready := _finish("54be8e", 0.10)
	ready.emission_enabled = true
	ready.emission = Color("57da96")
	ready.emission_energy_multiplier = 0.65

	# The deck is flush enough to walk over from any side. Its frame matches the
	# square trigger, including the two entry stripes on the near edge.
	_plate(Vector3(0, 0.034, 0), Vector3(3.0, 0.070, 3.0), frame)
	for i in 4:
		var z := -1.02 + 0.68 * i
		_plate(Vector3(0, 0.071, z), Vector3(2.65, 0.045, 0.65), steel)
	for x: float in [-1.39, 1.39]:
		_plate(Vector3(x, 0.077, 0), Vector3(0.070, 0.024, 2.85), ready)
	for x: float in [-0.78, 0.78]:
		_plate(Vector3(x, 0.078, 1.42), Vector3(0.52, 0.025, 0.078), paint)

	# Painted chevrons lead towards the readout, including for players who
	# cannot distinguish its green indicator from the surrounding metal.
	for z: float in [0.60, -0.02]:
		for side: float in [-1.0, 1.0]:
			var stripe := _plate(Vector3(side * 0.19, 0.101, z), Vector3(0.42, 0.012, 0.082), paint)
			stripe.rotation.y = -side * deg_to_rad(23.0)

	# The scale cabinet and its collision sit behind the sale trigger; the
	# player can walk freely across the entire marked deck.
	var cabinet_size := Vector3(1.52, 1.15, 0.30)
	var cabinet_center := Vector3(0, 0.575, -1.70)
	_plate(cabinet_center, cabinet_size, frame)
	var stop := StaticBody3D.new()
	var stop_shape := BoxShape3D.new()
	stop_shape.size = cabinet_size
	var stop_collider := CollisionShape3D.new()
	stop_collider.shape = stop_shape
	stop_collider.position = cabinet_center
	stop.add_child(stop_collider)
	add_child(stop)

	_plate(Vector3(0, 1.08, -1.53), Vector3(1.46, 0.080, 0.035), ready)
	_plate(Vector3(0, 0.77, -1.53), Vector3(1.37, 0.45, 0.045), steel)
	var sign := Label3D.new()
	sign.text = "SELL LOAD"
	sign.font_size = 72
	sign.pixel_size = 0.0037
	sign.modulate = Color("fff4d5")
	sign.outline_size = 3
	sign.position = Vector3(0, 0.78, -1.50)
	add_child(sign)


func _plate(at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = dimensions
	plate_mesh.material = material
	var plate := MeshInstance3D.new()
	plate.mesh = plate_mesh
	plate.position = at
	add_child(plate)
	return plate


func _finish(hex: String, metal: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(hex)
	material.metallic = metal
	material.roughness = 0.76
	return material


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		Game.sell_all()
	elif body is DrillTank and not Game.tank_cargo.is_empty():
		Game.sell_tank_cargo()
