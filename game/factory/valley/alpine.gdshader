shader_type sky;

uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun = vec3(-0.76, 0.38, 0.53);

// Integer hash. A sine hash rounds differently in neighbouring cells, which
// cut the clouds along the cell edges.
float speck(vec2 cell) {
	uvec2 q = uvec2(ivec2(cell)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 15u;
	return float((n * 2246822519u) >> 8u) / 16777216.0;
}

float vapor(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(speck(i), speck(i + vec2(1.0, 0.0)), f.x),
			mix(speck(i + vec2(0.0, 1.0)), speck(i + vec2(1.0)), f.x), f.y);
}

void sky() {
	float h = max(EYEDIR.y, 0.0);
	// Late afternoon: gold at the rim, then a soft green blue, then deep blue.
	vec3 day = mix(vec3(1.0, 0.74, 0.45), vec3(0.60, 0.79, 0.83), smoothstep(0.02, 0.24, h));
	day = mix(day, vec3(0.10, 0.36, 0.66), smoothstep(0.17, 0.72, h));
	vec3 evening = mix(vec3(1.0, 0.74, 0.26), vec3(0.93, 0.28, 0.32), smoothstep(0.14, 0.32, h));
	evening = mix(evening, vec3(0.32, 0.115, 0.49), smoothstep(0.25, 0.49, h));
	evening = mix(evening, vec3(0.08, 0.035, 0.25), smoothstep(0.42, 0.78, h));

	// Fixed glints on the upper hemisphere appear with the last detonation.
	if (dusk > 0.0 && h > 0.3) {
		vec2 cell = EYEDIR.xz / h * 9.0;
		float seed = fract(sin(dot(floor(cell), vec2(37.1, 81.3))) * 14621.3);
		vec2 d = abs(fract(cell) - 0.25 - 0.5 * vec2(seed, fract(seed * 17.0)));
		float rays = min(d.x, d.y) * 5.0 + max(d.x, d.y);
		float sparkle = 1.0 - smoothstep(0.0, 0.22, rays);
		evening += vec3(1.0, 0.8, 0.39) * sparkle * step(0.69, seed) * smoothstep(0.3, 0.48, h);
	}
	vec2 p = EYEDIR.xz * 2.1 / max(h, 0.17);
	float banks = vapor(p) * 0.58 + vapor(p * 2.6) * 0.27 + vapor(p * 6.2) * 0.15;
	float cloud = smoothstep(0.54, 0.69, banks) * smoothstep(0.16, 0.4, h);
	vec3 lining = mix(vec3(1.0,0.70,0.48), vec3(1.0,0.49,0.24), dusk);
	vec3 body = mix(vec3(1.0,0.89,0.74), vec3(0.51,0.19,0.46), dusk);
	vec3 horizon = mix(vec3(1.0,0.78,0.50), vec3(1.0,0.55,0.22), dusk);
	vec3 sky_color = mix(mix(day, evening, dusk), mix(lining, body, smoothstep(0.54, 0.72, banks)), cloud);
	COLOR = mix(sky_color, horizon, 0.42 * (1.0 - smoothstep(0.0, 0.27, h)));
	float near_sun = max(0.0, dot(EYEDIR, sun)) * (1.0 - dusk);
	COLOR += vec3(1.0, 0.62, 0.26) * (0.22 * pow(near_sun, 9.0) + 0.5 * pow(near_sun, 120.0));
	COLOR += vec3(1.0, 0.86, 0.6) * 2.4 * smoothstep(0.99955, 0.99975, near_sun);
}
