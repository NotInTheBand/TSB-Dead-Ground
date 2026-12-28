shader_type canvas_item;
render_mode unshaded, blend_add;
// Draws what one torch, lamp or fire lights onto the map of light (night.gd), with the shadows of walls and cars.

uniform sampler2D rays : filter_linear, repeat_enable;	// 1 / distance to the first thing in the way, a row for each light
uniform float row = 0.0;
uniform vec4 part;		// the piece of the world under this sheet: x, z, width, depth
uniform vec3 colour = vec3(1.0);
uniform float look = 0.0;
uniform float wide = 7.0;	// above a full circle: all around
uniform float reach = 10.0;

const float ROUND = 6.28318530718;

void fragment() {
	vec2 v = (UV - 0.5) * part.zw;
	float d = length(v);
	float a = atan(v.y, v.x);
	float open = 0.0;
	float beside = clamp(0.12 / max(d, 0.1), 0.004, 0.06);
	for (int i = -2; i <= 2; i++) {
		float limit = 1.0 / max(textureLod(rays, vec2((a + float(i) * beside) / ROUND, row), 0.0).r, 0.001) + 0.35;
		open += 0.2 * (1.0 - smoothstep(limit, limit + 0.25, d));
	}
	float much;
	if (wide < 6.3) {
		// a beam: brightest in its middle, and a little of it falls on whoever carries it
		float off = abs(mod(a - look + 3.5 * ROUND, ROUND) - ROUND * 0.5) / (wide * 0.5);
		much = (0.45 + 0.55 * (1.0 - smoothstep(0.0, 0.75, off))) * (1.0 - smoothstep(0.72, 1.0, off));
		much *= 1.0 - smoothstep(reach * 0.3, reach, d);
		much = max(much * smoothstep(0.1, 1.2, d), 0.4 * (1.0 - smoothstep(0.4, 2.2, d)));
	} else {
		much = 1.0 - smoothstep(0.0, 1.0, d / reach);
		much = much * 0.75 + 0.25 * much * much;
	}
	COLOR = vec4(colour * much * open * 0.5, 1.0);
}
