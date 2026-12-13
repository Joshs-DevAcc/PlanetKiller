// Living Worlds terrain detail layers, for the regional surface shader.
//
//     #include "res://solar/living/art/terrain_detail.gdshaderinc"
//     ...
//     vec3 emission = vec3(0.0);
//     float rough = ROUGHNESS;
//     living_detail(albedo, rough, emission, world_pos, world_normal, planet_up,
//                   world_id, biome, progress, TIME);
//
// world_pos is in metres, world_normal and planet_up are unit vectors (planet_up is
// the outward direction from the planet centre at this point). world_id follows
// system.gd NAMES, biome is 0-2 (Ilyra 0-4) and progress is planet degradation 0-1.
// Every layer is a small change to albedo and roughness, so the existing rock beds,
// veins and ore colours still show. Nothing here reads textures.

float ld_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float ld_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(ld_hash(i), ld_hash(i + vec3(1, 0, 0)), f.x), mix(ld_hash(i + vec3(0, 1, 0)), ld_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(ld_hash(i + vec3(0, 0, 1)), ld_hash(i + vec3(1, 0, 1)), f.x), mix(ld_hash(i + vec3(0, 1, 1)), ld_hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

float ld_fbm(vec3 p) {
	return ld_noise(p) * 0.5 + ld_noise(p * 2.03) * 0.3 + ld_noise(p * 4.1) * 0.2;
}

// Thin bright lines where cell noise changes: cracks, ripples, veins.
float ld_lines(float v, float width) {
	float d = abs(fract(v) - 0.5);
	return 1.0 - smoothstep(0.0, width, d);
}

void living_detail(inout vec3 albedo, inout float roughness, out vec3 emission,
		vec3 world_pos, vec3 n, vec3 up, int world_id, int biome, float progress, float time) {
	emission = vec3(0.0);
	float facing_up = clamp(dot(n, up), 0.0, 1.0);
	float flat_ground = smoothstep(0.55, 0.9, facing_up);
	float steep = 1.0 - smoothstep(0.35, 0.7, facing_up);
	float n1 = ld_fbm(world_pos * 0.9);
	float n2 = ld_fbm(world_pos * 3.7 + 11.0);
	float h = dot(world_pos, up);

	if (world_id == 0) {
		// Vesper: wind ripples on flats, pale salt streaks in canyons, darker desert varnish on cliffs.
		float ripple = ld_lines(dot(world_pos, normalize(vec3(0.8, 0.0, 0.6))) * 2.4 + n1 * 1.5, 0.08);
		albedo = mix(albedo, albedo * 1.12, ripple * flat_ground * 0.5);
		albedo = mix(albedo, vec3(0.86, 0.80, 0.72), smoothstep(0.62, 0.78, n2) * flat_ground * (biome == 1 ? 0.55 : 0.2));
		albedo = mix(albedo, albedo * vec3(0.55, 0.42, 0.36), steep * smoothstep(0.45, 0.7, n1) * 0.6);
	} else if (world_id == 1) {
		// Rime: snow on upward faces, blue ice in hollows, sparkle.
		albedo = mix(albedo, vec3(0.88, 0.94, 0.98), flat_ground * smoothstep(0.3, 0.55, n1));
		albedo = mix(albedo, vec3(0.45, 0.68, 0.82), steep * smoothstep(0.55, 0.75, n2) * 0.5);
		float glint = step(0.985, ld_hash(floor(world_pos * 22.0)));
		emission += vec3(0.7, 0.85, 1.0) * glint * flat_ground * 0.25;
		roughness = mix(roughness, 0.35, flat_ground * 0.4);
	} else if (world_id == 2) {
		// Cinder: cooled lava crust with faint warm cracks; more of them on the vent biome.
		float crack = ld_lines(n1 * 6.0, 0.05) * smoothstep(0.4, 0.6, n2);
		albedo = mix(albedo, albedo * 0.55, crack);
		float heat = crack * (biome == 1 ? 1.0 : 0.35) * (0.7 + 0.3 * sin(time * 0.8 + n1 * 9.0));
		emission += vec3(1.0, 0.35, 0.08) * heat * 0.6;
		albedo = mix(albedo, vec3(0.32, 0.30, 0.31), flat_ground * 0.3);
	} else if (world_id == 3) {
		// Verdance: moss on flats, wet dark soil in the wetland.
		albedo = mix(albedo, vec3(0.30, 0.42, 0.24), flat_ground * smoothstep(0.35, 0.6, n1) * 0.75);
		albedo = mix(albedo, albedo * 0.6, float(biome == 2) * flat_ground * 0.4);
		roughness = mix(roughness, 0.55, float(biome == 2) * flat_ground * 0.5);
	} else if (world_id == 4) {
		// Aurelia: dune ripples and gold sand drifting into hollows.
		float ripple = ld_lines(dot(world_pos, normalize(vec3(0.3, 0.0, 1.0))) * 3.2 + n1 * 2.0, 0.12);
		albedo = mix(albedo, vec3(0.93, 0.80, 0.52), flat_ground * 0.55);
		albedo *= 1.0 - ripple * flat_ground * 0.14;
	} else if (world_id == 5) {
		// Ferrum: rust streaks running down faces, metallic glints on flats.
		float streak = smoothstep(0.55, 0.8, ld_noise(vec3(world_pos.x * 3.0, h * 0.4, world_pos.z * 3.0)));
		albedo = mix(albedo, vec3(0.52, 0.27, 0.15), streak * steep * 0.6);
		roughness = mix(roughness, 0.4, smoothstep(0.7, 0.85, n2) * flat_ground);
	} else if (world_id == 6) {
		// Canopy: dark loam and leaf litter.
		albedo = mix(albedo, vec3(0.22, 0.20, 0.14), flat_ground * 0.6);
		float leaf = step(0.8, ld_hash(floor(world_pos * 9.0)));
		albedo = mix(albedo, vec3(0.55, 0.42, 0.18), leaf * flat_ground * 0.5);
	} else if (world_id == 7) {
		// Obsidia: glassy flows and an ash veneer.
		roughness = mix(roughness, 0.15, steep * smoothstep(0.5, 0.7, n1));
		albedo = mix(albedo, vec3(0.28, 0.26, 0.28), flat_ground * 0.5);
		float vent = ld_lines(n2 * 5.0, 0.04) * float(biome == 2);
		emission += vec3(1.0, 0.3, 0.1) * vent * 0.5;
	} else {
		// Ilyra: per biome.
		if (biome == 0) {
			albedo = mix(albedo, vec3(0.86, 0.90, 0.98), flat_ground * smoothstep(0.3, 0.55, n1));
		} else if (biome == 1) {
			float vein = ld_lines(n1 * 7.0, 0.04);
			emission += vec3(0.55, 0.85, 1.0) * vein * 0.35 * (0.8 + 0.2 * sin(time + n2 * 6.0));
		} else if (biome == 2) {
			float crack = ld_lines(n1 * 6.0, 0.05);
			albedo = mix(albedo, albedo * 0.5, crack);
			emission += vec3(1.0, 0.4, 0.15) * crack * 0.4;
		} else if (biome == 3) {
			albedo = mix(albedo, vec3(0.48, 0.46, 0.72), flat_ground * 0.45);
		} else {
			roughness = mix(roughness, 0.3, flat_ground * 0.5);
			emission += vec3(0.6, 0.9, 1.0) * step(0.99, ld_hash(floor(world_pos * 14.0))) * 0.4;
		}
	}

	// Degradation: fracture networks open, colour drains and ash gathers.
	float fracture = ld_lines(ld_fbm(world_pos * 0.35) * 8.0, 0.03 + 0.05 * progress) * smoothstep(0.2, 0.6, progress);
	albedo = mix(albedo, albedo * 0.35, fracture);
	emission += vec3(1.0, 0.45, 0.15) * fracture * smoothstep(0.75, 1.0, progress) * 0.6;
	float lum = dot(albedo, vec3(0.299, 0.587, 0.114));
	albedo = mix(albedo, vec3(lum) * vec3(0.82, 0.78, 0.75), progress * 0.5);
	albedo = mix(albedo, vec3(0.42, 0.40, 0.39), flat_ground * progress * progress * 0.5);
	emission *= 1.0 - progress * 0.4;
}
