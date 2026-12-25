shader_type spatial;

// The alpha byte is a finish code. All of the joinery is opaque, including
// the coloured bulbs. Mixing finishes doesn't split a batch by paint colour.
uniform bool simple = false;

void fragment() {
	// Multisampled edges can extrapolate a blended dye below zero.
	vec3 dye = max(COLOR.rgb, vec3(0.0));
	vec3 paint = OUTPUT_IS_SRGB ? dye : pow(dye, vec3(2.2));
	float lamp = step(0.90, COLOR.a);
	float metal = step(0.45, COLOR.a) - lamp;
	float mirror = step(0.76, COLOR.a) - lamp;
	float cloth = 1.0 - step(0.14, COLOR.a);
	float globe = lamp * (1.0 - step(0.975, COLOR.a));
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = paint * (1.0 - 0.85 * lamp);
	ROUGHNESS = 0.55 + 0.35 * cloth - 0.31 * metal - 0.11 * mirror;
	METALLIC = 0.08 * (1.0 - cloth) + 0.48 * metal + 0.29 * mirror;
	vec3 radiance = paint * (0.08 + 0.12 * metal + 0.94 * lamp);
	// Pile on velvet catches the light at its edges. Frosted globes are
	// hottest where the glass faces the eye.
	radiance += paint * cloth * 0.42 * pow(1.0 - facing, 2.0);
	radiance *= mix(vec3(1.0), mix(vec3(0.95, 0.56, 0.24), vec3(1.12, 1.08, 1.0), smoothstep(0.12, 0.82, facing)), globe);

	// The room has a colour-only environment. Keep a stable reflection of
	// the illuminated upper gallery in the brass and the silver pinball.
	if (metal > 0.0 && (!simple || mirror > 0.0)) {
		vec3 ray = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float height = ray.y + 0.06 * ray.x;
		float rail = 1.0 - smoothstep(0.015, 0.12, abs(height - 0.21));
		float eaves = smoothstep(0.26, 0.39, height) * (1.0 - smoothstep(0.55, 0.77, height));
		vec3 wing = mix(vec3(0.12,0.64,1.0), vec3(1.0,0.16,0.43), 0.5 + 0.5*ray.x);
		vec3 house = 0.42 * eaves * wing + rail * vec3(1.0,0.72,0.32);
		house += vec3(0.26,0.33,0.62) * smoothstep(0.36,0.91,height);
		house += 0.3 * wing * (1.0 - smoothstep(0.0,0.22,abs(height+0.36)));
		radiance += paint * house * (0.47 + mirror * 0.44);
	}
	EMISSION = radiance;
}
