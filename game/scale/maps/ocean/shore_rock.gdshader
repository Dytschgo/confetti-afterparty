shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

// Sea-worn stone. RGB is an artist sRGB swatch and alpha below 0.9 marks
// turf. Grain, bedding and the wet line are laid out in world metres, so
// rocks cast at any size keep the same texture and share one tide mark.
uniform bool simple = false;
uniform float sea = -1.20;
varying vec3 here;
varying vec4 dye;

void vertex() {
	here = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	dye = COLOR;
}

float salt(vec3 p) {
	p = fract(p*0.1031);
	p += dot(p,p.zyx+31.32);
	return fract((p.x+p.y)*p.z);
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(mix(salt(i),salt(i+vec3(1,0,0)),f.x),
			mix(salt(i+vec3(0,1,0)),salt(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(salt(i+vec3(0,0,1)),salt(i+vec3(1,0,1)),f.x),
			mix(salt(i+vec3(0,1,1)),salt(i+vec3(1,1,1)),f.x),f.y),f.z);
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL,0.0)).xyz);
	float turf = 1.0-smoothstep(0.72,0.95,dye.a);
	float away = distance(here,CAMERA_POSITION_WORLD);
	float fine = 1.0-smoothstep(9.0,34.0,away);
	float broad = grain(here*0.9);
	float speck = broad;
	float bed = 0.5;
	if (!simple) {
		speck = 0.6*grain(here*4.3)+0.4*grain(here*11.0);
		// Tilted beds, warped by the broad grain so that no line runs level.
		float y = here.y+0.10*here.x-0.06*here.z+0.55*broad;
		bed = 0.65*grain(vec3(here.xz*0.35,y*4.6))+0.35*grain(vec3(here.xz*0.8,y*13.0));
	}
	// MSAA samples a varying just outside its triangle on the skyline. A
	// negative dye there would turn into a white flare in the gamma curve.
	vec3 tint = max(dye.rgb,vec3(0.0));
	float tone = mix(0.74+0.54*bed,0.68+0.64*speck,mix(0.30+0.22*fine,0.70,turf));
	tint *= mix(1.0,tone,simple ? 0.0 : 1.0);
	// Lichen on the weather side, a green tide band and dark wet stone.
	tint = mix(tint,vec3(0.80,0.74,0.52),0.30*(1.0-turf)*smoothstep(0.56,0.80,broad)*smoothstep(0.0,0.7,n.y));
	float mark = here.y-sea+0.26*(broad-0.5)+0.10*(speck-0.5);
	float weed = (1.0-smoothstep(0.30,0.62,mark));
	tint = mix(tint,vec3(0.25,0.38,0.27)*(0.7+0.5*speck),0.45*weed);
	float wet = 1.0-smoothstep(0.10,0.38,mark);
	tint *= mix(1.0,0.70,wet);
	float lace = smoothstep(0.36,0.58,simple ? broad : grain(here*vec3(2.9,6.0,2.9)+vec3(3.0)))*(1.0-smoothstep(0.02,0.10,abs(here.y-sea-0.06)));
	tint = mix(tint,vec3(0.86,0.98,0.97),0.85*lace*(1.0-smoothstep(30.0,60.0,away)));
	// The same quay bounce as the enamel, then sea air over the far heads.
	float sky = smoothstep(-0.62,0.95,n.y);
	vec3 fill = mix(vec3(0.165,0.125,0.105),vec3(0.23,0.245,0.28),sky);
	float air = 0.62*smoothstep(34.0,92.0,away);
	vec3 col = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
	vec3 haze = OUTPUT_IS_SRGB ? vec3(0.62,0.80,0.92) : pow(vec3(0.62,0.80,0.92),vec3(2.2));
	ALBEDO = col*(1.0-air);
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	EMISSION = col*fill*(1.0-air)+haze*air*0.86;
}
