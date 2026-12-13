shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 paint : source_color;
uniform float metalness;
uniform float base_roughness;
uniform bool deck_plate;
uniform bool photovoltaic;
varying vec3 panel_position;
varying vec3 panel_normal;

void vertex() {
	panel_position = VERTEX;
	panel_normal = NORMAL;
}

void fragment() {
	vec3 p = panel_position;
	vec3 n = abs(panel_normal);
	vec2 uv = n.z > n.x ? p.xy : p.zy;
	if (n.y > n.z && n.y > n.x) uv = p.xz;
	vec2 edge = vec2(.5) - abs(uv);
	float filter_width = max(fwidth(uv.x), fwidth(uv.y));
	float clear = 1.0 - smoothstep(.004,.025,filter_width);
	float brushed = sin((uv.x*.11+uv.y)*410.0)*.018*clear;
	float bevel = smoothstep(.46,.496,max(abs(uv.x),abs(uv.y)));
	vec3 color = paint.rgb*(1.0+brushed+.16*bevel);
	float bare = 0.0;
	if (deck_plate && n.y > .92) {
		// Rolled treads, recessed edge and countersunk screws on each physical plate.
		float margin = min(edge.x,edge.y);
		float groove = 1.0-smoothstep(.003,.009+filter_width,abs(margin-.035));
		vec2 tread = abs(fract(vec2(uv.x*19.+uv.y*8.,uv.x*19.-uv.y*8.))-.5);
		float ridges = 1.0-smoothstep(.035,.14,min(tread.x,tread.y));
		float fixing = 1.0-smoothstep(.012,.018+filter_width,length(edge-vec2(.078)));
		color *= 1.0-.35*groove-.45*fixing;
		color += paint.rgb*clear*step(.09,margin)*ridges*.12;
		bare = max(bevel,fixing)*.18;
	}
	if (photovoltaic && n.y > .9) {
		vec2 cell = abs(fract((uv+.5)*vec2(4.,8.))-.5);
		float gap = smoothstep(.455,.485,max(cell.x,cell.y))*clear;
		color = mix(color,vec3(.043,.072,.085),gap*.82);
	}
	ALBEDO = color;
	ROUGHNESS = clamp(base_roughness+brushed-bare,.26,.98);
	METALLIC = clamp(metalness+bare,0.,1.);
}
