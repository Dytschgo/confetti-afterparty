shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;
// A warm wet-glaze pass over the travertine floor. It shares depth with
// deck.gdshader, so paper still buries both layers. Everything is in the
// garden's own plan coordinates, so the pass follows the map node.
uniform bool still = false;
varying vec3 plan;
varying vec3 eye;

const vec2 TREE = vec2(-2.83,-5.30);

void vertex() {
	plan = VERTEX;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.0)).xyz;
}

// The mirror image of a lamp lies as far under the stone as the lamp
// stands above it. The highlight sits where the eye ray to that image
// crosses the floor, smeared toward the viewer like light on wet stone.
float glint(vec2 p, vec3 e, vec3 lamp, float spread) {
	float t = e.y/max(0.05,e.y+lamp.y);
	vec2 c = e.xz+(lamp.xz-e.xz)*t;
	vec2 run = c-e.xz;
	float far = length(run);
	vec2 along = run/max(far,0.0001);
	vec2 q = p-c;
	float a = dot(q,along);
	float s = dot(q,vec2(-along.y,along.x));
	float reach = spread*(1.6+far*0.22);
	return exp(-s*s/(spread*spread)-a*a/(reach*reach));
}

float pool(vec2 p, vec2 at, float r) {
	vec2 d = p-at;
	return exp(-dot(d,d)/(r*r));
}

void fragment() {
	vec2 p = plan.xz;
	vec3 v = normalize(plan-eye);
	float t = still ? 0.0 : TIME;
	// A faint, slow shimmer only; the glaze is calm water, not a puddle.
	float ripple = sin(p.x*7.3+p.y*3.1+t*0.6)*sin(p.y*6.1-p.x*2.7-t*0.45);
	ripple *= 1.0-smoothstep(0.02,0.09,length(fwidth(p)));
	vec2 wp = p+ripple*0.018;

	// Twilight glass: rose at the horizon, lavender overhead, crossed by
	// the conservatory ribs where the mirrored ray meets the roof.
	float rise = clamp(-v.y,0.0,1.0);
	float fresnel = pow(1.0-rise,4.0);
	vec3 dusk = mix(vec3(1.0,0.56,0.47),vec3(0.55,0.43,0.86),smoothstep(0.05,0.55,rise));
	float roof = 8.6/max(0.06,rise);
	vec2 hit = wp+v.xz*roof;
	vec2 rib = abs(fract(hit*vec2(0.42,0.36))-0.5);
	float bars = smoothstep(0.43,0.48,max(rib.x,rib.y));
	vec3 glow = dusk*fresnel*(0.13-0.06*bars);

	// Lantern pools around the fountain rim, the four wind roses and the
	// parterres: honey light laid on the stone itself.
	float r = length(p-TREE);
	float ring = exp(-pow((r-2.75)/0.95,2.0));
	float pools = 0.85*ring;
	pools += pool(p,vec2(0.0,4.60),2.3)+pool(p,vec2(-13.45,-0.56),1.9);
	pools += pool(p,vec2(13.24,-0.52),1.9)+pool(p,vec2(6.72,-15.62),1.8);
	pools += 0.7*pool(p,vec2(-6.80,3.10),1.6)+0.7*pool(p,vec2(6.10,4.50),1.6);
	pools += 0.8*pool(p,vec2(-11.70,-5.20),2.0)+0.6*pool(p,vec2(8.80,4.40),2.4);
	pools += 0.6*pool(p,vec2(-8.60,8.40),2.0)+0.6*pool(p,vec2(8.60,8.40),2.0);
	glow += vec3(1.0,0.60,0.25)*pools*0.075;

	// Mirrored lanterns: six gaslights on the fountain rim, the crown,
	// the shop, café, citrus walk and fern cloister.
	float shine = 0.0;
	for (int i=0; i<6; i++) {
		float a = float(i)*TAU/6.0;
		shine += glint(wp,eye,vec3(TREE.x+cos(a)*2.05,0.86,TREE.y+sin(a)*2.05),0.11);
	}
	shine += 1.4*glint(wp,eye,vec3(-2.83,3.90,-5.30),0.42);
	shine += glint(wp,eye,vec3(-15.74,2.62,-0.48),0.24)+glint(wp,eye,vec3(-11.90,2.30,-5.40),0.26);
	shine += glint(wp,eye,vec3(17.56,3.46,0.17),0.24)+glint(wp,eye,vec3(6.70,3.24,-14.10),0.24);
	glow += vec3(1.0,0.66,0.32)*shine*0.42;

	float fade = 1.0-smoothstep(26.0,48.0,length(plan-eye));
	ALBEDO = glow*fade;
}
