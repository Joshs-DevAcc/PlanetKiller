shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color;
uniform float air_density = 1.0;
uniform float body_radius;
uniform float shell_radius;
uniform vec3 sun_direction;
uniform sampler2D cloud_field : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover;
uniform float drift_phase;
uniform bool polar_lights;
varying vec3 local_point;

void vertex() {
	local_point = VERTEX;
}

// A slow zonal wind stretches the condensed layers into wavy striations.
float weather(vec3 n) {
	float angle = drift_phase + TIME*(6.2831853/720.0) + .37*sin(n.y*4.2 + .7*n.x);
	vec2 rotated = mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle))) * n.xz;
	vec2 uv = vec2(.64*rotated.x+.32*rotated.y,.14*rotated.y+.89*n.y);
	uv += vec2(.024*sin(11.0*n.y + rotated.x*3.0),.046*sin(rotated.x*6.1 + rotated.y*3.4));
	uv += vec2(drift_phase*.73,drift_phase*.29);
	vec2 warp = vec2(texture(cloud_field,uv*.47).r,texture(cloud_field,uv*.53+.35).r)-.5;
	uv += warp*.19;
	float mass = texture(cloud_field,uv).r;
	float wisps = texture(cloud_field,uv*vec2(2.6,3.5)+vec2(TIME/450.0,0.0)).r;
	return smoothstep(.52,.77,mix(mass,wisps,.29)+.11*(cloud_cover-.5));
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	float distance_to_center = length(eye);
	bool airborne = distance_to_center > shell_radius;
	if (FRONT_FACING != airborne) discard;
	vec3 n = normalize(local_point);
	vec3 ray = normalize(local_point-eye);
	float sun_altitude = dot(n,sun_direction);
	float lit = smoothstep(-.35,.55,sun_altitude);
	float dawn = 1.0 - smoothstep(.01,.48,abs(sun_altitude));
	float wind = weather(n);
	float crossing = smoothstep(.04,1.7,abs(distance_to_center-shell_radius));
	vec3 upper = mix(vec3(.11,.32,.62),tint.rgb,.21);
	vec3 horizon = mix(upper, tint.rgb, .56);
	float cover;
	vec3 color;
	if (airborne) {
		// Closest approach to the planet gives the optical depth along
		// each ray. There is no bright rim at the artificial mesh edge.
		float altitude = (length(cross(eye,ray))-body_radius)/6.0;
		float rim = exp(-abs(altitude-.13)*4.95);
		float fade = 1.0-smoothstep(.29,.82,altitude);
		float haze = (.012+rim*.48)*fade;
		float clouds = wind*cloud_cover*.39*(1.0-smoothstep(.14,.60,altitude));
		cover = (haze+clouds)*(.38+.62*lit);
		color = mix(horizon,vec3(.85,.92,1.0),wind*.53);
		color *= .25+.94*lit;
		color += tint.rgb*dawn*.36;
	} else {
		// At the surface, the back of this same shell frames the terrain.
		// Normal depth testing keeps both the haze and its clouds behind rock.
		float elevation = dot(ray,normalize(eye+vec3(.0001)));
		float low = 1.0-smoothstep(-.52,.33,elevation);
		cover = (.14+.48*low+.23*wind)*(.55+.45*lit);
		color = mix(upper*.25,horizon*.46,low)*(.12+.88*lit);
		color += vec3(.68,.74,.85)*wind*cloud_cover*(.045+.30*lit);
		color += tint.rgb*dawn*(.025+.34*low);
	}
	if (polar_lights) {
		float curtain = abs(n.y)-.76-.048*sin(n.x*11.0+TIME*(6.2831853/40.0))-.036*sin(n.z*19.0);
		float aurora = exp(-abs(curtain)*19.0)*(.49+.25*sin(n.x*77.0+n.z*61.0+TIME*(6.2831853/16.0))+.23*sin(n.x*21.0+n.z*33.0+TIME*(6.2831853/24.0)));
		aurora *= (1.0-lit)*smoothstep(.03,.34,abs(dot(n,ray)));
		color += vec3(.045,.88,.61)*aurora;
		cover += aurora*.47;
	}
	ALBEDO = color;
	ALPHA = air_density*clamp(cover*crossing,0.0,.88);
}
