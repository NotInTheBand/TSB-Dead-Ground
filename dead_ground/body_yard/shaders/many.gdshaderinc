// Where each point of a light body is (many.gd). shaders.gd puts this into the text of person, glow, glow_keep and spot,
// in place of what those ask of a single figure.
// The three rows of an instance's place hold: where somebody was and is (x, z, height, direction), and four numbers with
// three bytes each. Its colour and its data say which rows of `walks` they are at.

uniform sampler2D walks : filter_nearest, repeat_disable;		// a row for each picture of a movement, three points for each bone
uniform float share = 1.0;		// how far the present step is

varying flat vec4 coat;
varying flat float shade;
varying flat float ghost;
varying flat float snow;
varying flat float much;		// of the light around them

vec3 bytes(float v) {
	return vec3(mod(v, 256.0), mod(floor(v / 256.0), 256.0), floor(v / 65536.0)) / 255.0;
}

mat4 bone(int which, int row) {
	return mat4(texelFetch(walks, ivec2(which * 3, row), 0), texelFetch(walks, ivec2(which * 3 + 1, row), 0), texelFetch(walks, ivec2(which * 3 + 2, row), 0), vec4(0.0, 0.0, 0.0, 1.0));
}

mat4 both(vec4 held, int row) {
	return bone(int(held.x * 255.0 + 0.5), row) * held.z + bone(int(held.y * 255.0 + 0.5), row) * (1.0 - held.z);
}

// Gives the place in the world, and turns `n` the same way. `size` is how large they are, `looks` what of them is there, only remembered, snow, light.
vec3 stands(mat4 m, vec4 clip, vec4 more, vec4 held, bool bends, vec3 v, inout vec3 n, out float size, out vec4 looks, out vec4 wears) {
	vec4 from = vec4(m[0].x, m[1].x, m[2].x, m[3].x);
	vec4 to = vec4(m[0].y, m[1].y, m[2].y, m[3].y);
	vec4 packed_ = vec4(m[0].z, m[1].z, m[2].z, m[3].z);
	vec3 a = bytes(packed_.z);
	vec3 b = bytes(packed_.w);
	size = a.x + 0.7;
	looks = vec4(mix(b.x, b.y, share), a.z, a.y, b.z);
	wears = vec4(0.0);
	if (packed_.y >= 0.0) {
		vec3 c = bytes(packed_.y);
		wears = vec4(c * c, 1.0);
	}
	if (bends) {
		float f = mod(mix(clip.z, clip.w, share), clip.y);
		float f0 = floor(f);
		int row = int(clip.x + 0.5);
		int one = row + int(f0);
		int two = row + int(mod(f0 + 1.0, clip.y));
		mat4 pose = both(held, one) * (1.0 - f + f0) + both(held, two) * (f - f0);
		mat4 spine = bone(22, one);
		float blend = mix(more.y, more.z, share);
		if (blend < 0.999) {
			pose = pose * blend + both(held, int(more.x + 0.5)) * (1.0 - blend);
		}
		v = (vec4(v, 1.0) * pose).xyz;
		n = (vec4(n, 0.0) * pose).xyz;
		if (held.w > 0.0) {			// each holds himself a little differently
			vec3 l = (bytes(packed_.x) * 255.0 - 128.0) / 512.0 * held.w;
			vec3 s = sin(l);
			vec3 c = cos(l);
			mat3 turn = mat3(vec3(c.y, 0.0, -s.y), vec3(0.0, 1.0, 0.0), vec3(s.y, 0.0, c.y)) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c.x, s.x), vec3(0.0, -s.x, c.x)) * mat3(vec3(c.z, s.z, 0.0), vec3(-s.z, c.z, 0.0), vec3(0.0, 0.0, 1.0));
			mat3 back = mat3(spine[0].xyz, spine[1].xyz, spine[2].xyz);		// its columns are the rows of where the spine is
			vec3 at_spine = vec3(spine[0].w, spine[1].w, spine[2].w);
			v = (turn * (back * (v - at_spine))) * back + at_spine;
			n = (turn * (back * n)) * back;
		}
	}
	float yaw = 1.57079632679 - mix(from.w, to.w, share);
	float si = sin(yaw);
	float co = cos(yaw);
	n = normalize(vec3(co * n.x + si * n.z, n.y, -si * n.x + co * n.z));
	v *= size;
	vec3 place = mix(from.xyz, to.xyz, share);
	return vec3(co * v.x + si * v.z, v.y, -si * v.x + co * v.z) + vec3(place.x, place.z, place.y);
}
