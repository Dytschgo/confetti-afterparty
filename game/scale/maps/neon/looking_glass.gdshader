shader_type spatial;
render_mode unshaded;

// The dressing-room mirrors look back over the rear aisle. Trace the night
// outside from the reflected ray: dusk, towers, the viaduct and the deck.
// COLOR.r rises toward the frame, where the bulbs spill on to the glass.
varying vec3 world;
varying vec3 face;

float cell(vec2 v) {
	vec3 p = fract(vec3(v.xyx) * vec3(0.1031,0.1030,0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec4 tower(float a, float h, float pitch, float seed) {
	float column = floor(a * pitch);
	float u = fract(a * pitch) - 0.5;
	float tall = 0.10 + 0.30 * cell(vec2(column, seed));
	// Two setbacks and a mast make the hall's deco skyline.
	float wide = h < tall * 0.62 ? 0.42 : (h < tall * 0.86 ? 0.29 : 0.16);
	float body = step(abs(u), wide) * step(h, tall);
	body = max(body, step(abs(u), 0.012) * step(h, tall + 0.07));
	vec2 pane = vec2(u * 9.0, h * 46.0);
	vec2 inside = abs(fract(pane) - 0.5);
	float lit = step(0.72, cell(floor(pane) + column * 7.0 + seed)) * step(inside.x, 0.26) * step(inside.y, 0.30);
	vec3 wall = mix(vec3(0.10,0.10,0.24), vec3(0.16,0.17,0.36), h / tall);
	return vec4(mix(wall, vec3(1.0,0.84,0.52), lit * step(h, tall)), body);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 d = reflect(normalize(world - CAMERA_POSITION_WORLD), normalize(face));
	float h = d.y / max(length(d.xz), 0.001);
	float a = atan(d.x, d.z);
	vec3 colour = mix(vec3(0.98,0.37,0.36), vec3(0.49,0.32,0.72), smoothstep(-0.06,0.20,h));
	colour = mix(colour, vec3(0.065,0.20,0.51), smoothstep(0.06,0.40,h));
	colour = mix(colour, vec3(0.026,0.037,0.16), smoothstep(0.29,0.89,h));
	vec4 far = tower(a, h + 0.05, 5.1, 3.0);
	colour = mix(colour, mix(far.rgb, vec3(0.42,0.30,0.62), 0.45), far.a);
	vec4 near = tower(a + 0.13, h + 0.09, 3.3, 11.0);
	colour = mix(colour, near.rgb, near.a);
	// The viaduct and its golden string course, then the lacquered floor.
	float bridge = smoothstep(0.075,0.08,h) * (1.0 - smoothstep(0.115,0.12,h));
	colour = mix(colour, vec3(0.19,0.22,0.38), bridge);
	colour = mix(colour, vec3(1.0,0.70,0.33), smoothstep(0.112,0.115,h) * (1.0 - smoothstep(0.122,0.125,h)));
	// Railing: the night goes on between its uprights down to the coping.
	float upright = smoothstep(0.30,0.26,abs(fract(a * 9.0) - 0.5) * 9.0);
	colour = mix(colour, vec3(0.78,0.46,0.24), upright * step(h,-0.05));
	vec3 deck = mix(vec3(0.44,0.20,0.42), vec3(0.10,0.07,0.17), smoothstep(-0.14,-0.62,h));
	colour = mix(deck, colour, smoothstep(-0.165,-0.16,h));
	float rail = smoothstep(0.009,0.005,abs(h + 0.052));
	rail = max(rail, smoothstep(0.012,0.008,abs(h + 0.158)));
	colour = mix(colour, vec3(1.0,0.76,0.42), rail);
	// Silvering, a slanted sheen and the warmth of the lamps.
	colour = mix(colour, vec3(0.60,0.72,0.92), 0.11);
	float sheen = smoothstep(0.10,0.0,abs(fract((world.x + world.y * 0.55) * 0.42) - 0.42));
	colour += vec3(0.55,0.68,0.90) * 0.10 * sheen;
	colour += vec3(1.0,0.66,0.32) * 0.62 * pow(clamp(COLOR.r, 0.0, 1.0), 2.4);
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour, vec3(2.2));
}
