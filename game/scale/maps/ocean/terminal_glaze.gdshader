shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;
// Polished slate-navy terrazzo in the departures hall. This pass shares
// depth with deck.gdshader, so paper still buries both layers. It adds the
// champagne chips and brass strips, the elliptical skylight mirrored in the
// polish and the ten chandeliers. Coordinates are the terminal's own plan.
uniform bool still = false;
varying vec3 plan;
varying vec3 eye;

const float ROOF = 9.40;
const vec2 LANTERN = vec2(8.65,6.12);

void vertex() {
	plan = VERTEX;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p,vec2(41.3,289.1)))*13758.5453);
}

// The mirror image of a lamp lies as far below the polish as the lamp
// hangs above it; the eye ray to it marks the highlight on the floor.
float glint(vec2 p, vec3 e, vec3 lamp, float spread) {
	float t = e.y/max(0.05,e.y+lamp.y);
	vec2 c = e.xz+(lamp.xz-e.xz)*t;
	vec2 run = c-e.xz;
	float far = length(run);
	vec2 along = run/max(far,0.0001);
	vec2 q = p-c;
	float a = dot(q,along);
	float s = dot(q,vec2(-along.y,along.x));
	float reach = spread*(1.4+far*0.16);
	return exp(-s*s/(spread*spread)-a*a/(reach*reach));
}

void fragment() {
	vec2 p = plan.xz;
	vec3 v = normalize(plan-eye);
	float rise = clamp(-v.y,0.0,1.0);
	float fresnel = pow(1.0-rise,4.0);
	float blur = length(fwidth(p));
	vec3 glow = vec3(0.0);

	// Champagne-gold and pearl chips set in the dark slate binder.
	vec2 cell = floor(p*11.0);
	vec2 f = fract(p*11.0)-0.5;
	float pick = hash(cell);
	vec2 jitter = vec2(hash(cell+3.7),hash(cell+9.1))-0.5;
	float chip = 1.0-smoothstep(0.10,0.17,length(f-jitter*0.5)*(0.8+0.6*pick));
	chip *= step(0.42,pick)*(1.0-smoothstep(0.012,0.05,blur));
	vec3 tone = mix(vec3(0.95,0.76,0.44),vec3(0.86,0.86,0.80),step(0.80,pick));
	glow += tone*chip*0.055*(0.6+0.8*fresnel);

	// Brass strips: a 1.5 m grid and a ring that echoes the skylight.
	vec2 g = abs(fract(p/1.5+0.5)-0.5)*1.5;
	float strip = 1.0-smoothstep(0.012,0.024+blur,min(g.x,g.y));
	float e = length(p/LANTERN);
	float ring = 1.0-smoothstep(0.018,0.034+blur,abs(e-1.0)*6.5);
	glow += vec3(0.95,0.70,0.34)*(0.06*strip+0.13*ring)*(0.45+0.9*fresnel);

	// The elliptical skylight and its bowed lattice, mirrored in the polish.
	float roof = (ROOF-0.0)/max(0.08,rise);
	vec2 hit = p+v.xz*roof;
	float inside = 1.0-smoothstep(0.92,1.0,length(hit/LANTERN));
	vec2 lattice = abs(fract(hit/vec2(LANTERN.x/6.0,LANTERN.y/4.0)+0.5)-0.5);
	float bars = smoothstep(0.40,0.47,max(lattice.x,lattice.y));
	vec3 sky = mix(vec3(1.0,0.86,0.62),vec3(0.62,0.80,1.0),smoothstep(0.0,0.9,length(hit/LANTERN)));
	glow += sky*inside*(1.0-0.65*bars)*(0.05+0.20*fresnel);

	// Ten brass chandeliers ring the lantern.
	float shine = 0.0;
	for (int i=0; i<10; i++) {
		float a = TAU*(float(i)+0.5)/10.0;
		float y = (i%2==1) ? 6.85 : 7.21;
		shine += glint(p,eye,vec3(10.12*cos(a),y,7.66*sin(a)),0.30);
	}
	glow += vec3(1.0,0.76,0.42)*shine*0.36;

	float fade = 1.0-smoothstep(28.0,50.0,length(plan-eye));
	ALBEDO = glow*fade;
}
