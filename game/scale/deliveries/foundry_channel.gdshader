shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// The brass runner in the floor. UV.x is metres from the crucible, UV.y runs
// from rim to rim. Molten between drain and flow, dull metal otherwise.
uniform float flow = -1.0;
uniform float drain = -1.0;
uniform float clock = 0.0;
uniform float cooling = 0.0;   // 1 = just emptied, 0 = cold
uniform float ready = 0.0;     // the channel is open and waits

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(41.3,289.1)))*43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}

void fragment() {
	float x = UV.x;
	float y = abs(UV.y);
	float aa = fwidth(UV.y);
	float rim = smoothstep(0.80-aa,0.80+aa,y);
	float line = smoothstep(0.66-aa,0.66+aa,y)*(1.0-smoothstep(0.71-aa,0.71+aa,y));
	vec3 brass = mix(vec3(0.72,0.36,0.12),vec3(1.0,0.76,0.36),0.5+0.5*sin(x*1.9+UV.y*3.0));
	// Chevrons point the way the metal runs.
	float arrow = fract(x*1.15+y*0.42);
	float chevron = smoothstep(0.0,0.03,arrow)*(1.0-smoothstep(0.075,0.105,arrow))*(1.0-smoothstep(0.46,0.52,y));
	vec3 bed = mix(vec3(0.27,0.145,0.15)*(0.90+0.16*noise(vec2(x*9.0,UV.y*7.0))),vec3(0.62,0.36,0.20),chevron);
	float beat = 0.5+0.5*sin(x*0.9-clock*2.2);
	bed += (vec3(0.42,0.20,0.03)*chevron+vec3(0.16,0.035,0.0)*(1.0-y))*ready*(0.35+0.65*beat);
	bed += vec3(0.80,0.11,0.01)*cooling*(0.45+0.55*noise(vec2(x*2.4,UV.y*2.0)));
	float wet = (1.0-smoothstep(flow-0.35,flow,x))*smoothstep(drain-1.2,drain,x);
	float n = noise(vec2(x*2.1-clock*5.0,UV.y*2.6))*0.62+noise(vec2(x*5.0-clock*8.5,UV.y*5.0+3.0))*0.38;
	vec3 molten = mix(vec3(0.95,0.20,0.02),vec3(1.0,0.55,0.07),smoothstep(0.25,0.55,n));
	molten = mix(molten,vec3(1.0,0.93,0.58),smoothstep(0.55,0.80,n)*(1.0-0.6*y));
	vec3 colour = mix(bed,molten*1.12,wet);
	colour = mix(colour,brass,max(rim,line*(1.0-wet)));
	colour += vec3(0.9,0.26,0.03)*rim*wet*0.35;
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(max(colour,vec3(0.0)),vec3(2.2));
}
