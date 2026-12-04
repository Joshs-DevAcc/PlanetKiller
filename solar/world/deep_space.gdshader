shader_type sky;

// Night Observatory sky: an indigo dome with a violet galactic band, silver stars,
// a pale sun and a dark eclipsed planet ringed by a thin corona.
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
	float bright = smoothstep(0.80, 1.0, chance);
	float width = mix(0.034,0.085,bright);
	float spot = exp(-r*r/(width*width));
	// Mostly silver-blue, with the occasional warm or violet star.
	float hue = hash21(tile-155.4);
	vec3 tint = mix(vec3(0.70,0.76,1.0), vec3(1.0,0.86,0.70), smoothstep(0.82,1.0,hue));
	tint = mix(tint, vec3(0.78,0.66,1.0), smoothstep(0.0,0.14,0.14-hue));
	return tint*spot*bright*(0.38+2.1*pow(chance,22.0));
}

void sky() {
	vec3 d = EYEDIR;
	vec3 axis = normalize(vec3(-0.32,0.88,-0.35));
	float zone = dot(d,axis);
	float cloud = haze(d.xy*9.0+d.z*5.1)*0.45 + haze(d.yz*22.0+d.x*9.0)*0.28 + haze(d.xz*46.0+d.y*19.0)*0.16 + haze(d.xy*97.0+d.z*37.2)*0.11;
	float dust = exp(-abs(zone+0.08*(cloud-0.5))*6.0);
	float lane = exp(-abs(zone+0.035+0.185*(cloud-0.5))*34.0);
	// Indigo night with a violet band; a dark dust lane splits it.
	vec3 nebula = mix(vec3(0.020,0.024,0.085),vec3(0.105,0.060,0.180),cloud);
	float gas = pow(cloud,2.0)*dust*(1.0-0.8*lane);
	vec3 result = vec3(0.0045,0.0055,0.020) + vec3(0.006,0.006,0.020)*dust + nebula*gas;
	vec3 w = pow(abs(d),vec3(6));
	w /= w.x+w.y+w.z;
	vec3 field = stars(d.yz/abs(d.x+0.00001),112.0,16.1)*w.x
		+ stars(d.xz/abs(d.y+0.00001),106.0,72.2)*w.y
		+ stars(d.xy/abs(d.z+0.00001),108.0,24.9)*w.z;
	// The galactic band is richer in faint stars.
	field *= 1.0 + 1.4*dust;
	// An eclipsed planet hangs opposite the sun: a black disc that hides the stars,
	// a hairline silver corona and a soft violet glow.
	vec3 eclipse_dir = normalize(vec3(-0.278,-0.653,-0.705));
	float e = acos(clamp(dot(d,eclipse_dir),-1.0,1.0));
	float disc = 0.085;
	float inside = 1.0 - smoothstep(disc-0.0015, disc+0.0015, e);
	float corona = exp(-max(e-disc,0.0)*140.0)*(1.0-inside);
	float glow = exp(-max(e-disc,0.0)*16.0)*(1.0-inside);
	// The corona is brighter on the side facing the sun.
	vec3 sun = normalize(vec3(-0.66,0.65,0.36));
	vec3 side = normalize(d - eclipse_dir*dot(d,eclipse_dir));
	float lit = 0.45 + 0.55*smoothstep(-0.6,0.9,dot(side, normalize(sun - eclipse_dir*dot(sun,eclipse_dir))));
	result = mix(result + field, vec3(0.006,0.006,0.016), inside);
	result += vec3(0.86,0.88,1.0)*corona*1.3*lit + vec3(0.40,0.28,0.85)*glow*0.22;
	// A pale, cool sun with a restrained violet-gold corona.
	float chord = length(d-sun);
	result += vec3(0.80,0.70,1.0)*0.16*exp(-chord*14.0) + vec3(1.0,0.82,0.62)*0.30*exp(-chord*52.0);
	result += vec3(1.6,1.55,1.5)*(1.0-smoothstep(0.015,0.018,chord));
	COLOR = result;
}
