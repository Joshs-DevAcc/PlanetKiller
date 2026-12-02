shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

void fragment() {
	// Cylinder side UVs run from the narrow downstream tip to the hot nozzle.
	float heat = smoothstep(0.0, 0.78, UV.y);
	float ripple = 0.72 + 0.28 * sin(UV.y * 31.0 - TIME * 22.0);
	vec3 flame = mix(vec3(0.12, 0.47, 0.93), vec3(0.76, 1.0, 0.91), heat * heat);
	ALBEDO = flame * (1.1 + heat);
	ALPHA = heat * ripple * 0.81;
}
