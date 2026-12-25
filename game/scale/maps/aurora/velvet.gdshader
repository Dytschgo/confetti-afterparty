shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
// A soft patch of the night itself behind the signs of the farewell.
uniform float lit = 0.0;

void fragment() {
	float r = length(UV*2.0-1.0);
	ALBEDO = vec3(0.007,0.016,0.062);
	ALPHA = (1.0-smoothstep(0.42,1.0,r))*0.90*lit;
}
