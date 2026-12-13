shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://solar/living/art/terrain_detail.gdshaderinc"

uniform sampler2D stone_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float biome;
uniform float reference_radius;
uniform bool living_provinces = false;
uniform bool regional_biomes = false;
uniform vec3 ridge_axis;
uniform vec4 surface_palette[5];
uniform float extraction_stage = 0.0;
uniform vec3 climate_axis = vec3(0.0,1.0,0.0);
varying vec3 rock_position;
varying vec3 rock_normal;
varying vec3 bedding_view;
varying vec3 ore_color;
varying vec2 ore_type;

vec3 assay_color(float id) {
	if (id < 1.5) return vec3(.46,.24,.16);
	if (id < 2.5) return vec3(.80,.35,.12);
	if (id < 3.5) return vec3(.88,.46,.57);
	if (id < 4.5) return vec3(.12,.35,.65);
	if (id < 5.5) return vec3(.18,.78,.77);
	if (id < 6.5) return vec3(.95,.60,.16);
	if (id < 7.5) return vec3(.83,.29,.67);
	if (id < 8.5) return vec3(.49,.65,.71);
	if (id < 9.5) return vec3(.98,.44,.075);
	if (id < 10.5) return vec3(.64,.46,.82);
	return vec3(.23,.97,.83);
}

void vertex() {
	rock_position = VERTEX;
	rock_normal = NORMAL;
	bedding_view = mat3(MODELVIEW_MATRIX)*normalize(vec3(.12,.69,-.19));
	float id = floor(UV.x + .5);
	ore_type = vec2(float(id > .5 && mod(id,2.0) == 0.0 || id == 1.0),
		float(id >= 3.0 && mod(id,2.0) == 1.0));
	ore_color = assay_color(id) * (ore_type.x + ore_type.y);
}

// Samples follow the density volume continuously when a fresh cross section opens.
vec2 mirror_uv(vec2 p) { return 1.0 - abs(mod(p,2.0) - 1.0); }

float hash3(vec3 cell) {
	cell = fract(cell*vec3(.1031,.11369,.13787));
	cell += dot(cell,cell.zyx+19.19);
	return fract((cell.x+cell.y)*cell.z);
}

float field(vec3 p) {
	vec3 i = floor(p);
	vec3 u = fract(p);
	u = u*u*(3.0-2.0*u);
	return mix(mix(mix(hash3(i),hash3(i+vec3(1,0,0)),u.x),
				   mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),u.x),u.y),
			   mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),u.x),
				   mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),u.x),u.y),u.z);
}

