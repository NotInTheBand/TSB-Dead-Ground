shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// What one walks on, in winter: clean snow where nobody goes, trodden and dirty where many went.

#include "sight.gdshaderinc"

global uniform float clock;
global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;

uniform bool frays = false;	// lies straight on the game's land: its edge is ragged there (shaders.gd, RAGGED)
uniform int kind = 0;	// 0 road, 1 pavement, 2 grass, 3 yard, 4 floor boards, 5 tiles, 6 waste land around the town
uniform vec4 tint : source_color = vec4(0.29, 0.30, 0.295, 1.0);
uniform vec2 shift = vec2(0.0);	// where the scene's 0, 0 is
uniform bool inside = false;	// under a roof: no snow
uniform vec4 box;		// x, z, width, depth: for what lies along the edge
uniform vec4 slant = vec4(0.0, 0.0, 1.0, 0.0);	// a road at an angle: around which point, and cosine and sine. `box` and `roads` are as if it ran straight

uniform sampler2D beyond : filter_linear, repeat_disable, hint_default_black;	// where nobody can get to, see beyond.gd
uniform vec4 beyond_area = vec4(0.0, 0.0, 1.0, 1.0);

uniform sampler2D snow : filter_linear_mipmap, repeat_enable, hint_default_black;	// from town.gd: slope in x and z, how high, fine grain
uniform vec4 roads[6];		// the roads that touch this piece, its own left out: x, z, width, depth
uniform int roads_n = 0;
uniform vec4 worn[12];		// where people go in and out or stand around: x, z, how wide, how much
uniform int worn_n = 0;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(shift.x, 0.0, shift.y);
	// lift
}

