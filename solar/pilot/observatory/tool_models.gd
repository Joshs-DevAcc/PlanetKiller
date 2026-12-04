extends RefCounted
## Night Observatory tool tiers. Each model is built in the same local frame as the
## original rig tools (forward is -Z, the working head ahead of the hand) so it frames
## below the reticle at the rig's rest pose. A model may name a "Spinner" child that
## turns about local Z while cutting, and lists any emissive parts under the "glow"
## meta. Motion code treats both as optional.

const HAND := ["pick", "alloy_pick"]

var silver: StandardMaterial3D
var indigo: StandardMaterial3D
var blackened: StandardMaterial3D
var brass: StandardMaterial3D
var grip: StandardMaterial3D
var cord: StandardMaterial3D
var lens: StandardMaterial3D
var violet: StandardMaterial3D
var starlight: StandardMaterial3D
var ember: StandardMaterial3D
var _glow: Array[Node3D] = []

func _init() -> void:
	silver = _mat(Color("d9dce8"), 0.62, 0.24)
	indigo = _mat(Color("1d2150"), 0.34, 0.33)
	blackened = _mat(Color("16182b"), 0.72, 0.46)
	brass = _mat(Color("c7a267"), 0.86, 0.30)
	grip = _mat(Color("2b2538"), 0.05, 0.82)
	cord = _mat(Color("5b4fa6"), 0.0, 0.7)
	lens = _mat(Color("2c3a8c"), 0.25, 0.05, 0.55)
	violet = _mat(Color("a58cff"), 0.2, 0.3, 2.4)
	starlight = _mat(Color("bfe6ff"), 0.2, 0.3, 1.8)
	ember = _mat(Color("ff9fd8"), 0.2, 0.3, 2.2)

static func is_hand_tool(id: String) -> bool:
	return id in HAND

