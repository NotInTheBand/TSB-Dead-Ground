shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, depth_draw_never;
// One's own noise: a thin line on the ground that runs out as far as it was heard.

instance uniform vec4 tint : source_color = vec4(0.44, 0.69, 1.0, 1.0);
instance uniform float age = 0.0;	// 0 to 1
instance uniform float far = 6.0;	// metres to the edge of the plane

void fragment() {
	float d = length(UV * 2.0 - 1.0) * far;
	float at = (1.0 - pow(1.0 - age, 2.0)) * (far - 0.4);
	float wide = 0.1 / far + fwidth(d) * 0.75;
	float line = smoothstep(wide * 2.0, wide, abs(d - at));
	float trail = 0.16 * smoothstep(at - 1.8, at, d) * step(d, at);
	ALBEDO = tint.rgb;
	ALPHA = (line + trail) * tint.a * smoothstep(1.0, 0.55, age);
}