float dice(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

// What wheels leave on one road. x: the ruts themselves, y: how far inside the road one is, in metres (less than 0: outside).
// `on`: how far they go on behind the road's end.
vec2 wheels(vec2 p, vec4 r, float loose, float on) {
	vec2 m = p - r.xy - r.zw * 0.5;
	vec2 far = r.zw * 0.5;
	if (r.z > r.w) {
		m = m.yx;
		far = far.yx;
	}
	// m.x across the road, m.y along it
	float behind = abs(m.y) - far.y;
	if (abs(m.x) > far.x || behind > on) {
		return vec2(0.0, -1.0);
	}
	float sway = 0.36 * sin(m.y * 0.083 + r.x) + 0.2 * sin(m.y * 0.21 + r.y) + 0.07 * sin(m.y * 0.67);
	float lane = far.x * 0.46;
	// two ways, each with two wheels. They were driven more than once, so a second, weaker pair lies beside the first
	float one = abs(abs(m.x - sway * 0.8) - lane);
	float rut = smoothstep(0.33, 0.13, abs(one - 0.74) + (loose - 0.5) * 0.2);
	float two = abs(abs(m.x + sway * 1.2 + 0.1 + 0.2 * sin(m.y * 0.049 + r.y)) - lane * 0.86);
	rut = max(rut, 0.62 * smoothstep(0.2, 0.05, abs(two - 0.71) + (loose - 0.5) * 0.22));
	rut *= 1.0 - smoothstep(on * 0.2, on + 0.3, behind);
	return vec2(rut, far.x * (1.0 - smoothstep(0.0, on + 0.3, behind)) - abs(m.x));
}

// Paths over an open place: people cross it by the shortest way, from side to side and from corner to corner.
float trail(vec2 p, float loose) {
	vec2 half_box = box.zw * 0.5;
	if (max(half_box.x, half_box.y) > 2.0 * min(half_box.x, half_box.y)) {
		return 0.0;
	}
	vec2 m = p - box.xy - half_box;
	vec4 n = textureLod(rubble, p * 0.012 + 0.4, 2.0);
	m += (n.rg - 0.5) * 9.0;		// never quite straight
	vec2 corner = normalize(half_box);
	float off = min(min(abs(m.x + 1.5), abs(m.y - 2.0)), min(abs(m.x * corner.y - m.y * corner.x), abs(m.x * corner.y + m.y * corner.x)));
	return smoothstep(1.5, 0.3, off + (loose - 0.5) * 1.2) * (0.6 + 0.8 * (n.b - 0.3));
}

// A boot's print in a net of steps, everyone a little off. `way`: where they go, `lost`: how far they turn from it.
float steps(vec2 p, vec2 way, float lost, float often) {
	vec2 q = vec2(dot(p, way), dot(p, vec2(-way.y, way.x))) * vec2(2.3, 3.1);
	q.x += 0.5 * mod(floor(q.y), 2.0);
	float n = dice(q + 3.0);
	float turn = (fract(n * 57.0) - 0.5) * lost;
	vec2 h = (fract(q) - 0.5 - (vec2(fract(n * 13.0), fract(n * 31.0)) - 0.5) * 0.34) / vec2(2.3, 3.1);
	h = vec2(h.x * cos(turn) + h.y * sin(turn), h.y * cos(turn) - h.x * sin(turn));
	return step(n, often) * smoothstep(1.25, 0.75, length(h * vec2(7.0, 14.5)));
}

// A place as the road's own box has it.
vec2 straight(vec2 p) {
	vec2 m = p - slant.xy;
	return slant.xy + vec2(m.x * slant.z + m.y * slant.w, m.y * slant.z - m.x * slant.w);
}

void fragment() {
	vec2 p = at.xz;
	vec4 a = texture(rubble, p * 0.05);
	vec4 b = texture(rubble, p * 0.21 + 0.31);
	vec3 light = night_light(p);
	vec3 c = from_given(tint.rgb);
	float rough = 0.86;
	vec2 own = straight(p);
	float edge = min(min(own.x - box.x, box.x + box.z - own.x), min(own.y - box.y, box.y + box.w - own.y));
	// ragged
	if (kind == 1) {
		vec2 s = p / 0.75;
		vec2 g = abs(fract(s) - 0.5);
		c *= 0.8 + 0.22 * dice(s) + 0.2 * (b.r - 0.5);
		float w = clamp(fwidth(s.x) * 1.5, 0.0, 1.0);
		c *= mix(1.0, 0.58, smoothstep(0.455, 0.49, max(g.x, g.y)) * (1.0 - w * 0.6));
	} else if (kind == 3 && inside) {
		c *= 0.72 + 0.32 * a.r + 0.25 * (texture(rubble, p * 0.9 + 0.7).b - 0.5);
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
	vec3 kept = c;			// what stays of it in memory: no grain, no prints
	float shine = 0.0;		// clean snow that can glitter
	if (!inside && kind != 4 && kind != 5) {
		vec4 drift = texture(snow, vec2(p.x * 0.8 - p.y * 0.6, p.y * 0.8 + p.x * 0.6) * vec2(0.044, 0.031) + (a.rg - 0.5) * 0.05);			// long soft waves, as the wind left them
		vec4 lump = texture(snow, vec2(p.x * 0.8 + p.y * 0.6, p.y * 0.8 - p.x * 0.6) * 0.31);
		float loose = lump.b * 0.6 + b.g * 0.4;
		float trod = 0.0;		// pressed down and dirty, 0 to 1
		float bare = 0.0;		// how much of what lies below can be seen
		float print = 0.0;
		float lie = 1.0;		// how much of the drifts is left
		float dark_line = 0.0;
		vec2 slope = vec2(0.0);
		float door = 0.0;
		for (int i = 0; i < worn_n; i++) {
			door = max(door, worn[i].w * smoothstep(worn[i].z, worn[i].z * 0.2, distance(p, worn[i].xy) + (a.g - 0.5) * 2.6 + (loose - 0.5) * 1.2));
		}
		if (kind == 0) {
			vec2 w = wheels(own, box, loose, 0.0);
			float cross_over = 0.0;
			for (int i = 0; i < roads_n; i++) {
				vec2 o = wheels(own, roads[i], loose, 1.6);
				cross_over = max(cross_over, smoothstep(0.0, 1.5, o.y));
				w = max(w, o);
			}
			w.x *= 1.0 - cross_over * (0.75 - 0.6 * a.g);		// where all cross, no track stays clear for long
			// what the plough and the wheels pushed aside lies along both edges, uneven
			float in_road = w.y + (drift.b - 0.5) * 0.9 + (loose - 0.5) * 0.35;
			w.x *= 0.5 + 0.5 * smoothstep(0.38, 0.55, a.g * 0.6 + b.g * 0.4);		// snow blew into some of it
			bool upright = box.z < box.w;
			float side = upright ? sign(own.x - box.x - box.z * 0.5) : sign(own.y - box.y - box.w * 0.5);
			float falls = (smoothstep(0.55, 0.85, in_road) * smoothstep(1.3, 0.95, in_road) - 0.8 * smoothstep(0.0, 0.2, in_road) * smoothstep(0.6, 0.3, in_road)) * side;
			slope = (upright ? vec2(falls, 0.0) : vec2(0.0, falls)) * 0.85;
			float open = smoothstep(0.75, 1.5, in_road);
			trod = open * (0.42 + 0.2 * (a.r - 0.5) + 0.2 * (loose - 0.5) + 0.5 * w.x);
			trod = max(trod, 0.62 * door);
			bare = open * w.x * smoothstep(0.24, 0.54, a.b * 0.5 + b.r * 0.5);
			lie = 1.0 - 0.75 * open;
			print = 0.4 * steps(p, vec2(0.6, 0.8), 6.0, 0.10) * open;
		} else if (kind == 1) {
			float kerb = 90.0;
			vec2 out_of = vec2(0.0);
			for (int i = 0; i < roads_n; i++) {
				vec2 m = own - roads[i].xy - roads[i].zw * 0.5;
				vec2 q = abs(m) - roads[i].zw * 0.5;
				float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
				if (d < kerb) {
					kerb = d;
					out_of = q.x > q.y ? vec2(sign(m.x), 0.0) : vec2(0.0, sign(m.y));
				}
			}
			bool upright = box.z < box.w;
			float mid = upright ? own.x - box.x - box.z * 0.5 : own.y - box.y - box.w * 0.5;
			float line = upright ? own.y : own.x;
			float sway = 0.35 * sin(line * 0.13 + box.x) + 0.2 * sin(line * 0.37 + box.y);
			// one path along the middle. On a wide place several, where people cross it
			bool narrow = min(box.z, box.w) < 8.0;
			float off = abs(narrow ? mid + sway : kerb - 1.9 + sway);
			float path = smoothstep(1.05, 0.35, off + (loose - 0.5) * 0.7);
			bare = 0.75 * smoothstep(0.62, 0.9, path * (0.3 + 0.62 * b.r) + 0.35 * door * loose);
			if (!narrow) {
				path = max(path, 0.75 * trail(p, loose) * smoothstep(3.0, 5.0, kerb));
			}
			path = max(path, door);
			trod = path * (0.5 + 0.3 * (loose - 0.5));
			lie = 1.0 - 0.7 * path;
			print = steps(p, narrow == upright ? vec2(0.0, 1.0) : vec2(1.0, 0.0), 0.9, 0.2 + 0.55 * path) * smoothstep(1.9, 0.9, off - 1.5 * door);
			// the kerb: a stone edge, here and there under snow, and a low bank behind it
			float bank = kerb + (drift.b - 0.5) * 0.5;
			slope = out_of * (0.7 * smoothstep(0.1, 0.25, bank) * smoothstep(0.5, 0.35, bank) * -1.0 + 0.55 * smoothstep(0.55, 0.75, bank) * smoothstep(1.2, 0.9, bank)) * -1.0;
			dark_line = smoothstep(0.13, 0.09, kerb) * smoothstep(0.6, 0.48, a.b * 0.8 + loose * 0.2);
		} else if (kind == 3) {
			float wild = edge + (a.g - 0.5) * 3.0 + (loose - 0.5) * 1.6;	// no straight edge
			float used = smoothstep(0.3, 3.2, wild);
			float path = 0.8 * trail(p, loose) * used;
			vec2 w = vec2(0.0);
			for (int i = 0; i < roads_n; i++) {
				vec2 o = wheels(p, roads[i], loose, 26.0);
				w = max(w, o);
				// the heaps along the road go on for a little
				vec2 m = p - roads[i].xy - roads[i].zw * 0.5;
				vec2 out_of = abs(m) - roads[i].zw * 0.5;
				bool upright = roads[i].z < roads[i].w;
				float in_road = (upright ? -out_of.x : -out_of.y) + (drift.b - 0.5) * 0.9 + (loose - 0.5) * 0.35;
				float gone = 1.0 - smoothstep(0.0, 6.0, upright ? out_of.y : out_of.x);
				float falls = gone * (smoothstep(0.55, 0.85, in_road) * smoothstep(1.3, 0.95, in_road) - 0.8 * smoothstep(0.0, 0.2, in_road) * smoothstep(0.6, 0.3, in_road));
				slope += (upright ? vec2(falls * sign(m.x), 0.0) : vec2(0.0, falls * sign(m.y))) * 0.85;
			}
			w.x *= 0.5 + 0.5 * smoothstep(0.38, 0.55, a.g * 0.6 + b.g * 0.4);
			path = max(path, door);
			trod = max(max(used * 0.24, path * (0.62 + 0.3 * (loose - 0.5))), smoothstep(0.75, 1.5, w.y + (drift.b - 0.5) * 0.9 + (loose - 0.5) * 0.35) * (0.42 + 0.2 * (loose - 0.5) + 0.2 * (a.r - 0.5)) + 0.5 * w.x);
			bare = max(smoothstep(0.52, 0.85, door * (0.45 + 0.9 * loose)) * smoothstep(0.0, 4.0, edge), w.x * smoothstep(0.24, 0.54, a.b * 0.5 + b.r * 0.5) * 0.85);
			lie = 1.0 - 0.6 * max(used * 0.5, path);
			print = steps(p, vec2(0.8, 0.6), 6.0, 0.02 + 0.5 * path) * used;
		} else if (kind == 7) {
			// a frozen river: the wind swept parts of it clear
			bare = smoothstep(0.52, 0.64, drift.b * 0.6 + a.g * 0.4) * 0.8;
			trod = bare * 0.2;
			lie = 1.0 - bare;
		}
		slope = vec2(slope.x * slant.z - slope.y * slant.w, slope.y * slant.z + slope.x * slant.w);
		trod = clamp(trod, 0.0, 1.0);
		slope += (drift.rg - 0.5) * 1.1 * lie + (lump.rg - 0.5) * mix(0.4, 0.5, trod);
		// clean snow, pressed snow, slush
		vec3 clean = vec3(0.445, 0.475, 0.52) * (0.95 + 0.1 * drift.b);
		vec3 pressed = vec3(0.335, 0.343, 0.36);
		vec3 slush = vec3(0.215, 0.212, 0.21);
		vec3 white = mix(mix(clean, pressed, smoothstep(0.0, 0.45, trod)), slush, smoothstep(0.45, 0.95, trod));
		// ice where it thawed and froze again: only on what was pressed down
		float ice = kind == 7 ? bare : smoothstep(0.56, 0.66, a.b * 0.55 + b.b * 0.45) * smoothstep(0.35, 0.6, trod) * 0.7;
		vec3 below = kind == 0 ? vec3(0.04, 0.044, 0.05) * (0.8 + 0.4 * lump.b) : kind == 7 ? vec3(0.13, 0.17, 0.21) * (0.7 + 0.6 * b.r) : c * (0.6 + 0.35 * a.r);
		c = mix(white, below, bare * (kind == 0 ? 0.88 : 0.72));
		c = mix(c, vec3(0.2, 0.235, 0.27), ice * (1.0 - bare) * 0.6);
		c = mix(c, vec3(0.17, 0.17, 0.165), dark_line * 0.8);
		kept = c * (kind == 3 ? 0.885 : kind == 0 ? 0.962 : 1.0);		// as light in memory as before, on the whole
		// the moon stands at the upper left. In a torch the snow is lit from where one stands
		float lit_by = min(light.g, 1.0) * step(0.5, night_on);
		vec2 from_me = sight_me.xy - p;
		vec2 toward = mix(vec2(-0.75, -0.66), from_me / max(length(from_me), 1.0), lit_by * 0.7);
		float faces = clamp(-dot(slope, toward), -0.5, 0.5);
		float relief = 1.0 + faces * (1.0 - 0.7 * bare);
		float grain = (lump.a - 0.5) * 0.24;
		kept *= 1.0 + faces * 0.45;
		c *= relief * (1.0 + grain * (1.0 - 0.6 * bare));
		c *= 1.0 - 0.3 * print * (1.0 - bare);
		if (kind == 2 || kind == 6) {
			// dry stalks that stick out
			float stalk = step(0.955, dice(p * 9.0)) * smoothstep(0.52, 0.64, b.g);
			c = mix(c, vec3(0.2, 0.17, 0.115), stalk * 0.6);
		}
		rough = mix(mix(0.95, kind == 0 ? 0.32 : 0.75, bare), 0.3, ice);
		shine = (1.0 - bare) * (1.0 - 0.7 * trod);
	}
	float nearest;
	float live = sight_all(p, 0.05, vec2(0.0), nearest);
	float known = sight_seen_before(p);
	if (!inside) {
		// behind the last wall snow lies to be made out at first and is lost in the dark further on, in drifts
		float left = texture(beyond, (p - beyond_area.xy) / beyond_area.zw).r;
		if (left > 0.004) {
			float drift = textureLod(rubble, p * vec2(0.021, 0.034), 0.0).r * 0.6 + b.g * 0.4;
			known = max(known, left * (0.18 + 0.27 * smoothstep(0.36, 0.66, drift)));
		}
	}
	// in shade everything loses its fine marks, as in something remembered
	vec3 now = night_shade(c, light);
	if (shine > 0.0 && light.g > 0.02) {
		// single crystals, only in light: another one with every step one takes
		vec2 cell = floor(p * 24.0);
		float one = dice(cell);
		float flash = fract(one * 91.7 + dot(CAMERA_POSITION_WORLD.xz, vec2(0.9, 0.7)) * 0.6);
		now += light * shine * step(0.975, one) * smoothstep(0.5, 1.0, flash) * 0.6;
	}
	c = sight_shade(kept, now, live, known);
	// thin fog that moves, only where one looks: what is remembered stands still
	float far_off = smoothstep(8.0, 34.0, nearest);
	float haze = sight_how.w * live * far_off * (0.6 + 0.8 * texture(rubble, p * 0.018 + vec2(clock * 0.006, clock * 0.004)).r);
	ALBEDO = to_give(c * (1.0 - haze));
	EMISSION = to_give(vec3(0.36, 0.39, 0.42) * haze * (night_on > 0.5 ? 0.14 + 0.5 * light : vec3(1.0)));
	ROUGHNESS = mix(0.95, rough, live);
	SPECULAR = 0.3 * live;
}
