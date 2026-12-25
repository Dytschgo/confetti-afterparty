shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The load on its way down: a rope of glowing paper from the lip to the
// channel. UV.x goes along the fall, UV.y around it.
uniform vec3 lip = vec3(0.0,4.0,0.0);
uniform vec3 foot = vec3(0.0);
uniform float clock = 0.0;
uniform float head = 0.0;     // the front of the fall, 0 at the lip, 1 on the floor
uniform float tail = -1.0;    // the end of it
uniform bool calm = false;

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
	float u = UV.x;
	float a = UV.y*6.2831853;
	float speed = calm ? 0.45 : 1.0;
	vec3 at = mix(lip,foot,u);
	at.y = mix(lip.y,foot.y,u*u*0.86+u*0.14);
	float wide = mix(0.30,0.17,smoothstep(0.0,0.35,u))+0.20*smoothstep(0.80,1.0,u);
	wide *= 0.86+0.28*noise(vec2(UV.y*6.0,u*7.0-clock*6.0*speed));
	at.x += 0.035*sin(u*9.0-clock*7.0*speed)*u;
	VERTEX = at+vec3(cos(a)*wide*mix(0.45,1.0,smoothstep(0.0,0.3,u)),0.0,sin(a)*wide*mix(1.25,1.0,u));
}

void fragment() {
	if (UV.x > head || UV.x < tail) {
		discard;
	}
	float strand = noise(vec2(UV.y*22.0,UV.x*5.0-clock*7.5));
	float scrap = noise(vec2(UV.y*34.0,UV.x*30.0-clock*30.0));
	// Frayed at both ends and in the lower half: it is paper, not water.
	float fray = 0.10+0.34*smoothstep(0.35,1.0,UV.x)+0.5*smoothstep(0.88,1.0,1.0-(head-UV.x)*2.5);
	if (scrap < fray*0.9) {
		discard;
	}
	vec3 colour = mix(vec3(0.98,0.26,0.03),vec3(1.0,0.62,0.12),smoothstep(0.2,0.6,strand));
	colour = mix(colour,vec3(1.0,0.94,0.62),smoothstep(0.55,0.85,strand)*(1.0-0.5*UV.x));
	colour *= 0.82+0.42*scrap;
	ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour,vec3(2.2));
}
