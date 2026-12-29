shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// A person of ours: a picture on the body, and everything else like solid.gdshader, so that sight, night, memory and
// snow treat them like whatever else stands around.

#include "sight.gdshaderinc"

uniform sampler2D colour : source_color, filter_linear_mipmap;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
uniform bool has_bumps = false;
uniform float filthy = 0.0;		// the infected: soaked and dark, so that on snow they stand out before anything else does
instance uniform vec4 coat : source_color = vec4(0.0);	// for the yellow coat, which stands for any colour. Alpha 0: as it is
instance uniform float shade = 0.0;		// 1: drawn as last seen
instance uniform float ghost = 1.0;		// fades in and out, by leaving out points
instance uniform float snow = 0.0;
instance uniform float found = 0.0;		// 1: a little light from above, so that one finds one's own people on dark ground

varying float up;
varying vec3 at;
varying vec3 own;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	own = VERTEX;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
}

float points(vec2 p) {
	return fract(52.9829189 * fract(dot(floor(p), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (ghost < 0.999 && points(FRAGCOORD.xy) >= ghost) {
		discard;
	}
	vec3 c = from_given(texture(colour, UV).rgb);
	if (coat.a > 0.5) {
		float yellow = smoothstep(0.7, 0.88, 1.0 - c.b / max(c.r, 0.001)) * smoothstep(0.01, 0.03, c.r);
		c = mix(c, from_given(coat.rgb) * clamp(0.55 + 0.45 * c.r / 0.42, 0.5, 1.25), yellow);
	}
	float bright = smoothstep(0.08, 0.35, dot(c, vec3(0.3, 0.59, 0.11)));
	c *= 1.0 - 0.45 * filthy;
	float grain = sin(own.x * 61.0 + sin(own.y * 43.0) * 2.0) * sin(own.z * 53.0 + sin(own.x * 37.0) * 2.0) * 0.12;
	float white = snow > 0.0 ? smoothstep(0.0, 0.25, up + grain - mix(1.0, 0.3 + 0.5 * filthy, snow)) : 0.0;
	c = mix(c, vec3(0.4, 0.43, 0.47) * (1.0 - 0.55 * filthy), white);
	vec3 light = night_light(at.xz) * (1.0 - 0.85 * smoothstep(2.6, 6.5, at.y));
	light *= 1.0 - filthy * mix(0.55, 0.3, bright);	// or a torch makes them pale
	float above = max(up, 0.0);
	c = c * (1.0 + found * (0.45 + 0.75 * above)) + found * (1.0 - white) * above * vec3(0.115, 0.115, 0.115);
	c *= 1.0 + 0.9 * shade;		// whoever was seen there stands out a little from the ground
	ALBEDO = to_give(sight_shade(c, night_shade(c, light), 1.0 - shade, 1.0));
	ROUGHNESS = 0.88;
	SPECULAR = 0.25 * (1.0 - shade);
	if (has_bumps) {
		NORMAL_MAP = texture(bumps, UV).rgb;
		NORMAL_MAP_DEPTH = 1.0 - white;
	}
}
