shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// UV holds the dominant host and ore IDs from Blocks. CUSTOM0 carries the
// ore color multiplied by its coverage. Decode IDs before interpolation so
// a transition between two minerals cannot turn into a third mineral.
const int GRASS = 1;
const int DIRT = 2;
const int WOOD = 3;
const int LEAVES = 4;
const int STONE = 5;
const int BASALT = 6;
const int COAL = 7;
const int IRON = 8;
const int GOLD = 9;
const int CORE = 12;
const int BASE_FLOOR = 13;
const int MAGMA = 14;
const int STARSTONE = 17;
const int QUARTZ = 22;
const int AMETHYST = 23;
const int HELIODOR = 24;

// A neutral, photographic value map. Sample the source channel values as data
// so the same fissures modulate chalk, basalt and magma under either renderer.
uniform sampler2D cleaved_stone : filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool radial_surface = false;
uniform vec3 planet_center = vec3(0.0);
const float STONE_TILE_METERS = 4.2;
varying vec3 planet_pos;
varying vec3 planet_normal;
varying vec3 host_color;
varying vec4 cover; // grass, leaves, bark, bedrock
varying vec4 deposit;
varying vec3 ore_family; // coal, metal, starstone, each weighted by coverage
varying vec3 crystal_habit; // quartz needles, amethyst clusters, heliodor tablets

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float stone_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 w = fract(p);
	w = w * w * (3.0 - 2.0 * w);
	vec3 e = vec3(1.0, 0.0, 0.0);
	return mix(
		mix(mix(hash3(i), hash3(i + e.xyy), w.x),
			mix(hash3(i + e.yxy), hash3(i + e.xxy), w.x), w.y),
		mix(mix(hash3(i + e.yyx), hash3(i + e.xyx), w.x),
			mix(hash3(i + e.yxx), hash3(i + e.xxx), w.x), w.y),
		w.z);
}

// A seam running through the volume. Width and antialiasing are in periods.
float seam(float phase, float width, float aa) {
	float distance_to_bed = abs(fract(phase + 0.5) - 0.5);
	return 1.0 - smoothstep(max(0.0, width - aa), width + aa, distance_to_bed);
}

float stone_luminance(vec2 uv, vec2 dx, vec2 dy) {
	// Reflect the tile at each edge, including its derivatives for mip selection.
	// This prevents a jump where opposite edges of the image meet.
	vec2 phase = mod(uv, 2.0);
	vec2 reflected = 1.0 - abs(phase - 1.0);
	vec2 direction = 1.0 - 2.0 * step(vec2(1.0), phase);
	vec3 sample_rgb = textureGrad(cleaved_stone, reflected, dx * direction, dy * direction).rgb;
	return dot(sample_rgb, vec3(0.25, 0.58, 0.17));
}

vec3 rock_projection(vec3 p) {
	return vec3(p.x, -p.y + 0.095 * p.x - 0.075 * p.z, p.z) / STONE_TILE_METERS;
}

// Cross-section of a six-sided prism with a point at each end.
float prism_distance(vec3 q, float width, float tip_height) {
	float hex = max(abs(q.z), abs(q.x) * 0.866 + abs(q.z) * 0.5);
	return max(hex * width + max(abs(q.y) - tip_height, 0.0) * 1.45, abs(q.y));
}

