shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, shadows_disabled, cull_disabled;
// A noise that was heard: rings that spread at a rough place, so the edge is wide and broken.

global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(0.9, 0.85, 0.7, 1.0);
instance uniform float age = 0.0;	// 0 to 1
instance uniform float seed = 0.0;

void fragment() {
	vec2 v = UV * 2.0 - 1.0;
	float d = length(v);
	float torn = texture(rubble, vec2(atan(v.y, v.x) * 0.16 + seed, seed)).r;
	float a = 0.0;
	for (int i = 0; i < 3; i++) {
		float at = age * 1.25 - float(i) * 0.16;
		if (at > 0.0) {
			a += smoothstep(0.045, 0.0, abs(d - at)) * (1.0 - at) * (1.0 - float(i) * 0.25);
		}
	}
	a *= smoothstep(0.25, 0.6, torn + 0.15) * (1.0 - age);
	ALBEDO = tint.rgb;
	ALPHA = clamp(a, 0.0, 1.0) * tint.a;
}
