extends Node3D
## Environmental dressing that rides on the destructible volume without
## adding nodes per object: loose rubble is a single MultiMesh per world and
## each instance is anchored to the rock under it. Sandstone arches stand on
## two feet and collapse into a shower of blocks when either foot is cut away.
## Nothing here changes terrain, mass or payouts.

const Body = preload("res://solar/world/body.gd")

## Rubble palette per world (dark, light) and how much there is.
const RUBBLE := [
	[Color("#7d4630"),Color("#e0a072"),900], # Vesper: copper sandstone
	[Color("#5c8597"),Color("#e4f4fb"),600], # Rime: ice-glazed scree
	[Color("#2f2a33"),Color("#86737a"),800], # Cinder: basalt clinker
	[Color("#3c5244"),Color("#93a986"),500], # Verdance: mossy stones
	[Color("#8f6638"),Color("#f0d29a"),700], # Aurelia: dune pebbles
	[Color("#3d454c"),Color("#b7bfc2"),900], # Ferrum: iron scree
	[Color("#3f4a33"),Color("#8d8f63"),450], # Canopy: forest litter
	[Color("#18141c"),Color("#6d5a78"),800], # Obsidia: glass chips
	[Color("#5a5687"),Color("#c9c4ea"),900], # Ilyra: crownworld scree
]
## Worlds with free-standing arches and how many.
const ARCHES := {0: 3, 4: 2}
const ARCH_BANDS := [Color("#7a3d27"),Color("#b8643d"),Color("#d98d5c"),Color("#9c4f30"),Color("#e2a678"),Color("#a85a37")]

var terrain: Body
var rubble: MultiMeshInstance3D
var rubble_roots := PackedVector3Array()
var rubble_poses: Array[Transform3D] = []
var rubble_down := PackedByteArray()
var arches: Array[Node3D] = []
## False while the world is a debris field: arches stop colliding.
var active := true


## Called when the world fractures (false) or an intact save is restored (true).
func set_active(on: bool) -> void:
	active = on
	for arch: StaticBody3D in arches:
		arch.collision_layer = 1 if on and arch.visible else 0


static func populate(body: Body, index: int, seed_value: int) -> Node3D:
	var dressing := new()
	dressing.name = "SurfaceDressing"
	dressing.terrain = body
	body.add_child(dressing)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	dressing._scatter_rubble(index,rng)
	# Living worlds carve a mineable bridge into the actual geology.
	for k in (0 if body.layout >= 3 else int(ARCHES.get(index,0))):
		dressing._raise_arch(index,rng,k)
	body.excavated.connect(dressing._on_excavated.unbind(2))
	return dressing


func _scatter_rubble(index: int, rng: RandomNumberGenerator) -> void:
	var palette: Array = RUBBLE[clampi(index,0,RUBBLE.size()-1)]
	var count: int = palette[2]
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = _pebble(rng)
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	var attempts := 0
	while poses.size() < count and attempts < count*3:
		attempts += 1
		var dir := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		# Keep the north landing shelf clear.
		if dir.dot(Vector3.UP) > .975:
			continue
		var frame := terrain.surface_frame(dir,.03,rng.randf()*TAU)
		# Rubble gathers in clusters below ridges: drop a few neighbours nearby.
		var cluster := rng.randi_range(2,7)
		var spread := rng.randf_range(.02,.06)
		for c in cluster:
			var jitter := (dir + frame.basis.x*rng.randfn()*spread + frame.basis.z*rng.randfn()*spread).normalized()
			var pose := terrain.surface_frame(jitter,.02,rng.randf()*TAU)
			var roll := rng.randf()
			var size := rng.randf_range(.07,.2) if roll < .65 else (rng.randf_range(.2,.42) if roll < .95 else rng.randf_range(.42,.8))
			var tilt := Basis(pose.basis.x,rng.randf_range(-.4,.4)) * Basis(pose.basis.z,rng.randf_range(-.4,.4))
			var shape := Vector3(size*rng.randf_range(.8,1.4),size*rng.randf_range(.45,.8),size*rng.randf_range(.8,1.2))
			pose.basis = (tilt*pose.basis).scaled_local(shape)
			pose.origin -= pose.basis.y.normalized()*size*.25
			# Only stones resting on solid rock; overhangs and cave mouths stay clear.
			if not terrain.solid_at(pose.origin - pose.basis.y.normalized()*.12):
				continue
			poses.append(pose)
			var shade: Color = (palette[0] as Color).lerp(palette[1],rng.randf_range(.1,.85))
			colors.append(shade)
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i,poses[i])
		batch.set_instance_color(i,colors[i])
		rubble_roots.append(poses[i].origin - poses[i].basis.y.normalized()*.12)
	rubble_poses = poses
	rubble_down.resize(poses.size())
	rubble_down.fill(0)
	rubble = MultiMeshInstance3D.new()
	rubble.name = "Rubble"
	rubble.multimesh = batch
	rubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = .92
	if index in [1,7]:
		# Ice and volcanic glass catch the light.
		stone.roughness = .28
		stone.metallic_specular = .8
	rubble.material_override = stone
	add_child(rubble)


