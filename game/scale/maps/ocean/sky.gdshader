shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// Directional sky behind the real island, masts and gantries. The cloud
// sheet is projected onto a shallow dome so it wraps without a seam.
uniform bool simple = false;
varying vec3 bearing;

void vertex() {
	bearing = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz - CAMERA_POSITION_WORLD;
}

float salt(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	p3 += dot(p3,p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2d(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t*t*(3.0-2.0*t);
	return mix(mix(salt(cell),salt(cell+vec2(1.0,0.0)),t.x),
		mix(salt(cell+vec2(0.0,1.0)),salt(cell+vec2(1.0,1.0)),t.x),t.y);
}

float layer(vec2 p) {
	float f = noise2d(p)*0.57 + noise2d(p*2.04+4.76)*0.28;
	if (!simple) {
		f += noise2d(p*4.84+7.08)*0.105 + noise2d(p*9.27)*0.045;
	} else {
		f += 0.075;
	}
	return f;
}

void fragment() {
	vec3 d = normalize(bearing);
	float up = clamp(d.y,0.0,1.0);
	vec3 azure = mix(vec3(0.42,0.80,0.99),vec3(0.065,0.375,0.911),
		smoothstep(0.0,0.68,up));
	vec3 sky = mix(vec3(1.0,0.889,0.736),azure,smoothstep(-0.044,0.177,up));
	vec3 sun = normalize(vec3(0.76,0.54,-0.475));
	float facing = max(0.0,dot(d,sun));
	sky += vec3(1.0,0.794,0.415)*(0.32*pow(facing,17.0)+0.71*pow(facing,315.0));
	vec2 p = d.xz*4.05/(up+0.23) + vec2(1.28,-6.35);
	float cloud = layer(p);
	float banks = smoothstep(0.47,0.68,cloud)*(1.0-smoothstep(0.45,0.85,up));
	float silver = simple ? cloud : layer(p+vec2(0.095,-0.071));
	float edge = clamp(0.39+(cloud-silver)*5.45+up*0.83,0.0,1.0);
	vec3 white = mix(vec3(0.665,0.773,0.962),vec3(1.04,1.02,0.933),edge);
	white += vec3(0.17,0.092,0.0)*(1.0-smoothstep(0.51,0.66,cloud));
	sky = mix(sky,white,banks*smoothstep(0.012,0.095,up));
	sky += vec3(1.0,0.856,0.639)*smoothstep(0.99955,0.99972,facing);
	ALBEDO = OUTPUT_IS_SRGB ? sky : pow(sky,vec3(2.2));
}
