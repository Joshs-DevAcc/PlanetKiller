shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add, shadows_disabled;

uniform vec4 tint : source_color;
uniform float body_radius = 20.0;
varying vec3 outward;
void vertex() {
	outward = normalize(VERTEX);
}
void fragment() {
	float incidence = max(0.0,dot(NORMAL,VIEW));
	float limb = smoothstep(0.005,0.155,incidence)*(1.0-smoothstep(0.19,0.50,incidence));
	float far_view = smoothstep(body_radius+3.0,body_radius*2.0,length(CAMERA_POSITION_WORLD-MODEL_MATRIX[3].xyz));
	float daylight = smoothstep(-0.65,0.65,dot(normalize(outward),normalize(vec3(-0.66,0.65,0.36))));
	// Night Observatory: the planet's own tint blends toward silver-violet, and the
	// night limb keeps a thin ring, as in an eclipse.
	ALBEDO = mix(tint.rgb, vec3(0.78,0.76,1.0), 0.35 + 0.35*(1.0-daylight));
	ALPHA = far_view*limb*(0.02+0.11*daylight);
}
