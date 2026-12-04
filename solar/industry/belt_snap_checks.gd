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

static func _tilted(root: Node3D, size: Vector3, pos: Vector3, tilt_degrees: float) -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = size
	var ground := _ground(root, box, "solar_body", 0, pos)
	ground.rotation.x = deg_to_rad(tilt_degrees)
	return ground

# Belts tolerate dips, pit edges and steep ground, and loose fittings join the
# grid of their neighbours.
static func _rough_ground(tree: SceneTree, stage: Node3D, build, check: Callable) -> void:
	var far_center := Vector3(75, -4000, 0)
	_tilted(stage, Vector3(10, 0.4, 3.2), Vector3(62, -0.2, 0), 0.0)
	_tilted(stage, Vector3(40, 0.4, 40), Vector3(62, -3.2, -12), 0.0)
	# A 55 degree slope falling away toward -Z from the edge of a second shelf.
	_tilted(stage, Vector3(3.2, 0.4, 3.2), Vector3(90, -0.2, 0), 0.0)
	var fall := Vector3(0, -sin(deg_to_rad(55.0)), -cos(deg_to_rad(55.0)))
	var normal := Vector3(0, cos(deg_to_rad(55.0)), -sin(deg_to_rad(55.0)))
	_tilted(stage, Vector3(3.2, 0.4, 10), Vector3(90, 0, -1.6) + fall*5.0 - normal*0.2, -55.0)
	for i in 3: await tree.physics_frame

	var edge := _fixture(build, "inlet", Vector3(60, 0, 0), 0)
	var over_dip: Dictionary = build.layout("belt", _hit(edge, 0), far_center, Vector3.FORWARD, 0)
	check.call(not over_dip.is_empty() and float(over_dip.get("lift", 0.0)) > 2.5 and not over_dip.anchored,
		"a belt continues off a ledge on legs instead of needing ground right under it")
	if over_dip.is_empty(): return
	var span: StaticBody3D = build.place(over_dip)
	var legs := 0
	for child in span.get_children():
		if child is MeshInstance3D and child.position.y < -1.0: legs += 1
	check.call(Ports.connects(edge, span) and legs >= 4 and span.get_meta("lift") == over_dip.lift,
		"the raised belt still connects and stands on trestle legs down to the ground")
	var next_span: Dictionary = build.layout("belt", _hit(span, 0), far_center, Vector3.FORWARD, 0)
	check.call(not next_span.is_empty() and next_span.pose.basis.y.dot(Vector3.UP) > 0.99,
		"a second bay keeps level across the gap")
	var record: Array = build.serialize().filter(func(row): return row.get("site") == span.get_meta("site"))
	check.call(record.size() == 1 and is_equal_approx(float(record[0].get("lift", 0.0)), float(over_dip.lift)),
		"trestle height is saved with the belt")

	var crest := _fixture(build, "inlet", Vector3(90, 0, 0), 0)
	var downhill: Dictionary = build.layout("belt", _hit(crest, 0), far_center, Vector3.FORWARD, 0)
	var drop := 0.0
	if not downhill.is_empty(): drop = (-downhill.pose.basis.z).dot(Vector3.DOWN)
	check.call(not downhill.is_empty() and drop > 0.5 and drop < 0.75,
		"a belt over a 55 degree slope follows it at the steepest safe grade (%.0f degrees)" % rad_to_deg(asin(clampf(drop, -1, 1))))

	var heading := Vector3(0.5, 0, -0.866)
	var loose_hit := {"collider": stage.get_child(stage.get_child_count()-4), "position": Vector3(63.4, 0, 0.4), "normal": Vector3.UP}
	var aligned: Dictionary = build.layout("belt", loose_hit, far_center, heading, 0)
	var facing := 0.0
	if not aligned.is_empty(): facing = absf(aligned.pose.basis.z.dot(edge.global_basis.z))
	check.call(not aligned.is_empty() and (facing > 0.999 or facing < 0.001),
		"a loose belt near other fittings turns square to their grid")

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
	var grazing := {"collider":null,"aim_only":true,"position":Vector3(27,1,-2),"ray_origin":Vector3(27,.65,6),
		"ray_dir":Vector3.FORWARD,"ray_length":8.0}
	var air: Dictionary = build.layout("belt",grazing,Vector3.ZERO,Vector3.LEFT,0,Vector3.UP)
	check.call(not air.is_empty() and air.pose.is_equal_approx(direct.pose) and air.has("joined_socket"),
		"a one-metre miss through open air previews the exact machine outlet")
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
	var continuation: Dictionary = build.layout("belt",out_hit,Vector3.ZERO,Vector3.FORWARD,0,Vector3.UP)
	check.call(continuation.is_empty() or continuation.pose.origin.distance_to(piece.global_position) > 1.5,
		"an occupied outlet can suggest an open neighbour but never stacks a second conveyor in the same bay")
	check.call(fitted.has("far_socket") and build.belt_preview.far_joint.visible,"a bridging preview marks both physical couplings")
	check.call(build.serialize().any(func(row): return row.get("site") == piece.get_meta("site") and row.get("bend") == 1 and row.get("port_version") == 1),
		"curve geometry and socket semantics are recorded with the placed machine")
	var end := _fixture(build, "filter", Vector3(32,0,4), -1)
	var reverse: Dictionary = build.layout("belt",_hit(end,2),Vector3.ZERO,Vector3.FORWARD,0,Vector3.UP)
	check.call(not reverse.is_empty() and Ports.connects(build.place(reverse),end), "building backwards mates the new output to an existing machine input")

	var obstructed := _fixture(build,"filter",Vector3(19,0,-5),-1)
	_fixture(build,"workbench",Vector3(19,0,-7.8),-1)
	var alternate: Dictionary = build.layout("belt",_hit(obstructed,0),Vector3.ZERO,Vector3.FORWARD,0,Vector3.UP)
	check.call(not alternate.is_empty() and Ports.connects(build.place(alternate),obstructed),
		"if the preferred bay is obstructed, placement finds the open receiving side of the same machine")
	var rig_shape := CylinderShape3D.new()
	rig_shape.radius = 0.65
	rig_shape.height = 1.6
	var rig := _ground(stage,rig_shape,"solar_bore",true,Vector3(0,16,0))
	var from_bore: Dictionary = build.layout("inlet",{"position":rig.position,"collider":rig,"normal":Vector3.UP},Vector3.ZERO,Vector3.FORWARD,0)
	check.call(not from_bore.is_empty() and from_bore.pose.origin.distance_to(rig.position) < 3.5
		and from_bore.pose.basis.z.dot(rig.global_basis.z) < -0.9,
		"clicking the actual bore places an intake at its assay spout facing away from the machine")

	var coupled: Dictionary = build.layout("belt",{"position":rig.position,"collider":rig,"normal":Vector3.UP},Vector3.ZERO,Vector3.FORWARD,0)
	if not coupled.is_empty():
		var conveyor: StaticBody3D = build.place(coupled)
		var dest := build.layout("depot", _hit(conveyor,0),Vector3.ZERO,Vector3.FORWARD,0)
		if not dest.is_empty():
			var bin: StaticBody3D = build.place(dest)
			var source := {"rig":rig,"pos":rig.position,"body":0,"hopper":{"iron":3}}
			for tick in 90: build.network.step(.1,build.pieces,[source])
			check.call(bin.get_meta("freight").get("iron",0) == 3 and source.hopper.is_empty(),"a snapped belt carries real bore ore to storage through its fitted intake")
			bin.set_meta("freight",{})
			build.reclaim(bin)
		else: check.call(false,"a stockpile snaps onto the bore-fed belt")
		build.reclaim(conveyor)
	else: check.call(false,"a conveyor snaps directly onto the discharge")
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
	await _rough_ground(tree, stage, build, check)
	view.queue_free()
	await tree.process_frame
