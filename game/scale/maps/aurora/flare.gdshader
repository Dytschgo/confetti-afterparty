shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;

void vertex() {
	vec3 offset = vec3(UV*UV2.x,UV2.x*.22);
	VERTEX += (INV_VIEW_MATRIX * vec4(offset,0.0)).xyz;
}

void fragment() {
	float r2 = dot(UV,UV);
	float haze = max(0.0,1.0-r2);
	haze = haze*haze*(.045+.235*exp(-8.0*r2));
	ALBEDO = COLOR.rgb;
	ALPHA = haze;
}
