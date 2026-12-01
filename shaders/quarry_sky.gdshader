shader_type sky;

// The pale, banded primary gives the player a landmark when surfacing.
// Rely on a static sky; only the direction the player looks changes.
uniform vec4 zenith : source_color = vec4(0.10, 0.34, 0.61, 1.0);
uniform vec4 horizon : source_color = vec4(0.73, 0.74, 0.69, 1.0);
uniform vec4 ground : source_color = vec4(0.35, 0.31, 0.27, 1.0);

float cloud_hash(vec2 v) {
	uvec2 cell = uvec2(ivec2(v));
	uint h = cell.x * 1597334677u ^ cell.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	return float((h ^ (h >> 13u)) & 65535u) / 65535.0;
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_hash(i), cloud_hash(i + vec2(1.0, 0.0)), f.x),
		mix(cloud_hash(i + vec2(0.0, 1.0)), cloud_hash(i + vec2(1.0)), f.x), f.y);
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 air = mix(horizon.rgb, zenith.rgb, pow(clamp(dir.y, 0.0, 1.0), 0.32));
	air = mix(air, ground.rgb, smoothstep(0.0, 0.42, -dir.y));

	vec3 axis = normalize(vec3(-0.52, 0.34, -1.0));
	vec3 east = normalize(cross(axis, vec3(0.0, 1.0, 0.0)));
	vec3 north = cross(east, axis);
	vec2 disk = vec2(dot(dir, east), dot(dir, north)) / 0.105;
	float radius_sq = dot(disk, disk);
	if (dot(dir, axis) > 0.0 && radius_sq < 1.0) {
		vec3 sphere = vec3(disk, sqrt(1.0 - radius_sq));
		float latitude = dot(sphere, normalize(vec3(0.23, 0.96, 0.15)));
		float bands = sin(latitude * 19.0 + 0.8 * sin(sphere.x * 7.0 + latitude * 4.0));
		float shade = max(0.0, dot(sphere, normalize(vec3(-0.64, 0.46, 0.28))));
		vec3 daylight = mix(horizon.rgb, vec3(1.02, 0.88, 0.70), 0.57 + bands * 0.12);
		air = mix(air, daylight, (1.0 - smoothstep(0.96, 1.0, radius_sq)) * (0.085 + shade * 0.67));
	}
	if (dir.y > 0.04) {
		vec2 sheet = dir.xz / (dir.y + 0.12);
		vec2 wind = mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * sheet;
		wind *= vec2(1.2, 4.1);
		float clouds = 0.62 * cloud_noise(wind) + 0.26 * cloud_noise(wind * 2.37) + 0.12 * cloud_noise(wind * 5.2);
		float veil = smoothstep(0.51, 0.74, clouds) * smoothstep(0.04, 0.20, dir.y);
		air = mix(air, horizon.rgb + vec3(0.08), veil * 0.48);
	}
	if (LIGHT0_ENABLED) {
		float sun_dot = max(0.0, dot(dir, LIGHT0_DIRECTION));
		air += vec3(1.0, 0.76, 0.48) * (0.24 * pow(sun_dot, 24.0) + 2.2 * smoothstep(0.9998, 0.99997, sun_dot));
	}
	COLOR = air;
}
