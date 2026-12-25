shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Paper falling out of the curtain onto its hem. INSTANCE_CUSTOM: place along
// the hem, start of its fall, spread, dye.
uniform vec2 across = vec2(1.0,0.0);
uniform vec2 ends = vec2(-20.0,20.0);
uniform float along = 0.0;
uniform float power = 0.0;
uniform float phase = 0.0;
uniform float ring = 0.0;
uniform vec2 centre = vec2(0.0);
uniform float top = 11.0;
varying vec3 dye;
varying float shade;

float hem(float u) {
	return 1.15*sin(0.36*u)+0.45*sin(0.91*u);
}

vec3 pick(float k) {
	if (k < 0.2) return vec3(0.98,0.42,0.52);
	if (k < 0.4) return vec3(0.42,0.90,0.74);
	if (k < 0.6) return vec3(1.0,0.84,0.44);
	if (k < 0.8) return vec3(0.55,0.68,1.0);
	return vec3(0.90,0.62,0.95);
}

void vertex() {
	vec4 k = INSTANCE_CUSTOM;
	float t = fract(k.y+phase*(0.34+0.16*k.w));
	float y = top*(1.0-t);
	float u = mix(ends.x,ends.y,k.x);
	float s = along+hem(u)+(k.z-0.35)*(0.9+1.6*(1.0-t));
	vec2 at = across*s+vec2(across.y,-across.x)*u;
	if (ring > 0.5) {
		// Over the whole column while it is narrow, along the hem once it opens.
		float r = max(0.0,along*mix(sqrt(k.z),1.0,smoothstep(2.2,5.0,along))+(k.z-0.6)*(1.0-t));
		at = centre+r*vec2(cos(k.x*TAU),sin(k.x*TAU));
	}
	float spin = phase*(2.4+3.0*k.z)+k.y*40.0;
	float roll = phase*(1.7+2.2*k.w)+k.x*90.0;
	mat3 a = mat3(vec3(cos(spin),0.0,-sin(spin)),vec3(0.0,1.0,0.0),vec3(sin(spin),0.0,cos(spin)));
	mat3 b = mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(roll),sin(roll)),vec3(0.0,-sin(roll),cos(roll)));
	float grow = power*smoothstep(0.0,0.10,t)*(1.0-smoothstep(0.96,1.0,t));
	// None close enough to the eye to cover the picture.
	grow *= smoothstep(0.9,2.6,distance(vec3(at.x,y,at.y),CAMERA_POSITION_WORLD));
	mat3 pose = a*b;
	VERTEX = pose*(VERTEX*(0.065+0.045*k.z)*grow)
			+vec3(at.x+0.20*sin(phase*1.9+k.w*50.0),y,at.y+0.20*cos(phase*1.6+k.x*70.0));
	shade = 0.72+0.38*abs((pose*vec3(0.0,1.0,0.0)).y);
	dye = pick(k.w);
}

void fragment() {
	ALBEDO = dye*shade;
}
