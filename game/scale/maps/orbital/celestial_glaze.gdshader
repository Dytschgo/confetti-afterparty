shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, fog_disabled;
// Midnight slate under the orrery: copper reflections of the eclipse, the
// library lamps and the amber star, over faint inlaid orbits.
uniform bool still = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 offset_to(vec3 at, vec3 ray, vec3 lamp) {
	vec3 to = lamp - at;
	return vec2(atan(ray.x * to.z - ray.z * to.x, ray.x * to.x + ray.z * to.z),
		atan(ray.y, length(ray.xz)) - atan(to.y, length(to.xz)));
}

float smear(vec3 at, vec3 ray, vec3 lamp, float wide, float tall) {
	vec2 d = offset_to(at, ray, lamp) / vec2(wide, tall);
	return exp(-dot(d, d));
}

float orbit(vec3 at, vec2 centre, vec2 squash, float radius, float pixel) {
	float d = abs(length((at.xz - centre) * squash) - radius);
	return 1.0 - smoothstep(.016, .016 + pixel * 1.5, d);
}

float speck(vec3 at, float pixel) {
	vec2 cell = floor(at.xz * .85);
	vec3 r = fract(vec3(cell.xyx) * vec3(.1031, .1030, .0973));
	r += dot(r, r.yzx + 33.33);
	r = fract((r.xxy + r.yzz) * r.zyx);
	vec2 d = fract(at.xz * .85) - (.2 + .6 * r.xy);
	float cross_rays = max(0.0, 1.0 - min(abs(d.x), abs(d.y)) * 55.0) * max(0.0, 1.0 - length(d) * 7.0);
	float core = 1.0 - smoothstep(.02, .035 + pixel, length(d));
	return (core + cross_rays * .7) * step(.62, r.z);
}

void fragment() {
	float t = still ? 0.0 : TIME;
	vec3 view = world - CAMERA_POSITION_WORLD;
	float pixel = max(length(dFdx(world.xz)), length(dFdy(world.xz)));
	float ripple = sin(world.x * 2.4 + sin(world.z * 1.3) * 2.1 + t * .22)
		* sin(world.z * 3.3 - sin(world.x * 1.9) * 1.7 - t * .18);
	vec3 ray = normalize(vec3(view.x, -view.y, view.z));
	ray.x += ripple * .009;
	ray.y += ripple * .017;
	float grazing = mix(.4, 1.0, pow(1.0 - clamp(ray.y, 0.0, 1.0), 3.0));

	// The corona reflects as a ring: brightest at its angular radius.
	vec3 dial = vec3(4.34, 5.24, -13.1);
	float spread = length(offset_to(world, ray, dial));
	float limb = 1.9 / max(length(dial - world), 4.0);
	float ring = exp(-pow((spread - limb) / .05, 2.0));
	vec3 glow = vec3(1.0, .62, .22) * ring * .5;
	glow += vec3(1.0, .5, .2) * smear(world, ray, dial, .2, .34) * .16;
	glow += vec3(1.0, .68, .3) * smear(world, ray, vec3(-5.49, 6.4, -11.2), .1, .16) * .3;
	for (int i = 0; i < 3; i++) {
		glow += vec3(.95, .55, .24) * smear(world, ray, vec3(-6.67 + 1.78 * float(i), 2.2, -11.3), .055, .17) * .2;
	}
	glow += vec3(.98, .6, .28) * smear(world, ray, vec3(25.0, 11.9, -24.2), .07, .12) * .42;
	glow += vec3(.3, .68, 1.0) * smear(world, ray, vec3(39.4, 7.7, -20.2), .06, .1) * .26;
	glow += vec3(.56, .24, .72) * smear(world, ray, vec3(-22.0, 16.0, -40.0), .7, .25) * .15;
	glow *= grazing;

	float inlay = orbit(world, vec2(0.0, 5.65), vec2(1.0, 1.35), 3.1, pixel)
		+ orbit(world, vec2(0.0, 5.65), vec2(.82, 1.5), 5.9, pixel)
		+ orbit(world, vec2(1.2, -8.0), vec2(1.0, 1.25), 7.4, pixel)
		+ orbit(world, vec2(-8.0, 3.0), vec2(1.2, .9), 6.3, pixel);
	float fade = 1.0 - smoothstep(9.0, 30.0, length(view));
	glow += vec3(.83, .57, .3) * (min(inlay, 1.0) * .12 + speck(world, pixel) * .2) * fade;

	ALBEDO = OUTPUT_IS_SRGB ? glow : pow(glow, vec3(2.2));
	ALPHA = 1.0;
}
