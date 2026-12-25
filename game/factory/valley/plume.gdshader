shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// Keep alpha blending off the solid confetti pass. One tile of noise serves every plume.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float age;
uniform int mode;
uniform float height;
uniform float motion;
// Nothing leaves the mouth after this moment; what is in the air drifts on.
uniform float stopped = 1e9;
varying vec4 tint;
varying vec2 swirl;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float clock = age * motion;
	vec3 p;
	vec2 size;
	float turn = seed.x * 6.283185;
	swirl = seed.yw + vec2(clock * 0.017, clock * 0.071);
	if (mode == 3) {
		float t = max(0.0, age - seed.w * 0.32);
		float reach = sqrt(seed.y);
		float drift = mix(0.65, 1.0, motion);
		float bloom = smoothstep(0.0, 0.47, t);
		float r = reach * (9.5 + t * 11.0) * drift * bloom;
		p = vec3(cos(turn) * r, (1.6 + seed.z * 4.4 + (1.0 - reach) * 7.6) * bloom,
			sin(turn) * r * 0.37 - 5.0);
		p.y += (2.1 + seed.w * 3.2) * t * drift;
		size = vec2(1.21, 0.92) * (6.7 + seed.z * 9.2) * bloom;
		vec3 core = mix(vec3(1.0, 0.82, 0.28), vec3(1.0, 0.32, 0.06), reach);
		tint.rgb = mix(core, COLOR.rgb, smoothstep(0.16, 0.89, reach));
		tint.a = 0.71 * (1.0 - smoothstep(0.88, 2.37, t));
		turn += clock * (seed.z - 0.5);
	} else {
		float t = fract(seed.z + clock * 0.19);
		p = vec3((seed.x - 0.5) * (0.5 + 3.1*t) + 4.5*t*t, t * height, seed.w - 0.5);
		p.x += 0.55 * sin(6.28*t + clock * 1.3) * t;
		size = vec2(1.0, 1.43) * (1.65 + 4.7*t);
		tint = vec4(COLOR.rgb, 0.68 * (1.0 - smoothstep(0.49, 1.0, t)));
		if (age - t / (0.19 * motion) > stopped) {
			size = vec2(0.0);
		}
		turn = 0.2 + t * 0.74 + 0.28 * sin(turn + clock);
	}
	vec2 corner = VERTEX.xy * size;
	vec2 offset = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
	// Form the sheet in view space so the edges never turn side-on to a player.
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(p, 1.0) + vec4(offset, 0.0, 0.0));
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float curl = texture(grain, swirl + UV * 0.64).r;
	float detail = texture(grain, UV * 1.42 - swirl * 0.67 + vec2(curl * 0.19)).r;
	float density = 0.68 * curl + 0.32 * detail;
	float edge = length(q) + 0.86 * (0.5 - density);
	float mask = (1.0 - smoothstep(0.24, 0.97, edge)) * (1.0 - smoothstep(0.83, 1.0, length(q)));
	float lining = smoothstep(0.29, 0.67, edge) * (1.0 - smoothstep(0.67, 0.91, edge));
	vec3 warm = mode == 3 ? vec3(1.0, 0.59, 0.21) : vec3(1.0, 0.86, 0.77);
	ALBEDO = tint.rgb * (0.52 + density * 0.81 - q.y * 0.24) + warm * lining * 0.42;
	ALPHA = mask * tint.a * smoothstep(0.11, 0.54, density);
}
