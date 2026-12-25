shader_type spatial;
// Cast and machined parts of the held machine and the hotel doors' sister
// finish. One material for a whole assembly: COLOR is the sRGB tint, UV.x the
// finish (matte, metal, enamel, glow, 5 cut glass), UV.y the role (own tint, dye, trim).
uniform vec3 dye : source_color = vec3(1.0);
uniform vec3 trim : source_color = vec3(1.0);
varying flat vec2 finish;

void vertex() {
	finish = UV;
}

void fragment() {
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	if (finish.y > 1.5) {
		tint *= trim;
	} else if (finish.y > 0.5) {
		tint *= dye;
	}
	vec3 n = normalize(NORMAL);
	vec3 reflection = reflect(-VIEW, n);
	// The same overhead strip that runs across the enamel shell, so brass and
	// steel keep a crisp glint in rooms without a reflection probe.
	float bar = smoothstep(0.50, 0.68, reflection.y) * (1.0 - smoothstep(0.80, 0.97, reflection.y));
	float floor_bounce = smoothstep(0.1, 0.9, -reflection.y);
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	if (finish.x > 4.5) {
		// Cut glass. Each facet bends its own piece of the warm room, so a
		// solid drop sparkles without a transparent pass.
		vec3 bent = refract(-VIEW, n, 0.66);
		vec3 bend = (INV_VIEW_MATRIX * vec4(bent, 0.0)).xyz;
		float fire = fract(dot(bend, vec3(2.7, 4.3, 3.1)));
		float spark = smoothstep(0.62, 0.95, fire);
		ALBEDO = tint * 0.32;
		ROUGHNESS = 0.08;
		METALLIC = 0.0;
		EMISSION = tint * (0.16 + 0.50 * fire) * mix(vec3(0.78, 0.66, 0.95), vec3(1.0, 0.86, 0.62), fire)
				+ vec3(1.0, 0.88, 0.64) * (1.25 * spark + 0.35 * edge);
	} else if (finish.x > 2.5) {
		ALBEDO = tint * 0.2;
		EMISSION = tint * 0.86;
		ROUGHNESS = 0.3;
	} else if (finish.x > 1.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.3;
		METALLIC = 0.04;
		EMISSION = tint * 0.16 + vec3(1.0, 0.96, 0.85) * (0.10 * bar + 0.05 * edge);
	} else if (finish.x > 0.5) {
		ALBEDO = tint;
		ROUGHNESS = 0.34;
		METALLIC = 0.42;
		EMISSION = tint * (0.13 + 0.42 * bar + 0.10 * floor_bounce + 0.22 * edge);
	} else {
		ALBEDO = tint;
		ROUGHNESS = 0.62;
		EMISSION = tint * 0.12 + vec3(0.02) * edge;
	}
}
