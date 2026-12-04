shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add, shadows_disabled;

uniform vec4 tint : source_color;
uniform float body_radius = 20.0;
uniform vec3 sun_direction = vec3(-0.78,0.42,0.46);
varying vec3 outward;
void vertex() {
	outward = normalize(VERTEX);
}
void fragment() {
	float incidence = max(0.0,dot(NORMAL,VIEW));
	float limb = smoothstep(0.005,0.155,incidence)*(1.0-smoothstep(0.19,0.50,incidence));
	float far_view = smoothstep(body_radius+3.0,body_radius*2.0,length(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz));
	float daylight = smoothstep(-0.48,0.79,dot(normalize(outward),normalize(sun_direction)));
	ALBEDO = mix(tint.rgb*vec3(.54,.82,1.02),tint.rgb*vec3(1.18,.97,.85),daylight);
	ALPHA = far_view*limb*(0.005+0.115*daylight);
}
