// Shades everything outside of the person's sight, over the finished picture of the world. `rays` has 1 / distance to
// the first thing in the way, all around.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D rays : filter_linear, repeat_enable;
uniform vec4 me;		// place x and z, facing, how wide
uniform vec4 how;		// far, near, height of the ground there

const float ROUND = 6.28318530718;
const float SLACK = 0.55;		// so far behind the first hit is still shown, or one would see no wall

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float open_to(float a, float d) {
	float open = 0.0;
	for (int i = -1; i <= 1; i++) {
		float far = 1.0 / max(texture(rays, vec2((a + float(i) * 0.008) / ROUND, 0.5)).r, 0.001) + SLACK;
		open += 1.0 - smoothstep(far, far + 0.3 + d * 0.012, d);
	}
	return open / 3.0;
}

void fragment() {
	float deep = texture(depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, deep) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, deep);
#endif
	vec4 at = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 p = (INV_VIEW_MATRIX * vec4(at.xyz / at.w, 1.0)).xyz;
	vec2 v = p.xz - me.xy;
	float d = max(length(v), 0.01);
	float a = atan(v.y, v.x);
	float off = abs(mod(a - me.z + ROUND * 3.5, ROUND) - ROUND * 0.5);
	float cone = 1.0 - smoothstep(me.w * 0.5 - 0.07, me.w * 0.5 + 0.05, off);
	cone *= 1.0 - smoothstep(how.x * 0.85, how.x, d);
	float live = max(cone, 1.0 - smoothstep(how.y * 0.72, how.y, d));
	live *= open_to(a, d);
	vec3 sharp = textureLod(screen, SCREEN_UV, 0.0).rgb;
	vec3 soft = textureLod(screen, SCREEN_UV, 1.2).rgb;
	vec3 grey = vec3(dot(soft, vec3(0.3, 0.59, 0.11)));
	vec3 dark = mix(grey, soft, 0.25) * vec3(0.27, 0.32, 0.38);
	ALBEDO = mix(dark, sharp, live);
	ALPHA = 1.0;
}
