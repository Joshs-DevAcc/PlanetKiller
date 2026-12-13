extends RefCounted
## Weather particles and lighting moods for the Living Worlds pass.
##
## weather() returns a Node3D of one or two GPUParticles3D emitters in a box
## around its origin. Parent it to the camera (or move it with the pilot); the
## particles live in world space so they trail naturally. mood() returns colours
## and numbers gameplay can feed to the WorldEnvironment and sun. Both take
## planet degradation into account through mood()'s progress argument.

const Kit := preload("res://solar/living/art/mesh_kit.gd")

## [color, glow 0-1, size m, amount, velocity m/s, gravity, lifetime s, box half-size, stretch]
const LAYERS := {
	"dust": [Color("#d9a070"), 0.0, .035, 220, Vector3(1.4, .1, .3), Vector3(0, -.05, 0), 6.0, Vector3(14, 5, 14), 1.0],
	"grit": [Color("#c98a5a"), 0.0, .02, 260, Vector3(5.5, .2, 1.0), Vector3(0, -.4, 0), 2.5, Vector3(12, 1.2, 12), 3.5],
	"snow": [Color("#f2f8ff"), 0.0, .05, 620, Vector3(.6, -1.1, .2), Vector3(0, -.3, 0), 7.0, Vector3(14, 7, 14), 1.0],
	"embers": [Color("#ff8a3a"), 1.0, .03, 140, Vector3(.3, .9, .2), Vector3(0, .3, 0), 4.0, Vector3(10, 4, 10), 1.6],
	"ash": [Color("#5a5458"), 0.0, .045, 420, Vector3(.4, -.5, .1), Vector3(0, -.15, 0), 8.0, Vector3(14, 7, 14), 1.0],
	"pollen": [Color("#f0e08a"), .35, .03, 180, Vector3(.3, .08, .2), Vector3(0, .02, 0), 8.0, Vector3(12, 4, 12), 1.0],
	"sand": [Color("#e8c47a"), 0.0, .025, 380, Vector3(7.0, .3, 1.5), Vector3(0, -.6, 0), 2.0, Vector3(14, 1.0, 14), 4.0],
	"glints": [Color("#d8e4ea"), .8, .018, 120, Vector3(.4, .05, .3), Vector3.ZERO, 5.0, Vector3(10, 3, 10), 1.0],
	"spores": [Color("#8af0b8"), .9, .03, 160, Vector3(.1, .12, .1), Vector3(0, .03, 0), 9.0, Vector3(10, 4, 10), 1.0],
	"aether": [Color("#a8e4ff"), 1.0, .028, 200, Vector3(.2, .25, .2), Vector3(0, .05, 0), 7.0, Vector3(12, 5, 12), 1.0],
	"lilac": [Color("#d8c8ff"), .7, .026, 160, Vector3(.25, .1, .2), Vector3.ZERO, 8.0, Vector3(12, 4, 12), 1.0],
}

## Weather layers per world, then per biome (Ilyra has five).
const WEATHER := [
	[["dust"], ["dust", "grit"], ["dust"]],
	[["snow"], ["snow", "glints"], ["snow"]],
	[["ash", "embers"], ["embers"], ["ash"]],
	[["pollen"], ["pollen"], ["pollen"]],
	[["sand"], ["sand", "dust"], ["pollen"]],
	[["glints", "dust"], ["glints"], ["dust"]],
	[["spores"], ["spores"], ["spores"]],
	[["ash", "embers"], ["ash"], ["embers", "ash"]],
	[["snow", "aether"], ["aether"], ["embers", "ash"], ["lilac"], ["aether"]],
]

## Base moods: sun colour, sun energy, ambient colour, fog colour, fog density.
const MOODS := [
	[Color("#ffd2a6"), 1.15, Color("#7a6458"), Color("#c99a78"), .004],
	[Color("#e8f2ff"), 1.0, Color("#7a92a8"), Color("#cfe2ee"), .006],
	[Color("#ffb489"), .9, Color("#5a4648"), Color("#5e4a4a"), .007],
	[Color("#fff0c8"), 1.1, Color("#6a7a62"), Color("#a8c0a0"), .004],
	[Color("#ffe0a0"), 1.25, Color("#8a7458"), Color("#e2c890"), .005],
	[Color("#f0ece4"), 1.0, Color("#666c70"), Color("#9aa2a6"), .005],
	[Color("#f4f0c8"), .85, Color("#4a5a44"), Color("#6a805e"), .009],
	[Color("#ffc0a0"), .8, Color("#3a3240"), Color("#4a3a48"), .008],
	[Color("#e8e4ff"), 1.05, Color("#6a6890"), Color("#a8b4e0"), .005],
]

