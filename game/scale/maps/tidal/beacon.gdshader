shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A soft column of light over a shell or a bottle, so that it is seen from afar.
uniform vec3 tint : source_color = vec3(1.0,0.74,0.22);
uniform float gain = 1.0;

void fragment() {
	float rim = abs(dot(NORMAL,VIEW));
	ALBEDO = tint;
	// The side of a cylinder only uses the upper half of the picture.
	float up = clamp(UV.y*2.0,0.0,1.0);
	ALPHA = gain*0.62*up*up*rim*rim;
}
