shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Tracks in the snow, all of them in one MultiMesh. Clear where one looks, faint where one remembers.
// They don't multiply the colour below them (blend_mul): under OpenGL that turns the whole piece dark.
// INSTANCE_CUSTOM: what it is, when nothing is left of it (by `clock`), how long it lasts, whether it is known, and behind the point how faint it is.

#include "sight.gdshaderinc"

global uniform float clock;
global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;

const float LONG = 1.1;		// metres of way in one piece, as the rules lay them
const float WIDE = 1.0;

varying flat float what;	// 0 steps, 1 steps of somebody who limps, 2 car, 3 something dragged
varying flat float left;
varying flat float known;
varying flat float faint;
varying vec2 at;

void vertex() {
	what = INSTANCE_CUSTOM.x;
	left = clamp((INSTANCE_CUSTOM.y - clock) / max(INSTANCE_CUSTOM.z, 1.0), 0.0, 1.0);
	known = floor(INSTANCE_CUSTOM.w + 0.001);
	faint = INSTANCE_CUSTOM.w - known;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	if (left <= 0.0) {
		VERTEX = vec3(0.0);
	}
}

float egg(vec2 p, vec2 half_size) {
	return length(p / half_size);
}

// One boot, its toe toward +x: sole and heel.
float boot(vec2 p) {
	return min(egg(p - vec2(0.05, 0.0), vec2(0.155, 0.085)), egg(p + vec2(0.125, 0.0), vec2(0.075, 0.068)));
}

void fragment() {
	float torn = texture(rubble, at * 0.9).r - 0.5;
	float a = 0.0;
	if (what > 2.5) {
		// a broad smear with a rough edge, deeper along both sides
		float y = abs((UV.y - 0.5) * 1.0) + torn * 0.16;
		a = smoothstep(0.34, 0.24, y) * (0.55 + 0.45 * smoothstep(0.08, 0.24, y));
	} else if (what > 1.5) {
		// two wheels, the profile across them
		float x = UV.x * 3.0;
		float y = abs(abs((UV.y - 0.5) * 2.2) - 0.74) + torn * 0.03;
		a = smoothstep(0.13, 0.1, y) * (0.72 + 0.28 * step(0.45, fract(x * 5.0 + y * 3.0)));
	} else {
		vec2 p = vec2((UV.x - 0.5) * LONG, (UV.y - 0.5) * WIDE);
		p += torn * 0.03;
		float one = boot(p - vec2(-0.275, 0.12));
		float other = boot(p - vec2(0.275, -0.12));
		float soft = mix(0.55, 0.22, known);		// not looked at closely yet: only that somebody went there
		if (what > 0.5) {
			// the bad foot is pulled along: a line as long as the step
			float pulled = smoothstep(0.085, 0.045, abs(p.y + 0.12 + torn * 0.05)) * smoothstep(0.55, 0.4, abs(p.x));
			a = max(smoothstep(1.0 + soft, 1.0, one), max(pulled * 0.8, smoothstep(1.0 + soft, 1.0, other)));
		} else {
			a = smoothstep(1.0 + soft, 1.0, min(one, other));
		}
	}
	// new snow fills them from the edges, and the colour of the ground comes back
	a *= smoothstep(0.0, 0.55, left) * (0.75 + 0.25 * left);
	if (a < 0.01) {
		discard;
	}
	ALBEDO = to_give(sight_shade(vec3(0.075, 0.09, 0.12), night_shade(vec3(0.075, 0.09, 0.12), night_light(at)), sight_live(at, 0.05), 1.0));
	ALPHA = a * 0.78 * (1.0 - faint);
}
