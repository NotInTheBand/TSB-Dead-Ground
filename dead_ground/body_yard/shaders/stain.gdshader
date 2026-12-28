shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// Dry stains on the ground: brown and black, never bright red.

#include "sight.gdshaderinc"
global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(0.13, 0.055, 0.04, 1.0);
instance uniform float seed = 0.0;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 v = UV * 2.0 - 1.0;
	float edge = texture(rubble, UV * 0.35 + seed).r * 0.75 + texture(rubble, UV * 0.9 + seed).g * 0.25;
	float a = smoothstep(0.08, 0.0, length(v) - edge * 1.1 + 0.18);
	ALBEDO = to_give(sight_shade(from_given(tint.rgb), night_shade(from_given(tint.rgb), night_light(at.xz)), sight_live(at.xz, 0.3), sight_seen_before(at.xz)));
	ALPHA = a * tint.a;
	ROUGHNESS = 0.35;
}
