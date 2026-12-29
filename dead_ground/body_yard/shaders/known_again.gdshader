shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Puts back what was seen at a place from the coarse map of the whole land, over whatever stood on this piece before.

uniform sampler2D all : filter_linear, repeat_disable;
uniform vec4 area;		// the part of the world on that map: x, z, width, depth
uniform vec4 part;		// the piece of the world under this sheet

void fragment() {
	COLOR = vec4(vec3(texture(all, (part.xy + UV * part.zw - area.xy) / area.zw).r), 1.0);
}