void vertex() {
	planet_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet_normal = MODEL_NORMAL_MATRIX * NORMAL;
	vec3 outward = planet_pos - planet_center;
	float upward = radial_surface ? dot(normalize(planet_normal), outward / max(length(outward), 0.001)) : NORMAL.y;
	int host_id = int(UV.x + 0.5);
	int ore_id = int(UV.y + 0.5);
	cover = vec4(0.0);
	host_color = COLOR.rgb;
	if (host_id == GRASS) {
		cover.x = smoothstep(0.42, 0.76, upward);
		host_color = mix(vec3(0.43, 0.375, 0.265), vec3(0.45, 0.51, 0.32), cover.x);
	} else if (host_id == LEAVES) {
		cover.y = 1.0;
		host_color = vec3(0.235, 0.425, 0.335);
	} else if (host_id == WOOD) {
		cover.z = 1.0;
		host_color = vec3(0.39, 0.285, 0.225);
	} else if (host_id == DIRT) {
		// A single dense soil sample can outweigh several grassy corners. Read
		// their blended tint so shallow topsoil melts into the surrounding turf.
		cover.x = smoothstep(-0.145, 0.09, COLOR.g - COLOR.r) * smoothstep(0.42, 0.76, upward);
		host_color = mix(vec3(0.45, 0.375, 0.28), vec3(0.45, 0.51, 0.32), cover.x);
	} else if (host_id == STONE) {
		cover.w = 1.0;
		host_color = vec3(0.555, 0.515, 0.45);
	} else if (host_id == BASALT) {
		cover.w = 1.0;
		host_color = vec3(0.365, 0.375, 0.40);
	} else if (host_id == MAGMA || host_id == CORE) {
		cover.w = 1.0;
		host_color = (host_id == MAGMA) ? vec3(0.445, 0.30, 0.265) : vec3(0.36, 0.19, 0.15);
	} else if (host_id == BASE_FLOOR) {
		host_color = vec3(0.42, 0.415, 0.39);
	}
	// Keep the blended corner tint, including changes to the block palette.
	host_color = mix(host_color, COLOR.rgb, 0.15);
	deposit = CUSTOM0;
	ore_family = vec3(0.0);
	crystal_habit = vec3(0.0);
	if (ore_id == COAL) {
		ore_family.x = deposit.a;
	} else if (ore_id == IRON || ore_id == GOLD) {
		ore_family.y = deposit.a;
	} else if (ore_id == STARSTONE) {
		ore_family.z = deposit.a;
	} else if (ore_id == QUARTZ) {
		crystal_habit.x = deposit.a;
	} else if (ore_id == AMETHYST) {
		crystal_habit.y = deposit.a;
	} else if (ore_id == HELIODOR) {
		crystal_habit.z = deposit.a;
	}
}

