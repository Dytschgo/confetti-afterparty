shader_type spatial;
render_mode cull_disabled;

uniform float flow_time;
uniform bool river = false;
varying vec3 local;

float hash_cell(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float flow_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), f.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + 1.0), f.x), f.y);
}

float flow_fbm(vec2 p) {
	return 0.57 * flow_noise(p) + 0.28 * flow_noise(p * 2.14 + 4.8)
		+ 0.15 * flow_noise(p * 4.53 - 6.1);
}

void vertex() {
	local = VERTEX;
	if (!river && UV.x > 1.5) {
		VERTEX.y += 0.09 * sin(6.0 * flow_time + 3.2 * VERTEX.x + 2.6 * VERTEX.z);
	}
}

void fragment() {
	if (river) {
		float current = local.x - flow_time * 2.85;
		float cross_stream = local.z - 27.0;
		vec2 flow = vec2(current * 0.21, cross_stream * 0.72);
		float eddies = flow_fbm(flow + vec2(0.0, 0.14 * sin(current * 0.57)));
		float chop = flow_fbm(vec2(current * 0.43, cross_stream * 2.8) + eddies * 1.1);
		float ripple = 0.5 + 0.5 * sin(current * 1.55 + cross_stream * 7.0 + eddies * 6.0);
		float brightness = smoothstep(0.17, 0.83, eddies * 0.67 + chop * 0.24 + ripple * 0.09);
		vec3 deep = vec3(0.08, 0.44, 0.58);
		vec3 sunlit = vec3(0.32, 0.78, 0.90);
		vec3 water = mix(deep, sunlit, brightness);
		float streaks = smoothstep(0.64, 0.91, chop * 0.84 + ripple * 0.16);
		float bank = smoothstep(3.70, 4.98, abs(cross_stream) + eddies * 0.36 - 0.18);
		float aeration = clamp(streaks * 0.63 + bank * (0.05 + 0.62 * eddies), 0.0, 0.82);
		vec3 slope = normalize(vec3(0.035 * cos(current * 1.55 + cross_stream * 7.0),
			1.0, 0.11 * (ripple - 0.5) + 0.05 * (chop - eddies)));
		NORMAL = normalize((VIEW_MATRIX * vec4(slope, 0.0)).xyz);
		ALBEDO = mix(water, vec3(0.90, 0.98, 1.0), aeration);
		EMISSION = mix(water * 0.22, ALBEDO * 0.32, aeration);
		ROUGHNESS = 0.28 + 0.47 * aeration;
	} else {
		bool foam = UV.x > 1.5;
		float t = UV.y - flow_time * 1.75;
		float u = UV.x + 0.011 * sin(13.0 * t + 17.0 * UV.x)
			+ 0.017 * cos(6.0 * t + 31.0 * UV.x);
		float strand = 0.50 + 0.29 * sin(144.0 * u + 4.0 * t) + 0.21 * cos(314.0 * u - 3.0 * t);
		float glint = sin(77.0 * u + 13.0 * t) * sin(185.0 * u - 23.0 * t);
		float lip = 1.0 - smoothstep(0.0, 1.6, min(abs(local.y - 14.5),
			min(abs(local.y - 6.75), abs(local.y))));
		float aeration = foam ? 0.82 + 0.15 * glint
			: max(smoothstep(0.55, 0.98, strand + 0.3 * glint), lip * (0.68 + 0.27 * strand));
		vec3 water = mix(vec3(0.07, 0.46, 0.64), vec3(0.41, 0.88, 0.98), strand * 0.87);
		ALBEDO = mix(water, vec3(0.91, 0.99, 1.0), clamp(aeration, 0.0, 1.0));
		EMISSION = ALBEDO * (0.11 + 0.14 * aeration);
		ROUGHNESS = 0.23 + 0.51 * aeration;
	}
}