static func weather(world_id: int, biome: int, quality := "Medium") -> Node3D:
	var w := clampi(world_id, 0, WEATHER.size() - 1)
	var list: Array = WEATHER[w][clampi(biome, 0, (WEATHER[w] as Array).size() - 1)]
	var scale := {"Low": .35, "Medium": .65, "High": 1.0, "Ultra": 1.5}.get(quality.capitalize(), .65) as float
	var root := Node3D.new()
	root.name = "Weather"
	for layer in list:
		root.add_child(_emitter(layer, scale))
	return root

static func _emitter(layer: String, scale: float) -> GPUParticles3D:
	var d: Array = LAYERS[layer]
	var p := GPUParticles3D.new()
	p.name = layer.capitalize()
	p.amount = maxi(8, int(float(d[3]) * scale))
	p.lifetime = d[6]
	p.preprocess = d[6]
	p.local_coords = false
	p.visibility_aabb = AABB(-(d[7] as Vector3) * 1.5, (d[7] as Vector3) * 3.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = d[7]
	var v: Vector3 = d[4]
	m.direction = v.normalized() if v.length() > 0.0 else Vector3.UP
	m.spread = 25.0
	m.initial_velocity_min = v.length() * .6
	m.initial_velocity_max = v.length() * 1.2
	m.gravity = d[5]
	m.turbulence_enabled = true
	m.turbulence_noise_strength = .6
	m.turbulence_noise_scale = 4.0
	m.turbulence_influence_min = .05
	m.turbulence_influence_max = .2
	m.scale_min = .6
	m.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(.15, Color(1, 1, 1, 1))
	fade.add_point(.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	m.color_ramp = ramp
	p.process_material = m
	var quad := QuadMesh.new()
	var stretch: float = d[8]
	quad.size = Vector2(float(d[2]) * stretch, float(d[2]))
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if stretch <= 1.0 else BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = d[0]
	mat.disable_receive_shadows = true
	if float(d[1]) > 0.0:
		mat.emission_enabled = true
		mat.emission = d[0]
		mat.emission_energy_multiplier = 2.0 * float(d[1])
	quad.material = mat
	p.draw_pass_1 = quad
	return p

## Suggested lighting for a world and biome as the planet degrades (0-1).
## Keys: sun_color, sun_energy, ambient_color, fog_color, fog_density, haze_color, saturation.
static func mood(world_id: int, biome: int, progress := 0.0) -> Dictionary:
	var w := clampi(world_id, 0, MOODS.size() - 1)
	var m: Array = MOODS[w]
	var p := clampf(progress, 0.0, 1.0)
	var sun: Color = m[0]
	var fog: Color = m[3]
	if w == 8:
		var biome_fog := [Color("#cfe0f4"), Color("#a8c8f0"), Color("#6a4a52"), Color("#c8b8f0"), Color("#9ad8f0")]
		fog = biome_fog[clampi(biome, 0, 4)]
	elif biome == 2 and w in [0, 4]:
		fog = fog.lightened(.1)
	# Degradation: the sky browns, the sun dims and reddens, dust thickens.
	var dying := Color("#7a5a48")
	return {
		"sun_color": sun.lerp(Color("#ff9a6a"), p * .45),
		"sun_energy": float(m[1]) * (1.0 - p * .3),
		"ambient_color": (m[2] as Color).lerp(dying.darkened(.3), p * .5),
		"fog_color": fog.lerp(dying, p * .6),
		"fog_density": float(m[4]) * (1.0 + p * 3.0),
		"haze_color": fog.lerp(Color("#b07a58"), p),
		"saturation": 1.0 - p * .35,
	}
