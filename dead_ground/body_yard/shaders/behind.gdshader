shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 173;
// Whoever the player leads shines softly through walls, fences and houses, in the colour of their ring. Nothing of it is
// seen while they stand free: it asks at three heights of the body whether something nearer to the camera covers them.
// Each point of the window takes it once, so it adds up nowhere. Only for one's own people: anybody else would be given away.

uniform vec4 colour : source_color = vec4(1.0);
uniform float much = 0.0;
uniform float wide = 0.0;		// metres it reaches beyond the body, for its soft edge
uniform float tall = 1.0;		// 0.2 for somebody who lies
uniform vec3 foot;				// where they stand
uniform sampler2D deep : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	VERTEX += NORMAL * wide / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

float depth_at(vec2 uv, mat4 back) {
	float z = textureLod(deep, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 v = back * vec4(vec3(uv, z) * 2.0 - 1.0, 1.0);
#else
	vec4 v = back * vec4(uv * 2.0 - 1.0, z, 1.0);
#endif
	return -v.z / v.w;
}

float covered(float high, mat4 view, mat4 lens, mat4 back) {
	vec4 v = view * vec4(foot + vec3(0.0, high * tall, 0.0), 1.0);
	vec4 p = lens * v;
	return smoothstep(0.45, 0.8, -v.z - depth_at(clamp(p.xy / p.w * 0.5 + 0.5, 0.0, 1.0), back));
}

void fragment() {
	// a crate before the legs is nothing, a wall up to the chest is
	float hidden = covered(0.4, VIEW_MATRIX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) + covered(1.0, VIEW_MATRIX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) + covered(1.6, VIEW_MATRIX, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	float a = smoothstep(1.0, 2.0, hidden) * smoothstep(0.3, 0.55, -VERTEX.z - depth_at(SCREEN_UV, INV_PROJECTION_MATRIX));
	if (a < 0.01) {
		discard;
	}
	ALBEDO = colour.rgb;
	ALPHA = a * much;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALPHA = pow(ALPHA, 1.25);
#endif
}
