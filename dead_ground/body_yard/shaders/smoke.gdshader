shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
// Thin smoke over a chimney, leaning with the wind. Pale and cold, so that it doesn't look like a light.

global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;
global uniform float clock;
uniform float own = 0.0;

void vertex() {
	// upright, turned to the camera
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	mat4 to = mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * to;
}

void fragment() {
	float up = 1.0 - UV.y;
	vec2 p = vec2(UV.x * 0.13 + own, UV.y * 0.17 + clock * 0.012 + own);
	vec4 r = texture(rubble, p);
	float middle = 0.2 + 0.42 * up * up + (r.r - 0.5) * 0.5 * up;
	float wide = 0.07 + 0.24 * up;
	float a = (1.0 - smoothstep(wide * 0.3, wide, abs(UV.x - middle))) * smoothstep(0.0, 0.05, up) * smoothstep(1.0, 0.35, up);
	a *= smoothstep(0.25, 0.7, r.a * 0.6 + r.b * 0.4);
	ALBEDO = vec3(0.60, 0.67, 0.76);
	ALPHA = a * 0.85;
}
