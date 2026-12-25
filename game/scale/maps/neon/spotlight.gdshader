shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform bool still = false;

void vertex() {
	float sweep = still ? 0.0 : TIME;
	VERTEX.x += 0.64 * UV.x * sin(sweep * 0.71 + UV.y * 1.63);
	VERTEX.z += 0.39 * UV.x * sin(sweep * 0.46 + UV.y * 2.10);
}

void fragment() {
	// Length through a soft cone falls to zero at its silhouette.
	float chord = pow(abs(dot(normalize(NORMAL), VIEW)), 1.56);
	float depth = smoothstep(0.0, 0.055, UV.x) * (1.0 - smoothstep(0.50, 1.0, UV.x));
	ALBEDO = COLOR.rgb;
	ALPHA = 0.23 * chord * depth * mix(1.0, 0.48, UV.x);
}
