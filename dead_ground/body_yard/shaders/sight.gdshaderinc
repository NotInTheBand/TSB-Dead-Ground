// Limited sight for everything that is drawn. Each surface asks here how it has to look at its place:
// live (in the person's cone), as last seen, or never seen.
// It is done in the surfaces and not over the finished picture, because only a surface knows which way it faces.

global uniform sampler2D sight_rays : filter_linear, repeat_enable;	// 1 / distance to the first thing in the way, all around
#ifndef DRAWS_KNOWN
global uniform sampler2D sight_known : filter_linear, repeat_disable;	// what was ever seen, from above
#endif
global uniform vec4 sight_me;		// place x and z, facing, how wide
global uniform vec4 sight_how;		// far, near, on (0 or 1), haze
global uniform vec4 sight_area;		// the part of the world that sight_known covers: x, z, width, depth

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

const float ROUND = 6.28318530718;

// How open the way from the person to a place is. `reach` is how far behind the first hit it still counts:
// little for a wall, a whole car for a car, or one would only see its front lit.
float sight_open(float a, float d, float reach) {
	float open = 0.0;
	float beside = clamp(0.16 / d, 0.006, 0.05);	// a corner's edge is as soft as that of the look
	for (int i = -4; i <= 4; i++) {
		float inv = texture(sight_rays, vec2((a + float(i) * 0.5 * beside) / ROUND, 0.5)).r;
		float limit = 1.0 / max(inv, 0.001) + reach;
		open += 1.0 - smoothstep(limit, limit + 0.12 + d * 0.006, d);
	}
	return open / 9.0;
}

float sight_live(vec2 p, float reach) {
	if (sight_how.z < 0.5) {
#ifdef DRAWS_KNOWN
		return 0.0;
#else
		return 1.0;
#endif
	}
	vec2 v = p - sight_me.xy;
	float d = max(length(v), 0.01);
	float a = atan(v.y, v.x);
	float off = abs(mod(a - sight_me.z + 3.0 * ROUND + ROUND * 0.5, ROUND) - ROUND * 0.5);
	float half_wide = sight_me.w * 0.5;
	// the edge of the look is about a metre wide wherever it is, and never quite sharp
	float soft = clamp(0.55 / d, 0.022, 0.32);
	float cone = 1.0 - smoothstep(half_wide - soft, half_wide + soft, off);
	cone *= 1.0 - smoothstep(sight_how.x * 0.78, sight_how.x, d);
	// what is close all around is heard and felt more than seen: paler, with a wide edge
	float close = (1.0 - smoothstep(sight_how.y * 0.6, sight_how.y * 1.05, d)) * 0.74;
	float both = max(cone, close);
	return both < 0.004 ? 0.0 : both * sight_open(a, d, reach);
}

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
vec3 sight_shade(vec3 c, float live, float known) {
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 old = mix(vec3(mix(0.24, grey, 0.5)), c, 0.1) * vec3(0.21, 0.29, 0.4);
	vec3 never = vec3(mix(0.16, grey, 0.45)) * vec3(0.085, 0.115, 0.16);
	return mix(mix(never, old, known), c, live);
}
