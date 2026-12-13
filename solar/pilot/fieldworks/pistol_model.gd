extends RefCounted
## The arc pistol held in the right hand: a graphite frame with a bronze rail, a steel barrel, a
## glowing turquoise coil wound round the barrel, copper capacitor fins
## and a gloved grip. Built from primitives in the Fieldworks rig palette, nose -Z.

static func assemble(bronze: Material, steel: Material, graphite: Material, coil: Material) -> Node3D:
	var gun := Node3D.new()
	gun.name = "ArcPistol"
	# Grip, raked back like a survey instrument.
	var grip := _box(gun, Vector3(0, -.055, .035), Vector3(.034, .095, .045), graphite)
	grip.rotation.x = .32
	_box(gun, Vector3(0, -.008, -.03), Vector3(.04, .042, .15), graphite) # frame
	_box(gun, Vector3(0, -.03, -.03), Vector3(.042, .008, .15), bronze) # frame rail
	_box(gun, Vector3(0, -.045, -.01), Vector3(.008, .028, .05), steel)  # trigger guard
	var barrel := _cylinder(gun, Vector3(0, .012, -.12), .012, .15, steel)
	barrel.rotation.x = PI * .5
	# Emitter muzzle and coil turns.
	var muzzle := _cylinder(gun, Vector3(0, .012, -.2), .019, .025, bronze)
	muzzle.rotation.x = PI * .5
	for i in 4:
		var turn := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = .015
		torus.outer_radius = .022
		torus.rings = 12
		torus.ring_segments = 6
		turn.mesh = torus
		turn.material_override = coil
		turn.rotation.x = PI * .5
		turn.position = Vector3(0, .012, -.08 - i * .028)
		turn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gun.add_child(turn)
	# Capacitor fins on top.
	for i in 3:
		_box(gun, Vector3(0, .036, -.01 - i * .028), Vector3(.03, .014, .007), bronze)
	# A glove around the grip and a short cuff so the hand does not float.
	_box(gun, Vector3(0, -.06, .04), Vector3(.052, .07, .06), graphite).rotation.x = .32
	var cuff := _cylinder(gun, Vector3(0, -.1, .1), .036, .09, steel)
	cuff.rotation.x = .9
	var light := OmniLight3D.new()
	light.light_color = Color("63dfda")
	light.light_energy = .35
	light.omni_range = .5
	light.position = Vector3(0, .02, -.15)
	light.shadow_enabled = false
	gun.add_child(light)
	return gun

static func _box(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

static func _cylinder(parent: Node3D, at: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part
