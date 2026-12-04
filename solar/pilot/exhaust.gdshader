shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

void fragment() {
	// UV.y runs from the downstream tip back to the fixed nozzle lip.
	float throat = clamp(UV.y, 0.0, 1.0);
	float travel = 1.0 - throat;
	float swirl = 6.283185 * UV.x;
	float filaments = 0.5 + 0.5*cos(swirl*5.0 + travel*12.0 - TIME*8.0);
	float cells = 0.5 + 0.5*cos(travel*28.0 - TIME*16.0 + 0.48*sin(swirl*3.0));
	float heat = 0.74*throat*throat + 0.26*cells*throat;
	vec3 flame = mix(vec3(0.07,0.38,0.84),vec3(0.59,1.0,0.89),heat);
	ALBEDO = flame * (0.72 + 1.52*heat);
	ALPHA = smoothstep(0.0,0.58,throat) * (0.34 + 0.35*filaments + 0.27*heat);
}
