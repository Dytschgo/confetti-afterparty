shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// The sky round the Sunrise Ballroom. sunrise_morning.gd sets the hour and the
// place of the sun, the same place the window light on the paper comes from.
uniform vec3 toward_sun = vec3(0.26, 0.38, -0.89);
uniform float hour = 1.0;
uniform bool detailed = true;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float wisps(vec2 p) {
	// Two crossing swells stretched along the horizon. No texture, no noise.
	float a = sin(p.x * 2.1 + 1.7 * sin(p.y * 1.3) + p.y * 5.0);
	float b = sin(p.x * 5.3 - p.y * 9.0 + 1.9 * sin(p.x * 1.1 + 2.0));
	float c = sin(p.x * 11.0 + p.y * 17.0 + 2.3 * sin(p.x * 2.9));
	return 0.5 + 0.25 * a + 0.17 * b + 0.08 * c;
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	float up = max(ray.y, 0.0);
	float near = dot(ray, toward_sun);
	float side = 0.5 + 0.5 * dot(normalize(ray.xz + vec2(1e-5)), normalize(toward_sun.xz));
	vec3 band = mix(mix(vec3(0.080, 0.090, 0.225), vec3(0.88, 0.27, 0.15), side * side * side * side),
			mix(vec3(0.60, 0.70, 0.86), vec3(1.0, 0.76, 0.47), side * side), hour);
	vec3 top = mix(vec3(0.014, 0.024, 0.100), vec3(0.17, 0.35, 0.72), hour);
	vec3 mid = mix(vec3(0.090, 0.070, 0.215), vec3(0.50, 0.60, 0.82), hour);
	vec3 sky = mix(band, mid, smoothstep(0.02, 0.26, up));
	sky = mix(sky, top, smoothstep(0.16, 0.74, up));
	if (detailed && up > 0.05 && up < 0.72) {
		// Cloud bars, lit from below while the sun is still low.
		vec2 plane = vec2(ray.x * 2.6 - ray.z * 1.4, up * 7.5);
		float cloud = smoothstep(0.52, 0.86, wisps(plane)) * smoothstep(0.05, 0.15, up) * (1.0 - smoothstep(0.38, 0.72, up));
		vec3 lit = mix(mix(vec3(0.13, 0.09, 0.22), vec3(0.95, 0.33, 0.20), side * side * side), vec3(1.0, 0.92, 0.80), hour);
		sky = mix(sky, lit, cloud * mix(0.62, 0.55, hour));
	}
	float halo = max(near, 0.0);
	sky += mix(vec3(0.90, 0.27, 0.08), vec3(0.85, 0.56, 0.24), hour) * (0.34 * pow(halo, 9.0) + 0.75 * pow(halo, 130.0));
	// A little over two degrees across, large enough to read behind a glazing bar.
	float disc = smoothstep(0.99885, 0.99915, near);
	sky = mix(sky, mix(vec3(3.2, 1.25, 0.42), vec3(3.6, 2.9, 1.7), hour), disc);
	ALBEDO = sky;
}
