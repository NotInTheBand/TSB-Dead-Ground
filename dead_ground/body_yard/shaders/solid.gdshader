shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Everything that stands: walls, roofs, props, people. What it looks like is worked out from its place,
// so there are no picture files.

#include "sight.gdshaderinc"

global uniform float clock;
global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;	// soft noise in four sizes

uniform int pattern = 0;	// 0 plain, 1 plaster, 2 brick, 3 roof tiles, 4 sheet metal, 5 boards, 6 cloth, 7 glass, 8 glow, 9 wall inside
instance uniform vec4 tint : source_color = vec4(0.6, 0.6, 0.6, 1.0);
instance uniform float cut = 1000.0;	// nothing above this height is drawn, so that one sees into a house
instance uniform float reach = 0.35;	// see sight_open. Below 0: always live
instance uniform float one_sided = 0.0;	// a wall is lit only where it faces whoever looks
instance uniform float shade = 0.0;		// 1: drawn as last seen, whatever the place says
instance uniform float known_all = 0.0;	// a roof is known once its house was seen
instance uniform float ghost = 1.0;		// fades in and out, by leaving out points
instance uniform float glow = 0.0;
instance uniform float snow = 0.0;		// how much lies on whatever faces up: 0 inside, 1 where it has been lying for days
instance uniform float snow_from = 0.45;	// not below this height: rugs and floors are part of a house, too

varying vec3 at;
varying vec3 up_to;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_to = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float points(vec2 p) {
	return fract(52.9829189 * fract(dot(floor(p), vec2(0.06711056, 0.00583715))));
}

