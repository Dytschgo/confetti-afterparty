shader_type spatial;
// Lobby brass, lacquer, paper and lamps from scripts/blender/lobby_morning.py.
// The hotel's fittings finish, plus the morning after: `lamp` is the circuit
// the part hangs on, `polish` takes the night's dullness off the brass.
uniform float lamp = 1.0;
uniform float hook = 0.0;
uniform float polish = 1.0;
varying flat vec2 finish;

void vertex() {
	finish = UV;
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 n = normalize(NORMAL);
	vec3 reflection = reflect(-VIEW, n);
	float bar = smoothstep(0.50, 0.68, reflection.y) * (1.0 - smoothstep(0.80, 0.97, reflection.y));
	float floor_bounce = smoothstep(0.1, 0.9, -reflection.y);
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	float shine = mix(0.42, 1.0, polish);
	if (finish.x > 4.5) {
		vec3 bent = refract(-VIEW, n, 0.66);
		vec3 bend = (INV_VIEW_MATRIX * vec4(bent, 0.0)).xyz;
		float fire = fract(dot(bend, vec3(2.7, 4.3, 3.1)));
		float spark = smoothstep(0.62, 0.95, fire);
		ALBEDO = tint * 0.32;
		ROUGHNESS = 0.08;
		vec3 night = vec3(0.10, 0.14, 0.19) * (0.4 + 0.6 * fire) + vec3(0.45, 0.60, 0.78) * (0.42 * spark + 0.2 * edge);
		vec3 lit = tint * (0.16 + 0.50 * fire) * mix(vec3(0.78, 0.66, 0.95), vec3(1.0, 0.86, 0.62), fire)
				+ vec3(1.0, 0.88, 0.64) * (1.25 * spark + 0.35 * edge);
		EMISSION = mix(night, lit, lamp);
	} else if (finish.x > 2.5) {
		float on = finish.y > 3.5 ? hook : lamp;
		ALBEDO = tint * mix(0.55, 0.2, on);
		EMISSION = tint * mix(0.05, 0.96, on);
		ROUGHNESS = 0.3;
	} else if (finish.x > 1.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.3;
		METALLIC = 0.04;
		EMISSION = tint * 0.13 + vec3(1.0, 0.96, 0.85) * (0.10 * bar + 0.05 * edge) * shine;
	} else if (finish.x > 0.5) {
		ALBEDO = tint * mix(0.72, 1.0, polish);
		ROUGHNESS = mix(0.58, 0.32, polish);
		METALLIC = 0.42;
		EMISSION = tint * (0.09 + shine * (0.04 + 0.42 * bar + 0.10 * floor_bounce + 0.22 * edge));
	} else {
		ALBEDO = tint;
		ROUGHNESS = 0.78;
		EMISSION = tint * 0.10;
	}
}
