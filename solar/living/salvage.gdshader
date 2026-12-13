shader_type spatial;
render_mode cull_back, diffuse_burley;
varying vec3 panel;
varying vec3 paint;

float speck(vec3 p) {
	p = fract(p * vec3(.1211,.1093,.1399));
	p += dot(p,p.yxz+19.2);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	panel = VERTEX;
	paint = COLOR.rgb;
}

void fragment() {
	vec2 edge = min(UV,1.0-UV);
	float bevel = 1.0-smoothstep(.009,.033,min(edge.x,edge.y));
	float pit = speck(floor(panel*62.0));
	float soot = speck(floor(panel*7.0));
	float soil = 1.0 - smoothstep(-.05,.73,panel.y);
	float salt = step(.87,pit)*smoothstep(.15,.5,soot);
	vec3 alloy = pow(paint,vec3(2.2));
	vec3 base = mix(alloy,vec3(.145,.071,.04),soil*.56 + salt*.18);
	ALBEDO = mix(base*(.91+.09*soot),vec3(.36,.32,.28),bevel*(.13+.33*pit));
	ROUGHNESS = .63+.18*pit;
	METALLIC = .17*(1.0-soil);
	if (paint.b > .93 && paint.g > .84 && paint.r < .57) {
		EMISSION = alloy * 1.15;
	}
}
