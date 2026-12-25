shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;

uniform bool detailed = true;
uniform float seconds = 0.0;
varying vec3 ray;

float hash(vec2 p) {
	vec3 k = fract(vec3(p.xyx)*vec3(.1031,.1071,.0931));
	k += dot(k,k.yzx+33.33);
	return fract((k.x+k.y)*k.z);
}

float vapor(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1.,0.)),f.x),
		mix(hash(a+vec2(0.,1.)),hash(a+1.0),f.x),f.y);
}

void vertex() {
	ray = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz-CAMERA_POSITION_WORLD;
}

void fragment() {
	vec3 d = normalize(ray);
	float h = max(0.,d.y);
	float west = 1.-smoothstep(-.9,.28,d.x+.22*d.z);
	vec3 glow = mix(vec3(1.,.585,.345),vec3(1.,.856,.706),west);
	vec3 zenith = mix(vec3(.112,.098,.339),vec3(.101,.496,.857),west);
	vec3 lilac = mix(vec3(.644,.256,.623),vec3(.425,.754,.954),west);
	vec3 colour = mix(glow,lilac,smoothstep(.016,.287,h));
	colour = mix(colour,zenith,smoothstep(.18,.798,h));
	vec3 lit = normalize(vec3(.57,.253,-.788));
	float fire = max(0.,dot(d,lit));
	colour += vec3(.49,.231,.066)*pow(fire,17.);
	if (detailed && d.y>0.012) {
		vec2 p = d.xz/(.32+h)*vec2(2.1,4.4)+vec2(seconds*.004,0.);
		p += .28*vapor(p*2.328);
		float w = .55*vapor(p)+.27*vapor(p*2.2)+.125*vapor(p*5.01)+.055*vapor(p*10.5);
		float veil = smoothstep(.428,.714,w)*smoothstep(.013,.126,h);
		vec3 underside = mix(vec3(.36,.214,.467),vec3(.79,.863,.96),west);
		colour = mix(colour,underside,veil*.72);
		float lip = smoothstep(.41,.492,w)*(1.-smoothstep(.49,.575,w));
		colour += mix(vec3(.29,.121,.032),vec3(.23,.178,.128),west)*lip*(1.-h);
	}
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour,vec3(2.2));
}
