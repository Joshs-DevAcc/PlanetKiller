shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://solar/living/art/living_common.gdshaderinc"

void vertex() {
	if (sway > 0.0 || wilt > 0.0) {
		VERTEX = lw_bend(VERTEX, MODEL_MATRIX[3].xyz, TIME);
	}
	v_local_n = NORMAL;
	v_world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float up;
	float mottle;
	vec3 base = lw_albedo(COLOR, up, mottle);
	ALBEDO = base;
	ROUGHNESS = clamp(roughness_base + 0.1 * decay - 0.25 * (1.0 - COLOR.a), 0.0, 1.0);
	EMISSION = lw_emission(base, 1.0 - COLOR.a, TIME);
}
