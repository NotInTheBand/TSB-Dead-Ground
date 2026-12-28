shader_type canvas_item;
render_mode unshaded, blend_add;
// Draws what the person looks at onto the map of what was ever seen. The picture is never wiped, so it adds up.

#define DRAWS_KNOWN	// it can't read the map that it draws on
#include "sight.gdshaderinc"

void fragment() {
	vec2 p = sight_area.xy + UV * sight_area.zw;
	COLOR = vec4(vec3(sight_live(p, 0.5) * 0.22), 1.0);
}
