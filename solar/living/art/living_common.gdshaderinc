// Shared by living_art.gdshader (solid parts) and living_thin.gdshader (wings,
// sails, leaves). Colour comes from vertex colours painted by mesh_kit.gd.
// Vertex alpha marks glowing paint: 1 = matte, 0 = fully emissive.

uniform float glow_energy = 2.6;
uniform float roughness_base : hint_range(0.0, 1.0) = 0.86;
uniform float mottle_scale = 3.1;

// Per-instance controls. collection.gd sets them with set_instance_shader_parameter,
// so every pooled mesh shares one material.
instance uniform float decay : hint_range(0.0, 1.0) = 0.0;   // planet degradation 0-1
instance uniform float frost : hint_range(0.0, 1.0) = 0.0;   // rime on upward faces
instance uniform float sway : hint_range(0.0, 2.0) = 0.0;    // wind bend for plants
instance uniform float wilt : hint_range(0.0, 1.0) = 0.0;    // droop for dying plants
instance uniform float pulse : hint_range(0.0, 1.0) = 0.0;   // breathing glow
instance uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 v_local_n;
varying vec3 v_world_p;

float lw_hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float lw_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(lw_hash(i), lw_hash(i + vec3(1, 0, 0)), f.x), mix(lw_hash(i + vec3(0, 1, 0)), lw_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(lw_hash(i + vec3(0, 0, 1)), lw_hash(i + vec3(1, 0, 1)), f.x), mix(lw_hash(i + vec3(0, 1, 1)), lw_hash(i + vec3(1, 1, 1)), f.x), f.y),
		f.z);
}

vec3 lw_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Bends geometry by its height above the node origin. Plants are built with
// their root at y = 0, so only the upper parts move.
vec3 lw_bend(vec3 vertex, vec3 origin, float time) {
	float h = max(vertex.y, 0.0);
	float bend = h * h;
	float ph = time * 1.6 + dot(origin, vec3(0.37, 0.21, 0.29));
	vertex.x += (sin(ph) + 0.35 * sin(ph * 2.3)) * sway * bend * 0.045;
	vertex.z += cos(ph * 0.8) * sway * bend * 0.035;
	vertex.y -= wilt * bend * 0.16;
	vertex.xz *= 1.0 + wilt * 0.10 * h;
	return vertex;
}

vec3 lw_albedo(vec4 color, out float up, out float mottle) {
	vec3 base = lw_linear(color.rgb) * tint.rgb;
	mottle = lw_noise(v_world_p * mottle_scale) * 0.6 + lw_noise(v_world_p * mottle_scale * 3.3) * 0.4;
	base *= 0.9 + 0.2 * mottle;
	up = smoothstep(0.2, 0.8, normalize(v_local_n).y);
	base = mix(base, vec3(0.78, 0.87, 0.95), frost * up * (0.55 + 0.45 * mottle));
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(base, vec3(lum) * vec3(0.80, 0.76, 0.73), smoothstep(0.0, 0.85, decay));
	base *= 1.0 - 0.38 * decay * smoothstep(0.58, 0.68, mottle);
	base = mix(base, vec3(0.40, 0.38, 0.37), decay * decay * up * 0.6);
	return base;
}

vec3 lw_emission(vec3 base, float glow_mask, float time) {
	float breathe = 1.0 + pulse * 0.45 * sin(time * 2.2 + v_world_p.x * 0.7 + v_world_p.z * 0.5);
	return base * glow_mask * glow_energy * (1.0 - 0.85 * decay) * breathe;
}
