shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying flat vec4 mineral;

void vertex() {
	mineral = INSTANCE_CUSTOM;
}

void fragment() {
	float ore = smoothstep(.1,.5,mineral.a);
	float crystal = smoothstep(.6,.9,mineral.a);
	float glint = pow(max(0.0,dot(NORMAL,normalize(vec3(-.52,.57,.63)))),28.0);
	float edge = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),3.0);
	ALBEDO = mineral.rgb;
	METALLIC = .08+.4*ore-.25*crystal;
	ROUGHNESS = .85-ore*.45-crystal*.19;
	EMISSION = mineral.rgb*(.08+ore*.22+crystal*(.36+edge*.8)) + glint*ore*vec3(.97,.83,.6);
}
