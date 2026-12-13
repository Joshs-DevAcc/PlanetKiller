extends Node3D
## Low undergrowth follows the same climate as the terrain. The scatter is
## deterministic and independent of graphics settings and extraction stage.
const Body := preload("res://solar/world/body.gd")
const LivingArt := preload("res://solar/living/art/collection.gd")
const FOLIAGE := preload("res://solar/living/understory.gdshader")
enum { AGAVE, FROST, FERN, CAP }
const SOIL := [
	["bd6040","ac6749","d29b66"], ["b8e2ef","5986b3","88b6c7"],
	["563735","827373","baa047"], ["31765c","829047","337b84"],
	["e2b45f","b67949","deb891"], ["647f8e","a66f57","495162"],
	["6d7835","367458","846882"], ["3d4167","705258","533c48"],
	["bbe8ff","9b4e3f","32977e","9075cd","c9aa76"]]
const PLANTS := [
	[AGAVE, AGAVE, FERN], [FROST, CAP, FROST], [FROST, AGAVE, CAP],
	[FERN, AGAVE, CAP], [AGAVE, FERN, FROST], [FROST, FROST, AGAVE],
	[CAP, FERN, CAP], [FROST, AGAVE, CAP], [FROST, AGAVE, FERN, FROST, CAP]]
const ACCENTS := [
	["e9ac64","8fbc90","c4ab58"], ["beefff","89eff9","e1edff"],
	["df6144","bd896f","e8d755"], ["64c56a","bad84d","51f1c5"],
	["ed9152","b2924d","a28ade"], ["9bc2cf","efa263","92a99c"],
	["ffb45a","98ce69","f089b3"], ["9991ce","db7055","f68f50"],
	["c3fbff","fc9d4e","68efb8","d297ff","ffd381"]]
const COVER := [1.0,.81,.59,.33,.09]
const DENSITY := [.27,.52,.78,1.0,.78]
const RANGE := [40.0,55.0,76.0,108.0,76.0]

class Plant:
	var form: int
	var pose: Transform3D
	var root: Vector3
	var color: Color
	var rank: float
	var phase: float
	var standing := true

var terrain: Body
var plants: Array[Plant] = []
# Each detailed clump borrows a real ground-cover root and its survival
# rank. All clumps of one kind share one mesh and one draw per planet.
class AccentBatch:
	var node: MultiMeshInstance3D
	var anchors: Array[Plant] = []
	var poses: Array[Transform3D] = []
	var distance: float
	var canopy: bool

var batches := {}
var accents: Dictionary[String, AccentBatch] = {}
var stage := 0
var quality := 2
var visible_count := 0


func setup(body: Body, seed_value: int) -> void:
	terrain = body
	var palette := PackedColorArray()
	for i in 5:
		var row: Array = SOIL[terrain.index]
		palette.append(Color(row[mini(i,row.size()-1)]).srgb_to_linear())
	terrain.terrain_material.set_shader_parameter("surface_palette",palette)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ (0x4ae237 + body.index*1309)
	# Older groves supply the canopy. Keep nearby rosettes and fruiting
	# bodies in patches, with clearings between them for player structures.
	var lush := body.index in [3,6,8]
	var patches := clampi(roundi(body.radius*body.radius*(.49 if lush else .32)),60,290)
	var anchors: Array[Plant] = []
	for i in patches:
		var axis := Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		if axis.y > .952: continue
		var tangent := axis.cross(Vector3.FORWARD if absf(axis.z)<.8 else Vector3.RIGHT).normalized()
		var rank := rng.randf()
		var spread := rng.randf_range(.28,.94)
		var first := plants.size()
		for j in rng.randi_range(4,9):
			var d := tangent*rng.randfn() + axis.cross(tangent)*rng.randfn()
			var normal := (axis*body.radius+d*spread).normalized()
			if normal.y > .962: continue
			var item := Plant.new()
			item.pose = body.surface_frame(normal,.042,rng.randf()*TAU)
			var up := item.pose.basis.y
			if up.dot(normal) < .48 or item.pose.origin.length() < body.radius-3.7: continue
			item.root = item.pose.origin - up*.08
			if body._sample(item.root) < Body.ISO: continue
			var zone := body.biome_at(item.pose.origin)
			item.form = PLANTS[body.index][zone]
			item.color = Color(ACCENTS[body.index][zone]).lerp(Color("fff2c0"),rng.randf()*.26)
			item.color = item.color.darkened(rng.randf()*.28).srgb_to_linear()
			item.phase = rng.randf()*TAU
			item.rank = rank*.38+rng.randf()*.62
			var scale_factor := rng.randf_range(.48,1.36)*(.78 if not lush else 1.0)
			item.pose.basis = item.pose.basis.scaled_local(Vector3(1,rng.randf_range(.8,1.18),1)*scale_factor)
			plants.append(item)
		if plants.size() > first:
			anchors.append(plants[first])
	if DisplayServer.get_name() != "headless":
		_build_accents(anchors,seed_value)
		var counts := [0,0,0,0]
		for item in plants:
			counts[item.form] += 1
		for form in counts.size():
			if counts[form] > 0:
				_build_batch(form,counts[form])
	body.excavated.connect(_on_cut)
	refresh()


