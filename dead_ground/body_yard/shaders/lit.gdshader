shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back;
// Laid over a thing: it lights up as a whole.

uniform vec4 tint : source_color = vec4(0.8, 0.9, 1.0, 0.28);

void vertex() {
	VERTEX += NORMAL * 0.006;
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
