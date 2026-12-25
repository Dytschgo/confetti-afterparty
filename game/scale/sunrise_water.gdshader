shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The bay below the ballroom's windows. It mirrors the sky of dawn.gdshader,
// broken by ripples that flatten out with the distance. The old foam slats
// carry the same paint and so vanish in it.
uniform vec3 toward_sun = vec3(0.26, 0.38, -0.89);
uniform float hour = 1.0;
uniform vec3 haze : source_color = vec3(1.0, 0.69, 0.49);
uniform float drift = 1.0; // 0 holds the water still.
uniform bool detailed = true;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Slope of one long-crested wave: direction, waves per metre and speed.
vec2 swell(vec2 p, vec2 way, float rate, float speed, float t) {
	float bend = 0.9 * sin(dot(p, vec2(-way.y, way.x)) * rate * 0.31 + way.x * 5.0);
	float phase = dot(p, way) * rate + bend + t * speed;
	// Waves smaller than a pixel would only shimmer.
	return way * cos(phase) * (1.0 - smoothstep(0.7, 2.2, fwidth(phase)));
}

void fragment() {
	vec2 p = world.xz;
	float t = TIME * drift;
	vec3 to = world - CAMERA_POSITION_WORLD;
	float away = length(to);
	vec3 ray = to / away;
	vec2 slope = 0.050 * swell(p, vec2(0.80, 0.60), 1.9, 0.8, t);
	slope += 0.045 * swell(p, vec2(-0.55, 0.84), 3.1, 1.1, t);
	if (detailed) {
		slope += 0.040 * swell(p, vec2(0.98, -0.17), 5.3, 1.5, t);
		slope += 0.034 * swell(p, vec2(0.28, 0.96), 8.9, 2.0, t);
		slope += 0.024 * swell(p, vec2(-0.87, 0.50), 15.1, 2.7, t);
	}
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 back = reflect(ray, n);
	back.y = abs(back.y);
	float side = 0.5 + 0.5 * dot(normalize(back.xz + vec2(1e-5)), normalize(toward_sun.xz));
	vec3 band = mix(mix(vec3(0.080, 0.090, 0.225), vec3(0.88, 0.27, 0.15), side * side * side * side),
			mix(vec3(0.60, 0.70, 0.86), vec3(1.0, 0.76, 0.47), side * side), hour);
	vec3 top = mix(vec3(0.014, 0.024, 0.100), vec3(0.17, 0.35, 0.72), hour);
	vec3 sky = mix(band, top, smoothstep(0.02, 0.55, back.y));
	vec3 deep = mix(vec3(0.012, 0.022, 0.070), vec3(0.030, 0.150, 0.230), hour);
	float shine = 0.06 + 0.94 * pow(1.0 - clamp(dot(-ray, n), 0.0, 1.0), 4.0);
	vec3 water = mix(deep, sky, clamp(shine * 1.15, 0.0, 0.92));
	// The far shore stands dark in the water just in front of it.
	float shore = smoothstep(24.0, 33.0, max(abs(p.x), abs(p.y)));
	water *= 1.0 - 0.38 * shore * (0.75 + 6.0 * slope.x);
	// The path of the sun.
	float glint = max(dot(back, toward_sun), 0.0);
	water += mix(vec3(1.0, 0.38, 0.14), vec3(1.0, 0.80, 0.50), hour) * (0.30 * pow(glint, 22.0) + 1.1 * pow(glint, 420.0));
	ALBEDO = mix(water, haze, 0.22 * smoothstep(12.0, 40.0, away));
}
