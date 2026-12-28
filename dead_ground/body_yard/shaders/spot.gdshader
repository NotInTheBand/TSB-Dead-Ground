shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, shadows_disabled;
// A soft round patch. Flat under somebody's feet it is the little shadow that even a covered sky leaves; upright and
// pale it is breath in the cold.

global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(0.05, 0.06, 0.07, 0.6);
instance uniform float torn = 0.0;
instance uniform float seed = 0.0;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float cloud = texture(rubble, UV * 0.4 + seed).g;
	ALBEDO = tint.rgb;
	ALPHA = tint.a * smoothstep(1.0, 0.25, d + torn * (cloud - 0.45) * 1.6);
}
