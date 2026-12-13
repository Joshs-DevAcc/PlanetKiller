extends RefCounted
## Material-specific excavation feedback layered over the cut chips and dust.
## Everything here is cosmetic: payouts always come from the terrain edit.
##
## Profiles describe how a host rock breaks. Ice sprays fine bright powder,
## volcanic glass throws long dark slivers, metal-rich ground sparks against
## the pick, crystal shatters into glinting needles and soft sediment slumps
## into a heavier dust cloud. Each strike also leaves a short-lived fracture
## scar on the fresh face. Decals come from a small shared pool.

const POOL_SIZE := 14
const SCAR_LIFE := 7.0

## Per-world host rock, in body index order: Vesper, Rime, Cinder, Verdance,
## Aurelia, Ferrum, Canopy, Obsidia, Ilyra.
const HOSTS := ["sediment","ice","basalt","loam","sediment","metal","loam","glass","sediment"]

const PROFILES := {
	# count, size, slender (1 = blocky, 2.5 = needle), speed, dust, gloss (0-1), sparks
	"sediment": {"count": 1.0, "size": 1.0, "slender": 1.0, "speed": 1.0, "dust": 1.25, "gloss": 0.0, "sparks": false},
	"ice": {"count": 1.6, "size": .62, "slender": 1.5, "speed": 1.25, "dust": 1.1, "gloss": .72, "sparks": false, "tint": Color("#e8f6ff")},
	"basalt": {"count": .9, "size": 1.15, "slender": .85, "speed": .9, "dust": .8, "gloss": .1, "sparks": true},
	"loam": {"count": .8, "size": .9, "slender": .8, "speed": .7, "dust": 1.45, "gloss": 0.0, "sparks": false},
	"metal": {"count": 1.0, "size": .9, "slender": 1.1, "speed": 1.1, "dust": .7, "gloss": .3, "sparks": true},
	"glass": {"count": 1.3, "size": .85, "slender": 2.4, "speed": 1.35, "dust": .55, "gloss": .95, "sparks": true},
}
const METAL_ORES := ["iron","copper","cobalt","gold","nickel","iridium"]
const CRYSTAL_ORES := ["quartz","crystal","amber","prism","aether"]

static var _scars: Array[Decal] = []
static var _scar_texture: ImageTexture
static var _spark_mesh: Mesh
static var _spark_material: StandardMaterial3D


## Chooses the break profile for a cut. Crystal yields shatter whatever the host.
static func profile(body_index: int, yielded: Dictionary) -> Dictionary:
	var host: String = HOSTS[clampi(body_index,0,HOSTS.size()-1)]
	var result: Dictionary = PROFILES[host].duplicate()
	result.host = host
	var total := 0
	var crystal := 0
	var metal := 0
	for ore: String in yielded:
		var amount := int(yielded[ore])
		total += amount
		if ore in CRYSTAL_ORES: crystal += amount
		if ore in METAL_ORES: metal += amount
	if total > 0 and crystal*3 >= total:
		result.slender = maxf(float(result.slender),2.0)
		result.gloss = maxf(float(result.gloss),.85)
		result.count = float(result.count)*1.25
		result.host = "crystal"
	if total > 0 and metal*4 >= total:
		result.sparks = true
	return result


## Throws a short fan of sparks off the struck face for metal-on-rock contacts.
static func sparks(parent: Node3D, point: Vector3, normal: Vector3, gravity: Vector3, heavy: bool) -> void:
	var burst := CPUParticles3D.new()
	burst.name = "StrikeSparks"
	burst.emitting = false
	burst.one_shot = true
	burst.amount = 18 if heavy else 9
	burst.lifetime = .32
	burst.explosiveness = 1.0
	burst.local_coords = false
	burst.direction = Vector3.UP
	burst.spread = 62.0
	burst.initial_velocity_min = 2.6
	burst.initial_velocity_max = 6.5
	burst.gravity = gravity*.6
	burst.damping_min = 2.0
	burst.damping_max = 5.0
	burst.particle_flag_align_y = true
	burst.scale_amount_min = .55
	burst.scale_amount_max = 1.0
	var fade := Gradient.new()
	fade.set_color(0,Color(1.0,.86,.55,1))
	fade.add_point(.45,Color(1.0,.55,.18,.9))
	fade.set_color(1,Color(.9,.25,.05,0))
	burst.color_ramp = fade
	burst.mesh = _spark()
	parent.add_child(burst)
	burst.global_position = point + normal*.05
	# Emit along the face normal: rotate local up onto it.
	var up := normal.normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < .9 else Vector3.FORWARD).normalized()
	burst.global_basis = Basis(side,up,side.cross(up)).orthonormalized()
	burst.emitting = true
	burst.finished.connect(burst.queue_free)