func set_quality(value: int) -> void:
	quality = clampi(value,0,4)
	_repack()


func refresh() -> void:
	stage = _stage()
	terrain.terrain_material.set_shader_parameter("extraction_stage",float(stage))
	for item in plants:
		item.standing = terrain._sample(item.root) >= Body.ISO
	_repack()


func _stage() -> int:
	return mini(4, floori(5.0*(terrain.initial_solid-terrain.remaining)/maxi(1,terrain.initial_solid)))


func _on_cut(points: PackedVector3Array, brush: float) -> void:
	if stage != _stage():
		refresh()
		return
	# Reject distant roots before touching the density field. Only update
	# instance buffers if this pass actually detached a plant.
	var margin := brush+terrain.spacing*4.0
	var changed := false
	var bounds := AABB(points[0],Vector3.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	bounds = bounds.grow(margin)
	for item in plants:
		if item.standing and bounds.has_point(item.root) and terrain._sample(item.root) < Body.ISO:
			item.standing = false
			changed = true
	if changed:
		_repack()


func _repack() -> void:
	var sizes := PackedInt32Array([0,0,0,0])
	visible_count = 0
	var threshold: float = DENSITY[quality]*COVER[stage]
	for item in plants:
		if not item.standing or item.rank >= threshold: continue
		visible_count += 1
		if batches.is_empty(): continue
		var node: MultiMeshInstance3D = batches[item.form]
		var mesh := node.multimesh
		var k := sizes[item.form]
		mesh.set_instance_transform(k,item.pose)
		mesh.set_instance_color(k,item.color)
		mesh.set_instance_custom_data(k,Color(item.phase,0,0))
		sizes[item.form] += 1
	for form in batches:
		var node: MultiMeshInstance3D = batches[form]
		node.multimesh.visible_instance_count = sizes[form]
		node.visibility_range_end = RANGE[quality]
	for batch: AccentBatch in accents.values():
		var amount := 0
		for i in batch.anchors.size():
			var anchor: Plant = batch.anchors[i]
			if anchor.standing and anchor.rank < threshold:
				batch.node.multimesh.set_instance_transform(amount,batch.poses[i])
				amount += 1
		batch.node.multimesh.visible_instance_count = amount
		batch.node.visibility_range_end = batch.distance * float([.55,.8,1.0,1.35,.8][quality])
		var shadows := batch.canopy and quality in [2,3]
		batch.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		LivingArt.degrade(batch.node,stage*.25)


func _build_accents(anchors: Array[Plant], seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ (0x33c2f0 + terrain.index*941)
	var tables := {}
	for anchor in anchors:
		var zone := terrain.biome_at(anchor.pose.origin)
		# Match the art library's order to the campaign's region order.
		if terrain.index == 8:
			zone = [0,2,1,4,3][zone]
		elif terrain.index == 0:
			zone = [1,0,2][zone]
		if not tables.has(zone):
			tables[zone] = LivingArt.vegetation_kinds(terrain.index,zone)
		var choices: Array = tables[zone]
		var total := 0
		for option in choices:
			total += int(option.weight)
		var ticket := rng.randi_range(0,total-1)
		var kind: Dictionary = choices[0]
		for option in choices:
			ticket -= int(option.weight)
			if ticket < 0:
				kind = option
				break
		var canopy := float(kind.footprint) > .9
		if canopy and (anchor.pose.origin.normalized().y > .84 or anchor.pose.basis.y.normalized().dot(anchor.pose.origin.normalized()) < .8):
			continue
		if not accents.has(kind.kind):
			var batch := AccentBatch.new()
			batch.node = MultiMeshInstance3D.new()
			batch.node.name = str(kind.kind).to_pascal_case()
			batch.node.set_meta("kind",kind.kind)
			batch.node.multimesh = MultiMesh.new()
			batch.node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			batch.node.multimesh.mesh = kind.meshes[rng.randi_range(0,kind.meshes.size()-1)]
			batch.node.set_instance_shader_parameter("sway",kind.sway)
			batch.distance = kind.visible_to
			batch.canopy = canopy
			add_child(batch.node)
			accents[kind.kind] = batch
		var group: AccentBatch = accents[kind.kind]
		group.anchors.append(anchor)
		var pose := anchor.pose.orthonormalized()
		var size := rng.randf_range(kind.scale_min,kind.scale_max)
		pose.basis = pose.basis.scaled_local(Vector3.ONE*size)
		group.poses.append(pose)
	for batch: AccentBatch in accents.values():
		batch.node.multimesh.instance_count = batch.anchors.size()


func _build_batch(form: int, count: int) -> void:
	var node := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = _plant_mesh(form)
	batch.instance_count = count
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = FOLIAGE
	material.set_shader_parameter("sway",.045 if form == FERN else (.018 if form == AGAVE else 0.0))
	material.set_shader_parameter("gloss",.95 if form == FROST else .12)
	material.set_shader_parameter("glow",.36 if form == CAP else .05)
	node.material_override = material
	add_child(node)
	batches[form] = node


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tone: float) -> void:
	st.set_normal((c-a).cross(b-a).normalized())
	st.set_color(Color(tone,tone,tone))
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _plant_mesh(form: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if form == CAP:
		# Fungal rosette with pale stems, shaded gills and domed caps.
		for i in 3:
			var p := Vector3(.14,0,0).rotated(Vector3.UP,2.4*i)
			var tip := p+Vector3.UP*(.58-i*.13)
			for side in 7:
				var a := Vector3.RIGHT.rotated(Vector3.UP,side*TAU/7)
				var b := Vector3.RIGHT.rotated(Vector3.UP,(side+1)*TAU/7)
				var r := .18-.035*i
				_triangle(st,p+a*.04,p+b*.04,tip,.65)
				_triangle(st,tip+a*r,tip+b*r,tip+Vector3.UP*r*.57,1.0)
				_triangle(st,tip+b*r,tip+a*r,tip-Vector3.UP*.055,.47)
	else:
		for i in 11:
			var front := Vector3.RIGHT.rotated(Vector3.UP,i*2.39996)
			var side := front.cross(Vector3.UP)
			var reach := .23+.19*sin(i*3.7)
			var end := Vector3.UP*(.68-reach)+front*reach
			if form == FROST:
				for j in 4:
					var a := front.rotated(Vector3.UP,j*PI*.5)
					var b := front.rotated(Vector3.UP,(j+1)*PI*.5)
					_triangle(st,a*.075,b*.075,end,.44+j*.18)
			else:
				var joint := end*.63+Vector3.UP*.088
				for sign_side in [-1.0,1.0]:
					var rim := joint+side*.061*float(sign_side)-Vector3.UP*.026
					_triangle(st,Vector3.ZERO,joint,rim,.38)
					_triangle(st,joint,end,rim,.91)
					if form == FERN:
						for j in 3:
							var stem := joint.lerp(end,j*.28)
							var leaf := stem+side*.15*float(sign_side)+front*.018
							_triangle(st,stem,stem.lerp(end,.26),leaf,.60+j*.17)
	return st.commit()
