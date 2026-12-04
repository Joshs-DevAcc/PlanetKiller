shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float biome;
uniform float reference_radius;
varying vec3 body_position;
varying vec3 body_normal;
varying float metal;
varying float gemstone;
varying vec3 ore_tint;
varying float ore_presence;

// Night Observatory: the same ore palette as body.gd ORE_COLORS, so a seam in the
// rock matches its name, chips and pickups. Index 0 is host stone.
const vec3 ORE[12] = vec3[12](vec3(1.0), vec3(0.643,0.529,0.510), vec3(0.831,0.518,0.337),
	vec3(0.898,0.702,0.773), vec3(0.322,0.541,0.733), vec3(0.518,0.910,0.882),
	vec3(0.925,0.757,0.463), vec3(0.878,0.514,0.792), vec3(0.741,0.812,0.824),
	vec3(1.0,0.714,0.318), vec3(0.831,0.741,0.902), vec3(0.545,1.0,0.933));

float cell_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7)))*43758.5453);
}

vec2 mirrored(vec2 p) {
	return 1.0 - abs(mod(p, 2.0) - 1.0);
}

void vertex() {
	body_position = VERTEX;
	body_normal = NORMAL;
	float id = floor(UV.x + 0.5);
	metal = float(id == 1.0 || id == 2.0 || id == 4.0 || id == 6.0 || id == 8.0 || id == 10.0);
	gemstone = float(id == 3.0 || id == 5.0 || id == 7.0 || id == 9.0 || id == 11.0);
	int slot = int(clamp(id, 0.0, 11.0));
	ore_presence = float(slot > 0);
	ore_tint = ORE[slot];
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
	vec3 glow = vec3(0.0);
	float gloss = 0.0;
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
		pigment = mix(pigment,vec3(0.56,0.64,0.80)*grain,frost*0.74);
		gloss += frost*0.45;
	} else if (biome < 2.5) {
		float cooled = smoothstep(-0.25,0.75,sweep);
		pigment = mix(pigment,vec3(0.049,0.041,0.069)*grain,cooled*0.76);
		float rift = (1.0-smoothstep(0.012,0.067,abs(upland-0.44)))*frequency_fade;
		pigment = mix(pigment,vec3(0.65,0.16,0.045),rift*0.67);
		// Cooling rifts still glow faintly, magenta-orange against black glass.
		glow += vec3(0.85,0.20,0.32)*rift*0.55;
		gloss += cooled*0.35;
	} else if (biome < 3.5) {
		float bands = smoothstep(0.18,0.76,sin(4.2*warp+upland));
		pigment = mix(pigment,vec3(0.04,0.26,0.16)*grain,bands*0.69);
		pigment += vec3(0.09,0.18,0.12)*pow(max(sweep,0.0),6.0);
	} else if (biome < 4.5) {
		float dune = smoothstep(-0.40,0.67,sin(phase*1.4+upland));
		pigment = mix(pigment,vec3(0.52,0.30,0.092)*grain,dune*0.70);
		pigment += vec3(0.18,0.12,0.046)*bed;
	} else if (biome < 5.5) {
		pigment = mix(pigment, vec3(0.26,0.30,0.36)*grain, bed*0.6);
		gloss += bed*0.3;
	} else if (biome < 6.5) {
		float moss = smoothstep(0.30,0.85,aspect)*smoothstep(-0.5,0.45,upland);
		pigment = mix(pigment,vec3(0.10,0.25,0.075)*grain,moss*0.7);
	} else if (biome < 7.5) {
		float fissure = 1.0-smoothstep(0.02,0.09,abs(sweep));
		pigment = mix(pigment, vec3(0.03,0.025,0.045)*grain, 0.45);
		pigment += vec3(0.48,0.085,0.025)*fissure*frequency_fade;
		glow += vec3(0.9,0.22,0.12)*fissure*frequency_fade*0.45;
		gloss += 0.4;
	} else {
		float reef = smoothstep(0.32,0.92,sin(phase*2.0+upland));
		pigment = mix(pigment,vec3(0.17,0.16,0.36)*grain,reef*0.55);
		float filament = (1.0-smoothstep(0.03,0.10,abs(sin(phase*2.0+upland)-0.62)))*frequency_fade;
		glow += vec3(0.45,0.85,1.0)*filament*0.22;
	}
	float vein = (1.0 - smoothstep(0.06,0.28,abs(sin(phase*3.5 + fracture*2.5)))) * frequency_fade;
	float fleck = smoothstep(0.48,0.78,fracture);
	pigment += vec3(0.095,0.052,0.025)*vein*metal + vec3(0.075,0.1,0.12)*fleck*gemstone;
	// Real seams only: the ore id comes from the sampled mineral, so the bright metal
	// and the crystal glints appear exactly where the terrain holds that mineral.
	// Seam emphasis is for the pilot at the rock face. From orbit or across the
	// system it fades, so distant worlds do not break up into coloured pixels.
	float near_view = 1.0 - smoothstep(35.0, 90.0, length(VERTEX));
	float seam = smoothstep(0.35, 0.9, ore_presence)*near_view;
	vec3 ore_lin = pow(ore_tint, vec3(2.2));
	float streak = max(vein, 0.35*smoothstep(0.55,0.85,fracture));
	// Metal seams lighten toward their ore colour with a polished streak; a dark
	// metallic finish would only reflect the night sky and read as a crack.
	pigment = mix(pigment, ore_lin*(0.95 + 0.45*grain) + 0.03, seam*metal*(0.30 + 0.55*streak));
	// Crystals: small facets that catch the light as the view moves.
	vec3 facet_cell = floor(p*7.0);
	vec3 facet = normalize(vec3(cell_hash(facet_cell), cell_hash(facet_cell+3.1), cell_hash(facet_cell+7.7)) - 0.5 + normal*0.8);
	float glint = pow(max(dot(reflect(-VIEW, NORMAL), normalize((VIEW_MATRIX*MODEL_MATRIX*vec4(facet,0.0)).xyz)), 0.0), 24.0);
	// Facets smaller than a pixel would shimmer, so glints fade out with distance.
	float facet_fade = 1.0 - smoothstep(0.25, 0.8, length(fwidth(p*7.0)));
	glint *= step(0.55, cell_hash(facet_cell+1.9))*facet_fade;
	pigment = mix(pigment, ore_lin*0.7, seam*gemstone*0.4*fleck);
	ALBEDO = max(vec3(0.001), pigment);
	ROUGHNESS = clamp(0.94 - 0.14*fracture - 0.32*vein*metal*seam - 0.32*gemstone - 0.45*gloss, 0.16, 1.0);
	METALLIC = 0.025 + vein*metal*0.12 + seam*metal*streak*0.10;
	EMISSION = pigment*gemstone*fleck*0.15 + ore_lin*glint*seam*gemstone*1.6 + glow;
	SPECULAR = 0.32 + 0.2*seam;
	// Starlight rim: a faint silver-violet edge on silhouettes facing the light.
	RIM = 0.12;
	RIM_TINT = 0.55;
}
