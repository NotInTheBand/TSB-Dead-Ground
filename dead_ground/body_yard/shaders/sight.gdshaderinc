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

const float ROUND = 6.28318530718;

// How open the way from the person to a place is. `reach` is how far behind the first hit it still counts:
// little for a wall, a whole car for a car, or one would only see its front lit.
float sight_open(float a, float d, float reach) {
	float open = 0.0;
	for (int i = -1; i <= 1; i++) {
		float inv = texture(sight_rays, vec2((a + float(i) * 0.005) / ROUND, 0.5)).r;
		float limit = 1.0 / max(inv, 0.001) + reach;
		open += 1.0 - smoothstep(limit, limit + 0.12 + d * 0.006, d);
	}
	return open / 3.0;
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
	float cone = 1.0 - smoothstep(half_wide - 0.07, half_wide + 0.05, off);
	cone *= 1.0 - smoothstep(sight_how.x * 0.8, sight_how.x, d);
	float close = 1.0 - smoothstep(sight_how.y * 0.72, sight_how.y, d);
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

// The colour in shade: drained, cooler and darker. Nearly nothing where nobody has looked yet.
vec3 sight_shade(vec3 c, float live, float known) {
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 old = mix(vec3(grey), c, 0.22) * vec3(0.235, 0.275, 0.32);
	vec3 never = vec3(grey) * vec3(0.04, 0.05, 0.06);
	return mix(mix(never, old, known), c, live);
}
