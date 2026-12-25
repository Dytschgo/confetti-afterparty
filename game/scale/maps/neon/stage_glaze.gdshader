shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float soft_line(float distance_to_line, float radius) {
	return 1.0 - smoothstep(radius * 0.25, radius, abs(distance_to_line));
}

vec3 reflected_equalizer(vec2 hit) {
	float cross_stage = abs(hit.x);
	float index = clamp(floor((cross_stage - 1.245) / 0.406 + 0.5), 0.0, 11.0);
	float column = abs(cross_stage - 1.245 - 0.406 * index);
	float bottom = index < 6.0 ? 6.67 : 1.32;
	float top = 9.89 - 1.51 * abs(sin(index * 0.872)) - 0.038 * index;
	float segments = max(3.0, floor((top - bottom) / 0.34));
	float row = fract((hit.y - bottom) * segments / (top - bottom));
	float mask = soft_line(column, 0.243) * (0.46 + 0.54 * soft_line(row - 0.5, 0.55));
	mask *= smoothstep(bottom - 0.21, bottom + 0.15, hit.y);
	mask *= 1.0 - smoothstep(top - 0.12, top + 0.27, hit.y);
	vec3 tint = mix(vec3(0.04, 0.78, 1.0), vec3(0.43, 0.21, 0.91), smoothstep(1.4, 6.7, hit.y));
	return mix(tint, vec3(1.0, 0.04, 0.43), smoothstep(6.5, 9.2, hit.y)) * mask;
}

vec3 reflected_portal(vec2 hit) {
	vec3 traces = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float stripe = float(i);
		vec2 radii = vec2(1.61 + 0.213 * stripe, 1.176 + 0.21 * stripe);
		vec2 arch = vec2(hit.x, max(0.0, hit.y - 2.67)) / radii;
		float edge = soft_line(length(arch) - 1.0, 0.086);
		traces += edge * (i == 0 ? vec3(0.07, 0.85, 1.0) : (i == 1 ? vec3(1.0, 0.55, 0.13) : vec3(1.0, 0.07, 0.33)));
	}
	vec2 star = hit - vec2(0.0, 2.457);
	float angle = atan(star.x, star.y + 0.00001);
	float arm = abs(mod(angle + 0.628319, 1.256637) - 0.628319);
	float outline = 0.309 / cos(arm - 1.09);
	traces += soft_line(length(star) - outline, 0.124) * vec3(1.0, 0.22, 0.37);
	return traces * smoothstep(-0.07, 0.32, hit.y);
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	ray.y = abs(ray.y);
	vec2 p = world.xz;
	float ripple = sin(13.8 * p.x + 10.2 * p.y) * sin(12.1 * p.y - 5.3 * p.x);
	ripple *= 1.0 - smoothstep(0.035, 0.145, length(fwidth(p)));
	ray.xz += 0.0035 * ripple;
	vec3 glow = vec3(0.0);
	float wall = (-11.17 - p.y) / min(-0.015, ray.z);
	if (ray.z < -0.015 && wall > 0.0) {
		glow += 0.83 * reflected_equalizer(vec2(p.x + ray.x * wall, ray.y * wall));
		float portal = (-10.62 - p.y) / ray.z;
		if (portal > 0.0) {
			glow += 0.58 * reflected_portal(vec2(p.x + ray.x * portal, ray.y * portal));
		}
	}
	vec2 ring_hit = p + ray.xz * (11.93 / max(0.025, ray.y)) - vec2(0.0, -8.72);
	float rig = soft_line(length(ring_hit) - 4.71, 0.27);
	float inner = soft_line(length(ring_hit) - 2.19, 0.22);
	float lamps = pow(abs(cos(7.0 * atan(ring_hit.y, ring_hit.x + 0.00001))), 18.0);
	glow += rig * mix(vec3(0.60, 0.07, 0.22), vec3(1.0, 0.55, 0.21), lamps);
	glow += inner * vec3(0.04, 0.72, 1.0);
	ALBEDO = glow;
	ALPHA = (0.54 + 0.04 * ripple) * (1.0 - smoothstep(0.52, 0.94, ray.y));
}
