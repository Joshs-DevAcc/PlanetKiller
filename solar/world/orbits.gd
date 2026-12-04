extends RefCounted
## Eight slightly inclined orbits around Ilyra. Distances are metres and time is active expedition seconds.
const CROWN := 8
const LANE_RADII := [104.0, 164.0, 235.0, 305.0, 371.0, 438.0, 506.0, 578.0]
const PERIODS := [1500.0, 2040.0, 2520.0, 3120.0, 3660.0, 4230.0, 4920.0, 5520.0]

var lanes: Array[Transform3D] = []
var phases := PackedFloat64Array()


func configure(expedition_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = expedition_seed ^ 0x49a85
	lanes.clear()
	phases.clear()
	var season := rng.randf_range(0.0,TAU)
	for i in CROWN:
		var radius := float(LANE_RADII[i]) + rng.randf_range(-3.0,3.0)
		var plane := Basis(Vector3.UP,rng.randf_range(0.0,TAU)) * Basis(Vector3.RIGHT,rng.randf_range(0.035,0.14))
		lanes.append(Transform3D(plane.scaled(Vector3.ONE*radius),Vector3.ZERO))
		phases.append(season + i*2.39996 + rng.randf_range(-0.22,0.22))


func on_lane(id: int, angle: float) -> Vector3:
	return lanes[id].basis * Vector3(cos(angle),0.0,sin(angle))


func position_at(id: int, seconds: float) -> Vector3:
	if id == CROWN:
		return Vector3.ZERO
	return on_lane(id, phases[id] + TAU*fmod(seconds,PERIODS[id])/PERIODS[id])

# Drawn only by the system overview. Each vertex samples the same inclined
# circle as the physical planet, so a chart track can never drift off course.
func chart_mesh() -> ImmediateMesh:
	var track := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#3c6670")
	for i in CROWN:
		track.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,ink)
		for segment in 145:
			track.surface_add_vertex(on_lane(i,TAU*segment/144.0))
		track.surface_end()
	return track
