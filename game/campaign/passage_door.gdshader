shader_type spatial;

// One finish for both batches. UV.x distinguishes lacquer, metal, opal
// and the two graduated strips in the jambs.
uniform float progress = 0.0;
uniform vec3 signal_color : source_color;
uniform float sweep = -1.0;
// UV.y names the owner of the tint: the part itself, the destination's enamel
// and glass, or the enamel and glass of the room the doorway stands in.
uniform vec3 enamel : source_color = vec3(1.0);
uniform vec3 glass : source_color = vec3(1.0);
uniform vec3 room_enamel : source_color = vec3(1.0);
uniform vec3 room_glass : source_color = vec3(1.0);
varying float elevation;
varying flat vec2 role;

void vertex() {
	elevation = VERTEX.y;
	role = UV;
}

void fragment() {
	vec3 tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
	if (role.y > 0.5) {
		tint *= role.y < 1.5 ? enamel : (role.y < 2.5 ? glass : (role.y < 3.5 ? room_enamel : room_glass));
	}
	bool brass = role.x > 0.5 && role.x < 1.5;
	METALLIC = brass ? 0.61 : 0.09;
	ROUGHNESS = brass ? 0.32 : 0.58;
	ALBEDO = tint;
	// A little bounced light keeps the dark leaf visible in the club.
	EMISSION = tint * (brass ? 0.17 : 0.09);
	// A soft overhead strip in the rolled edges, for rooms without a probe.
	vec3 mirrored = reflect(-VIEW, normalize(NORMAL));
	float strip = smoothstep(0.30, 0.62, mirrored.y) * (1.0 - smoothstep(0.80, 0.98, mirrored.y));
	EMISSION += tint * strip * (brass ? 0.34 : 0.16);
	if (role.x > 1.5) {
		if (role.x > 2.5) {
			float level = (elevation - 0.46) / 2.12;
			tint = mix(tint * 0.14, signal_color, step(level, progress));
		}
		float flash = 1.0 - smoothstep(0.0, 0.38, abs(elevation - sweep));
		ALBEDO = tint * 0.22;
		EMISSION = tint * (0.85 + 0.8 * flash);
	}
}
