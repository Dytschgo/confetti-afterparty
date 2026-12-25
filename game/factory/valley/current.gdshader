shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float age;
uniform bool skimming = false;
uniform float speed;
// How far each workshop's colour has washed out of the water, 0 to 1.
uniform vec4 clear = vec4(0.0);
varying float washed;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	q += dot(q, q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

void vertex() {
	washed = clear[int(COLOR.a*4.0+0.5) % 4];
	if (skimming) {
		vec4 seed = INSTANCE_CUSTOM;
		float travel = mod(seed.x*seed.w + age*speed*(1.95+0.3*seed.y),seed.w);
		float a = seed.z*6.283185 + age*speed*(0.9+seed.y);
		vec2 card = VERTEX.xy * vec2(0.045+0.035*seed.z,0.053);
		vec2 p = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*card;
		p *= step(washed*1.02,seed.x*0.98+0.02);
		VERTEX = vec3(p.x,0.067+0.043*sin(3.2*travel-age*speed*6.4)+p.x*sin(2.0*a),travel+p.y);
	} else {
		VERTEX.y += 0.043*sin(3.2*UV.y - age*speed*6.4);
	}
}

void fragment() {
	// Offset printing rows run in the local downstream direction on every reach.
	vec2 p = UV;
	p.y -= age * speed * 2.0;
	float foam = sin(4.3*p.y+sin(3.8*p.x)+sin(1.9*p.y));
	p.x += 0.052*sin(2.3*p.y+p.x);
	p *= vec2(19.0,15.0);
	p.y += hash(vec2(floor(p.x),0.0));
	float h = hash(floor(p));
	vec2 q = fract(p)-0.5;
	float fold = abs(q.y+q.x*(h-0.5));
	float detail = 1.0-smoothstep(0.4,1.6,length(fwidth(p)));
	float shade = 0.86+detail*(0.51*(h-0.5)-0.17*step(0.43,fold));
	ALBEDO = COLOR.rgb*shade + vec3(0.1,0.085,0.065)*smoothstep(0.79,1.0,foam)
		+ vec3(0.22)*detail*step(0.91,h)*step(0.3,fold);
	if (skimming) {
		ALBEDO = COLOR.rgb * (0.83+0.25*UV.x);
	} else if (washed > 0.0) {
		// Clear water, with the last paper leaving in patches.
		float ripple = sin(3.1*UV.y-age*speed*6.0+2.2*sin(2.6*UV.x+0.7*UV.y));
		vec3 water = mix(vec3(0.035,0.30,0.40),vec3(0.10,0.56,0.62),0.5+0.5*ripple);
		water += vec3(0.75,0.72,0.55)*smoothstep(0.93,1.0,ripple)*(0.4+0.6*h)*detail;
		float patches = hash(floor(vec2(UV.x*5.0,(UV.y-age*speed*2.0)*2.0)));
		ALBEDO = mix(ALBEDO,water,smoothstep(patches*0.75,patches*0.75+0.25,washed));
	}
}
