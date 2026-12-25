shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

uniform bool floor_pool = false;
varying vec3 ray_origin;
varying vec3 surface_point;

void vertex() {
	ray_origin = (inverse(MODELVIEW_MATRIX) * vec4(0.0,0.0,0.0,1.0)).xyz;
	surface_point = VERTEX;
}

void fragment() {
	ALBEDO = vec3(1.0, 0.64, 0.23);
	if (floor_pool) {
		vec2 cell = abs(fract(UV * vec2(3.0, 4.0)) - 0.5);
		float bars = 1.0 - smoothstep(0.395, 0.5, max(cell.x, cell.y));
		float halo = 1.0 - smoothstep(0.27, 0.59, distance(UV, vec2(0.5)));
		ALPHA = (0.33 * bars + 0.07) * halo;
	} else {
		vec3 ray = normalize(surface_point - ray_origin);
		float chord = max(0.0, -dot(ray, normalize(surface_point)));
		float haze = 0.71 + 0.18*sin(10.0*surface_point.y) + 0.11*sin(21.0*surface_point.y);
		float glow = smoothstep(-1.0, 0.65, surface_point.x);
		ALPHA = (0.1 + 0.17 * glow) * chord * chord * haze;
	}
}
