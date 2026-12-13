shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float sway = 0.0;
uniform float gloss = 0.0;
uniform float glow = 0.0;
varying float tips;

void vertex() {
	// Height-weighted bending leaves every root locked to its support.
	tips = smoothstep(.21,.57,VERTEX.y);
	float phase = TIME*1.75+INSTANCE_CUSTOM.x;
	VERTEX.x += tips*sway*(sin(phase)+.4*sin(phase*2.41));
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .81 - gloss*.56;
	SPECULAR = .26+gloss*.50;
	EMISSION = COLOR.rgb*tips*glow;
}
