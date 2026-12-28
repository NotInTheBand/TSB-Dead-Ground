shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// A thin edge in one colour around whoever matters at the moment: the same shape once more, a little larger, from behind.

uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	VERTEX += NORMAL * 0.035;
}

void fragment() {
	ALBEDO = tint.rgb;
}
