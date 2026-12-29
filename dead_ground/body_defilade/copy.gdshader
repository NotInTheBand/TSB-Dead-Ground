shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled, fog_disabled;
// Somebody or something as last seen. It comes after the remembered picture and has the same tone by itself, a little
// lighter than the ground, as in body_yard/shaders/person.gdshader.

#include "sight.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D colour : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_shift = vec3(0.0);
instance uniform float shade = 1.0;		// 0: as one saw them a moment ago
instance uniform float ghost = 1.0;

const float MEAN = 0.3;
varying vec3 up_to;

void vertex() {
	up_to = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 all = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		all += 0.25 * from_given(textureLod(screen, vec2(0.25 + 0.5 * float(i % 2), 0.25 + 0.5 * float(i / 2)), 7.0).rgb);
	}
	float much = clamp(clamp(dot(all, vec3(0.3, 0.59, 0.11)), 0.02, 2.0) / MEAN, 0.4, 1.3);
	much = night_on > 0.5 ? 0.8 : much;		// NIGHT in shade.gdshader
	vec2 uv = UV * uv_scale.xy + uv_shift.xy;
	vec3 n = normalize(up_to);
	vec3 c = from_given(texture(colour, uv).rgb);
	// Camouflage does its work in the remembered picture, too, and somebody who was seen would seem to be gone. So its
	// pattern goes there and a dark shape stays, darker than snow and earth.
	vec3 even = from_given(textureLod(colour, uv, 6.0).rgb);
	c = mix(c, even, 0.85 * shade) * from_given(tint.rgb);
	c *= mix(1.0, min(1.0, 0.025 / max(dot(c, vec3(0.3, 0.59, 0.11)), 0.001)), shade);
	c *= 0.72 + 0.34 * n.y + 0.12 * dot(n.xz, vec2(-0.7, -0.4));		// a little light from above, or it would be a flat cut-out
	// a pale rim, or a dark shape would be lost on dark ground
	float rim = shade * smoothstep(0.55, 0.95, 1.0 - abs(dot(normalize(NORMAL), VIEW)));
	c += rim * 0.16;
	ALBEDO = to_give(sight_shade(c * (1.0 + 0.9 * shade), c, 1.0 - shade, 1.0) * much * mix(vec3(1.0), vec3(1.1, 1.27, 1.42) * 1.25, shade));		// the blue as in shade.gdshader
	ALPHA = ghost;
}
