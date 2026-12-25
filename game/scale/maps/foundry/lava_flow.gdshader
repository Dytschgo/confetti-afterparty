shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// Molten basalt cascades: dark crust broken by bright veins that slide
// downhill (towards -X and -Y) in world space, so every braid of the
// sculpted falls in foundry_lava_cliffs.glb flows the same way.

uniform float seconds = 0.0;
uniform float heat = 1.0;
uniform bool detailed = true;
varying vec3 world;

float lava_hash(vec3 p) {
	p = fract(p * vec3(.1031, .1103, .0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float lava_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(lava_hash(i), lava_hash(i + vec3(1, 0, 0)), f.x),
			mix(lava_hash(i + vec3(0, 1, 0)), lava_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(lava_hash(i + vec3(0, 0, 1)), lava_hash(i + vec3(1, 0, 1)), f.x),
			mix(lava_hash(i + vec3(0, 1, 1)), lava_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Sample upstream: the pattern travels at (-0.55, -0.9, 0) m/s.
	vec3 flow = world + vec3(seconds * .55, seconds * .9, 0.0);
	float n = lava_noise(flow * vec3(1.7, 1.2, 1.7));
	if (detailed) {
		n = n * .62 + lava_noise(flow * 4.3 + 7.1) * .38;
	}
	float vein = smoothstep(.36, .74, n);
	float pulse = .9 + .1 * sin(seconds * 1.3 + world.z * .7 + world.y * 1.1);
	vec3 crust = vec3(.30, .055, .03);
	vec3 molten = vec3(1.0, .40, .07);
	vec3 core = vec3(1.0, .84, .42);
	vec3 colour = mix(crust, molten, clamp(vein * heat, 0.0, 1.0));
	colour = mix(colour, core, smoothstep(.68, .95, n) * clamp(heat - .3, 0.0, 1.0));
	colour *= pulse * (.9 + .45 * heat);
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour, vec3(2.2));
}
