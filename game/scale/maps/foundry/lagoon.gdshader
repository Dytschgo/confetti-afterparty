shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float seconds = 0.0;
uniform bool detailed = true;
varying vec3 at;

float glint_hash(vec2 p) {
	vec3 a = fract(vec3(p.xyx)*vec3(.1031,.1089,.1175));
	a += dot(a, a.yzx+19.19);
	return fract((a.x+a.y)*a.z);
}

// Distance between the two nearest drifting cell points: the bright web that
// sunlight casts through shallow water.
float caustic(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float near = 8.0;
	float next = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 c = cell + o;
			vec2 seed = vec2(glint_hash(c), glint_hash(c + 17.3));
			vec2 d = o + .5 + .38 * sin(t + seed * 6.2831) - f;
			float l = length(d);
			if (l < near) {
				next = near;
				near = l;
			} else {
				next = min(next, l);
			}
		}
	}
	return 1.0 - smoothstep(.02, .26, next - near);
}

void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment() {
	vec2 p = at.xz;
	vec3 v = normalize(CAMERA_POSITION_WORLD-at);
	float west = 1.-smoothstep(-20.,9.,p.x);
	float t = seconds*.37;
	float glint = sin(p.y*8.7+p.x*1.9+t+sin(1.9*p.x+t));
	glint += .6*sin(p.y*4.35-p.x*3.7-t*.77);
	float edge = smoothstep(.72,1.53,glint);
	float fresnel = pow(1.-max(v.y,.0),3.);
	vec3 bay = mix(vec3(.107,.108,.241),vec3(.035,.398,.507),west);
	vec3 sky = mix(vec3(.589,.264,.444),vec3(.289,.734,.827),west);
	vec3 water = mix(bay,sky,.32*fresnel+.156*edge);
	if (detailed) {
		vec2 grain = floor(p*vec2(3.8,18.2)+sin(t+glint));
		float sparkle = glint_hash(grain);
		float fade = 1.-smoothstep(5.,38.,length(CAMERA_POSITION_WORLD-at));
		water += vec3(.20,.263,.32)*sparkle*fade*edge;
		water += vec3(.46,.447,.408)*smoothstep(.82,.99,sparkle)*fade*edge;
	}
	if (detailed && west > .01) {
		vec2 warp = vec2(sin(p.y * .9 + seconds * .6), cos(p.x * 1.1 - seconds * .5)) * .22;
		float web = caustic(p * .95 + warp, seconds * .85);
		web += .55 * caustic(p * 1.9 - warp, seconds * 1.15 + 2.0);
		float reach = 1.0 - smoothstep(16.0, 52.0, length(CAMERA_POSITION_WORLD - at));
		water += vec3(.10, .52, .50) * web * west * reach * .62;
	}
	// Long, broken columns of light beneath the arcades and lava cataracts.
	float s = p.y+.155*glint+.29*sin(.63*p.x+t);
	float lamps = pow(max(0.,cos(2.567*s)),17.)*smoothstep(22.,33.,-p.x);
	float heat = exp(-.127*(s-5.)*(s-5.)) + exp(-.143*(s+10.)*(s+10.));
	heat *= smoothstep(22.,33.,p.x);
	water += (lamps*vec3(.72,.497,.261)+heat*vec3(.97,.328,.056))*(.18+.77*edge);
	ALBEDO = OUTPUT_IS_SRGB ? water : pow(water,vec3(2.2));
}
