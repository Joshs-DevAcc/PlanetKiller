shader_type spatial;
// The sphere is the actual dig volume. A survey line marks its intersection
// with the tangent plane at the ray hit; a fine rim remains on uneven ground.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 chalk : source_color = vec4(1.0, 0.81, 0.47, 1.0);
uniform vec3 surface_normal = vec3(0.0, 1.0, 0.0);
uniform float surface_offset = 0.35;
uniform float mining : hint_range(0.0, 1.0) = 0.0;
varying vec3 shell_position;

void vertex() {
	shell_position = VERTEX;
}

void fragment() {
	vec3 p = normalize(shell_position);
	float plane = dot(p, surface_normal) - surface_offset - 0.018;
	float aa = clamp(fwidth(plane), 0.001, 0.04);
	float line = 1.0 - smoothstep(0.006, 0.006 + aa, abs(plane));
	vec3 reference = abs(surface_normal.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 u = normalize(cross(surface_normal, reference));
	vec3 v = cross(surface_normal, u);
	float angle = atan(dot(p, v), dot(p, u));
	float idle_ticks = smoothstep(0.85, 0.94, cos(4.0 * angle));
	float active_dashes = smoothstep(-0.1, 0.25, cos(12.0 * angle));
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = 1.0 - smoothstep(0.02, 0.13, facing);
	ALBEDO = chalk.rgb;
	float ink = mix(0.15 * idle_ticks, mix(0.08, 0.68, active_dashes), mining);
	ALPHA = max(line * ink, rim * active_dashes * mining * 0.17);
}
