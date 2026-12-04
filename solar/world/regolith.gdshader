shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float biome;
uniform float reference_radius;
varying vec3 body_position;
varying vec3 body_normal;
varying float metal;
varying float gemstone;

vec2 mirrored(vec2 p) {
	return 1.0 - abs(mod(p, 2.0) - 1.0);
}

void vertex() {
	body_position = VERTEX;
	body_normal = NORMAL;
	float id = floor(UV.x + 0.5);
	metal = float(id == 1.0 || id == 2.0 || id == 4.0 || id == 6.0 || id == 8.0 || id == 10.0);
	gemstone = float(id == 3.0 || id == 5.0 || id == 7.0 || id == 9.0 || id == 11.0);
}

void fragment() {
	vec3 p = body_position;
	vec3 radial = normalize(p + vec3(0.0001));
	vec3 normal = normalize(body_normal);
	vec3 weights = pow(abs(normal), vec3(4.0));
	weights /= max(0.001, weights.x + weights.y + weights.z);
	vec3 q = p / 3.7;
	vec3 sample_rgb = texture(stone_tex, mirrored(q.yz)).rgb * weights.x
		+ texture(stone_tex, mirrored(q.xz)).rgb * weights.y
		+ texture(stone_tex, mirrored(q.xy)).rgb * weights.z;
	float fracture = dot(sample_rgb, vec3(0.26, 0.51, 0.23));
	// A local rock-height field perturbs the rendered normal at player scale.
	// Derivatives of view-space position keep relief stable on all six sides.
	vec3 rx = cross(dFdy(VERTEX), NORMAL);
	vec3 ry = cross(NORMAL, dFdx(VERTEX));
	float det = dot(dFdx(VERTEX),rx);
	float stone_height = fracture*0.042;
	vec3 relief = abs(det)*NORMAL - sign(det)*(rx*dFdx(stone_height)+ry*dFdy(stone_height));
	if (dot(relief,relief)>0.0000000001) {
		NORMAL = normalize(relief);
	}
	float warp = sin(p.z * 0.38 + p.x * 0.24) + 0.38 * sin(p.x * 0.94 - p.y * 0.65);
	float phase = (length(p) - reference_radius) * 1.10 + dot(p, vec3(0.05,0.16,0.08)) + warp;
	float frequency_fade = 1.0 - smoothstep(0.13, 0.55, fwidth(phase));
	float bed = smoothstep(0.47, 0.76, sin(phase * 4.0)) * frequency_fade;
	float aspect = dot(normal, radial);
	vec3 pigment = pow(COLOR.rgb, vec3(1.78)) * 0.74;
	float grain = clamp((fracture-0.42)*3.2+0.82,0.37,1.41);
	pigment *= grain + 0.12 * bed;
	// Three geological masks span the whole globe and continue through cuts.
	float sweep = sin(p.x * 0.32 + p.y * 0.20 + sin(p.z * 0.28)*1.7 + fracture*0.8);
	float upland = sin(radial.x*6.1 + radial.y*4.7 + sin(radial.z*8.1 + radial.y*3.0)*0.96)
		+ 0.27*sin(p.y*0.83+p.z*0.43+warp);
	if (biome < 0.5) {
		float pale = smoothstep(0.59, 0.91, sweep);
		float basalt = smoothstep(0.07,0.73,upland);
		float rim = smoothstep(0.70,0.82,upland)*(1.0-smoothstep(0.83,0.96,upland));
		pigment = mix(pigment, vec3(0.28,0.118,0.057)*grain, pale*0.49);
		pigment = mix(pigment, vec3(0.089,0.057,0.065)*grain, basalt*0.76);
		pigment += vec3(0.14,0.096,0.063)*rim*grain;
	} else if (biome < 1.5) {
		float frost = smoothstep(0.3,0.8,aspect) * smoothstep(-0.15,0.81,sweep);
		pigment = mix(pigment,vec3(0.055,0.14,0.184)*grain,smoothstep(-0.21,0.65,upland)*0.73);
		pigment = mix(pigment,vec3(0.49,0.60,0.70)*grain,frost*0.72);
	} else if (biome < 2.5) {
		float cooled = smoothstep(-0.25,0.75,sweep);
		pigment = mix(pigment,vec3(0.049,0.041,0.069)*grain,cooled*0.76);
		float rift = (1.0-smoothstep(0.012,0.067,abs(upland-0.44)))*frequency_fade;
		pigment = mix(pigment,vec3(0.65,0.16,0.045),rift*0.67);
	} else if (biome < 3.5) {
		float bands = smoothstep(0.18,0.76,sin(4.2*warp+upland));
		pigment = mix(pigment,vec3(0.04,0.26,0.16)*grain,bands*0.69);
		pigment += vec3(0.09,0.18,0.12)*pow(max(sweep,0.0),6.0);
	} else if (biome < 4.5) {
		float dune = smoothstep(-0.40,0.67,sin(phase*1.4+upland));
		pigment = mix(pigment,vec3(0.52,0.30,0.092)*grain,dune*0.70);
		pigment += vec3(0.18,0.12,0.046)*bed;
	} else if (biome < 5.5) {
		pigment = mix(pigment, vec3(0.24,0.29,0.33)*grain, bed*0.55);
	} else if (biome < 6.5) {
		float moss = smoothstep(0.30,0.85,aspect)*smoothstep(-0.5,0.45,upland);
		pigment = mix(pigment,vec3(0.10,0.25,0.075)*grain,moss*0.7);
	} else if (biome < 7.5) {
		float fissure = 1.0-smoothstep(0.02,0.09,abs(sweep));
		pigment += vec3(0.48,0.085,0.025)*fissure*frequency_fade;
	} else {
		float reef = smoothstep(0.32,0.92,sin(phase*2.0+upland));
		pigment = mix(pigment,vec3(0.085,0.30,0.32)*grain,reef*0.58);
	}
	float vein = (1.0 - smoothstep(0.06,0.28,abs(sin(phase*3.5 + fracture*2.5)))) * frequency_fade;
	float fleck = smoothstep(0.48,0.78,fracture);
	pigment += vec3(0.095,0.052,0.025)*vein*metal + vec3(0.075,0.1,0.12)*fleck*gemstone;
	ALBEDO = max(vec3(0.001), pigment);
	ROUGHNESS = clamp(0.94 - 0.14*fracture - 0.27*vein*metal - 0.32*gemstone, 0.3, 1.0);
	METALLIC = 0.025 + vein*metal*0.21;
	EMISSION = pigment*gemstone*fleck*0.15;
	SPECULAR = 0.32;
}
