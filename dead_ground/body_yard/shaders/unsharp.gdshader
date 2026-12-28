shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Lies over the whole picture and takes the sharpness from whatever isn't in sight: remembered, not looked at.

#include "sight.gdshaderinc"

uniform sampler2D picture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float z = texture(depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, z) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, z);
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 at = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float live = sight_live(at.xz, 0.9);
	float off = (1.0 - smoothstep(0.0, 0.7, live)) * min(sight_how.z, 1.0);
	if (off < 0.02) {
		discard;
	}
	vec2 px = 1.6 / VIEWPORT_SIZE * (VIEWPORT_SIZE.y / 720.0);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 1.0472 + 0.4;
		c += textureLod(picture, SCREEN_UV + vec2(cos(a), sin(a)) * px, 0.7).rgb;
	}
	ALBEDO = c / 6.0;
	ALPHA = off;
}
