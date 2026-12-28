shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// A thin edge in one colour around whoever or whatever matters at the moment: the same shape once more, a little larger,
// from behind. A second, still larger one in dark (next_pass) keeps it readable on snow.

uniform vec4 tint : source_color = vec4(1.0);
uniform float wide = 0.035;

void vertex() {
	VERTEX += NORMAL * wide;
}

void fragment() {
	ALBEDO = tint.rgb;
}
