extends MultiMeshInstance3D
## One draw call for the whole strike. Positions stay local to the planet,
## including when a pilot on a moving world opens a pocket in the ceiling.
const Body = preload("res://solar/world/body.gd")
const Sample = preload("res://solar/industry/mineral_sample.gd")
const Finish = preload("res://solar/pilot/fieldworks/cut_debris.gdshader")

var rock: Body
var elapsed := 0.0
var lifetime := 0.0
var acceleration := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var speeds := PackedVector3Array()
var spins := PackedVector3Array()
var poses: Array[Transform3D] = []
var bounced := PackedByteArray()
static var finish: ShaderMaterial


func scatter(terrain: Body, point: Vector3, normal: Vector3, gravity: Vector3,
		yielded: Dictionary, stone: Color, blast: bool, breaks := {}) -> void:
	rock = terrain
	rock.add_child(self)
	name = "CutFragments"
	global_position = point + normal*.045
	acceleration = gravity
	lifetime = 1.45 if blast else .96
	# The host rock's break profile shapes how many chips fly, how big and
	# slender they are, how fast they leave and how much they glint.
	var count := maxi(yielded.size(),int(round((46 if blast else 16)*float(breaks.get("count",1.0)))))
	var size_scale := float(breaks.get("size",1.0))
	var slender := float(breaks.get("slender",1.0))
	var speed_scale := float(breaks.get("speed",1.0))
	var gloss := float(breaks.get("gloss",0.0))
	var host_tint: Color = breaks.get("tint",stone)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = Sample.mesh_for("stone")
	batch.instance_count = count
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not finish:
		finish = ShaderMaterial.new()
		finish.shader = Finish
	material_override = finish
	# Guarantee one visible chip of every material cut. Weight the rest by
	# the actual sample count so a single crystal glints amid ordinary rubble.
	var ores := yielded.keys()
	var total := 0
	for value in yielded.values(): total += int(value)
	var tangent := normal.cross(Vector3.RIGHT if absf(normal.x)<.9 else Vector3.UP).normalized()
	var up := -gravity.normalized()
	var phase := rng.randf_range(0,TAU)
	bounced.resize(count)
	for i in count:
		var ore: String = ores[i] if i < ores.size() else _draw_ore(yielded,total)
		var index := Body.MATERIALS.find(ore)
		var color: Color = Body.ORE_COLORS[index] if index > 0 else stone
		if index <= 0 and gloss > 0.0 and i%3 != 0:
			color = stone.lerp(host_tint,.65)
		var crystalline := ore in ["quartz","crystal","amber","prism","aether"] or (index <= 0 and slender > 1.9)
		var gem := 1.0 if crystalline else (.5 if index > 0 else gloss*.75)
		var pigment := color.srgb_to_linear() * rng.randf_range(.72,1.12)
		batch.set_instance_custom_data(i,Color(pigment,gem))
		var axis := tangent.rotated(normal,phase + i*2.39996)
		var launch := (normal*rng.randf_range(.27,1.0)+axis*rng.randf_range(.42,1.0)+up*.22).normalized()
		var size := (rng.randf_range(.17,.49) if i >= ores.size() else .54)*size_scale
		if blast: size *= 1.42
		var proportions := Vector3(.70,1.65,.66) if crystalline else Vector3(1.2,rng.randf_range(.38,.86),.74)
		if slender > 1.2:
			proportions *= Vector3(.8/sqrt(slender),slender*.75,.8/sqrt(slender))
		elif slender < 1.0:
			proportions = proportions.lerp(Vector3.ONE*.9,1.0-slender)
		var shape := Basis(axis,rng.randf_range(0,TAU)) * Basis.from_scale(proportions*size)
		var start := axis*rng.randf_range(.025,.55 if blast else .17)
		var pose := Transform3D(shape,start)
		poses.append(pose)
		batch.set_instance_transform(i,pose)
		speeds.append(launch*rng.randf_range(1.6,7.9 if blast else 3.9)*speed_scale)
		spins.append(axis*rng.randf_range(4.0,17.0))


func _draw_ore(yielded: Dictionary, total: int) -> String:
	var sample := rng.randi_range(1,maxi(1,total))
	for id in yielded:
		sample -= int(yielded[id])
		if sample <= 0: return id
	return "stone"


func _physics_process(delta: float) -> void:
	elapsed += delta
	if elapsed >= lifetime:
		queue_free()
		return
	var remaining := 1.0-smoothstep(lifetime*.55,lifetime,elapsed)
	for i in poses.size():
		var pose := poses[i]
		if bounced[i] < 2:
			speeds[i] += acceleration*delta
			var next := pose.origin + speeds[i]*delta
			# Use the edited volume. The old collision mesh can survive until
			# the next physics frame when excavating many chunks at once.
			if rock.solid_at(position+next):
				bounced[i] += 1
				speeds[i] = speeds[i].bounce(_surface_normal(position+next))*.32
				spins[i] *= .45
			else:
				pose.origin = next
			pose.basis = pose.basis.rotated(spins[i].normalized(),spins[i].length()*delta)
			poses[i] = pose
		pose.basis = pose.basis.scaled(Vector3.ONE*remaining)
		multimesh.set_instance_transform(i,pose)


func _surface_normal(at: Vector3) -> Vector3:
	var n := Vector3(
		rock._sample(at-Vector3.RIGHT*.45)-rock._sample(at+Vector3.RIGHT*.45),
		rock._sample(at-Vector3.UP*.45)-rock._sample(at+Vector3.UP*.45),
		rock._sample(at-Vector3.BACK*.45)-rock._sample(at+Vector3.BACK*.45))
	return n.normalized() if not n.is_zero_approx() else Vector3.UP
