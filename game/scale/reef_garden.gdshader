shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool animated = true;
varying vec3 water;
varying vec3 tint;
varying float stone;

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f *= f*(3.0-2.0*f);
	vec4 h = i.x+i.y*57.0+i.z*113.0+vec4(0.0,57.0,113.0,170.0);
	vec4 a = fract(sin(mod(h,vec4(6283.0)))*4375.85);
	vec4 b = fract(sin(mod(h+1.0,vec4(6283.0)))*4375.85);
	vec4 x = mix(a,b,f.x);
	vec2 y = mix(x.xz,x.yw,f.y);
	return mix(y.x,y.y,f.z);
}

void vertex() {
	water = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	tint = COLOR.rgb;
	stone = 1.0-COLOR.a; // Boulders carry alpha 0, corals 1.
}

void fragment() {
	// Keep warm, local colour on sponge rims. The light field matches
	// the direction of the overhead shafts without adding a light pass.
	float depth = length(water-CAMERA_POSITION_WORLD);
	float sky = smoothstep(-1.8,2.8,water.y);
	vec3 pigment = tint;
	if (stone > 0.5) {
		// Bedded limestone: long strata, a gritty face and small worn holes.
		float strata = grain(water*vec3(1.3,7.5,1.3));
		float grit = grain(water*vec3(9.0,13.0,9.0));
		float worn = smoothstep(0.72,0.90,grain(water*vec3(6.1,8.3,6.1)+17.0));
		pigment *= (0.66+0.44*strata+0.26*grit)*(1.0-0.42*worn);
		if (depth < 8.0) {
			// Close to the sea dome the stone shows a finer, sandy face.
			float sand = grain(water*vec3(37.0,49.0,37.0))-0.5;
			pigment *= 1.0+0.42*sand*(1.0-smoothstep(3.0,8.0,depth));
		}
	}
	vec3 c = pigment*mix(vec3(0.39,0.52,0.72),vec3(0.98,0.96,0.92),sky);
	if (animated) {
		vec2 p = water.xz-0.26*water.y;
		vec2 drift = TIME*vec2(0.31,-0.19);
		vec2 uv = 2.4*p+0.79*sin(2.06*p.yx-drift.yx)+drift;
		float pulse = 1.0-smoothstep(0.04,0.48,abs(sin(uv.x)+cos(uv.y)));
		c += vec3(0.062,0.16,0.18)*pulse*sky;
	}
	float haze = smoothstep(7.0,39.0,depth);
	vec3 fog = mix(vec3(0.04,0.29,0.46),vec3(0.13,0.58,0.72),sky);
	float mote = step(30.0,length(water.xz))*step(1.1,water.y)*step(0.82,tint.g);
	c = mix(c,fog,haze*(0.86-0.63*mote));
	ALBEDO = OUTPUT_IS_SRGB ? c : pow(max(c,vec3(0.0)),vec3(2.2));
}