## Faceted pebble: a jittered double-cone with flat shading.
static func _pebble(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var sides := 7
	var ring := PackedVector3Array()
	for i in sides:
		var a := TAU*i/sides + rng.randf_range(-.2,.2)
		ring.append(Vector3(cos(a),rng.randf_range(-.15,.25),sin(a))*rng.randf_range(.75,1.05))
	var top := Vector3(rng.randf_range(-.2,.2),.85,rng.randf_range(-.2,.2))
	var bottom := Vector3(0,-.55,0)
	for i in sides:
		var j := (i+1)%sides
		for p in [ring[i],top,ring[j], ring[i],ring[j],bottom]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


func _raise_arch(index: int, rng: RandomNumberGenerator, k: int) -> void:
	# Pick a site on open ground away from the landing shelf, with both feet in rock.
	for attempt in 40:
		var dir := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		if dir.dot(Vector3.UP) > .80:
			continue
		var frame := terrain.surface_frame(dir,0.0,rng.randf()*TAU)
		var span := rng.randf_range(5.0,7.2)
		var rise := span*rng.randf_range(.55,.75)
		var feet: Array[Vector3] = []
		for side in [-1.0,1.0]:
			var out: Vector3 = (frame.origin + frame.basis.x*float(side)*span*.5).normalized()
			feet.append(terrain.surface(out))
		var solid := true
		for foot in feet:
			solid = solid and terrain.solid_at(foot - foot.normalized()*.6)
		if not solid:
			continue
		var arch := StaticBody3D.new()
		arch.name = "SandstoneArch%d" % k
		var mid := (feet[0]+feet[1])*.5
		var up := mid.normalized()
		var across := feet[0].direction_to(feet[1])
		var forward := across.cross(up).normalized()
		up = forward.cross(across).normalized()
		arch.transform = Transform3D(Basis(across,up,forward*-1.0).orthonormalized(),mid)
		var half := feet[0].distance_to(feet[1])*.5
		var mesh := _arch_mesh(half,rise,rng)
		var skin := MeshInstance3D.new()
		skin.mesh = mesh
		skin.visibility_range_end = 120.0
		skin.material_override = _arch_material()
		arch.add_child(skin)
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		arch.add_child(shape)
		arch.collision_layer = 1
		arch.collision_mask = 0
		arch.set_meta("roots",PackedVector3Array([feet[0]-feet[0].normalized()*.55,feet[1]-feet[1].normalized()*.55]))
		add_child(arch)
		arches.append(arch)
		return


## A layered sandstone arch in local space: x spans the feet, y rises, the
## cross-section thins toward the crown and swells in weathered bulges.
## Colour follows height in horizontal strata, as in the terrain beds.
static func _arch_mesh(half: float, rise: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var steps := 28
	var sides := 12
	var rings: Array[PackedVector3Array] = []
	var phase := rng.randf_range(0,TAU)
	var bumps := PackedFloat32Array()
	for i in sides:
		bumps.append(rng.randf_range(-.12,.12))
	for s in steps+1:
		var t := float(s)/steps
		var angle := PI*(1.0-t)
		var center := Vector3(cos(angle)*half,sin(angle)*rise - .8*(1.0-sin(angle)),0)
		var tangent := Vector3(-sin(angle)*half,cos(angle)*rise,0).normalized()*-1.0
		var normal := Vector3(-tangent.y,tangent.x,0)
		var crown := sin(angle)
		# Wide, buttressed feet; a slimmer, deeper lintel at the crown.
		var swell := 1.0 + .16*sin(t*TAU*2.0+phase) + .08*sin(t*TAU*5.0+phase*2.0)
		var thick := lerpf(1.75,.95,crown)*swell
		var depth := lerpf(1.9,1.25,crown)*(2.0-swell)
		var ring := PackedVector3Array()
		for i in sides:
			var a := TAU*i/sides
			var rough := 1.0 + bumps[i]*(.6+.4*sin(t*9.0+i)) + .05*sin(t*31.0+i*2.3)
			ring.append(center + normal*cos(a)*thick*.5*rough + Vector3.BACK*sin(a)*depth*.5*rough)
		rings.append(ring)
	for s in steps:
		for i in sides:
			var j := (i+1)%sides
			for p in [rings[s][i],rings[s+1][i],rings[s+1][j], rings[s][i],rings[s+1][j],rings[s][j]]:
				st.set_color(_stratum(p.y,rise))
				st.add_vertex(p)
	# Cap the buried ends.
	for end in [0,steps]:
		var c := Vector3.ZERO
		for p in rings[end]: c += p
		c /= sides
		for i in sides:
			var j := (i+1)%sides
			st.set_color(ARCH_BANDS[0])
			st.add_vertex(rings[end][i]); st.add_vertex(c); st.add_vertex(rings[end][j])
	st.generate_normals()
	return st.commit()


## Horizontal sandstone beds: soft gradients between bands, darker at the base.
static func _stratum(height: float, rise: float) -> Color:
	var bed := (height+.8)*2.3 + .35*sin(height*7.0)
	var k := int(floor(bed))
	var blend := smoothstep(.75,1.0,bed-floor(bed))
	var a: Color = ARCH_BANDS[posmod(k,ARCH_BANDS.size())]
	var b: Color = ARCH_BANDS[posmod(k+1,ARCH_BANDS.size())]
	var base := 1.0 - .28*(1.0-clampf((height+.8)/maxf(.5,rise),0.0,1.0))
	return a.lerp(b,blend)*Color(base,base,base,1.0)


func _on_excavated() -> void:
	refresh(false)


## Re-reads every anchor. After a restore, rubble and arches whose rock came
## back stand again; during play only losses are handled.
func refresh(restored := true) -> void:
	for i in rubble_roots.size():
		var solid := terrain.solid_at(rubble_roots[i])
		if rubble_down[i] == 0 and not solid:
			rubble_down[i] = 1
			rubble.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*.0001),rubble_poses[i].origin))
		elif restored and rubble_down[i] == 1 and solid:
			rubble_down[i] = 0
			rubble.multimesh.set_instance_transform(i,rubble_poses[i])
	for arch: StaticBody3D in arches:
		var supported := true
		for root: Vector3 in arch.get_meta("roots"):
			supported = supported and terrain.solid_at(root)
		if arch.visible and not supported:
			if restored:
				arch.visible = false
				arch.collision_layer = 0
			else:
				_collapse(arch)
		elif restored and supported and not arch.visible:
			arch.visible = true
			arch.collision_layer = 1 if active else 0


