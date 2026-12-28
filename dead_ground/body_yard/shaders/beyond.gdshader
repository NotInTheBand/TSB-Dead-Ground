shader_type spatial;
render_mode cull_disabled, unshaded;
// What stands beyond the last place that one can reach: only outlines, dim and blue, that end in the dark.
// It is no news about anything, so it doesn't wait for being seen.

#include "sight.gdshaderinc"

uniform sampler2D beyond : filter_linear, repeat_disable, hint_default_black;	// how much is left of it: 1 at the wall, 0 far away
uniform vec4 beyond_area;

varying vec3 at;
varying vec3 up_to;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_to = NORMAL;
}

void fragment() {
	float left = texture(beyond, (at.xz - beyond_area.xy) / beyond_area.zw).r;
	vec3 n = normalize(up_to);
	// snow on what faces up, a little light from the upper left on the rest, as everywhere
	float lit = n.y > 0.62 ? 0.33 : 0.1 + 0.07 * max(0.0, dot(n, normalize(vec3(-0.6, 0.2, 0.5))));
	vec3 own = mix(vec3(lit), COLOR.rgb, 0.35) * vec3(0.24, 0.32, 0.43);
	vec3 none = vec3(0.021, 0.028, 0.039);		// the ground out there
	vec3 c = mix(none, own * 0.85, left * 0.8);
	// where one does look through a fence, it is seen a little better, but never as bright as the place itself
	c *= 1.0 + 1.6 * sight_live(at.xz, 1.0) * left;
	ALBEDO = to_give(c);
}
