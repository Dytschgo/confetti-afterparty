shader_type spatial;
// The After Hours' lamps from scripts/blender/club_lights.py. One material for
// all of them: every instance has its own colour and says how far it is lit.
instance uniform vec3 ink : source_color = vec3(1.0);
instance uniform float lit = 0.0;
// 0 a plain lamp, 1 a pane of floor glass, 2 the drawing on it.
instance uniform float pane = 0.0;
varying flat vec2 finish;

void vertex() {
	finish = UV;
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 n = normalize(NORMAL);
	vec3 reflection = reflect(-VIEW, n);
	float bar = smoothstep(0.50, 0.68, reflection.y) * (1.0 - smoothstep(0.80, 0.97, reflection.y));
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	if (finish.x > 2.5) {
		if (pane > 1.5) {
			ALBEDO = vec3(0.05);
			EMISSION = mix(ink * 0.30, vec3(1.0, 0.97, 0.90) * 1.15, clamp(lit, 0.0, 1.0));
		} else {
			float glass = pane > 0.5 ? 0.62 : 1.0;
			ALBEDO = ink * (pane > 0.5 ? 0.05 : 0.14);
			EMISSION = ink * (mix(0.045, 1.25, lit) * glass + 0.10 * edge) + vec3(0.16) * lit * (1.0 - glass) * edge;
		}
		ROUGHNESS = 0.22;
	} else if (finish.x > 1.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.32;
		EMISSION = tint * 0.10 + vec3(0.9, 0.95, 1.0) * (0.09 * bar + 0.05 * edge);
	} else if (finish.x > 0.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.34;
		METALLIC = 0.42;
		EMISSION = tint * (0.10 + 0.34 * bar + 0.20 * edge);
	} else {
		ALBEDO = tint;
		ROUGHNESS = 0.66;
	}
}
