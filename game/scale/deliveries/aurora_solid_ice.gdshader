shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_always, shadows_disabled;
// Drawn over the ice arch while a curtain of light crosses. It adds no colour,
// only depth, so that the light shows in front of the ice and never through it.
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
