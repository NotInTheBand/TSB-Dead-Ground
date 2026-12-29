// Stands in for body_yard/shaders/sight.gdshaderinc on whatever is drawn inside of a battle. There the game's own sun
// lights things, and sight, memory and night are laid over the finished picture afterwards, by the same rules. So a
// surface says here only what colour it is.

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

const vec4 sight_how = vec4(0.0);	// no haze
const vec4 sight_me = vec4(0.0);
const float night_on = 0.0;

float sight_live(vec2 p, float reach) {
	return 1.0;
}
float sight_seen_before(vec2 p) {
	return 1.0;
}
float sight_all(vec2 p, float reach, vec2 side, out float nearest) {
	nearest = 0.0;
	return 1.0;
}
vec3 night_light(vec2 p) {
	return vec3(0.0);
}
vec3 night_shade(vec3 c, vec3 light) {
	return c;
}
// `now` is lit by the sun. Whoever is only remembered keeps that, too: the place around them gets its tone from above.
vec3 sight_shade(vec3 c, vec3 now, float live, float known) {
	return mix(c, now, live);
}