float dice(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	if (at.y > cut) {
		discard;
	}
	if (ghost < 0.999 && points(FRAGCOORD.xy) >= ghost) {
		discard;
	}
	vec3 n = normalize(up_to);
	if (!FRONT_FACING) {
		n = -n;
	}
	// along a wall and up it, or flat for what lies
	bool lies = abs(n.y) > 0.6;
	vec2 on = lies ? at.xz : vec2(abs(n.x) > abs(n.z) ? at.z : at.x, at.y);
	vec4 r = texture(rubble, on * 0.11);
	vec4 big = texture(rubble, on * 0.023 + 0.37);
	vec3 own = from_given(tint.rgb) * COLOR.rgb;
	vec3 c = own;
	float rough = 0.9;
	if (pattern == 1) {
		c *= 0.84 + 0.3 * big.r;
		float worn = smoothstep(0.58, 0.68, r.g * 0.6 + big.g * 0.4 + max(0.0, 0.5 - at.y) * 0.3);
		vec2 b = on * vec2(4.0, 12.0);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		vec3 brick = vec3(0.17, 0.085, 0.06) * (0.8 + 0.4 * r.b);
		brick = mix(brick, vec3(0.2, 0.185, 0.165), step(0.9, max(fract(b.x), fract(b.y))));
		c = mix(c, brick, worn * 0.85);
		c *= mix(0.62, 1.0, smoothstep(0.0, 0.9, at.y + r.r * 0.5));	// damp from below
	} else if (pattern == 2) {
		vec2 b = on * vec2(3.6, 11.0);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		float one = dice(b);
		c *= 0.78 + 0.35 * one + 0.15 * r.r;
		vec2 f = abs(fract(b) - 0.5);
		float far_off = clamp(fwidth(b.y) * 1.2, 0.0, 1.0);
		c = mix(c, c * 0.62 + 0.05, max(smoothstep(0.44, 0.48, f.x), smoothstep(0.38, 0.46, f.y)) * (1.0 - far_off));
		c *= mix(0.7, 1.0, smoothstep(0.0, 0.7, at.y + r.g * 0.4));
	} else if (pattern == 3) {
		vec2 t = vec2(abs(n.x) > abs(n.z) ? at.z : at.x, at.y * 1.35) * vec2(3.4, 3.8);
		t.x += 0.5 * mod(floor(t.y), 2.0);
		float one = dice(t);
		c *= 0.72 + 0.4 * one;
		c = mix(c, vec3(0.075, 0.08, 0.05), smoothstep(0.55, 0.75, big.g) * 0.6);
		c *= 0.62 + 0.38 * smoothstep(0.0, 0.35, fract(t.y));
	} else if (pattern == 4) {
		c *= 0.82 + 0.18 * sin((abs(n.x) > abs(n.z) ? at.z : at.x) * 22.0);
		c = mix(c, vec3(0.115, 0.052, 0.03), smoothstep(0.52, 0.66, r.r * 0.55 + big.r * 0.45) * 0.75);
		rough = 0.6;
	} else if (pattern == 5) {
		float w = (lies ? at.x : on.x) * 7.0;
		c *= 0.7 + 0.45 * dice(vec2(w, 3.0)) + 0.15 * (r.g - 0.5);
		c *= 0.55 + 0.45 * smoothstep(0.0, 0.12, fract(w));
	} else if (pattern == 6) {
		c *= 0.86 + 0.28 * r.b;
	} else if (pattern == 7) {
		c *= 0.7 + 0.5 * big.g;
		rough = 0.12;
	} else if (pattern == 9) {
		// papered rooms, faded where the light came in
		c *= 0.86 + 0.22 * big.r + 0.05 * step(0.5, fract(on.x * 2.6));
		c *= mix(0.7, 1.0, smoothstep(0.05, 0.12, at.y));
	} else {
		c *= 0.9 + 0.2 * r.r;
	}
	if (snow > 0.0 && pattern != 8) {
		float up = n.y + (r.r - 0.5) * 0.35 + (big.b - 0.5) * 0.2;
		float lie = smoothstep(1.02 - snow * 0.62, 1.12 - snow * 0.62, up) * step(snow_from, at.y);
		// some hangs on rough walls, blown there
		lie = max(lie, 0.5 * snow * smoothstep(0.64, 0.74, r.g * 0.55 + big.r * 0.45) * step(0.2, n.y + 0.25) * (lies ? 0.0 : 1.0) * smoothstep(1.4, 0.0, at.y));
		if (pattern == 3 || pattern == 4) {
			// it slides off a roof in places, and the rows stay to be seen through it
			lie *= 1.0 - 0.9 * smoothstep(0.6, 0.66, big.g * 0.55 + big.a * 0.25 + r.g * 0.25);
		}
		vec3 white = vec3(0.435, 0.465, 0.51) * (0.9 + 0.2 * big.g + 0.08 * (r.b - 0.5));
		if (pattern == 3) {
			white *= 0.9 + 0.1 * smoothstep(0.0, 0.5, fract(at.y * 5.13));
		} else if (pattern == 4) {
			white *= 0.96 + 0.04 * sin((abs(n.x) > abs(n.z) ? at.z : at.x) * 11.0);
		}
		c = mix(c, white, clamp(lie, 0.0, 1.0));
		rough = mix(rough, 0.95, lie);
	}
	float live = 1.0;
	float known = 1.0;
	if (shade > 0.001) {
		live = 1.0 - shade;
	} else if (reach >= 0.0) {
		live = sight_live(at.xz, reach);
		// a wall is only seen from the side it faces
		if (!lies && one_sided > 0.5 && sight_how.z > 0.5) {
			live *= smoothstep(-0.02, 0.08, dot(normalize(sight_me.xy - at.xz), n.xz));
		}
		live *= 1.0 - known_all;
		known = max(known_all, max(sight_seen_before(at.xz + n.xz * 0.45), sight_seen_before(at.xz)));
	}
	vec3 shine = own * (pattern == 8 ? 2.2 + glow : glow);
	if (!FRONT_FACING && cut < 100.0) {
		// looking down into a wall that is cut off: paint the cut
		c = vec3(0.045, 0.048, 0.05);
		live = 0.0;
		known = 1.0;
		shine = vec3(0.0);
	}
	ALBEDO = to_give(sight_shade(c * (1.0 + 0.9 * shade), live, known));		// whoever was seen there stands out a little from the ground
	EMISSION = to_give(shine * mix(0.35 * known, 1.0, live));
	ROUGHNESS = rough;
	SPECULAR = 0.3 * live;
	METALLIC = 0.0;
}
