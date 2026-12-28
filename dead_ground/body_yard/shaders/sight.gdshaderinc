// Limited sight for everything that is drawn. Each surface asks here how it has to look at its place:
// live (in the cone of anybody who sees for this player), as last seen, or never seen.
// It is done in the surfaces and not over the finished picture, because only a surface knows which way it faces.

global uniform sampler2D sight_rays : filter_linear, repeat_enable;	// 1 / distance to the first thing in the way, all around. One row for each pair of eyes
global uniform sampler2D sight_eyes : filter_nearest, repeat_disable;	// a column for each pair: place x and z, facing, how wide; below: far, near, how far what lies in light is seen
#ifndef DRAWS_KNOWN
global uniform sampler2D sight_known : filter_linear, repeat_disable;	// what was ever seen, from above
#endif
global uniform vec4 sight_me;		// one's own person: place x and z, facing, how wide
global uniform vec4 sight_how;		// far, near, how many pairs of eyes (0: everything is seen), haze
global uniform vec4 sight_area;		// the part of the world that sight_known covers: x, z, width, depth

global uniform float night_on;		// 1 at night. By day nothing of what follows changes a point
#ifndef NIGHT_BY_TORCH
global uniform sampler2D night_map : filter_linear, repeat_disable;	// the light that falls on the ground around the camera, halved (night.gd)
global uniform vec4 night_area;		// the part of the world that it covers
#else
uniform vec4 torches[5];		// in Defilade, where nothing is drawn from above: place x and z, where to, how far (0: there is none)
uniform float torch_wide = 1.745;
#endif

// Under OpenGL a shader gets and gives colours as the screen has them. We work in linear ones everywhere.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 from_given(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
vec3 to_give(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}
#else
vec3 from_given(vec3 c) {
	return c;
}
vec3 to_give(vec3 c) {
	return c;
}
#endif

// The light of torches, lamps and fires at a place. Nothing by day.
#ifdef NIGHT_BY_TORCH
// The same beam as in light.gdshader. It needs no shadows of its own: whoever carries it looks along it.
vec3 night_light(vec2 p) {
	float much = 0.0;
	for (int n = 0; n < 5 && night_on > 0.5; n++) {
		vec4 t = torches[n];
		vec2 v = p - t.xy;
		float d = length(v);
		if (d < t.w) {
			float off = abs(mod(atan(v.y, v.x) - t.z + 21.99114857513, 6.28318530718) - 3.14159265359);
			off = off / (torch_wide * 0.5);
			float one = (0.45 + 0.55 * (1.0 - smoothstep(0.0, 0.75, off))) * (1.0 - smoothstep(0.72, 1.0, off));
			one *= 1.0 - smoothstep(t.w * 0.3, t.w, d);
			much = max(much, max(one * smoothstep(0.1, 1.2, d), 0.4 * (1.0 - smoothstep(0.4, 2.2, d))));
		}
	}
	return vec3(1.0, 0.86, 0.6) * 1.45 * much;
}
#else
vec3 night_light(vec2 p) {
	vec2 q = (p - night_area.xy) / night_area.zw;
	if (night_on < 0.5 || q != clamp(q, vec2(0.0), vec2(1.0))) {
		return vec3(0.0);
	}
	return textureLod(night_map, q, 0.0).rgb * 2.0;
}
#endif

const float ROUND = 6.28318530718;
const int EYES_MOST = 5;		// as in sight.gd
#ifndef EYES_ROWS
#define EYES_ROWS EYES_MOST		// how many rows sight_rays has. The body for Defilade keeps an older round of each, too
#endif

// How open the way from the person to a place is. `reach` is how far behind the first hit it still counts:
// little for a wall, a whole car for a car, or one would only see its front lit.
float sight_open(float row, float a, float d, float reach) {
	float open = 0.0;
	float beside = clamp(0.16 / d, 0.006, 0.05);	// a corner's edge is as soft as that of the look
	for (int i = -4; i <= 4; i++) {
		float inv = textureLod(sight_rays, vec2((a + float(i) * 0.5 * beside) / ROUND, row), 0.0).r;
		float limit = 1.0 / max(inv, 0.001) + reach;
		open += 1.0 - smoothstep(limit, limit + 0.12 + d * 0.006, d);
	}
	return open / 9.0;
}

