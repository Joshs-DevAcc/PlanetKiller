shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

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
	paint = mix(paint,vec3(0.42,0.39,0.30),scratch*UV2.y*0.26);
	paint += vec3(0.034,0.041,0.046)*machined*max(0.0,fine);
	ALBEDO = paint * (1.0 + 0.045 * fine * metallic);
	ROUGHNESS = clamp(UV.y + 0.042 * fine,0.18,0.9);
	METALLIC = metallic;
	EMISSION = paint * (0.10 + lamp * 1.2);
}
