shader_type spatial;
render_mode cull_disabled, unshaded;

// Per-instance random seeds keep the thousands of ballistic paths off the CPU.
uniform float age;
uniform int mode;
uniform float height;
uniform float motion;
uniform float stopped = 1e9;
varying vec3 tint;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec3 p = vec3(0.0);
	float w = 0.2;
	float angle = seed.y * 6.283185 + age * motion * (2.0 + seed.x * 5.0);
	if (mode == 0) {
		float t = fract(seed.z + age * motion * 0.55);
		p = vec3((seed.x - 0.5) * (2.28 + 0.56 * t), -height * t * t,
			t * 4.0 + (seed.y - 0.5) * (0.2 + t * 0.94));
		w = 0.04 + seed.w * 0.04;
		if (age - t / (motion * 0.55) > stopped) {
			w = 0.0;
		}
	} else if (mode == 1) {
		// A radial fan with multiple launch times. High petals rise near the
		// axis and the outer petals skim the banks instead of filling a box.
		float t = max(0.0, age - seed.w * 0.51);
		float az = seed.x * 6.283185 + motion * t * (0.7 + seed.y * 1.6);
		float spread = sqrt(seed.y);
		float speed = 19.0 + 25.0 * seed.z;
		float distance_out = t * speed * spread;
		p = vec3(sin(az), 0.0, cos(az) * 0.83) * distance_out;
		p.y = speed * sqrt(max(0.0, 1.0 - seed.y)) * t - 9.2 * t * t;
		p.y += 1.9 * sin(az*3.0 + 4.0*t) * t;
		p *= mix(0.48, 1.0, motion);
		w = (0.15 + 0.51 * seed.w) * (1.0 - smoothstep(1.85, 2.79, age));
		w *= smoothstep(0.0, 0.09, t);
		float depth = -(MODELVIEW_MATRIX * vec4(p, 1.0)).z;
		w *= smoothstep(2.0, 14.0, depth);
		// Let the rising face show through the foreground.
		w *= mix(0.12, 1.0, smoothstep(3.0, 8.5, abs(p.x)));
	} else if (mode == 4) {
		// Timed secondary starbursts on both sides and high over the crest.
		float group_id = floor(seed.x * 5.0);
		float side = mod(group_id, 2.0) * 2.0 - 1.0;
		float t = max(0.0, age - 0.18 - group_id * 0.101 - seed.w * 0.08);
		float a = seed.y * 6.283185;
		float r = t * (12.0 + 15.0 * seed.z) * mix(0.54, 1.0, motion);
		p = vec3(side * (13.0 + group_id*3.1), 15.0 + 6.0 * cos(group_id*2.2), -4.0);
		p += vec3(cos(a)*r, sin(a)*r - t*t*7.6, (seed.w - 0.5) * r);
		w = (0.17 + 0.46 * seed.w) * smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.52, 1.31, t));
		angle = a;
	}
	vec2 v = VERTEX.xy * w;
	if (mode == 1) {
		float tilt = seed.z * 6.283185 + age * motion * 7.0;
		VERTEX.z = v.x * sin(tilt);
		v.x *= cos(tilt);
		v.y *= 0.72;
	} else {
		VERTEX.z = v.x * sin(angle);
	}
	if (mode == 4) {
		v.x *= 2.7;
	}
	VERTEX.xy = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * v;
	VERTEX += p;
	tint = COLOR.rgb;
}

void fragment() {
	vec2 d = abs(UV - vec2(0.5));
	if (mode == 4 && min(d.x, d.y) * 4.0 + max(d.x, d.y) > 0.5) {
		discard;
	}
	ALBEDO = tint;
	if (mode == 1) {
		ALBEDO *= 0.79 + 0.39 * UV.x;
	}
}
