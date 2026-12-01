class_name ListeningSpike
extends Node3D
## A spike hammered into the rock (press G while aiming at a wall). It listens for
## echoes and shows where the nearest natural cave is, and with a better spike the
## richest ore nearby, as glowing markers you can see through rock for a while.
## Stats are in Upgrades.SPIKES; the search itself is VoxelWorld.echo_scan().

const MARKER_SECONDS := 14.0

var result := {}
var _time := 0.0
var _markers: Array[Node3D] = []


## Drives a spike at pos (on the rock face, normal pointing out) and runs the scan.
## Returns the scan result (see VoxelWorld.echo_scan).
static func use(world: VoxelWorld, pos: Vector3, normal: Vector3) -> ListeningSpike:
	var spike := ListeningSpike.new()
	world.get_parent().add_child(spike)
	spike.global_position = pos
	var stats: Dictionary = Upgrades.SPIKES[Game.spike_level]
	spike.result = world.echo_scan(pos - normal * 0.5, stats["range"], stats["ore"])
	spike._build(normal)
	return spike


func _build(normal: Vector3) -> void:
	# The spike itself: a metal rod sticking out of the rock.
	var rod := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.05
	cyl.height = 0.6
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.75, 0.75, 0.8)
	steel.metallic = 0.9
	steel.roughness = 0.3
	cyl.material = steel
	rod.mesh = cyl
	add_child(rod)
	var axis := normal.normalized()
	if absf(axis.dot(Vector3.UP)) < 0.99:
		rod.look_at_from_position(global_position + axis * 0.15, global_position + axis * 2.0, Vector3.UP)
		rod.rotate_object_local(Vector3.RIGHT, -PI / 2)
	else:
		rod.global_position = global_position + axis * 0.15

	var lines := []
	var cave: Vector3 = result["cave"]
	if cave != Vector3.INF:
		_add_marker(cave, Color(0.45, 0.85, 1.0), "Hollow  %dm" % roundi(cave.distance_to(global_position)))
		lines.append("Hollow echo %s, %dm away" % [_bearing(cave), roundi(cave.distance_to(global_position))])
	var ore: Vector3 = result["ore"]
	if ore != Vector3.INF:
		var id: int = result["ore_id"]
		_add_marker(ore, Blocks.color(id).lightened(0.3), "%s  %dm" % [Blocks.block_name(id), roundi(ore.distance_to(global_position))])
		lines.append("%s ringing %s, %dm away" % [Blocks.block_name(id), _bearing(ore), roundi(ore.distance_to(global_position))])
	if lines.is_empty():
		Game.show_toast("The spike hears only solid rock nearby")
	else:
		Game.show_toast("   ".join(lines))
	Sfx.play("ping")


## "north-east and below" style directions.
func _bearing(to: Vector3) -> String:
	var d := to - global_position
	var dirs := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var angle := atan2(d.x, -d.z) # 0 = north (-z)
	var idx := posmod(roundi(angle / (PI / 4)), 8)
	var vert := ""
	if d.y < -2.0:
		vert = " and below"
	elif d.y > 2.0:
		vert = " and above"
	return dirs[idx] + vert


func _add_marker(at: Vector3, color: Color, text: String) -> void:
	var marker := Node3D.new()
	marker.top_level = true
	add_child(marker)
	marker.global_position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(color, 0.7)
	mat.render_priority = 10
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.35
	sphere.height = 0.7
	sphere.material = mat
	orb.mesh = sphere
	marker.add_child(orb)
	# A faint line back to the spike so you can follow it.
	var line := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var line_mat := mat.duplicate() as StandardMaterial3D
	line_mat.albedo_color = Color(color, 0.35)
	im.surface_begin(Mesh.PRIMITIVE_LINES, line_mat)
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_add_vertex(global_position - at)
	im.surface_end()
	line.mesh = im
	marker.add_child(line)
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 36
	label.outline_size = 10
	label.modulate = color.lightened(0.3)
	label.position = Vector3(0, 0.7, 0)
	label.render_priority = 11
	marker.add_child(label)
	_markers.append(marker)


func _process(delta: float) -> void:
	_time += delta
	var pulse := 1.0 + sin(_time * 5.0) * 0.15
	for m in _markers:
		m.scale = Vector3.ONE * pulse
	if _time > MARKER_SECONDS:
		for m in _markers:
			m.queue_free()
		_markers.clear()
		set_process(false)
