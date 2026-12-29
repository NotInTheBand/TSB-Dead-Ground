shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// A soft ring on the ground around somebody's feet. It lies on whatever ground is there, also on a slope, and has no hard
// edge on either side. Drawn on a flat box, whose place and turn it takes.

uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 1.0;
uniform float round_at = 0.6;	// metres to the middle of the ring
uniform float soft = 0.075;		// metres in which it fades to both sides
uniform float point = 0.0;		// how far its tip reaches toward x
uniform float within = 0.0;		// how much light lies inside of it
uniform float dark = 0.0;		// a soft shade around it, for snow in the light
uniform float through = 0.0;	// how much of it is still seen behind a wall
uniform sampler2D deep : hint_depth_texture, filter_nearest, repeat_disable;

varying mat4 own;
varying vec3 on_box;

void vertex() {
	own = inverse(MODEL_MATRIX);
	on_box = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ring(vec2 p, float least) {
	float off = length(p) - round_at;
	float s = max(soft, least);
	float line = exp(-off * off / (s * s));
	float shade = exp(-off * off / (s * s * 6.0));
	float inside = within * smoothstep(0.1, -round_at, off) * 0.5 + within * exp(-max(off, 0.0) / 0.12) * 0.5;
	if (point > 0.0) {
		float out_there = p.x - round_at;
		float side = 0.17 * (1.0 - out_there / point) - abs(p.y);
		float tip = smoothstep(-s * 0.7, s * 0.7, side) * smoothstep(-s, 0.0, out_there);
		line = max(line, tip);
		shade = max(shade, smoothstep(-s * 2.5, 0.0, side) * smoothstep(-s, 0.0, out_there));
	}
	return vec2(max(line, inside), shade);
}

void fragment() {
	float z = textureLod(deep, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
#else
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
#endif
	vec3 p = (own * INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float metre = 2.0 * (PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : -VERTEX.z) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);	// that a pixel covers
	vec2 a = ring(p.xz, metre * 1.6) * (1.0 - smoothstep(0.22, 0.42, abs(p.y)));
	bool is_leg = p.y > 0.12 && length(p.xz) < 0.5;		// whoever stands in it isn't painted
	if (is_leg) {
		a = vec2(0.0);
	} else if (through > 0.0 && p.y > 0.42) {
		vec3 way = (own * INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec3 from = (own * vec4(on_box, 1.0)).xyz;
		vec2 flat_at = (from - way * (from.y / way.y)).xz;
		a = max(a, vec2(ring(flat_at, metre * 1.6).x * through, 0.0));
	}
	float light = a.x * tint.a;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	light = pow(light, 1.25);		// there colours are mixed as light, and it would fade too late
#endif
	float shade = a.y * dark * (1.0 - light);
	ALPHA = (light + shade) * strength;
	ALBEDO = mix(vec3(0.004, 0.007, 0.011), tint.rgb, light / max(light + shade, 0.001));
}
