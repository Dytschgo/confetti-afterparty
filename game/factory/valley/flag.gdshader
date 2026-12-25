shader_type spatial;
render_mode cull_disabled;

// A workshop's own paper colour with a cream sun, waved by the valley wind.
uniform vec3 dye : source_color = vec3(1.0, 0.3, 0.5);
uniform float clock;
uniform float open = 0.0; // Furled at 0, flying at 1.

vec3 fly(vec3 p, vec2 uv) {
	float loose = uv.x * open;
	float wave = sin(uv.x * 7.4 - clock * 3.1 + uv.y * 1.1) * 0.52 + sin(uv.x * 12.7 - clock * 4.7 - uv.y * 2.3) * 0.17;
	p.x *= mix(0.07, 0.97, open);
	p.z += wave * loose;
	p.y -= 0.55 * uv.x * uv.x * (1.0 - 0.45 * open) + (1.0 - open) * uv.x * 0.8;
	return p;
}

void vertex() {
	vec3 across = fly(VERTEX + vec3(0.12, 0.0, 0.0), UV + vec2(0.016, 0.0));
	vec3 down = fly(VERTEX - vec3(0.0, 0.12, 0.0), UV + vec2(0.0, 0.028));
	VERTEX = fly(VERTEX, UV);
	NORMAL = normalize(cross(down - VERTEX, across - VERTEX));
}

void fragment() {
	vec2 p = (UV - vec2(0.43, 0.5)) * vec2(1.77, 1.0);
	float r = length(p);
	float a = atan(p.y, p.x);
	float ray = abs(fract(a * 12.0 / 6.2831853) - 0.5) * 2.0;
	float aa = fwidth(r) + 0.004;
	float disc = 1.0 - smoothstep(0.17 - aa, 0.17 + aa, r);
	float tip = mix(0.33, 0.21, ray);
	float rays = (1.0 - smoothstep(tip - aa, tip + aa, r)) * smoothstep(0.19, 0.19 + aa, r);
	float hem = max(1.0 - smoothstep(0.045, 0.055, UV.y), smoothstep(0.945, 0.955, UV.y));
	ALBEDO = mix(dye, vec3(1.0, 0.84, 0.52), max(max(disc, rays), hem));
	ROUGHNESS = 0.78;
	BACKLIGHT = ALBEDO * 0.45;
}
