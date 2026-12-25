shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform bool simple = false;
uniform float clock = 0.0;
varying vec3 at;
varying float crest;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	vec2 p = at.xz;
	crest = 0.60*sin(1.38*p.x+0.78*p.y-clock*1.34)
		+ 0.40*sin(-0.45*p.x+1.76*p.y+clock*0.90);
	// The campaign packet boat lays its foam 105 mm over mean sea level.
	VERTEX.y += 0.052*crest;
}

void fragment() {
	vec2 p = at.xz;
	vec3 eye = normalize(CAMERA_POSITION_WORLD-at);
	float t = clock;
	vec2 wave = vec2(1.71*p.x+0.82*p.y-t*1.36,1.83*p.y-0.59*p.x+t*0.96);
	vec2 chop = vec2(sin(wave.x+sin(wave.y)),cos(wave.y+0.66*cos(wave.x)));
	float glint = sin(p.y*6.5+p.x*2.26+chop.x*2.4+t*1.5);
	vec3 n = normalize(vec3(chop.x*0.11,1.0,chop.y*0.13+glint*0.073));
	float lookup = clamp(eye.y*1.66+0.17*crest+0.07*chop.x,0.0,1.0);
	vec3 sea = mix(vec3(0.065,0.335,0.638),vec3(0.052,0.722,0.757),lookup);
	float foam = smoothstep(1.19,1.53,0.82*crest+glint*0.55+chop.x*0.42);
	float aa = max(fwidth(p.x),fwidth(p.y));
	if (!simple) {
		float ridges = sin(13.6*p.y+2.7*sin(p.x*3.2+chop.y)+t*1.28);
		float diamonds = max(0.0,glint*0.80+ridges*0.46+0.56*chop.y);
		foam += smoothstep(1.25,1.67,diamonds)*(1.0-smoothstep(0.10,0.84,aa));
	}
	vec3 ray = reflect(-eye,n);
	float gold = pow(max(0.0,dot(ray,normalize(vec3(0.76,0.54,-0.475)))),80.0);
	sea += vec3(0.096,0.134,0.162)*(crest*0.36+0.57*chop.x+glint*0.29);
	sea = mix(sea,vec3(0.817,1.0,0.99),clamp(foam,0.0,1.0));
	sea += vec3(1.0,0.78,0.45)*gold;
	sea = mix(sea,vec3(0.578,0.822,0.967),smoothstep(40.0,97.0,distance(at,CAMERA_POSITION_WORLD)));
	ALBEDO = OUTPUT_IS_SRGB ? sea : pow(max(sea,vec3(0.0)),vec3(2.2));
}
