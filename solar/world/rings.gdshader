shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

void fragment() {
	float r = UV.y;
	float footprint = fwidth(r);
	float grit = (sin(314.0*r)*sin(137.0*r) + 0.48*sin(721.0*r))*(1.0-smoothstep(0.002,0.014,footprint));
	float edge = smoothstep(0.0,0.055,r)*(1.0-smoothstep(0.94,1.0,r));
	float gap = smoothstep(0.012,0.025+0.45*footprint,abs(r-0.66)) * smoothstep(0.005,0.012+0.35*footprint,abs(r-0.24));
	vec3 pigment = mix(vec3(0.37,0.29,0.33),vec3(0.84,0.67,0.49),0.53+0.23*sin(r*22.0)+grit*0.09);
	ALBEDO = pigment;
	ALPHA = edge*gap*(0.45+0.16*sin(r*43.0)+0.14*grit);
}
