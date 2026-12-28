shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// What one walks on, in winter: clean snow where nobody goes, trodden and dirty where many went.

#include "sight.gdshaderinc"

global uniform float clock;
global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;

uniform int kind = 0;	// 0 road, 1 pavement, 2 grass, 3 yard, 4 floor boards, 5 tiles, 6 waste land around the town
uniform vec4 tint : source_color = vec4(0.29, 0.30, 0.295, 1.0);
uniform bool inside = false;	// under a roof: no snow
uniform vec4 box;		// x, z, width, depth: for what lies along the edge

uniform sampler2D beyond : filter_linear, repeat_disable, hint_default_black;	// where nobody can get to, see beyond.gd
uniform vec4 beyond_area = vec4(0.0, 0.0, 1.0, 1.0);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float dice(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 p = at.xz;
	vec4 a = texture(rubble, p * 0.05);
	vec4 b = texture(rubble, p * 0.21 + 0.31);
	vec4 f = texture(rubble, p * 0.9 + 0.7);
	vec3 c = from_given(tint.rgb);
	float rough = 0.86;
	float edge = min(min(p.x - box.x, box.x + box.z - p.x), min(p.y - box.y, box.y + box.w - p.y));
	if (kind == 0) {
		c *= 0.75 + 0.35 * a.r + 0.22 * (f.g - 0.5);
		// mended places, darker and square
		vec2 q = p * vec2(0.28, 0.17) + vec2(0.0, dice(vec2(floor(p.x * 0.28), 2.0)));
		float mend = step(0.83, dice(q + 11.0));
		c *= 1.0 - 0.2 * mend;
		// cracks where two noises meet
		float crack = abs(b.r - 0.5) + abs(a.g - 0.48) * 0.35;
		c *= mix(0.45, 1.0, smoothstep(0.004, 0.022, crack));
		float wet = smoothstep(0.57, 0.66, a.b * 0.7 + b.g * 0.3);
		c *= 1.0 - 0.42 * wet;
		rough = mix(0.8, 0.28, wet);
		// old tyre lanes
		c *= 1.0 - 0.08 * smoothstep(0.5, 0.0, abs(abs(p.x - box.x - box.z * 0.5) - 1.6));
	} else if (kind == 1) {
		vec2 s = p / 0.75;
		vec2 g = abs(fract(s) - 0.5);
		c *= 0.8 + 0.22 * dice(s) + 0.2 * (b.r - 0.5);
		float w = clamp(fwidth(s.x) * 1.5, 0.0, 1.0);
		c *= mix(1.0, 0.58, smoothstep(0.455, 0.49, max(g.x, g.y)) * (1.0 - w * 0.6));
		c = mix(c, c * 0.62, smoothstep(0.6, 0.7, a.g));
		// the kerb
		c = mix(vec3(0.13, 0.13, 0.122), c, smoothstep(0.12, 0.17, edge));
	} else if (kind == 2 || kind == 6) {
		c = mix(c, vec3(0.075, 0.06, 0.042), smoothstep(0.45, 0.62, a.r * 0.6 + b.g * 0.4));
		c *= 0.66 + 0.55 * f.r;
	} else if (kind == 3) {
		c *= 0.72 + 0.32 * a.r + 0.25 * (f.b - 0.5);
		float wet = smoothstep(0.58, 0.68, a.g * 0.6 + b.b * 0.4);
		c *= 1.0 - 0.4 * wet;
		rough = mix(0.92, 0.4, wet);
	} else if (kind == 4) {
		float w = p.x * 5.5;
		c *= 0.68 + 0.42 * dice(vec2(floor(w), floor(p.y * 0.45 + dice(vec2(floor(w), 1.0)) * 3.0)));
		c *= 0.6 + 0.4 * smoothstep(0.0, 0.1, fract(w));
		c *= 0.85 + 0.3 * b.r;
		rough = 0.7;
	} else if (kind == 5) {
		vec2 s = p * 2.2;
		c *= 0.8 + 0.3 * mod(floor(s.x) + floor(s.y), 2.0) + 0.15 * (b.r - 0.5);
		vec2 g = abs(fract(s) - 0.5);
		c *= mix(1.0, 0.6, smoothstep(0.46, 0.5, max(g.x, g.y)));
		rough = 0.45;
	}
	if (!inside && (kind <= 3 || kind == 6)) {
		// `trod`: how much was walked and driven away. `lies`: how much snow still covers the ground.
		vec4 wide = texture(rubble, p * 0.031 + 0.17);
		float trod = 0.0;
		if (kind == 0) {
			vec2 mid = abs(p - box.xy - box.zw * 0.5);
			float side = box.z < box.w ? mid.x : mid.y;			// metres from the middle of the road
			float half_road = min(box.z, box.w) * 0.5;
			float lane = side - 1.5 + (wide.r - 0.5) * 2.2;		// several cars went, none quite in the track of the other
			float ruts = max(smoothstep(0.5, 0.05, abs(lane + (b.b - 0.5) * 0.5)), 0.75 * smoothstep(0.4, 0.05, abs(lane + 0.75 + (a.g - 0.5) * 2.0)));
			trod = 0.4 + 0.5 * ruts - 1.2 * smoothstep(half_road - 1.15, half_road - 0.1, side + (b.g - 0.5) * 0.9);
			trod += (a.r - 0.5) * 1.0;
		} else if (kind == 1) {
			// one path along the middle, snow swept or fallen against the walls and the kerb
			trod = 0.52 - 0.75 * smoothstep(1.35, 0.35, edge + (b.r - 0.5) * 1.1) + (a.g - 0.5) * 1.0;
		} else if (kind == 3) {
			trod = 0.32 - 0.6 * smoothstep(1.8, 0.2, edge) + (a.b - 0.5) * 1.5;
		} else {
			trod = -0.25 + (wide.g - 0.5) * 0.9;
		}
		trod = clamp(trod, 0.0, 1.0);
		float bumps = 0.5 + (f.r - 0.5) * 0.9 + (b.b - 0.5) * 0.5;
		// prints: many small hollows where people went
		vec2 q = p * vec2(2.6, 2.1) + (f.gb - 0.5) * 1.6;
		vec2 h = fract(q) - 0.5;
		float print = step(0.55, dice(q)) * smoothstep(0.34, 0.16, length(h * vec2(1.5, 1.0))) * smoothstep(0.08, 0.3, trod) * (1.0 - smoothstep(0.55, 0.8, trod));
		vec3 clean = vec3(0.445, 0.475, 0.52) * (0.93 + 0.12 * wide.b + 0.07 * (f.g - 0.5));
		vec3 dirty = vec3(0.24, 0.232, 0.222) * (0.82 + 0.36 * bumps);
		vec3 snow = mix(clean, dirty, smoothstep(0.1, 0.62, trod + (f.b - 0.5) * 0.22));
		snow *= 1.0 - 0.24 * print;
		float bare = smoothstep(0.66, 0.92, trod + (bumps - 0.5) * 0.35);
		c = mix(snow, c * 0.92 + 0.012, bare * (kind == 0 ? 0.85 : 0.7));
		if (kind == 2 || kind == 6) {
			// dry stalks that stick out
			float stalk = step(0.93, dice(p * 9.0)) * smoothstep(0.5, 0.62, b.g);
			c = mix(c, vec3(0.2, 0.17, 0.115), stalk * 0.7);
		}
		rough = mix(0.95, kind == 0 ? 0.55 : 0.8, bare);
	}
	float nearest;
	float live = sight_all(p, 0.05, vec2(0.0), nearest);
	float known = sight_seen_before(p);
	if (!inside) {
		// behind the last wall snow lies to be made out at first and is lost in the dark further on, in drifts
		float left = texture(beyond, (p - beyond_area.xy) / beyond_area.zw).r;
		float drift = texture(rubble, p * vec2(0.021, 0.034)).r * 0.6 + b.g * 0.4;
		known = max(known, left * (0.18 + 0.27 * smoothstep(0.36, 0.66, drift)));
	}
	// in shade everything loses its fine marks, as in something remembered
	c = sight_shade(c, live, known);
	// thin fog that moves, only where one looks: what is remembered stands still
	float far_off = smoothstep(8.0, 34.0, nearest);
	float haze = sight_how.w * live * far_off * (0.6 + 0.8 * texture(rubble, p * 0.018 + vec2(clock * 0.006, clock * 0.004)).r);
	ALBEDO = to_give(c * (1.0 - haze));
	EMISSION = to_give(vec3(0.36, 0.39, 0.42) * haze);
	ROUGHNESS = mix(0.95, rough, live);
	SPECULAR = 0.3 * live;
}
