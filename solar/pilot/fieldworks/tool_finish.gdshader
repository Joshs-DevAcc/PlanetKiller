shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

instance uniform float motor_load : hint_range(0.0,1.0) = 0.0;
// Builds up on cutting heads under sustained load and bleeds away at rest.
instance uniform float heat : hint_range(0.0,1.0) = 0.0;
varying vec3 machining_position;

void vertex() {
	machining_position = VERTEX;
}

void fragment() {
	vec3 p = machining_position;
	// The cut and the brushing follow the component as its spindle turns.
	float track = dot(p,vec3(30.0,190.0,750.0));
	float fine = sin(track) * (1.0 - smoothstep(0.4,2.4,fwidth(track)));
	float metallic = UV.x;
	float lamp = UV2.x;
	vec3 paint = COLOR.rgb;
	float machined = smoothstep(0.52,0.92,metallic);
	float grain = sin(dot(p,vec3(61.2,99.4,307.8)) + sin(p.z*147.0)) * 0.025;
	float scratch = pow(max(0.0,sin(p.x*186.0+p.z*36.0)*cos(p.y*221.0-p.z*57.0)),18.0);
	paint *= 1.0 + grain;
	paint = mix(paint,vec3(0.42,0.39,0.30),scratch*max(UV2.y,0.0)*0.26);
	if (UV2.y < -0.5) {
		vec2 weave = vec2(dot(p.xy,vec2(280.0,-178.0)), p.z*140.0);
		vec2 filtered = 1.0 - smoothstep(vec2(0.45),vec2(2.4),fwidth(weave));
		paint *= 1.0 + 0.10*dot(sin(weave),filtered);
	}
	paint += vec3(0.034,0.041,0.046)*machined*max(0.0,fine);
	// Bevelled edges: where the faceted normal turns, paint chips back to
	// bright steel and bare metal catches a polished highlight. Recesses
	// between parts keep a darker film of rock dust.
	float edge = smoothstep(0.10,0.55,length(fwidth(NORMAL)));
	float chipped = edge * step(0.5,abs(UV2.y)) * step(0.0,UV2.y);
	paint = mix(paint,vec3(0.62,0.62,0.58),chipped*0.55);
	paint *= 1.0 + edge*0.22*machined;
	ALBEDO = paint * (1.0 + 0.045 * fine * metallic);
	ROUGHNESS = clamp(UV.y + 0.042 * fine - edge*0.12*machined - chipped*0.2,0.14,0.9);
	METALLIC = metallic;
	// Each diagnostic bar lights as the drive builds pressure.
	if (lamp > 0.5 && p.z > 0.0) {
		float threshold = clamp((.042 - p.z) * 21.0, 0.0, .78);
		float level = smoothstep(threshold,threshold + .16,motor_load);
		lamp *= .18 + 2.5*level;
	}
	// Heat tint runs from the cutting edge back along the head.
	float glow = heat*heat*smoothstep(-0.20,-0.42,p.z)*machined;
	EMISSION = paint * (0.10 + lamp * 1.2) + vec3(1.0,0.36,0.08)*glow*2.2;
}