## Builds the model for one tool id under parent. Returns null for an unknown id
## so the caller can keep its original geometry.
func build(id: String, parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Observatory_" + id
	_glow = []
	match id:
		"pick": _survey_pick(root)
		"alloy_pick": _alloy_mattock(root)
		"auger_drill": _auger(root)
		"bore_drill": _bore(root)
		"prism_drill": _prism(root)
		"industrial_drill": _tunnel(root)
		"laser_drill": _laser(root)
		"plasma_drill": _plasma(root)
		"resonance_drill": _resonator(root)
		_:
			root.free()
			return null
	if not is_hand_tool(id):
		# Powered tools sit a little further out and turn their heads toward the
		# reticle, so the working end reads before the housing.
		root.position = Vector3(-0.02, -0.012, -0.05)
		root.rotation = Vector3(0.02, 0.15, 0.0)
		root.scale = Vector3.ONE*0.9
	root.set_meta("glow", _glow.duplicate())
	parent.add_child(root)
	return root

# --- primitives -----------------------------------------------------------------

func _mat(color: Color, metal: float, rough: float, glow := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat

func _part(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	mesh.material = material
	instance.mesh = mesh
	instance.position = pos
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	if material == violet or material == starlight or material == ember or material == lens:
		_glow.append(instance)
	return instance

func _box(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, mat)

func _ball(parent: Node3D, at: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r*2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return _part(parent, mesh, at, mat)

func _strut(parent: Node3D, a: Vector3, b: Vector3, r1: float, r2: float, mat: Material, sides := 12) -> MeshInstance3D:
	var axis := (b - a).normalized()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r1
	mesh.top_radius = r2
	mesh.height = maxf(a.distance_to(b), 0.001)
	mesh.radial_segments = sides
	mesh.rings = 1
	var part := _part(parent, mesh, (a + b) * 0.5, mat)
	part.quaternion = Quaternion(Vector3.UP, axis)
	return part

## A ring around the local Z axis at depth z.
func _ring(parent: Node3D, z: float, radius: float, thickness: float, mat: Material, segments := 28) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = segments
	mesh.ring_segments = 8
	var part := _part(parent, mesh, Vector3(0, 0, z), mat)
	part.rotation.x = PI*0.5
	return part

func _spinner(root: Node3D) -> Node3D:
	var spin := Node3D.new()
	spin.name = "Spinner"
	root.add_child(spin)
	return spin

## A pistol grip and trigger guard hanging below a powered body.
func _pistol(root: Node3D, at: Vector3, length := 0.12) -> void:
	_strut(root, at, at + Vector3(0.006, -length, 0.045), 0.026, 0.022, grip, 10)
	_box(root, at + Vector3(0.0, -0.028, -0.048), Vector3(0.012, 0.022, 0.006), brass).name = "Trigger"
	_strut(root, at + Vector3(0, -0.004, -0.07), at + Vector3(0.0, -0.05, -0.062), 0.006, 0.006, blackened, 6)

# --- hand tools -------------------------------------------------------------------

## A field geologist's pick: slim silver haft, plum leather wrap with brass ferrules,
## a square hammer face behind and a long curved point ahead.
func _survey_pick(root: Node3D) -> void:
	var heel := Vector3(0.09, -0.17, 0.12)
	var head := Vector3(-0.06, 0.14, -0.18)
	_strut(root, heel, head, 0.019, 0.022, silver, 10)
	_strut(root, heel, heel.lerp(head, 0.42), 0.026, 0.026, grip, 10)
	for t in [0.0, 0.42]:
		var at := heel.lerp(head, t)
		_strut(root, at - (head-heel).normalized()*0.008, at + (head-heel).normalized()*0.008, 0.029, 0.029, brass, 12)
	# Head: a short indigo block with a brass compass rivet.
	var across := Vector3(1, -0.14, -0.2).normalized()
	_box(root, head, Vector3(0.056, 0.058, 0.064), indigo)
	_ball(root, head + Vector3(0, 0, 0.034), 0.013, brass)
	_strut(root, head - across*0.03, head - across*0.105, 0.03, 0.033, silver, 8)
	_box(root, head - across*0.11, Vector3(0.018, 0.064, 0.064), silver)
	# The point sweeps forward and down in three tapering segments.
	var a := head + across*0.028
	var b := a + across*0.075 + Vector3(0, -0.006, -0.012)
	var c := b + across*0.07 + Vector3(0, -0.035, -0.02)
	var d := c + across*0.045 + Vector3(0, -0.055, -0.016)
	_strut(root, a, b, 0.027, 0.021, silver, 7)
	_strut(root, b, c, 0.021, 0.013, silver, 7)
	_strut(root, c, d, 0.013, 0.002, silver, 7)
	_ball(root, heel, 0.03, brass)

## The alloy mattock: a heavier indigo head with a wide chisel adze, a spike,
## a sighting ring on the haft and a violet cord wrap.
func _alloy_mattock(root: Node3D) -> void:
	var heel := Vector3(0.095, -0.19, 0.14)
	var head := Vector3(-0.065, 0.15, -0.19)
	var along := (head - heel).normalized()
	_strut(root, heel, head, 0.023, 0.026, blackened, 10)
	for i in 7:
		var a := heel.lerp(head, 0.03 + i*0.055)
		_strut(root, a, a + along*0.03, 0.03, 0.03, cord, 10)
	_ring_on(root, heel.lerp(head, 0.62), along, 0.038, 0.006, brass)
	var across := Vector3(1, -0.12, -0.22).normalized()
	_box(root, head, Vector3(0.082, 0.078, 0.09), indigo)
	_box(root, head + Vector3(0, 0.043, 0), Vector3(0.086, 0.008, 0.094), silver)
	# Adze: a broad flat blade behind the head, flaring toward its edge.
	var up := across.cross(Vector3.FORWARD).normalized()
	var frame := Basis(across, up, across.cross(up)).orthonormalized()
	var adze := _box(root, head - across*0.1 + up*0.004, Vector3(0.11, 0.07, 0.016), silver)
	adze.basis = frame
	var edge := _box(root, head - across*0.16 + up*0.004, Vector3(0.014, 0.098, 0.02), silver)
	edge.basis = frame
	# Spike forward: a long, straight four-sided point.
	var tip := head + across*0.2 + Vector3(0, -0.05, -0.03)
	_strut(root, head + across*0.04, tip, 0.034, 0.003, silver, 4)
	_strut(root, head + across*0.04, head + across*0.06, 0.04, 0.04, brass, 4)
	_ball(root, heel, 0.034, brass)

func _ring_on(root: Node3D, at: Vector3, axis: Vector3, radius: float, thickness: float, mat: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 24
	mesh.ring_segments = 6
	var part := _part(root, mesh, at, mat)
	part.quaternion = Quaternion(Vector3.UP, axis)

# --- mechanical drills -------------------------------------------------------------

## Powered auger: an eyepiece-sized body with brass focus bands and a long helical flight.
func _auger(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.13), Vector3(0, 0, -0.15), 0.046, 0.052, indigo, 16)
	for z in [0.10, -0.02, -0.13]:
		_strut(root, Vector3(0, 0, z+0.012), Vector3(0, 0, z-0.012), 0.062, 0.062, brass, 16)
	_strut(root, Vector3(0, 0, 0.13), Vector3(0, 0, 0.16), 0.045, 0.03, blackened, 16)
	_pistol(root, Vector3(0.0, -0.05, 0.06))
	_box(root, Vector3(0, 0.062, -0.02), Vector3(0.018, 0.012, 0.12), starlight)
	var spin := _spinner(root)
	_strut(spin, Vector3(0, 0, -0.15), Vector3(0, 0, -0.47), 0.014, 0.004, silver, 8)
	for j in 22:
		var a := TAU*j/7.0
		var b := TAU*(j+1)/7.0
		var r := lerpf(0.05, 0.014, j/22.0)
		_strut(spin, Vector3(cos(a)*r, sin(a)*r, -0.16 - j*0.0135), Vector3(cos(b)*r, sin(b)*r, -0.1735 - j*0.0135), 0.009, 0.008, silver, 5)

## Bore drill: a dew-shielded tube, a top carry loop and a toothed crown.
func _bore(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.12), Vector3(0, 0, -0.17), 0.056, 0.072, silver, 18)
	_strut(root, Vector3(0, 0, 0.15), Vector3(0, 0, 0.12), 0.04, 0.056, blackened, 18)
	_strut(root, Vector3(0, 0, -0.12), Vector3(0, 0, -0.22), 0.086, 0.09, indigo, 18)
	for z in [0.11, 0.05]:
		_strut(root, Vector3(0, 0, z+0.008), Vector3(0, 0, z-0.008), 0.078, 0.078, blackened, 18)
	_strut(root, Vector3(0, 0.075, 0.09), Vector3(0, 0.125, 0.05), 0.013, 0.013, blackened, 8)
	_strut(root, Vector3(0, 0.125, 0.05), Vector3(0, 0.125, -0.07), 0.013, 0.013, grip, 8)
	_strut(root, Vector3(0, 0.125, -0.07), Vector3(0, 0.08, -0.1), 0.013, 0.013, blackened, 8)
	_pistol(root, Vector3(0, -0.065, 0.08), 0.13)
	_box(root, Vector3(0.076, 0.0, 0.0), Vector3(0.006, 0.03, 0.09), starlight)
	var spin := _spinner(root)
	_strut(spin, Vector3(0, 0, -0.22), Vector3(0, 0, -0.36), 0.08, 0.03, blackened, 14)
	_strut(spin, Vector3(0, 0, -0.36), Vector3(0, 0, -0.42), 0.03, 0.004, silver, 8)
	for k in 8:
		var a := TAU*k/8.0
		var tooth := _box(spin, Vector3(cos(a)*0.074, sin(a)*0.074, -0.245), Vector3(0.022, 0.022, 0.05), silver)
		tooth.rotation.z = a

## Prism drill: a slotted silver housing shows a violet prism; the crown is faceted.
func _prism(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.13), Vector3(0, 0, -0.2), 0.052, 0.068, silver, 6)
	for k in 6:
		var a := TAU*k/6.0 + TAU/12.0
		_box(root, Vector3(cos(a)*0.066, sin(a)*0.066, -0.03), Vector3(0.012, 0.012, 0.22), indigo).rotation.z = a
	var core := _strut(root, Vector3(0, 0, 0.07), Vector3(0, 0, -0.13), 0.072, 0.072, violet, 6)
	core.scale = Vector3(0.62, 1.0, 0.62)
	_strut(root, Vector3(0, 0, 0.155), Vector3(0, 0, 0.18), 0.05, 0.035, brass, 6)
	_pistol(root, Vector3(0, -0.06, 0.08), 0.12)
	var spin := _spinner(root)
	_strut(spin, Vector3(0, 0, -0.2), Vector3(0, 0, -0.29), 0.07, 0.05, silver, 6)
	_strut(spin, Vector3(0, 0, -0.29), Vector3(0, 0, -0.45), 0.05, 0.002, violet, 6)
	for k in 3:
		var a := TAU*k/3.0
		var facet := _strut(spin, Vector3(cos(a)*0.05, sin(a)*0.05, -0.27), Vector3(cos(a)*0.02, sin(a)*0.02, -0.4), 0.012, 0.002, starlight, 4)
		facet.visible = true

## Industrial tunnel drill: a squared indigo housing on side rails, a shoulder brace
## and a three-cone roller head.
func _tunnel(root: Node3D) -> void:
	_box(root, Vector3(0, 0.0, -0.04), Vector3(0.15, 0.13, 0.3), indigo)
	_box(root, Vector3(0, 0.07, -0.04), Vector3(0.11, 0.012, 0.27), silver)
	for side in [-1.0, 1.0]:
		_strut(root, Vector3(side*0.095, -0.05, 0.14), Vector3(side*0.095, -0.05, -0.2), 0.012, 0.012, silver, 8)
		for k in 3:
			_box(root, Vector3(side*0.088, 0.02, 0.08 - k*0.05), Vector3(0.008, 0.07, 0.016), blackened)
	_box(root, Vector3(0, 0.0, 0.12), Vector3(0.1, 0.09, 0.04), blackened)
	_strut(root, Vector3(-0.05, 0.11, 0.06), Vector3(-0.05, 0.11, -0.12), 0.014, 0.014, grip, 8)
	_pistol(root, Vector3(0.0, -0.08, 0.06), 0.11)
	_box(root, Vector3(0, 0.05, -0.19), Vector3(0.1, 0.01, 0.004), starlight)
	_strut(root, Vector3(0, 0, -0.19), Vector3(0, 0, -0.25), 0.09, 0.1, blackened, 16)
	var spin := _spinner(root)
	_strut(spin, Vector3(0, 0, -0.25), Vector3(0, 0, -0.3), 0.1, 0.07, silver, 16)
	for k in 3:
		var a := TAU*k/3.0
		var hub := Vector3(cos(a)*0.045, sin(a)*0.045, -0.31)
		var tip := Vector3(cos(a)*0.012, sin(a)*0.012, -0.46)
		_strut(spin, hub, tip, 0.05, 0.008, blackened, 9)
		for t in [0.25, 0.55]:
			var at := hub.lerp(tip, t)
			_strut(spin, at, at + (tip-hub).normalized()*0.012, lerpf(0.05, 0.008, t)+0.006, lerpf(0.05, 0.008, t)+0.006, silver, 9)

# --- energy tools --------------------------------------------------------------------

## Collimated laser: a long graduated refractor with a finder scope and a violet objective.
func _laser(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.11), Vector3(0, 0, -0.32), 0.04, 0.052, silver, 18)
	_strut(root, Vector3(0, 0, 0.14), Vector3(0, 0, 0.11), 0.03, 0.04, blackened, 18)
	for k in 7:
		var z := 0.12 - k*0.05
		_strut(root, Vector3(0, 0, z+0.003), Vector3(0, 0, z-0.003), 0.055 if k % 3 == 0 else 0.051, 0.055 if k % 3 == 0 else 0.051, blackened, 18)
	_strut(root, Vector3(0, 0, -0.32), Vector3(0, 0, -0.38), 0.062, 0.066, indigo, 18)
	_ring(root, -0.385, 0.05, 0.007, brass)
	var objective := _ball(root, Vector3(0, 0, -0.372), 0.05, lens)
	objective.scale = Vector3(1, 1, 0.3)
	_ball(root, Vector3(0, 0, -0.378), 0.02, violet)
	# Finder scope on a pair of brass saddles.
	for z in [0.02, -0.12]:
		_strut(root, Vector3(0, 0.045, z), Vector3(0, 0.075, z), 0.008, 0.008, brass, 6)
	_strut(root, Vector3(0, 0.085, 0.06), Vector3(0, 0.085, -0.16), 0.016, 0.018, indigo, 10)
	_ball(root, Vector3(0, 0.085, -0.16), 0.014, starlight).scale = Vector3(1, 1, 0.4)
	_pistol(root, Vector3(0, -0.045, 0.08), 0.12)
	var spin := _spinner(root)
	spin.position.z = -0.3
	for k in 3:
		var a := TAU*k/3.0
		_box(spin, Vector3(cos(a)*0.06, sin(a)*0.06, 0), Vector3(0.012, 0.012, 0.016), brass)

## Plasma excavator: three containment rings around a pink-violet core,
## with radiator fins on the housing.
func _plasma(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.13), Vector3(0, 0, -0.12), 0.05, 0.078, indigo, 16)
	for k in 5:
		var a := TAU*k/5.0
		var fin := _box(root, Vector3(cos(a)*0.08, sin(a)*0.08, -0.02), Vector3(0.03, 0.006, 0.13), silver)
		fin.rotation.z = a
	_strut(root, Vector3(0, 0, -0.12), Vector3(0, 0, -0.17), 0.078, 0.05, blackened, 16)
	_strut(root, Vector3(0, 0, -0.17), Vector3(0, 0, -0.37), 0.022, 0.014, blackened, 10)
	_ball(root, Vector3(0, 0, -0.29), 0.042, ember)
	_strut(root, Vector3(0, 0, -0.37), Vector3(0, 0, -0.4), 0.03, 0.045, silver, 12)
	_pistol(root, Vector3(0, -0.07, 0.08), 0.12)
	var spin := _spinner(root)
	for k in 3:
		var ring := _ring(spin, -0.21 - k*0.06, 0.07 - k*0.008, 0.008, silver if k != 1 else brass)
		ring.rotation.y = 0.0
	for k in 4:
		var a := TAU*k/4.0
		_strut(spin, Vector3(cos(a)*0.065, sin(a)*0.065, -0.2), Vector3(cos(a)*0.05, sin(a)*0.05, -0.34), 0.005, 0.005, blackened, 6)

