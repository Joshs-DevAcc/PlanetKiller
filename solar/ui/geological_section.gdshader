shader_type canvas_item;
render_mode unshaded;

// Upload density and mineral IDs separately so the mineral map can stay resident.
// Filtering two adjacent slices preserves the surface-net threshold at any zoom.
uniform sampler2D field : filter_linear, repeat_disable;
uniform sampler2D minerals : filter_nearest, repeat_disable;
uniform float side;
uniform float extent;
uniform float world_radius;
uniform vec3 east;
uniform vec3 north;
uniform vec4 ore_ink[12] : source_color;
uniform vec4 bed : source_color;
uniform float pixel_m;

uniform float spacing = 1.0;

vec2 atlas_xy(vec3 q) {
	float cols = ceil(sqrt(side));
	return q.xy + vec2(mod(q.z,cols),floor(q.z/cols))*side;
}

float density_at(vec3 q) {
	vec2 dims = vec2(textureSize(field,0));
	vec3 slice = vec3(q.xy,floor(q.z));
	return mix(texture(field,(atlas_xy(slice)+0.5)/dims).r,
		texture(field,(atlas_xy(slice+vec3(0,0,1))+0.5)/dims).r,fract(q.z));
}

// Mix neighbouring mineral pigments near a sample boundary. The assay still
// resolves to the nearest saved mineral cell, just as the mining tool does.
vec4 pigment(vec3 g) {
	int id = int(255.0*texelFetch(minerals,ivec2(atlas_xy(g)),0).r + 0.5);
	if (id <= 0 || id >= 12) return vec4(0.0);
	float strength = id <= 2 ? .58 : .93;
	return vec4(ore_ink[id].rgb*strength,strength);
}

vec4 mineral(vec3 q) {
	vec3 g = floor(q);
	vec3 t = smoothstep(vec3(.26),vec3(.74),fract(q));
	vec3 x = vec3(1,0,0);
	vec3 y = vec3(0,1,0);
	vec3 z = vec3(0,0,1);
	vec4 lo = mix(mix(pigment(g),pigment(g+x),t.x),mix(pigment(g+y),pigment(g+y+x),t.x),t.y);
	vec4 hi = mix(mix(pigment(g+z),pigment(g+z+x),t.x),mix(pigment(g+z+y),pigment(g+z+y+x),t.x),t.y);
	return mix(lo,hi,t.z);
}

void fragment() {
	vec2 pos = (UV*2.0-1.0)*vec2(1.0,-1.0)*extent;
	vec3 p = pos.x*east + pos.y*north;
	float radius = length(pos);
	float half_grid = (side-1.0)*0.5;
	vec3 q = clamp(p/spacing+half_grid,vec3(0.0),vec3(side-1.001));
	float d = density_at(q);
	if (any(greaterThan(abs(p),vec3(half_grid*spacing)))) { d = 0.0; }
	float edge = smoothstep(.47,.54,d);
	float lip = 1.0-smoothstep(.50,.65,d);
	// Fine strata and five-metre contours keep mineral fields legible at zoom.
	float warp = 0.9*sin(p.x)+0.5*p.y+0.6*sin(1.7*p.z);
	float beds = sin(3.2*radius+warp)*.034+sin(13.5*radius+2.5*warp)*.018;
	vec3 rock = mix(vec3(.15,.27,.30),bed.rgb,.16+.38*radius/world_radius)+beds;
	vec4 vein = mineral(q);
	rock = rock*(1.0-vein.a)+vein.rgb;
	rock = mix(rock,vec3(.83,.96,.89),lip*.8);
	float iso = abs(fract(radius/5.0+0.5)-0.5)*5.0;
	float grid = 1.0-smoothstep(0.0,pixel_m*1.2,iso);
	rock = mix(rock,vec3(.96,.92,.82),grid*.22);
	rock *= 1.0-.25*clamp(fwidth(vein.a)*3.0,0.0,1.0);
	vec3 air = mix(vec3(.021,.063,.091),vec3(.080,.17,.195),grid);
	float mask = 1.0-smoothstep(extent-1.5*pixel_m,extent,radius);
	COLOR = vec4(mix(air,rock,edge),mask*.97);
}
