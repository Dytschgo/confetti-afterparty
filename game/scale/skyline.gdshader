shader_type spatial;
render_mode unshaded;
// Sunrise city. The sun hangs in the north, so the light is worked out here
// and the whole ring needs no lamp. INSTANCE_CUSTOM.x is the haze of the row.
uniform vec3 haze : source_color = vec3(1.0, 0.69, 0.49);
uniform vec3 toward_sun = vec3(0.18, 0.40, -0.90);
// 0 is the cold minute before the sun, 1 the finished morning.
uniform float hour = 1.0;
varying flat vec4 paint;
varying flat float distance_haze;
varying float height;

void vertex() {
	paint = vec4(COLOR.rgb, UV.x);
	distance_haze = INSTANCE_CUSTOM.x;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 tint = pow(paint.rgb, vec3(2.2));
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float mist = distance_haze + 0.22 * (1.0 - smoothstep(-1.2, 2.4, height));
	if (paint.a > 2.5) {
		// Lamps behind the panes go out as the day comes up.
		ALBEDO = mix(tint * mix(1.15, 0.72, hour), haze, mist * 0.45);
	} else {
		vec3 shade = mix(vec3(0.27, 0.29, 0.50), vec3(0.80), hour);
		vec3 sun = mix(vec3(1.05, 0.40, 0.18), vec3(1.0, 0.86, 0.72), hour);
		vec3 lit = tint * (shade + 0.62 * max(dot(n, toward_sun), 0.0) * sun);
		ALBEDO = mix(lit, haze, mist);
	}
}
