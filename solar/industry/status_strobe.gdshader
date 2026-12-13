shader_type spatial;
render_mode unshaded, shadows_disabled;
// A revolving amber warning lamp. A reflector sweeps around the vertical
// axis while the machine works; the dome glows softly when it is stopped.
instance uniform float spin = 0.0;
varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 dir = normalize(local_position.xz + vec2(1e-4));
	float angle = TIME * 6.0;
	vec2 beam = vec2(cos(angle), sin(angle));
	float sweep = pow(max(0.0, dot(dir, beam)), 6.0) + pow(max(0.0, dot(dir, -beam)), 6.0);
	vec3 amber = vec3(1.0, 0.58, 0.12);
	float glow = mix(0.25, 0.35 + 3.2 * sweep, spin);
	ALBEDO = amber * glow;
	ALPHA = 1.0;
}
