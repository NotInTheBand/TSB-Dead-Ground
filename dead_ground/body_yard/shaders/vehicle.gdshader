shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// A vehicle of ours: a picture on it, and everything else like solid.gdshader, so that sight, night, memory and snow
// treat it like whatever else stands around. The cover of snow on one that has stood is drawn here, too.

#include "sight.gdshaderinc"

global uniform sampler2D rubble : filter_linear_mipmap, repeat_enable;

uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic;
uniform bool is_snow = false;
uniform float bare_before = -100.0;		// no snow in front of this: somebody has opened the bonnet
uniform float load_from = 100.0;			// what was packed on it lies above this height. Snow leaves some of that bare
uniform vec4 paint : source_color = vec4(0.0);	// what it was painted in. Alpha 0: it keeps that
uniform float burnt = 0.0;						// for one that has no burnt model of its own
instance uniform vec4 coat : source_color = vec4(0.0);	// painted in this instead
instance uniform float reach = 0.35;	// as in solid.gdshader. Below 0: always live
instance uniform float shade = 0.0;
instance uniform float ghost = 1.0;
instance uniform float snow = 0.0;

varying vec3 at;
varying float along;
varying float high;
varying vec3 up_to;

void vertex() {
	along = VERTEX.z;
	high = VERTEX.y;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_to = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float points(vec2 p) {
	return fract(52.9829189 * fract(dot(floor(p), vec2(0.06711056, 0.00583715))));
}

void fragment() {
	if (ghost < 0.999 && points(FRAGCOORD.xy) >= ghost) {
		discard;
	}
	if (is_snow && along < bare_before) {
		discard;
	}
	vec3 n = normalize(up_to);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec4 r = texture(rubble, at.xz * 0.11);
	vec4 big = texture(rubble, at.xz * 0.023 + 0.37);
	vec3 white = vec3(0.435, 0.465, 0.51) * (0.9 + 0.2 * big.g + 0.08 * (r.b - 0.5));
	vec3 c;
	float rough = 0.95;
	if (is_snow) {
		c = white * (0.84 + 0.16 * clamp(n.y, 0.0, 1.0));
	} else {
		c = from_given(texture(colour, UV).rgb);
		if (coat.a > 0.5 && paint.a > 0.5) {
			// only what has the colour of the old paint: not dirt, rust, glass or rubber
			vec3 was = from_given(paint.rgb);
			float hue = c.b / max(c.r, 0.001);
			float old = was.b / was.r;
			float it_is = smoothstep(old * 0.35, old * 0.6, hue) * (1.0 - smoothstep(old * 1.3, old * 1.75, hue)) * smoothstep(0.03, 0.09, c.r);
			c = mix(c, from_given(coat.rgb) * dot(c, vec3(0.34)) / dot(was, vec3(0.34)), it_is);
		}
		c = mix(c, vec3(0.045, 0.034, 0.028) + 0.06 * dot(c, vec3(0.34)) + vec3(0.05, 0.022, 0.012) * smoothstep(0.5, 0.65, r.r), burnt);
		rough = 0.62;
		if (snow > 0.0) {
			float up = n.y + (r.r - 0.5) * 0.35 + (big.b - 0.5) * 0.2;
			float here = snow * (high > load_from ? 0.4 : 1.0);
			float lie = smoothstep(1.02 - here * 0.62, 1.12 - here * 0.62, up) * step(0.25, at.y);
			lie *= smoothstep(0.012, 0.03, dot(c, vec3(0.34)));		// not on wipers and rubber, which would only flicker
			c = mix(c, white, lie);
			rough = mix(rough, 0.95, lie);
		}
	}
	float live = 1.0;
	float known = 1.0;
	if (shade > 0.001) {
		live = 1.0 - shade;
	} else if (reach >= 0.0) {
		live = sight_live(at.xz, reach);
		known = max(sight_seen_before(at.xz + n.xz * 0.45), sight_seen_before(at.xz));
	}
	vec3 light = night_light(at.xz + n.xz * 0.4) * (1.0 - 0.85 * smoothstep(2.6, 6.5, at.y));
	c *= 1.0 + 0.9 * shade;
	ALBEDO = to_give(sight_shade(c, night_shade(c, light), live, known));
	ROUGHNESS = rough;
	SPECULAR = 0.3 * live;
	METALLIC = 0.0;
}
