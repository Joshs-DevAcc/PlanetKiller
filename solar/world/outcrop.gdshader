shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 stone : source_color;
uniform vec4 mineral : source_color;
uniform bool crystal;
uniform sampler2D grain_tex : filter_linear_mipmap, repeat_disable;
varying vec3 p;
varying vec3 normal_local;

void vertex() {
	p = VERTEX;
	normal_local = NORMAL;
}

vec2 mirror_patch(vec2 uv) {
	return 1.0-abs(mod(uv,2.0)-1.0);
}

void fragment() {
	vec3 weight = pow(abs(normalize(normal_local)),vec3(4.0));
	weight /= max(.001,weight.x+weight.y+weight.z);
	vec3 q = p*1.23;
	float grain = dot(weight,vec3(texture(grain_tex,mirror_patch(q.yz)).g,
		texture(grain_tex,mirror_patch(q.zx)).g,texture(grain_tex,mirror_patch(q.xy)).g));
	float height = p.y + p.x*.14 + p.z*.23 + .11*grain;
	float seam = 1.0-smoothstep(.025,.14+fwidth(height),abs(fract(height*1.6)-.4));
	float zoning = smoothstep(.1,.95,p.y);
	if (crystal) {
		// Smoky inclusions at the root dissolve into a clear, brighter tip.
		ALBEDO = mix(stone.rgb*.43,mineral.rgb,.30+.66*zoning)*(.61+.31*grain+.14*seam);
		ROUGHNESS = .18+.13*grain;
		METALLIC = .18;
		EMISSION = mineral.rgb*(.028+.19*zoning*zoning);
	} else {
		ALBEDO = mix(stone.rgb,mineral.rgb,.18*grain+.55*seam)*(.41+.40*grain+.13*zoning);
		ROUGHNESS = .84-.16*grain;
		METALLIC = .06+.17*seam;
	}
}
