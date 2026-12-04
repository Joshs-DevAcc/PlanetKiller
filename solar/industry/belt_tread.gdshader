shader_type spatial;
render_mode cull_back;

uniform float belt_distance = 0.0;
uniform vec4 rubber : source_color = vec4(0.17,0.21,0.22,1.0);
uniform vec4 rib : source_color = vec4(0.31,0.36,0.36,1.0);
uniform vec4 stencil : source_color = vec4(0.94,0.75,0.46,1.0);

void fragment() {
	// UV.y is distance along the belt in metres, including through an elbow.
	float travel = UV.y - belt_distance;
	float pitch = abs(fract(travel / 0.20 + 0.5) - 0.5);
	float aa = max(fwidth(travel) / 0.20, 0.012);
	float seam = 1.0 - smoothstep(0.02,0.07 + aa,pitch);
	float cleat = 1.0 - smoothstep(0.015,0.05 + aa,abs(pitch - 0.14));
	float side = abs(UV.x - 0.5);
	float chevron = abs(fract((travel + side * 0.51) / 0.80 + 0.5) - 0.5);
	float ink = (1.0 - smoothstep(0.013,0.035 + aa * 0.22,chevron)) * (1.0 - smoothstep(0.26,0.29,side));
	vec3 bed = mix(rubber.rgb,rib.rgb,0.18 + 0.66 * cleat);
	ALBEDO = mix(bed * (1.0 - 0.48 * seam),stencil.rgb,ink * 0.87);
	METALLIC = 0.16;
	ROUGHNESS = 0.79 - 0.16 * cleat;
	SPECULAR = 0.34;
}
