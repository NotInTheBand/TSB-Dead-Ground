shader_type canvas_item;
render_mode unshaded, blend_add;
// Draws what one pair of eyes looks at onto the map of what was ever seen. The picture is never wiped, so it adds up.

#define DRAWS_KNOWN	// it can't read the map that it draws on
#include "sight.gdshaderinc"

uniform int eyes = 0;	// whose
uniform vec4 part;		// the piece of the world under this sheet: x, z, width, depth

void fragment() {
	float d;
	vec2 v;
	COLOR = vec4(vec3(sight_one(eyes, part.xy + UV * part.zw, 0.5, d, v) * 0.22), 1.0);
}
