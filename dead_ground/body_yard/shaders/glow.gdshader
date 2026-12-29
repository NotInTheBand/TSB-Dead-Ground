shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_not_equal, 171;
// A soft light around whoever or whatever matters at the moment: the same shape several times more, each a little larger
// and fainter than the one before (`glow` in shaders.gd puts them together). The smallest one is drawn first, and each
// point of the window takes only the first that reaches it. So the light fades outward evenly, nowhere adds up where arms
// lie over a body, and runs together where several stand side by side. It is as wide in the window however far away the
// camera is, and lies behind whatever stands in front.

uniform vec4 tint : source_color = vec4(1.0);
uniform float strength = 0.0;	// 0 to 1: how much of it there is
uniform float wide = 0.0;		// as a share of the window's height
uniform float share = 1.0;		// of the light in this one

void vertex() {
	float far = PROJECTION_MATRIX[3][3] > 0.5 ? 1.0 : -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;	// 1: a camera without perspective
	VERTEX += NORMAL * min(wide * 2.0 * far / abs(PROJECTION_MATRIX[1][1]), 0.3) / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = share * strength * tint.a;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	ALPHA = pow(ALPHA, 1.25);		// there colours are mixed as light, and it would fade too late
#endif
}
