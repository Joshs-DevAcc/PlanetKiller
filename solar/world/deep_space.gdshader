shader_type sky;
uniform vec3 sun_direction = vec3(-0.78,0.42,0.46);

// A direction-space stellar field has no skybox seam, even at the poles.
// Place stars on three perpendicular projection planes, then fade their edges.
float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float haze(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}

vec3 stars(vec2 uv, float density, float layer) {
	vec2 tile = floor(uv*density);
	vec2 sub = fract(uv*density);
	float chance = hash21(tile+layer);
	vec2 centre = vec2(hash21(tile+73.8+layer), hash21(tile+17.3+layer))*0.72+0.14;
	float r = length(sub-centre);
	float bright = smoothstep(0.83, 1.0, chance);
	float width = mix(0.036,0.087,bright);
	float spot = exp(-r*r/(width*width));
	vec3 tint = mix(vec3(0.52,0.67,0.97),vec3(1.0,0.82,0.62),hash21(tile-155.4));
	return tint*spot*bright*(0.35+2.0*pow(chance,22.0));
}
void sky() {
	vec3 d = EYEDIR;
	vec3 axis = normalize(vec3(-0.32,0.88,-0.35));
	float zone = dot(d,axis);
	float cloud = haze(d.xy*9.0+d.z*5.1)*0.45 + haze(d.yz*22.0+d.x*9.0)*0.28 + haze(d.xz*46.0+d.y*19.0)*0.16 + haze(d.xy*97.0+d.z*37.2)*0.11;
	float dust = exp(-abs(zone+0.08*(cloud-0.5))*6.5);
	float lane = exp(-abs(zone+0.035+0.185*(cloud-0.5))*36.0);
	// A split dust lane reads as one continuous galactic arm from either pole.
	float filament = exp(-abs(zone*.87-.075 + .20*(cloud-.5))*19.0);
	float cloud_core = smoothstep(.21,.73,cloud)*dust;
	vec3 gas = mix(vec3(.024,.079,.11),vec3(.27,.12,.075),smoothstep(-.32,.52,d.x+cloud*.4));
	vec3 result = vec3(.0016,.0048,.009) + gas*cloud_core*(1.0-.86*lane)*.54;
	result += vec3(.036,.073,.084)*filament*cloud*cloud;
	vec3 w = pow(abs(d),vec3(6));
	w /= w.x+w.y+w.z;
	result += stars(d.yz/abs(d.x+0.00001),106.0,16.1)*w.x;
	result += stars(d.xz/abs(d.y+0.00001),100.0,72.2)*w.y;
	result += stars(d.xy/abs(d.z+0.00001),102.0,24.9)*w.z;
	vec3 sun = normalize(sun_direction);
	float chord = length(d-sun);
	result += vec3(1.0,0.62,0.33)*(0.24*exp(-chord*15.0)+0.40*exp(-chord*49.0));
	result += vec3(2.6,1.78,.98)*(1.0-smoothstep(0.017,0.020,chord));
	COLOR = result;
}