void fragment() {
	vec3 p = planet_pos;
	vec3 pixel_x = dFdx(p);
	vec3 pixel_y = dFdy(p);
	float pixel_m = max(length(pixel_x), length(pixel_y));
	float close_detail = 1.0 - smoothstep(0.04, 0.20, pixel_m);
	float broad = stone_noise(p * 0.27);
	float flake = stone_noise(p * vec3(2.1, 2.9, 2.1));
	float grain = stone_noise(p * 12.7) - 0.5;
	vec3 albedo = host_color * (0.87 + 0.22 * broad + 0.07 * flake + 0.08 * grain * close_detail);
	float rough = 0.88;
	float metallic = 0.0;
	float glow = 0.0;
	float relief = (flake - 0.5) * 0.012;

	// Gently folded beds cut continuously across cave walls, ceilings and new digs.
	if (cover.w > 0.005) {
		float bed_height = radial_surface ? length(p - planet_center) : p.y;
		float tilt = 0.57 * bed_height + 0.075 * p.x - 0.115 * p.z;
		float fold_noise = stone_noise(p * vec3(0.14, 0.29, 0.14) + vec3(6.4, 0.0, 3.2));
		float matrix_noise = stone_noise(p * vec3(0.85, 1.35, 0.85) + vec3(3.1, 9.7, 0.6));
		float fold = tilt + fold_noise * 1.95 + (broad - 0.5) * 0.72
			+ (flake - 0.5) * 0.18 + 0.17 * sin(1.23 * bed_height + fold_noise);
		float aa = clamp(pixel_m * 0.8, 0.009, 0.12);
		float layer_strength = smoothstep(0.30, 0.69, matrix_noise + (flake - 0.5) * 0.43);
		float parting = seam(fold, 0.018 + flake * 0.034, aa) * layer_strength;
		float thin_beds = seam(fold * 2.63 + broad * 0.94, 0.032, aa * 2.5) * (1.0 - layer_strength);
		float bed = sin(fold * 6.28318 - 0.6) * 0.5 + 0.5;
		vec3 layers = mix(vec3(0.95, 0.95, 0.97), vec3(1.065, 1.035, 1.0), bed);
		layers *= 1.0 - (parting * 0.17 + thin_beds * 0.065) * close_detail;
		albedo *= mix(vec3(1.0), layers, cover.w);
		float weathered = smoothstep(0.42, 0.80, matrix_noise + (broad - 0.5) * 0.72 + (flake - 0.5) * 0.2);
		float chalk = smoothstep(0.50, 0.80, flake + (grain * 0.19)) * smoothstep(0.4, 0.68, broad);
		albedo *= mix(vec3(1.0), vec3(1.19, 1.065, 0.91), weathered * cover.w);
		albedo = mix(albedo, vec3(0.69, 0.66, 0.58), chalk * 0.27 * cover.w);
		relief += cover.w * (bed * 0.009 - parting * 0.006 - thin_beds * 0.003 + chalk * 0.009);

		vec3 uvw = rock_projection(p);
		vec3 dx = rock_projection(pixel_x);
		vec3 dy = rock_projection(pixel_y);
		vec3 weight = pow(abs(normalize(planet_normal)), vec3(6.0));
		weight /= dot(weight, vec3(1.0));
		float plate = stone_luminance(uvw.zy + vec2(0.19, 0.67), dx.zy, dy.zy) * weight.x
			+ stone_luminance(uvw.xz + vec2(0.72, 0.23), dx.xz, dy.xz) * weight.y
			+ stone_luminance(uvw.xy + vec2(0.41, 0.87), dx.xy, dy.xy) * weight.z;
		// The source's average luminance is 0.52. Multiply about that midpoint
		// so its cleaved edges and facets keep the color of the host rock.
		float cleavage = clamp((plate - 0.52) * 3.1, -0.57, 0.47);
		albedo *= 1.0 + cover.w * cleavage;
		rough -= cover.w * cleavage * 0.12;
		relief += cover.w * (plate - 0.52) * 0.070;
	}

	if (dot(cover.xyz, vec3(1.0)) > 0.005) {
		float organic = stone_noise(p * vec3(6.2, 1.05, 6.2) + broad * 0.6);
		float dry = smoothstep(0.44, 0.77, broad + (flake - 0.5) * 0.23);
		albedo += vec3(0.08, 0.045, -0.012) * dry * cover.x;
		float leaves = smoothstep(0.40, 0.72, organic * 0.67 + flake * 0.33);
		albedo += vec3(0.065, 0.085, 0.038) * (leaves - 0.41) * cover.y * 2.2;
		float bark = smoothstep(0.37, 0.63, organic);
		albedo *= 1.0 + (bark - 0.6) * 0.45 * cover.z;
		relief += (bark * cover.z * 0.018 + leaves * cover.y * 0.012) * close_detail;
	}

	float amount = deposit.a;
	if (amount > 0.008) {
		vec3 ore_color = deposit.rgb / amount;
		vec3 families = clamp(ore_family / amount, vec3(0.0), vec3(1.0));
		float gem_family = max(0.0, 1.0 - families.x - families.y);
		float exposure = smoothstep(0.035, 0.48, amount);
		float aa = clamp(pixel_m * 1.2, 0.015, 0.14);
		float fold = dot(p, vec3(0.58, 1.19, -0.37)) + broad * 1.36 + flake * 0.31 + grain * 0.025;

		// Coal beds are wide, broken and matte. Ductile metals follow slender
		// branching fissures with a paler polished ridge down the center.
		float coal_bed = seam(fold * 0.71 + 0.09, 0.06 + amount * 0.16, aa);
		float coal = coal_bed * exposure * families.x;
		float fissure = seam(fold, 0.024 + amount * (0.03 + 0.11 * flake), aa);
		float branch = seam(fold + 0.16 + 0.38 * flake, 0.042, aa) * smoothstep(0.22, 0.62, flake);
		float metal = max(fissure, branch) * exposure * families.y * smoothstep(0.18, 0.47, flake);
		float ridge = seam(fold, 0.025, aa) * metal;
		albedo = mix(albedo, vec3(0.115, 0.125, 0.139) * (0.78 + flake * 0.48), coal);
		albedo = mix(albedo, ore_color * (0.79 + flake * 0.28), metal);
		albedo = mix(albedo, mix(ore_color, vec3(0.98, 0.88, 0.71), 0.48), ridge * 0.72);
		metallic = metal * 0.60 + coal * 0.07;
		rough = mix(rough, 0.35, metal);
		relief += metal * 0.014 - coal * 0.009;

		// Gem pockets contain irregular, offset octahedra. Their opposing planes
		// catch the lamp as separate facets, including on a freshly opened wall.
		if (gem_family > 0.005) {
			vec3 cell = vec3(dot(p, vec3(2.4, 0.5, 1.1)), dot(p, vec3(-0.65, 2.0, 0.4)),
				dot(p, vec3(-0.95, -0.8, 2.4))) + vec3(broad * 0.61, flake * 0.18, broad * 0.43);
			vec3 cell_id = floor(cell);
			float seed = hash3(cell_id);
			vec3 q = fract(cell) - 0.5;
			q -= (vec3(seed, hash3(cell_id + 7.2), hash3(cell_id + 15.1)) - 0.5) * 0.22;
			float rotation = (seed - 0.5) * 1.3;
			q.xz = mat2(vec2(cos(rotation), sin(rotation)), vec2(-sin(rotation), cos(rotation))) * q.xz;
			float planes = abs(q.x) * 1.35 + abs(q.y) * 0.85 + abs(q.z) * 1.35;
			vec3 habits = clamp(crystal_habit / amount, vec3(0.0), vec3(1.0));
			if (dot(habits, vec3(1.0)) > 0.005) {
				float needle = prism_distance(q, 2.9, 0.20);
				// Twin shorter purple points share a base but lean apart.
				vec3 twin_a = vec3(q.x - 0.11 - q.y * 0.24, q.y + 0.06, q.z);
				vec3 twin_b = vec3(q.x + 0.10 + q.y * 0.18, q.y - 0.05, q.z + 0.02);
				float cluster = min(prism_distance(twin_a, 3.6, 0.06), prism_distance(twin_b * 1.14, 3.8, 0.07));
				float tablet = max(abs(q.y) * 2.5 + abs(q.x) * 0.22, 1.55 * max(abs(q.z), 0.866 * abs(q.x) + 0.5 * abs(q.z)));
				planes = planes * max(0.0, 1.0 - dot(habits, vec3(1.0))) + dot(habits, vec3(needle, cluster, tablet));
			}
			float size = 0.27 + 0.12 * seed + 0.17 * amount;
			float rim = (1.0 - smoothstep(size, size + 0.085, planes)) * exposure * gem_family;
			float crystal = (1.0 - smoothstep(size - aa, size + aa, planes)) * exposure * gem_family;
			float facet = (q.x > 0.0 ? 0.18 : 0.0) + (q.y > 0.0 ? 0.13 : 0.0) + (q.z < 0.0 ? 0.12 : 0.0);
			vec3 mineral = mix(ore_color * (0.59 + flake * 0.22), vec3(0.93, 0.96, 0.96), facet);
			float cloudy_base = 1.0 - smoothstep(-0.30, 0.13, q.y);
			mineral = mix(mineral, vec3(0.89, 0.80, 0.91), habits.y * cloudy_base * 0.57);
			float growth_ring = seam(planes * 7.2 + 0.12 * seed, 0.08, aa * 2.0);
			mineral = mix(mineral, vec3(1.0, 0.81, 0.41), habits.z * growth_ring * 0.68);
			albedo *= 1.0 - 0.19 * rim;
			albedo = mix(albedo, mineral, crystal);
			rough = mix(rough, 0.24, crystal);
			relief += crystal * (0.018 + 0.06 * max(size - planes, 0.0));
			glow = crystal * (0.025 + families.z * 0.24 + habits.z * growth_ring * 0.18);
		}
	}

	// A small surface-gradient bump uses the real view-space normal. This also
	// works on vertical and overhanging faces without UVs or tangent generation.
	vec3 tangent_x = dFdx(VERTEX);
	vec3 tangent_y = dFdy(VERTEX);
	vec3 across = cross(tangent_y, NORMAL);
	vec3 along = cross(NORMAL, tangent_x);
	float area = dot(tangent_x, across);
	vec3 slope = (across * dFdx(relief) + along * dFdy(relief)) * sign(area) / max(abs(area), 0.0000001);
	NORMAL = normalize(NORMAL - slope * close_detail / max(1.0, length(slope) * 2.7));

	// The palette is authored in sRGB. Forward+ expects linear albedo, while
	// Compatibility lights the scene in sRGB.
	albedo = clamp(albedo, vec3(0.0), vec3(1.0));
	ALBEDO = OUTPUT_IS_SRGB ? albedo : pow(albedo, vec3(2.2));
	ROUGHNESS = rough;
	METALLIC = metallic;
	EMISSION = ALBEDO * glow;
}
