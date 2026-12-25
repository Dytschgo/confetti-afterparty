shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// Three hot parts of the crucible in one shader: the gauge windows that fill
// from below, the surface of the melt and the jets of the burner.
uniform int part = 0;          // 0 gauge, 1 melt, 2 flames
uniform float level = 0.0;
uniform float clock = 0.0;
varying vec3 local;

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

void vertex() {
	local = VERTEX;
	if (part == 2) {
		float lick = 0.75+0.35*noise(vec2(atan(VERTEX.z,VERTEX.x)*3.0,clock*5.0));
		VERTEX.y *= level*lick;
		VERTEX.xz += normalize(VERTEX.xz+vec2(0.0001))*0.05*local.y*sin(clock*7.0+VERTEX.x*9.0);
	}
}

void fragment() {
	vec3 colour;
	if (part == 0) {
		float h = clamp((local.y+0.38)/0.57,0.0,1.0);
		float top = 1.03*level+0.012*sin(local.x*11.0+clock*2.1);
		float full = 1.0-smoothstep(top-0.02,top+0.02,h);
		vec3 cold = vec3(0.13,0.075,0.10)+vec3(0.10,0.03,0.02)*h;
		vec3 hot = mix(vec3(1.0,0.30,0.03),vec3(1.0,0.70,0.20),smoothstep(0.0,1.0,1.0-abs(h-top*0.5)*1.4));
		colour = mix(cold,hot,full)+vec3(1.0,0.9,0.6)*0.6*(1.0-smoothstep(0.0,0.035,abs(h-top)))*step(0.02,level);
	} else if (part == 1) {
		vec2 p = local.xz*2.4;
		float n = noise(p+vec2(clock*0.5,-clock*0.3))*0.6+noise(p*2.3-vec2(clock*0.6,0.0))*0.4;
		vec3 crust = vec3(0.20,0.055,0.045);
		vec3 molten = mix(vec3(1.0,0.34,0.04),vec3(1.0,0.90,0.52),smoothstep(0.35,0.75,n));
		colour = mix(crust+vec3(0.5,0.08,0.0)*smoothstep(0.6,0.8,n),molten,smoothstep(0.03,0.45,level));
	} else {
		colour = mix(vec3(0.55,0.80,1.0),vec3(1.0,0.50,0.08),smoothstep(0.02,0.16,local.y));
		colour = mix(colour,vec3(1.0,0.86,0.45),smoothstep(0.18,0.38,local.y));
	}
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour,vec3(2.2));
}
