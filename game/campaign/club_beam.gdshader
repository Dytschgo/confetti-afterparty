shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A stage lamp's light in the haze. Brightest at the lens, soft at its edge.
instance uniform vec3 ink : source_color = vec3(1.0);
instance uniform float lit = 0.0;
varying float along;

void vertex() {
	along = UV.y * 2.0; // the side of a cylinder has the upper half
}

void fragment() {
	float rim = min(1.0, abs(dot(normalize(NORMAL), VIEW)));
	float far = clamp(along, 0.0, 1.0); // a hair over 1 at the rim would be no number
	float body = pow(rim, 1.7) * pow(1.0 - far, 1.6) * smoothstep(0.0, 0.02, far);
	ALBEDO = ink * body * lit * 0.34;
}
