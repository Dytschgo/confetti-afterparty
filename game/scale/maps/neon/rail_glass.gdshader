shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	ALBEDO = mix(vec3(0.08, 0.24, 0.34), vec3(0.25, 0.57, 0.66), edge);
	ALPHA = 0.10 + 0.24 * edge;
}
