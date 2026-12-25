shader_type spatial;
render_mode cull_disabled;
// Glacier ice lit from within: sapphire at the foot, aqua through the vault,
// pale at grazing angles, with trapped veins and snow on the crown.
// The colour of the hall that is shown in the sky just now (farewell.gd).
uniform vec3 wash = vec3(0.0);
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float rim = pow(1.0 - clamp(facing, 0.0, 1.0), 2.6);
	vec3 p = world;
	float warp = sin(p.x * .9 + sin(p.z * 1.3)) + sin(p.y * 1.4 - p.z * .7);
	float strata = sin(p.y * 4.6 + warp * 2.3 + sin(p.x * 2.1) * .8);
	float deep = .5 + .5 * sin(warp * 2.1 + p.z * .8);
	float vein = pow(max(0.0, 1.0 - abs(sin(p.x * 2.6 + p.y * 1.1 + warp * 1.9) + sin(p.z * 2.2 - p.y * 1.7)) * .5), 12.0);
	vec3 body = mix(vec3(.035, .15, .40), vec3(.09, .47, .66), smoothstep(.4, 8.6, p.y));
	body = mix(body, vec3(.13, .63, .70), deep * .42);
	// The dark strata can take more red than the deep blue holds. A negative
	// channel turns into NaN in pow() below and burns as a white blob.
	body = max(body + vec3(.05, .10, .14) * strata, vec3(0.0));
	body = mix(body, vec3(.66, .93, 1.0), rim * .72);
	// Depth and light change softly over the rounded ice.
	float swell = .5 + .5 * sin(p.x * 1.7 + p.y * .9 + warp * 1.3) * cos(p.z * 1.5 - p.y * .6);
	body *= (.86 + .22 * swell) * (.84 + .28 * max(0.0, dot(n, vec3(.37, .65, .66))));
	float snow = smoothstep(.45, .82, abs(n.y)) * smoothstep(9.3, 10.6, p.y);
	body = mix(body, vec3(.80, .90, 1.0), snow);
	vec3 glow = body * (.29 + .20 * deep) + vec3(.42, .88, 1.0) * (vein * .3 + rim * .24) * (1.0 - snow);
	glow += wash * (.12 + .5 * rim + .2 * swell);
	ALBEDO = OUTPUT_IS_SRGB ? body * .72 : pow(body, vec3(2.2)) * .72;
	EMISSION = OUTPUT_IS_SRGB ? glow : pow(glow, vec3(2.2));
	ROUGHNESS = mix(.27, .62, snow);
	METALLIC = .12;
	SPECULAR = .7;
	// Opaque: seen through, the inner faces showed as jagged dark patches.
}
