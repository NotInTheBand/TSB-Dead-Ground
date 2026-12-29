shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode write, 171;
// Goes before glow.gdshader: it marks where the body itself is, so that the light stays around it. Nothing of it is seen.

uniform float room = 0.004;	// metres. Without it the mark would have holes

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.z += room;			// towards the camera, not along the normal: that of a wrapped cloth may point inward
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
