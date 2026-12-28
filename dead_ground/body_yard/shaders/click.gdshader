shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, shadows_disabled, cull_disabled;
// The answer to a click: a ring that closes in, with four points toward its middle. Bright with a dark edge, so that it
// reads on snow and in shade.

instance uniform vec4 tint : source_color = vec4(0.75, 0.88, 1.0, 1.0);
instance uniform float age = 0.0;	// 0 to 1
instance uniform float seed = 0.0;

float band(float off, float half_wide) {
	return 1.0 - smoothstep(half_wide - 0.02, half_wide + 0.02, off);
}

void fragment() {
	vec2 v = UV * 2.0 - 1.0;
	float close = 1.0 - pow(1.0 - age, 2.5);
	float r = mix(0.8, 0.36, close);
	float off = abs(length(v) - r);
	// points: along the four diagonals, from outside to the ring
	vec2 q = abs(v);
	float along = (q.x + q.y) * 0.7071;
	float beside = abs(q.x - q.y) * 0.7071;
	float from = r - 0.06;
	float inside = step(from, along) * step(along, from + 0.26);
	float arrow = beside - (along - from) * 0.55;
	float bright = max(band(off, 0.045), inside * (1.0 - smoothstep(-0.02, 0.02, arrow)));
	bright = max(bright, band(length(v), 0.06));
	float dark = max(band(off, 0.105), step(from - 0.06, along) * step(along, from + 0.32) * (1.0 - smoothstep(0.04, 0.09, arrow)));
	dark = max(dark, band(length(v), 0.12));
	float gone = 1.0 - smoothstep(0.65, 1.0, age);
	ALBEDO = mix(vec3(0.03, 0.045, 0.06), tint.rgb, bright);
	ALPHA = max(bright, dark * 0.8) * gone;
}