static func _spark() -> Mesh:
	if _spark_mesh:
		return _spark_mesh
	var quad := QuadMesh.new()
	quad.size = Vector2(.012,.11)
	_spark_material = StandardMaterial3D.new()
	_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_material.vertex_color_use_as_albedo = true
	_spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_material.billboard_keep_scale = true
	_spark_material.albedo_color = Color(2.4,1.8,1.2)
	_spark_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = _spark_material
	_spark_mesh = quad
	return _spark_mesh


## Leaves a fracture scar centred on the strike. The decal projects along
## the face normal deep enough to cover the walls of the new hollow.
static func scar(parent: Node3D, point: Vector3, normal: Vector3, radius: float, tint: Color) -> Decal:
	var decal: Decal
	_scars = _scars.filter(func(d): return is_instance_valid(d))
	if _scars.size() >= POOL_SIZE:
		decal = _scars.pop_front()
		if decal.get_parent():
			decal.get_parent().remove_child(decal)
		# A recycled scar must not inherit the previous strike's fade.
		var old_fade = decal.get_meta(&"fade",null)
		if old_fade is Tween and old_fade.is_valid():
			old_fade.kill()
	else:
		decal = Decal.new()
		decal.name = "FractureScar"
		decal.texture_albedo = _scar_tex()
		decal.cull_mask = 1
		decal.upper_fade = .25
		decal.lower_fade = .25
		decal.normal_fade = .35
	_scars.append(decal)
	parent.add_child(decal)
	var span := clampf(radius*1.9,.9,5.0)
	decal.size = Vector3(span,radius*2.4,span)
	var up := normal.normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < .9 else Vector3.FORWARD).normalized()
	var spin := randf()*TAU
	decal.global_transform = Transform3D(Basis(side,up,side.cross(up)).rotated(up,spin).orthonormalized(),point - up*radius*.3)
	decal.modulate = Color(tint.darkened(.55),1.0)
	decal.albedo_mix = .85
	decal.set_meta(&"born",Time.get_ticks_msec())
	var fade := decal.create_tween()
	decal.set_meta(&"fade",fade)
	fade.tween_interval(SCAR_LIFE*.6)
	fade.tween_property(decal,"albedo_mix",0.0,SCAR_LIFE*.4)
	return decal


## A radial fracture pattern: a dark crushed core with forked cracks.
static func _scar_tex() -> ImageTexture:
	if _scar_texture:
		return _scar_texture
	var size := 128
	var image := Image.create(size,size,false,Image.FORMAT_RGBA8)
	image.fill(Color(0,0,0,0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7183
	var c := Vector2(size,size)*.5
	# Crushed core.
	for y in size:
		for x in size:
			var d := Vector2(x,y).distance_to(c)/(size*.5)
			var a := (1.0-smoothstep(.10,.30,d))*.55*(.75+.25*rng.randf())
			if a > 0.0:
				image.set_pixel(x,y,Color(.12,.10,.09,a))
	# Forked cracks radiating from the core.
	for i in 9:
		var angle := TAU*i/9.0 + rng.randf_range(-.25,.25)
		_crack(image,rng,c,angle,size*rng.randf_range(.30,.46),2.0,3)
	image.generate_mipmaps()
	_scar_texture = ImageTexture.create_from_image(image)
	return _scar_texture


static func _crack(image: Image, rng: RandomNumberGenerator, from: Vector2, angle: float, length: float, width: float, forks: int) -> void:
	var p := from
	var steps := int(length/2.0)
	for s in steps:
		angle += rng.randf_range(-.28,.28)
		p += Vector2(cos(angle),sin(angle))*2.0
		var fadeout := 1.0-float(s)/steps
		var w := maxf(.6,width*fadeout)
		for oy in range(-2,3):
			for ox in range(-2,3):
				var q := Vector2i(p) + Vector2i(ox,oy)
				if q.x < 0 or q.y < 0 or q.x >= image.get_width() or q.y >= image.get_height(): continue
				var d := Vector2(q).distance_to(p)
				var a := clampf(w-d+.5,0.0,1.0)*(.55+.4*fadeout)
				var prior := image.get_pixelv(q)
				if a > prior.a:
					image.set_pixelv(q,Color(.08,.07,.06,a))
		if forks > 0 and rng.randf() < .06:
			_crack(image,rng,p,angle+rng.randf_range(-.9,.9),length*.45*fadeout,w*.7,forks-1)
