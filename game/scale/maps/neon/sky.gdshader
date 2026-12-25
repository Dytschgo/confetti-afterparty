shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled;

uniform bool simple = false;
varying vec3 world;

float random_cell(vec2 v) {
	vec3 p = fract(vec3(v.xyx) * vec3(0.1031,0.1030,0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(world - CAMERA_POSITION_WORLD);
	float h = max(d.y,0.0);
	vec3 dusk = mix(vec3(0.98,0.37,0.36), vec3(0.49,0.32,0.72), smoothstep(-0.06,0.20,h));
	vec3 colour = mix(dusk, vec3(0.065,0.20,0.51), smoothstep(0.06,0.40,h));
	colour = mix(colour, vec3(0.026,0.037,0.16), smoothstep(0.29,0.89,h));
	colour = mix(vec3(0.038,0.044,0.115),colour,smoothstep(-0.27,0.05,d.y));
	if (!simple && d.y > 0.0) {
		vec2 p = d.xz / (0.28 + h) * 63.0;
		float seed = random_cell(floor(p));
		vec2 v = abs(fract(p)-0.5);
		float aa = min(0.42, length(fwidth(p)));
		float spark = 1.0-smoothstep(0.035,0.07 + aa, length(v));
		colour += vec3(0.65,0.77,1.0)*spark*step(0.973,seed)*smoothstep(0.16,0.5,h);
	}
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour,vec3(2.2));
}
