shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Painted moonlit snow. Gullies and the snow edge are drawn per pixel, so
// the smooth summits never read as flat triangles.
uniform float snowline = 9.2;
uniform float haze = 0.3;
varying vec3 world;
varying vec3 slope_way;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_way = mat3(MODEL_MATRIX) * NORMAL;
}

// Whole numbers: a sine hash rounds differently on the two sides of a cell, and
// that showed as straight cuts across the snow.
float speck(ivec2 at) {
	uint h = uint(at.x + 4096) * 374761393u + uint(at.y + 4096) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 65535u) / 65535.0;
}

float grain(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	vec4 h = vec4(speck(i), speck(i + ivec2(1, 0)), speck(i + ivec2(0, 1)), speck(i + ivec2(1, 1)));
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void fragment() {
	// Straight from the mesh. The engine turns NORMAL over from one triangle to
	// the next where a slope overhangs, which cut hard steps into the snow.
	vec3 n = normalize(slope_way);
	n.y = abs(n.y);
	float bearing = atan(world.x, -world.z);
	vec2 face = vec2(bearing * 46.0, world.y * .34);
	float broad = grain(face * .6 + grain(face * .35) * 1.6);
	float fine = grain(vec2(bearing * 170.0 + broad * 5.0, world.y * .9));
	float slope = 1.0 - n.y;
	float sun = clamp(dot(n, normalize(vec3(.56, .7, -.2))) + (broad - .5) * 1.15 + (fine - .5) * .5, 0.0, 1.0);

	vec3 rock = mix(vec3(.094, .172, .355), vec3(.125, .222, .420), smoothstep(.0, .5, sun));
	rock = mix(rock, vec3(.325, .431, .682), smoothstep(.45, 1.0, sun) * .8);
	vec3 snow = mix(vec3(.30, .42, .70), vec3(.549, .706, .957), smoothstep(.15, .62, sun));
	snow = mix(snow, vec3(.847, .922, 1.0), smoothstep(.62, .95, sun));
	// A soft, wide edge: a hard one tore the slopes into jagged dark patches.
	float line = snowline + slope * 7.0 + (broad - .5) * 5.0 + (fine - .5) * .9;
	float cover = smoothstep(-4.2, 3.4, world.y - line);
	vec3 colour = mix(rock, snow, cover);
	float air = haze * (.8 - .45 * smoothstep(2.0, 30.0, world.y));
	colour = mix(colour, vec3(.188, .267, .54), clamp(air + .25 * (1.0 - smoothstep(-12.0, 6.0, world.y)), 0.0, 1.0));
	// Moonlit mist lies at the foot of the range. Without it the bare rock there
	// made a dark band behind the bright hills in front.
	colour = mix(colour, vec3(.40, .52, .79), clamp(haze * 2.2, 0.0, .72) * (1.0 - smoothstep(-2.0, 15.0, world.y + (broad - .5) * 5.0)));
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour, vec3(2.2));
}
