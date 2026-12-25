shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float phase = 0.0;

void vertex() {
	vec3 centre = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 axis = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = normalize(cross(axis, CAMERA_POSITION_WORLD - centre));
	centre += side * UV.x * mix(.22, 1.05, UV.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(centre, 1.0);
}

void fragment() {
	float across = max(0.0, 1.0 - UV.x * UV.x);
	// Multisampled edges read UV.y slightly past 1 at the tip.
	float fade = smoothstep(0.0, .06, UV.y) * pow(max(0.0, 1.0 - UV.y), 1.35);
	float drift = .82 + .18 * sin(UV.y * 17.0 - phase * 1.1 + UV2.x * 2.3 + UV.x * 2.0);
	vec3 colour = mix(vec3(.30, .92, 1.0), vec3(.34, .50, 1.0), UV.y);
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour, vec3(2.2));
	ALPHA = (across * across * .26 + pow(across, 9.0) * .16) * fade * drift;
}
