extends RefCounted
const Outposts = preload("res://solar/outposts.gd")
const Ports = preload("res://solar/industry/belt_ports.gd")
const Snap = preload("res://solar/industry/belt_snap.gd")

class WorldStub extends RefCounted:
	func nearest_body(_pos: Vector3) -> int: return 0

static func _ground(root: Node3D, shape: Shape3D, key: String, value: Variant, pos: Vector3) -> StaticBody3D:
	var ground := StaticBody3D.new()
	ground.set_meta(key, value)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	ground.add_child(collider)
	root.add_child(ground)
	ground.position = pos
	return ground

static func _fixture(build, kind: String, point: Vector3, home: int, facing := Basis.IDENTITY) -> StaticBody3D:
	return build.place({"kind":kind, "pose":Transform3D(facing,point), "body":home,"port_version":1})

static func _hit(part: StaticBody3D, side: int) -> Dictionary:
	return {"collider":part,"position":Ports.socket(part.global_transform, side), "normal":part.global_basis.y}

static func run(tree: SceneTree, check: Callable) -> void:
	var view := SubViewport.new()
	view.own_world_3d = true
	tree.root.add_child(view)
	var stage := Node3D.new()
	view.add_child(stage)
	var build := Outposts.new()
	build.world = WorldStub.new()
	stage.add_child(build)
	var pad := BoxShape3D.new()
	pad.size = Vector3(32, 0.4, 32)
	var floor_body := _ground(stage, pad, "station_deck", true, Vector3(26, -0.2, 0))
	var sphere := SphereShape3D.new()
	sphere.radius = 16
	_ground(stage, sphere, "solar_body", 0, Vector3.ZERO)
	for i in 3: await tree.physics_frame

	var base := _fixture(build, "inlet", Vector3(26,0,4), -1)
	var out_hit := _hit(base, 0)
	var ground_hit := {"collider":floor_body,"position":Vector3(26.34,0,1.62),"normal":Vector3.UP}
	var direct: Dictionary = build.layout("belt", out_hit, Vector3.ZERO, Vector3.LEFT, 0, Vector3.UP)
	var magnetic: Dictionary = build.layout("belt", ground_hit, Vector3.ZERO, Vector3.LEFT, 0, Vector3.UP)
	check.call(not direct.is_empty() and not magnetic.is_empty() and direct.pose.is_equal_approx(magnetic.pose),
		"aiming near the conveyor end on the deck snaps the same fitting as aiming at the socket")
	if direct.is_empty(): view.queue_free(); return
	var turning: Dictionary = build.layout("belt", out_hit, Vector3.ZERO, Vector3.LEFT, 1, Vector3.UP)
	var left: Dictionary = build.layout("belt", out_hit, Vector3.ZERO, Vector3.LEFT, 2, Vector3.UP)
	check.call(turning.get("bend",0) == 1 and left.get("bend",0) == -1 and turning.pose.is_equal_approx(left.pose),
		"R selects left and right curves while keeping the visible inlet connected")
	var forward := Basis.looking_at(Vector3.RIGHT, Vector3.UP)
	var receiver := _fixture(build,"depot",Vector3(28.8,0,1.2),-1,forward)
	var fitted: Dictionary = build.layout("belt", out_hit, Vector3.ZERO, Vector3.FORWARD, 0, Vector3.UP)
	check.call(fitted.get("bend",0) == 1, "an automatic belt turns toward a second existing socket across a one-tile gap")
	if fitted.is_empty(): view.queue_free(); return
	build.show_preview(fitted)
	var piece: StaticBody3D = build.place(fitted)
	check.call(build.belt_preview.visible and build.belt_preview.global_transform.is_equal_approx(piece.global_transform)
		and Ports.connects(base, piece) and Ports.connects(piece, receiver) and not Ports.connects(piece,base),
		"ghost, installed curved mesh and directed route share both connector positions")
	check.call(build.layout("belt",out_hit,Vector3.ZERO,Vector3.FORWARD,0,Vector3.UP).is_empty(),
		"an occupied outlet cannot stack a second conveyor in the same bay")
	check.call(build.serialize().any(func(row): return row.get("site") == piece.get_meta("site") and row.get("bend") == 1 and row.get("port_version") == 1),
		"curve geometry and socket semantics are recorded with the placed machine")
	var end := _fixture(build, "filter", Vector3(32,0,4), -1)
	var reverse: Dictionary = build.layout("belt",_hit(end,2),Vector3.ZERO,Vector3.FORWARD,0,Vector3.UP)
	check.call(not reverse.is_empty() and Ports.connects(build.place(reverse),end), "building backwards mates the new output to an existing machine input")

	var rig_shape := CylinderShape3D.new()
	rig_shape.radius = 0.65
	rig_shape.height = 1.6
	var rig := _ground(stage,rig_shape,"solar_bore",true,Vector3(0,16,0))
	var from_bore: Dictionary = build.layout("inlet",{"position":rig.position,"collider":rig,"normal":Vector3.UP},Vector3.ZERO,Vector3.FORWARD,0)
	check.call(not from_bore.is_empty() and from_bore.pose.origin.distance_to(rig.position) < 3.5
		and from_bore.pose.basis.z.dot(rig.global_basis.z) < -0.9,
		"clicking the actual bore places an intake at its assay spout facing away from the machine")

	var lead := _fixture(build, "inlet", Vector3(0,16,0), 0)
	var first_up := lead.global_basis.y
	var count := 0
	var worst_gap := 0.0
	for i in 6:
		var next: Dictionary = build.layout("belt", _hit(lead,0), Vector3.ZERO, Vector3.FORWARD, 0)
		if next.is_empty(): break
		var segment: StaticBody3D = build.place(next)
		if not Ports.connects(lead,segment): break
		worst_gap = maxf(worst_gap, Ports.socket(lead.global_transform,0).distance_to(Ports.socket(segment.global_transform,2)))
		lead = segment
		count += 1
	check.call(count == 6 and worst_gap < .005 and first_up.dot(lead.global_basis.y) < .85 and absf(lead.global_position.length()-16.0) < .25,
		"six snapped bays follow a round planet with physically coincident ports and supported feet")
	var loose := _fixture(build, "belt",Vector3(26.64, 0, -6),-1)
	var diagonal := _fixture(build,"belt",Vector3(27.55,0,-8.8),-1)
	check.call(not Ports.connects(loose,diagonal) and not Snap.footprint_free(build.pieces, "depot", loose.global_transform,-1,0),
		"offset modern belts cannot teleport ore across a gap or be overlapped by storage")
	loose.remove_meta("port_version")
	diagonal.remove_meta("port_version")
	check.call(Ports.connects(loose,diagonal), "existing pre-socket lines preserve their original directional reach")
	var diagonal_hub := _fixture(build, "junction", Vector3(26,0,-10), -1)
	var diagonal_bin := _fixture(build, "depot", Vector3(28,0,-12), -1)
	diagonal_hub.remove_meta("port_version")
	diagonal_bin.remove_meta("port_version")
	check.call(Ports.connects(diagonal_hub,diagonal_bin), "older four-sided fittings still accept diagonal neighbors from their saved layout")
	view.queue_free()
	await tree.process_frame
