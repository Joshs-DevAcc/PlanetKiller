shader_type spatial;
// Preview of terrain_detail.gdshaderinc on a flat tint, for the art gallery.
#include "res://solar/living/art/terrain_detail.gdshaderinc"

uniform vec4 base : source_color = vec4(0.6, 0.5, 0.4, 1.0);
uniform int world_id = 0;
uniform int biome = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 albedo = base.rgb;
	float rough = 0.9;
	vec3 emission;
	living_detail(albedo, rough, emission, wp, wn, vec3(0.0, 1.0, 0.0), world_id, biome, progress, TIME);
	ALBEDO = albedo;
	ROUGHNESS = rough;
	EMISSION = emission;
}