## Planetary resonator: an armillary sphere of nested rings around a glowing orb,
## carried on twin tuning-fork prongs.
func _resonator(root: Node3D) -> void:
	_strut(root, Vector3(0, 0, 0.14), Vector3(0, 0, -0.1), 0.05, 0.06, silver, 16)
	_strut(root, Vector3(0, 0, -0.03), Vector3(0, 0, -0.08), 0.074, 0.074, brass, 16)
	_strut(root, Vector3(0, 0, 0.1), Vector3(0, 0, 0.06), 0.074, 0.074, indigo, 16)
	for side in [-1.0, 1.0]:
		_strut(root, Vector3(side*0.04, 0, -0.1), Vector3(side*0.075, 0, -0.2), 0.012, 0.012, silver, 8)
		_strut(root, Vector3(side*0.075, 0, -0.2), Vector3(side*0.075, 0, -0.43), 0.012, 0.006, silver, 8)
	_pistol(root, Vector3(0, -0.06, 0.09), 0.12)
	var spin := _spinner(root)
	spin.position.z = -0.32
	_ball(spin, Vector3.ZERO, 0.032, violet)
	var equator := _ring(spin, 0.0, 0.065, 0.005, silver, 32)
	equator.rotation = Vector3(PI*0.5, 0, 0)
	var meridian := _ring(spin, 0.0, 0.065, 0.005, brass, 32)
	meridian.rotation = Vector3(0, 0, 0)
	var ecliptic := _ring(spin, 0.0, 0.058, 0.004, starlight, 32)
	ecliptic.rotation = Vector3(PI*0.5, 0, 0.41)
	_ball(spin, Vector3(0.065, 0, 0), 0.01, starlight)
