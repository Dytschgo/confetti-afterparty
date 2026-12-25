shader_type spatial;
render_mode cull_disabled;
// The twin falls: three sheets of water slide down at different speeds,
// each carrying its own streaks, and the white water thickens toward the
// plunge pool. Vertex alpha below 0.7 marks the falling ribbons, 0.8 the
// clear pool around them, and the opaque pieces are the churning foam.
uniform float seconds = 0.0;
uniform bool still = false;
// 1 while the falls are frozen; the thaw runs down from the lip.
uniform float ice = 0.0;
varying vec3 room_point;
// Where the two sheets of arcade.gd land, on the floor plan.
const vec2 SOUTH = vec2(6.28,-6.76);
const vec2 NORTH = vec2(6.61,-12.49);

void vertex() {
	room_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*f*(f*(f*6.0-15.0)+10.0);
	return mix(mix(hash(i),hash(i+vec2(1.0,0.0)),f.x),
		mix(hash(i+vec2(0.0,1.0)),hash(i+vec2(1.0,1.0)),f.x),f.y);
}

// Rings that spread from a landing and die out toward the coping.
float rings(vec2 p, vec2 at, float t) {
	float d = length((p-at)*vec2(0.86,1.0));
	return sin(d*13.0-t*4.2+0.9*sin(p.x*2.7+p.y*1.9))*exp(-d*0.85);
}

// Crossing swells; value noise would show its grid in the reflections.
float height(vec2 p, float t) {
	float swell = 0.5+0.17*sin(dot(p,vec2(2.1,1.3))+t*0.9+0.8*sin(p.y*1.7))
			+0.14*sin(dot(p,vec2(-1.6,3.4))-t*1.1+0.9*sin(p.x*2.3))
			+0.09*sin(dot(p,vec2(5.7,-2.9))+t*1.5+1.1*sin(p.y*3.1))
			+0.06*sin(dot(p,vec2(4.4,7.3))-t*1.9);
	return swell*0.55+0.34*(rings(p,SOUTH,t)+rings(p,NORTH,t));
}

void fragment() {
	float t = still ? 0.0 : seconds;
	vec3 tint = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	float falls = 1.0-step(0.7,COLOR.a);
	vec3 white = vec3(0.93,0.985,1.0);
	float fresnel = pow(max(0.0,1.0-abs(dot(NORMAL,VIEW))),3.0);
	// Both falls throw along Z, so X runs across each sheet.
	float across = room_point.x+room_point.z*0.31;
	float down = room_point.y;
	float a = noise(vec2(across*6.5,down*2.1+t*2.5));
	float b = noise(vec2(across*14.0+3.1,down*4.4+t*4.0));
	float c = noise(vec2(across*29.0+7.7,down*8.8+t*6.2));
	float streak = a*0.5+b*0.32+c*0.18;
	float froth = smoothstep(0.50,0.80,streak);
	float plunge = 1.0-smoothstep(0.25,1.5,down);
	float sheet = clamp(froth+plunge*0.6*smoothstep(0.30,0.62,streak),0.0,1.0);
	// Foam caps and rings: a bubbling, slowly turning churn.
	vec2 boil = room_point.xz*8.0+vec2(t*0.6,-t*0.45);
	float churn = noise(boil)*0.6+noise(room_point.xy*15.0-vec2(0.0,t*1.4))*0.4;
	float cap = 0.70+0.30*smoothstep(0.35,0.75,churn);
	float f = mix(cap,sheet,falls);
	vec3 water = tint*(0.52+0.30*a);
	float pool = step(0.7,COLOR.a)*(1.0-step(0.9,COLOR.a));
	if (pool>0.5) {
		vec2 p = room_point.xz;
		float h = height(p,t);
		vec2 slope = vec2(height(p+vec2(0.04,0.0),t)-h,height(p+vec2(0.0,0.04),t)-h)/0.04;
		NORMAL = normalize((VIEW_MATRIX*vec4(normalize(vec3(-slope.x*0.085,1.0,-slope.y*0.085)),0.0)).xyz);
		float near = min(length((p-SOUTH)*vec2(0.72,1.0)),length((p-NORTH)*vec2(0.90,1.12)));
		vec2 turn = mat2(vec2(0.77,0.64),vec2(-0.64,0.77))*p;
		// Lacy froth is torn off the landings and thins out within a metre.
		float lace = noise(turn*4.2+0.9*sin(turn.yx*3.7+1.3*sin(p*2.9))+vec2(t*0.35,-t*0.2))*0.6
			+noise((p+turn)*7.0-vec2(t*0.3,t*0.5))*0.4;
		f = smoothstep(0.0,0.26,lace-smoothstep(0.35,1.55,near)*0.62-0.20);
		float crest = smoothstep(0.62,1.05,h);
		water = tint*mix(0.42,1.0,smoothstep(2.6,0.4,near))*(0.66+0.55*h)
			+vec3(0.40,0.78,0.86)*crest*0.22;
		fresnel = pow(1.0-abs(dot(NORMAL,VIEW)),4.0);
	}
	// The top lets go first, the pool last.
	float hard = mix(smoothstep(0.0,0.4,ice*7.0-room_point.y),smoothstep(0.0,0.5,ice),pool);
	ALBEDO = mix(water,white,f);
	EMISSION = tint*(0.16+0.10*b)*(1.0-0.45*pool)+white*(0.30*f)+vec3(0.57,0.90,1.0)*0.26*fresnel;
	ROUGHNESS = mix(0.10,0.55,f);
	METALLIC = mix(0.22,0.0,f);
	if (hard > 0.0) {
		// Ribbed blue ice: long curtains that hang where the water ran.
		float wander = noise(vec2(across*3.0,down*0.7));
		float rib = 1.0-abs(sin(across*11.0+2.6*wander));
		float thin = 1.0-abs(sin(across*27.0+3.0*wander+1.3));
		float vein = pow(rib,1.6)*0.62+pow(thin,2.0)*0.26+0.12*noise(vec2(across*9.0,down*2.6));
		// Snow has settled where the sheet bends over the lip and on the pool.
		float rest = smoothstep(0.35,0.85,abs((INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y));
		vec3 deep = OUTPUT_IS_SRGB ? vec3(0.24,0.54,0.76) : vec3(0.05,0.25,0.52);
		vec3 frost = mix(deep,vec3(0.80,0.94,1.0),mix(vein,0.45+0.55*noise(room_point.xz*1.7),pool));
		frost = mix(frost,vec3(0.90,0.96,1.0),rest*(1.0-pool)*0.8);
		ALBEDO = mix(ALBEDO,frost*0.86,hard);
		EMISSION = mix(EMISSION,frost*0.10+vec3(0.35,0.62,0.85)*0.22*fresnel,hard);
		ROUGHNESS = mix(ROUGHNESS,0.30,hard);
		METALLIC *= 1.0-hard;
	}
}
