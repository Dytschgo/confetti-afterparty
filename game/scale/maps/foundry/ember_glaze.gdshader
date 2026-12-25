shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, fog_disabled;
// Furnace light on polished obsidian: pools on the stone and long smeared
// reflections of the court's three hottest objects.
uniform bool still = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float smear(vec3 at, vec3 ray, vec3 lamp, float wide, float tall) {
	vec3 to = lamp - at;
	float turn = atan(ray.x * to.z - ray.z * to.x, ray.x * to.x + ray.z * to.z);
	float lift = atan(ray.y, length(ray.xz)) - atan(to.y, length(to.xz));
	return exp(-turn * turn / (wide * wide) - lift * lift / (tall * tall));
}

float pool(vec3 at, vec2 centre, vec2 reach) {
	vec2 d = (at.xz - centre) / reach;
	return exp(-dot(d, d) * 2.2);
}

void fragment() {
	float t = still ? 0.0 : TIME;
	vec3 view = world - CAMERA_POSITION_WORLD;
	float ripple = sin(world.x * 3.1 + sin(world.z * 1.7) * 2.0 + t * .35)
		* sin(world.z * 4.3 - sin(world.x * 2.3) * 1.6 - t * .27);
	vec3 ray = normalize(vec3(view.x, -view.y, view.z));
	ray.x += ripple * .012;
	ray.y += ripple * .022;
	float grazing = mix(.35, 1.0, pow(1.0 - clamp(ray.y, 0.0, 1.0), 3.0));

	vec3 glow = vec3(1.0, .43, .09) * smear(world, ray, vec3(-9.25, 2.4, -14.2), .085, .2) * .52;
	glow += vec3(1.0, .72, .24) * smear(world, ray, vec3(-9.25, 6.3, -14.2), .07, .11) * .3;
	glow += vec3(1.0, .38, .06) * smear(world, ray, vec3(0.0, 4.0, -14.0), .15, .24) * .34;
	glow += vec3(1.0, .57, .14) * smear(world, ray, vec3(8.0, 3.6, -18.6), .09, .2) * .55;
	glow += vec3(1.0, .76, .28) * smear(world, ray, vec3(0.0, 8.3, -7.0), .42, .055) * .14;
	glow *= grazing;

	float warmth = pool(world, vec2(-7.4, -10.2), vec2(5.0, 4.0)) + pool(world, vec2(8.4, -12.4), vec2(5.0, 4.4))
		+ pool(world, vec2(0.0, -8.6), vec2(4.6, 3.4)) + pool(world, vec2(-19.0, 11.0), vec2(5.5, 5.0)) * .7
		+ pool(world, vec2(19.0, 6.0), vec2(5.5, 5.0)) * .7;
	glow += vec3(1.0, .33, .07) * warmth * (.075 + .012 * ripple);

	ALBEDO = OUTPUT_IS_SRGB ? glow : pow(glow, vec3(2.2));
	ALPHA = 1.0;
}