## Undermining a foot drops the arch: hide it, stop it colliding and shed blocks.
func _collapse(arch: StaticBody3D) -> void:
	arch.visible = false
	arch.collision_layer = 0
	if DisplayServer.get_name() == "headless":
		return
	var blocks := CPUParticles3D.new()
	blocks.one_shot = true
	blocks.explosiveness = .85
	blocks.amount = 40
	blocks.lifetime = 2.4
	blocks.local_coords = false
	var shape := BoxMesh.new()
	shape.size = Vector3(.32,.22,.28)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .9
	shape.material = mat
	blocks.mesh = shape
	blocks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	blocks.emission_box_extents = Vector3(2.4,1.6,.5)
	blocks.direction = Vector3.UP
	blocks.spread = 60.0
	blocks.initial_velocity_min = .2
	blocks.initial_velocity_max = 1.6
	blocks.angular_velocity_min = -160
	blocks.angular_velocity_max = 160
	blocks.scale_amount_min = .6
	blocks.scale_amount_max = 1.8
	blocks.color = ARCH_BANDS[2]
	add_child(blocks)
	blocks.global_transform = arch.global_transform.translated_local(Vector3.UP*1.5)
	blocks.gravity = (terrain.global_position-blocks.global_position).normalized()*9.0
	blocks.emitting = true
	blocks.finished.connect(blocks.queue_free)


static var _sandstone: StandardMaterial3D

## Vertex-coloured strata over the shared cleaved-stone grain, projected
## in world space so the texture never stretches along the span.
static func _arch_material() -> StandardMaterial3D:
	if _sandstone:
		return _sandstone
	_sandstone = StandardMaterial3D.new()
	_sandstone.vertex_color_use_as_albedo = true
	_sandstone.albedo_texture = Body.STONE_TEXTURE
	_sandstone.uv1_triplanar = true
	_sandstone.uv1_world_triplanar = false
	_sandstone.uv1_scale = Vector3.ONE*.55
	_sandstone.roughness = .9
	return _sandstone


## Counts for tests: instances still standing and arches still up.
func standing() -> Dictionary:
	var rocks := 0
	for flag in rubble_down:
		if flag == 0: rocks += 1
	var up := 0
	for arch in arches:
		if arch.visible: up += 1
	return {"rubble": rocks, "arches": up}
