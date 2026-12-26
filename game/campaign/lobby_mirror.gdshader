shader_type spatial;
render_mode specular_disabled;
// Old silver. The picture comes from lobby_mirrors.gd: the room as the mirrored
// eye sees it through exactly this glass. Without a picture (Low graphics) the
// glass is clouded and only takes the light of the room.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform vec2 glass = vec2(1.412, 2.512);
uniform float live = 0.0;
uniform float light = 1.0;
varying vec2 at;

void vertex() {
	at = VERTEX.xy / glass;
}

void fragment() {
	// The mirrored eye has its right on the left of the glass.
	vec2 where = vec2(0.5 - at.x, 0.5 - at.y);
	vec2 soft = 0.45 / vec2(textureSize(seen, 0));
	vec3 room = 0.25 * (textureLod(seen, where + soft, 0.0).rgb + textureLod(seen, where - soft, 0.0).rgb
			+ textureLod(seen, where + vec2(soft.x, -soft.y), 0.0).rgb + textureLod(seen, where + vec2(-soft.x, soft.y), 0.0).rgb);
	// Clouded silver: bright above, where the lamps are, and dim below.
	float height = at.y + 0.5;
	float cloud = 0.5 + 0.5 * sin(at.x * 5.0 + 2.2 * sin(at.y * 3.1)) * sin(at.y * 4.3 + 1.7);
	vec3 clouded = mix(vec3(0.13, 0.15, 0.17), vec3(0.38, 0.42, 0.44), smoothstep(0.0, 1.0, height + 0.12 * cloud)) * light;
	// Two slanted gleams, so that it still reads as glass.
	float slant = at.x + 0.42 * at.y;
	clouded += vec3(0.13, 0.16, 0.18) * light * (smoothstep(0.10, 0.0, abs(slant + 0.10)) + 0.6 * smoothstep(0.035, 0.0, abs(slant - 0.10)));
	// The silver has gone at the very edge.
	vec2 rim = 0.5 - abs(at);
	float worn = 1.0 - smoothstep(0.0, 0.055, min(rim.x * glass.x, rim.y * glass.y));
	float graze = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	EMISSION = mix(clouded, room * vec3(0.88, 0.90, 0.86) + vec3(0.012, 0.014, 0.012), live)
			* (1.0 - 0.45 * worn) + graze * 0.03;
}
