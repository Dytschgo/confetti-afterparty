shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform vec4 enamel : source_color = vec4(0.4, 1.0, 0.8902, 1.0);
uniform vec4 graphite : source_color = vec4(0.0314, 0.0941, 0.1294, 1.0);
void fragment() {
	float radius = length(UV - vec2(0.5)) * 0.096;
	float half_pixel = max(0.00001, 0.5 * fwidth(radius));
	float edge = abs(radius - 0.035);
	float core = 1.0 - smoothstep(0.004-half_pixel,0.004+half_pixel,edge);
	ALBEDO = mix(graphite.rgb,enamel.rgb,core);
	ALPHA = 1.0 - smoothstep(0.008-half_pixel,0.008+half_pixel,edge);
}
