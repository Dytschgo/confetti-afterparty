shader_type spatial;
// The three ballroom chandeliers, with drive_fittings.gdshader's finishes. Each
// one has its own strength, so the second portrait can light them in turn.
uniform vec3 lit = vec3(1.0);
varying flat vec2 finish;
varying flat float on;

void vertex() {
	finish = UV;
	float z = MODEL_MATRIX[3].z;
	on = z < -3.0 ? lit.x : (z > 3.0 ? lit.z : lit.y);
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 n = normalize(NORMAL);
	vec3 reflection = reflect(-VIEW, n);
	float bar = smoothstep(0.50, 0.68, reflection.y) * (1.0 - smoothstep(0.80, 0.97, reflection.y));
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	float power = mix(0.20, 1.0, on);
	if (finish.x > 4.5) {
		vec3 bent = refract(-VIEW, n, 0.66);
		vec3 bend = (INV_VIEW_MATRIX * vec4(bent, 0.0)).xyz;
		float fire = fract(dot(bend, vec3(2.7, 4.3, 3.1)));
		float spark = smoothstep(0.62, 0.95, fire);
		ALBEDO = tint * 0.32;
		ROUGHNESS = 0.08;
		vec3 cold = tint * (0.10 + 0.20 * fire) * vec3(0.62, 0.70, 1.0);
		vec3 warm = tint * (0.18 + 0.56 * fire) * mix(vec3(0.86, 0.66, 0.80), vec3(1.0, 0.86, 0.62), fire)
				+ vec3(1.0, 0.84, 0.55) * (1.7 * spark + 0.40 * edge);
		EMISSION = mix(cold, warm, on);
	} else if (finish.x > 2.5) {
		// Candle flames.
		ALBEDO = tint * mix(0.45, 0.2, on);
		EMISSION = tint * mix(0.03, 2.9, on);
		ROUGHNESS = 0.3;
	} else if (finish.x > 1.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.3;
		EMISSION = (tint * 0.30 + vec3(1.0, 0.90, 0.70) * (0.12 * bar + 0.08 * edge)) * power;
	} else {
		ALBEDO = tint;
		ROUGHNESS = 0.34;
		METALLIC = 0.42;
		EMISSION = tint * (0.16 + 0.50 * bar + 0.24 * edge) * power;
	}
}