// What one pair of eyes sees of a place. `d` is how far it is from them.
float sight_one(int n, vec2 p, float reach, out float d, out vec2 v) {
	vec4 eye = texelFetch(sight_eyes, ivec2(n, 0), 0);
	vec3 how = texelFetch(sight_eyes, ivec2(n, 1), 0).xyz;
	v = p - eye.xy;
	d = max(length(v), 0.01);
	if (d > max(max(how.x, how.z), how.y * 1.05)) {
		return 0.0;
	}
	float a = atan(v.y, v.x);
	float off = abs(mod(a - eye.z + 3.0 * ROUND + ROUND * 0.5, ROUND) - ROUND * 0.5);
	float half_wide = eye.w * 0.5;
	// the edge of the look is about a metre wide wherever it is, and never quite sharp
	float soft = clamp(0.55 / d, 0.022, 0.32);
	float cone = 1.0 - smoothstep(half_wide - soft, half_wide + soft, off);
	float far = 1.0 - smoothstep(how.x * (night_on > 0.5 ? 0.6 : 0.78), how.x, d);
	if (night_on > 0.5 && d < how.z) {
		// what lies in light is seen from farther away than what lies in the dark
		vec3 light = night_light(p);
		far = max(far, (1.0 - smoothstep(how.z * 0.85, how.z, d)) * smoothstep(0.06, 0.3, max(light.r, light.b)));
	}
	cone *= far;
	// what is close all around is heard and felt more than seen: paler, with a wide edge
	float close = (1.0 - smoothstep(how.y * 0.6, how.y * 1.05, d)) * 0.74;
	float both = max(cone, close);
	return both < 0.004 ? 0.0 : both * sight_open((float(n) + 0.5) / float(EYES_ROWS), a, d, reach);
}

#ifndef DRAWS_KNOWN
// All of them together. `side`: a wall is only seen from where it faces, (0, 0) for everything else.
// `nearest`: metres to the closest eyes.
float sight_all(vec2 p, float reach, vec2 side, out float nearest) {
	nearest = distance(p, sight_me.xy);
	if (sight_how.z < 0.5) {
		return 1.0;
	}
	float dark = 1.0;
	bool faces = dot(side, side) > 0.01;
	for (int n = 0; n < int(sight_how.z + 0.5); n++) {
		float d;
		vec2 v;
		float one = sight_one(n, p, reach, d, v);
		nearest = min(nearest, d);
		if (faces) {
			one *= smoothstep(-0.02, 0.08, dot(-v / d, side));
		}
		dark *= 1.0 - one;
		if (dark < 0.01) {
			break;
		}
	}
	return 1.0 - dark;
}

float sight_live(vec2 p, float reach) {
	float nearest;
	return sight_all(p, reach, vec2(0.0), nearest);
}
#endif

#ifndef DRAWS_KNOWN
float sight_seen_before(vec2 p) {
	if (sight_how.z < 0.5) {
		return 1.0;
	}
	return smoothstep(0.1, 0.8, texture(sight_known, (p - sight_area.xy) / sight_area.zw).r);
}
#endif

// The colour in shade: cold, flat and drained, but light enough to find the way in it. Where nobody has looked yet it is
// darker still, and only outlines are left.
// `now` is what it looks like to whoever looks at it, `c` what it is like without light and shade of any kind.
vec3 sight_shade(vec3 c, vec3 now, float live, float known) {
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 old = mix(vec3(mix(0.24, grey, 0.5)), c, 0.1) * vec3(0.21, 0.29, 0.4);
	vec3 never = vec3(mix(0.16, grey, 0.45)) * vec3(0.085, 0.115, 0.16);
	return mix(mix(never, old, known), now, live);
}

// What is looked at, at night. Without light it keeps its own colours, dim and cool under snow and moon, and stays lighter
// than what is only remembered. In light it is warm and clear.
vec3 night_shade(vec3 c, vec3 light) {
	if (night_on < 0.5) {
		return c;
	}
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 dim = (mix(vec3(grey), c, 0.7) + 0.03) * vec3(0.398, 0.428, 0.468);
	return dim * (1.0 - 0.7 * min(light.g, 1.0)) + c * light;
}
