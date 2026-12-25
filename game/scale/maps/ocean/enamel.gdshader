shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Opaque coloured joinery, polished metal and signal glass share a draw.
// The last byte selects the finish. RGB values are artist sRGB swatches.
uniform bool simple = false;
varying vec3 tint;
varying float polish;
varying float lit;
varying vec3 here;

void vertex() {
	tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	polish = 1.0 - step(0.86,COLOR.a);
	lit = 1.0 - step(0.35,COLOR.a);
	here = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).xyz);
	float gloss = polish * (1.0-lit);
	float sky = smoothstep(-0.62,0.95,n.y);
	float edge = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),0.0,1.0),3.0);
	// Warm quay bounce on the undersides, blue afternoon skylight on top.
	vec3 fill = mix(vec3(0.195,0.120,0.086),vec3(0.23,0.245,0.28),sky);
	vec3 shine = vec3(0.0);
	if (!simple) {
		vec3 ray = reflect(normalize(here - CAMERA_POSITION_WORLD),n);
		float line = smoothstep(0.72,0.995,abs(cos(ray.y*6.0+ray.x*1.9)));
		shine = mix(vec3(0.9,0.55,0.29),vec3(0.7,0.92,1.0),sky)
			* (0.035+0.29*gloss) * (0.42*edge+line*0.56);
	}
	ALBEDO = tint*(1.0-lit);
	METALLIC = 0.08+gloss*0.40;
	ROUGHNESS = mix(0.56,0.26,gloss);
	SPECULAR = 0.33+0.13*gloss;
	EMISSION = mix(tint*(fill+gloss*0.19)+shine,tint*1.08,lit);
}
