shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// One shared material for every machine beacon. Each instance picks its glyph
// and colour, so a large factory adds no materials and no per-frame scripts.
uniform sampler2D glyphs : source_color, filter_linear_mipmap;
instance uniform float glyph = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float pulse = 0.0;
const float CELLS = 6.0;

void vertex() {
	// Face the camera while keeping the beacon upright on its machine.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 uv = vec2((UV.x + glyph) / CELLS, UV.y);
	vec4 cell = texture(glyphs, uv);
	// Red channel: dark backing disc. Green: the glyph. Blue: the outer ring.
	float beat = 1.0 - pulse * (0.5 + 0.5 * sin(TIME * 7.0));
	vec3 ink = vec3(0.035, 0.05, 0.065);
	vec3 color = mix(ink, tint.rgb * 2.2, cell.g) ;
	color = mix(color, tint.rgb * 1.6, cell.b * (1.0 - cell.g));
	ALBEDO = color;
	ALPHA = max(cell.r * 0.82, max(cell.g, cell.b)) * mix(0.55, 1.0, beat) * tint.a;
}
