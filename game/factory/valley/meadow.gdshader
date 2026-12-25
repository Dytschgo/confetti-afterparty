shader_type spatial;

varying vec2 meadow;

float grain(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float field(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 i = floor(p);
	return mix(mix(grain(i), grain(i + vec2(1.0, 0.0)), f.x),
		mix(grain(i + vec2(0.0, 1.0)), grain(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	meadow = VERTEX.xz;
}

void fragment() {
	float patchwork = 0.58 * field(meadow * 0.105) + 0.28 * field(meadow * 0.58)
		+ 0.14 * field(meadow * vec2(4.0, 2.2));
	vec3 turf = mix(vec3(0.043, 0.215, 0.18), vec3(0.17, 0.5, 0.245),
		smoothstep(0.15, 0.6, patchwork));
	turf = mix(turf, vec3(0.57, 0.72, 0.235), smoothstep(0.53, 0.89, patchwork));
	float near_blades = 1.0 - smoothstep(8.0, 28.0, length(VERTEX));
	ALBEDO = turf * (1.0 + near_blades * 0.28 * (grain(floor(meadow * vec2(22.0, 12.0))) - 0.5));
	ROUGHNESS = 0.89;
}
