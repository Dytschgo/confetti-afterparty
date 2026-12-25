shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool fine = true;
varying vec3 sky_position;

void vertex() {
	sky_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float seed(vec3 p) {
	p = fract(p*vec3(.1031,.11369,.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}

// Sample on the unit sphere. There is no seam at the south meridian.
float stars(vec3 ray,float frequency,float density) {
	vec3 p = ray*frequency;
	float pick = seed(floor(p));
	float spread = .12 + .13*pick;
	float aa = max(.012,length(fwidth(p))*.29);
	float spot = 1.0-smoothstep(.0,spread+aa,length(fract(p)-.5));
	return smoothstep(1.0-density,1.0,pick)*spot*(spread/(spread+aa));
}

void fragment() {
	vec3 v = normalize(sky_position-CAMERA_POSITION_WORLD);
	float up = smoothstep(-.12,.49,v.y);
	vec3 sky = mix(vec3(.188,.267,.54),vec3(.017,.04,.145),up);
	sky = mix(sky,vec3(.012,.012,.064),smoothstep(.4,.93,v.y));
	float haze = exp(-abs(v.y-.13)*9.1);
	sky += vec3(.17,.072,.15)*haze;
	float dust = stars(v,114.0,.14);
	if (fine) {
		dust += stars(v,246.0,.24)*.91;
		dust += stars(v,62.0,.026)*1.5;
	}
	vec3 ice = mix(vec3(.67,.83,1.0),vec3(1.0,.81,.54),smoothstep(.26,.94,sin(70.0*v.z)));
	ALBEDO = sky+ice*dust*smoothstep(.05,.31,v.y);
}
