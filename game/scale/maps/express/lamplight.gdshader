shader_type spatial;
render_mode unshaded;
// Lantern glass: a hot heart seen through tinted glass that deepens toward
// the rim. Vertex colour is the glass tint.
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 rim = tint * tint * vec3(0.92, 0.72, 0.62);
	vec3 heart = mix(tint, vec3(1.0, 0.97, 0.86), 0.72);
	vec3 col = mix(rim, tint, smoothstep(0.05, 0.62, facing));
	col = mix(col, heart, smoothstep(0.6, 0.97, facing));
	ALBEDO = OUTPUT_IS_SRGB ? pow(col, vec3(0.4545)) : col;
}
