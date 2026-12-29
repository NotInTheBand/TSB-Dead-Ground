shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The remembered picture, laid over the finished one of the world: what is looked at stays as it is, what was seen before
// goes over to the cool tone, and what nobody has seen yet is dark. How sight ends and which tones these are is written
// once, for the Yard and for this: body_yard/shaders/sight.gdshaderinc. `sight.gd` puts it in place of the line below.

#define EYES_ROWS 10		// for each pair of eyes the newest round of rays and, five further down, the one before
#include "sight.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D deep : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D roofs : filter_nearest, repeat_disable, hint_default_black;	// red: houses that were seen, so their roofs are known. Green: all houses. Blue: walls
uniform vec2 shift;			// where the scene's 0, 0 is on the map
uniform float low = 0.0;	// height of the ground at the person

uniform float strong = 1.0;

const float NIGHT = 0.8;	// how light the whole is at night, whatever the game's own day is like
const float MEAN = 0.3;		// how light the Yard's things are on average. The tones are made for that

vec3 place(vec2 uv, mat4 back, mat4 to_world) {
	float z = textureLod(deep, uv, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, z) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, z);
#endif
	vec4 at = back * vec4(ndc, 1.0);
	return (to_world * vec4(at.xyz / at.w, 1.0)).xyz;
}

// the Yard's own light is a little blue, which its tones count on
const vec3 COOL = vec3(1.1, 1.27, 1.42);

vec3 shorter(vec3 a, vec3 b) {
	return dot(a, a) < dot(b, b) ? a : b;
}

float live_at(vec2 p, float reach, vec2 side) {
	float dark = 1.0;
	for (int n = 0; n < int(sight_how.z + 0.5); n++) {
		float d;
		vec2 v;
		float one = sight_one(n, p, reach, d, v);
		float share = texelFetch(sight_eyes, ivec2(n, 1), 0).w;
		if (share < 0.995) {
			float d2;
			vec2 v2;
			one = mix(sight_one(n + 5, p, reach, d2, v2), one, share);
		}
		if (dot(side, side) > 0.01) {
			one *= smoothstep(-0.02, 0.08, dot(-v / d, side));		// a wall is only seen from where it faces
		}
		dark *= 1.0 - one;
	}
	return 1.0 - dark;
}

// The map of what was seen has a point every 25 cm, whose corners show in a picture from close by. So it is read as a soft
// curve through sixteen of them instead of straight lines between four.
float seen_before(vec2 p) {
	if (sight_how.z < 0.5) {
		return 1.0;
	}
	vec2 size = vec2(textureSize(sight_known, 0));
	vec2 at = (p - sight_area.xy) / sight_area.zw * size - 0.5;
	vec2 f = fract(at);
	at -= f;
	vec2 a = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 b = 2.0 / 3.0 - 0.5 * f * f * (2.0 - f);
	vec2 d = f * f * f / 6.0;
	vec2 one = a + b;
	vec2 two = 1.0 - one;
	vec2 from = (at - 0.5 + b / one) / size;
	vec2 to = (at + 1.5 + d / two) / size;
	float seen = one.y * (one.x * textureLod(sight_known, from, 0.0).r + two.x * textureLod(sight_known, vec2(to.x, from.y), 0.0).r)
			+ two.y * (one.x * textureLod(sight_known, vec2(from.x, to.y), 0.0).r + two.x * textureLod(sight_known, to, 0.0).r);
	return smoothstep(0.1, 0.8, seen);
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 p = place(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	// which way the surface faces, from the nearer neighbour on each side, so that edges stay clean
	vec3 x = shorter(place(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) - p, p - place(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX));
	vec3 y = shorter(place(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) - p, p - place(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX, INV_VIEW_MATRIX));
	vec3 n = normalize(cross(x, y) + vec3(0.0, 1e-9, 0.0));
	vec3 to_camera = PROJECTION_MATRIX[3][3] > 0.5 ? INV_VIEW_MATRIX[2].xyz : INV_VIEW_MATRIX[3].xyz - p;
	if (dot(n, to_camera) < 0.0) {
		n = -n;
	}
	vec2 at = p.xz - shift;
	float up = p.y - low;
	bool lies = abs(n.y) > 0.6;
	bool wall = abs(n.y) < 0.3;
	vec2 house = texture(roofs, (at - sight_area.xy) / sight_area.zw).rg;
	// What stands as high as a car outside of houses is seen as a whole, or one would only see its front lit. The sides of
	// cars, people and bushes begin lower down than that, but the ground behind them isn't seen.
	float whole = (lies ? smoothstep(0.55, 0.8, up) : smoothstep(0.03, 0.12, up)) * (1.0 - smoothstep(2.0, 2.3, up)) * (1.0 - house.g);
	float reach = mix(lies ? mix(0.12, 0.6, smoothstep(0.5, 1.2, up)) : 0.35, 2.4, whole);
	// Only walls hide what is behind them. Leaves and coats face everywhere, and nobody sees half a bush.
	vec3 behind = max(texture(roofs, (at - n.xz * 0.15 - sight_area.xy) / sight_area.zw).rgb, texture(roofs, (at - n.xz * 0.4 - sight_area.xy) / sight_area.zw).rgb);
	bool one_side = abs(n.y) < 0.1 && max(house.g, max(behind.g, behind.b)) > 0.5;
	float live = live_at(at, reach, one_side ? n.xz : vec2(0.0));
	if (up > 2.2 && n.y > 0.3) {
		live *= 1.0 - house.g;		// nobody looks at a roof from the street
	}
	if (live > 0.996 && night_on < 0.5) {
		discard;		// by day, what is looked at is the game's own picture, untouched
	}
	float known = max(seen_before(at), wall ? seen_before(at + n.xz * 0.45) : 0.0);
	if (up > 2.2) {
		known = max(known, house.r);
	}
	// The Yard has its things without light. Here they are lit already, so the light is taken out again as far as one
	// can: measured by the whole picture, and less difference between sun and shadow.
	vec3 all = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		all += 0.25 * from_given(textureLod(screen, vec2(0.25 + 0.5 * float(i % 2), 0.25 + 0.5 * float(i / 2)), 7.0).rgb);
	}
	float much = clamp(dot(all, vec3(0.3, 0.59, 0.11)), 0.02, 2.0) / MEAN;
	vec3 c = from_given(textureLod(screen, SCREEN_UV, 1.0).rgb) / much;
	float grey = max(dot(c, vec3(0.3, 0.59, 0.11)), 0.001);
	c *= pow(grey / MEAN, 0.72) * MEAN / grey;
	if (night_on > 0.5) {
		// The game has only day. So what is looked at gets the Yard's night: dim and cool, or warm in the light of a torch
		vec3 light = night_light(at + (wall ? n.xz * 0.4 : vec2(0.0))) * (1.0 - 0.85 * smoothstep(2.6, 6.5, up));
		vec3 now = night_shade(c, vec3(0.0)) * 1.15 * (1.0 - 0.7 * min(light.g, 1.0)) + c * light * 1.2 / COOL;
		ALBEDO = to_give(sight_shade(c, now, live, known) * NIGHT * strong * COOL);
		ALPHA = 1.0;
	} else {
		ALBEDO = to_give(sight_shade(c, c, 0.0, known) * clamp(much, 0.4, 1.3) * strong * COOL);
		ALPHA = 1.0 - live;
	}
}