void fragment() {
	vec3 p = rock_position;
	float orbital_view = smoothstep(reference_radius*.72,reference_radius*2.45,length(VERTEX));
	vec3 radial = normalize(p + vec3(.00001));
	vec3 local_normal = normalize(rock_normal);
	vec3 w = pow(abs(local_normal),vec3(4.0));
	w /= max(.001,w.x+w.y+w.z);
	vec3 q = p*.48;
	float grain = texture(stone_tex,mirror_uv(q.yz)).g*w.x
		+ texture(stone_tex,mirror_uv(q.zx)).g*w.y + texture(stone_tex,mirror_uv(q.xy)).g*w.z;
	grain = mix(grain,.49,.67*orbital_view);
	float mass = field(p*.145 + vec3(4.3,1.2,7.8));
	float fault = field(p*.36 + vec3(8.2,3.6,5.4));
	float geology = dot(p,vec3(.12,.69,-.19)) + mass*2.75 + .40*fault + .19*grain;
	float bed_height = fract(geology*.27);
	float bank = smoothstep(.07,.20,bed_height)*(1.0-smoothstep(.26,.48,bed_height));
	float detail = 1.0-smoothstep(.18,.75,fwidth(geology));
	float lamina = .5+.5*sin(geology*11.0+1.6*grain);
	float face = dot(local_normal,radial);
	float crest = smoothstep(.38,.93,face);
	float depth = reference_radius-length(p);
	float exposed = smoothstep(.05,2.2,depth);
	float province = (mass-.5)*1.5 + (fault-.5)*.50;
	vec3 base;
	vec3 light_bed;
	vec3 dark_bed;
	if (biome < .5) {
		base = vec3(.36,.128,.081); light_bed = vec3(.69,.43,.27); dark_bed = vec3(.128,.068,.082);
	} else if (biome < 1.5) {
		base = vec3(.25,.45,.53); light_bed = vec3(.72,.87,.91); dark_bed = vec3(.047,.17,.26);
	} else if (biome < 2.5) {
		base = vec3(.16,.118,.13); light_bed = vec3(.32,.23,.21); dark_bed = vec3(.06,.053,.074);
	} else if (biome < 3.5) {
		base = vec3(.13,.28,.22); light_bed = vec3(.39,.51,.29); dark_bed = vec3(.042,.14,.15);
	} else if (biome < 4.5) {
		base = vec3(.57,.33,.12); light_bed = vec3(.84,.62,.30); dark_bed = vec3(.27,.14,.082);
	} else if (biome < 5.5) {
		base = vec3(.25,.29,.31); light_bed = vec3(.52,.56,.54); dark_bed = vec3(.088,.13,.15);
	} else if (biome < 6.5) {
		base = vec3(.19,.24,.134); light_bed = vec3(.33,.44,.18); dark_bed = vec3(.077,.12,.084);
	} else if (biome < 7.5) {
		base = vec3(.14,.079,.092); light_bed = vec3(.43,.20,.13); dark_bed = vec3(.052,.049,.071);
	} else {
		base = vec3(.27,.21,.36); light_bed = vec3(.42,.46,.64); dark_bed = vec3(.075,.16,.22);
	}
	if (living_provinces) {
		// The same latitude field places the reef vegetation and polar ice blades.
		float latitude = dot(radial,climate_axis)+.14*sin(radial.x*5.0+radial.z*3.0)
			+.21*cos(radial.y*4.2+radial.z*3.8)*sin(radial.x*3.7-radial.z*1.2);
		float ice = smoothstep(.30,.56,latitude + .15*(mass-.5));
		float ember = 1.0-smoothstep(-.50,-.28,latitude + .18*(mass-.5));
		base = mix(mix(vec3(.063,.29,.20),vec3(.30,.089,.057),ember),vec3(.33,.58,.70),ice);
		light_bed = mix(mix(vec3(.31,.54,.26),vec3(.74,.36,.18),ember),vec3(.85,.91,.93),ice);
		dark_bed = mix(mix(vec3(.030,.11,.10),vec3(.078,.055,.080),ember),vec3(.09,.23,.35),ice);
	}
	// Share the actual habitat boundaries, including the grade and rain
	// shadow, with plants, wildlife and the survey. No polar seam.
	float erosion = extraction_stage * .25;
	int region_id = 0;
	if (regional_biomes) {
		float latitude = dot(radial,climate_axis)+.14*sin(radial.x*5.0+radial.z*3.0)
			+.21*cos(radial.y*4.2+radial.z*3.8)*sin(radial.x*3.7-radial.z*1.2);
		float moisture = sin(dot(radial,ridge_axis)*6.2+radial.x*2.3)*cos(radial.y*3.3-radial.z*2.7);
		float climate = latitude + .17*moisture + .055*clamp(-depth,-3.0,3.0);
		float zones = biome > 7.5 ? 5.0 : 3.0;
		float zone = clamp((1.0-climate)*.5*zones-.5,0.0,zones-1.0);
		region_id = int(round(zone));
		int low = int(floor(zone));
		vec3 soil = mix(surface_palette[low].rgb, surface_palette[min(4,low+1)].rgb,
			smoothstep(.26,.74,fract(zone)));
		// The soil thins first on high, wind-exposed ridges. Intact colour
		// remains in hollows; the rock beneath still carries mineral seams.
		float topsoil = smoothstep(.06,.86,crest + .34*(mass-.5) - erosion*.46);
		float patina = (1.0-.81*exposed)*(.35+.65*topsoil)*(1.0-.68*erosion);
		base = mix(base,soil,patina);
		light_bed = mix(light_bed,soil*1.16+vec3(.053),patina*.77);
		dark_bed = mix(dark_bed,soil*.33,patina*.62);
		dark_bed *= 1.0-erosion*.18;
		light_bed *= 1.0+erosion*.14;
	}
	float surface_cap = (1.0-exposed)*crest*(1.0-.75*erosion);
	float terraces = smoothstep(-.39,.33,province);
	vec3 rock = mix(dark_bed,base,.23+.70*terraces);
	float visible_bedding = (.17+.44*(1.0-crest))*(.30+.7*terraces);
	rock = mix(rock,light_bed,bank*visible_bedding*(1.0+erosion*.36) + surface_cap*.12);
	// Weathering follows the bedding on existing surfaces and freshly cut walls.
	float flake = smoothstep(.61,.74,grain + .2*(fault-.5));
	float patina = smoothstep(.11,.34,abs(fault-.54));
	rock = mix(rock,light_bed,flake*patina*detail*.22);
	// Narrow sediment partings lie along the bedding, most visible on cut faces.
	float layer_line = abs(fract(geology*.81 + .10*fault)-.52);
	float parting = (1.0-smoothstep(.016,.08+fwidth(geology),layer_line)) * detail;
	rock *= 1.0-parting*(.09+.23*(1.0-crest));
	float facets = smoothstep(.29,.71,grain);
	rock *= .45 + facets*.41 + detail*(lamina-.5)*(.018+.057*(1.0-crest));
	float mineral = ore_type.x+ore_type.y;
	// A broken fissure breaks into smaller inclusions inside each actual deposit.
	float deposit = fault*.65 + field(p*1.21 + mass*2.7)*.35;
	float seam_line = abs(deposit-.52);
	float seam = (1.0-smoothstep(.017,.055+fwidth(seam_line),seam_line))*smoothstep(.29,.61,grain);
	float vein = 1.0-smoothstep(.01,.029+fwidth(seam_line),seam_line);
	float cut_detail = detail*(1.0-orbital_view);
	float inclusion = smoothstep(.30,.85,mineral)*(.08+.46*seam+.27*vein*cut_detail)
		*mix(1.0,.84,surface_cap)*(1.0-.78*orbital_view);
	vec3 assay = ore_color/max(.001,mineral);
	rock = mix(rock,assay*(.65+.42*grain),inclusion);
	float fleck = smoothstep(.52,.72,grain)*inclusion;
	ALBEDO = rock;
	ROUGHNESS = clamp(.90-.12*grain-.47*inclusion,.27,.94);
	METALLIC = .018+ore_type.x*inclusion*.59;
	// Small reflective faces pick up highlights as the pilot moves past a seam.
	vec3 facet = normalize(NORMAL+.22*vec3(fault-.5,grain-.5,mass-.5));
	float glint = pow(max(0.0,dot(facet,VIEW)),20.0)*flake*cut_detail;
	EMISSION = assay*(fleck*ore_type.y*.29 + inclusion*glint*.54);
	if ((biome > 1.5 && biome < 2.5) || (biome > 6.5 && biome < 7.5)) {
		float fissure = (1.0-smoothstep(.018,.08+fwidth(province),abs(province+.27)))*(1.0-surface_cap)*detail;
		EMISSION += vec3(.47,.075,.019)*fissure;
	}
	if (regional_biomes && orbital_view < .95 && depth < 4.0) {
		vec3 glow;
		vec3 stratum = rock;
		float texture_rough = ROUGHNESS;
		living_detail(stratum,texture_rough,glow,p,local_normal,radial,int(biome),region_id,erosion,TIME);
		float amount = (1.0-orbital_view)*(1.0-smoothstep(2.0,4.0,depth))*(1.0-inclusion);
		ALBEDO = mix(rock,stratum,amount);
		ROUGHNESS = mix(ROUGHNESS,texture_rough,amount);
		EMISSION += glow*amount;
	}
	// Tilt the relief normal across broad sediment beds. Sampling gradients of
	// fine grain at grazing angles produces a crawling checkerboard on ice.
	vec3 across_beds = bedding_view - NORMAL*dot(NORMAL,bedding_view);
	float relief = sin(geology*6.0+fault)*detail*(.034+.058*(1.0-crest));
	NORMAL = normalize(NORMAL - across_beds*relief);
	SPECULAR = .32;
}
