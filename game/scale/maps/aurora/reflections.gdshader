shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled;
uniform bool still = false;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

// A gently rippled image on clear ice. Intersect the reflected
// eye ray with the real hotel facade and the plane of the crystal fan.
// This pass shares depth with deck.gdshader, so paper buries both layers.
void fragment() {
	vec3 v = normalize(world-CAMERA_POSITION_WORLD);
	v.y = abs(v.y);
	vec2 p = world.xz;
	float ripple = sin(19.3*p.x+11.4*p.y)*sin(13.77*p.y-7.13*p.x);
	ripple += .54*sin(53.0*p.y+cos(p.x*47.0));
	ripple *= 1.0-smoothstep(.016,.088,length(fwidth(p)));
	v.xz += .0021*ripple;
	// A slow, broad swell breaks the hard vertical stripes into soft strokes.
	vec2 swell = vec2(sin(p.y*1.9+sin(p.x*1.3)*1.6), sin(p.x*2.3+sin(p.y*.9)*1.8));
	v.xz += .0085*swell*(1.0-smoothstep(.05,.3,length(fwidth(p))));
	vec3 reflectance = vec3(0.0);
	float angle = -(v.x+v.z);
	float hotel = (37.0+p.x+p.y)/max(.007,angle);
	if (angle>0.0 && hotel>0.0) {
		vec2 hit = p+v.xz*hotel;
		float x = (hit.x-hit.y+2.0)*.707107;
		float h = hotel*v.y;
		float panes = 1.0-smoothstep(.34,1.0,abs(mod(x+1.0,2.0)-1.0));
		float stories = 1.0-smoothstep(.75,2.2,abs(mod(h+.17,4.0)-2.0));
		float limit = (1.0-smoothstep(12.2,14.6,abs(x)))*(1.0-smoothstep(8.0,13.1,h));
		float glass = 1.0-smoothstep(.30,.92,abs(mod(x+1.0,2.0)-1.0));
		float reach = 1.0-.45*smoothstep(18.0,55.0,hotel);
		reflectance += vec3(.58,.25,.062)*panes*(.22+.78*stories)*limit*(.52+.48*glass)*reach;
	}
	if (abs(v.z)>.023) {
		float graze = 1.0-smoothstep(.26,.72,v.y);
		float fan = (-14.45-p.y)/v.z;
		if (fan>0.0) {
			float x = p.x+fan*v.x;
			float h = fan*v.y;
			// Fade strictly above the arch so the polar origin never pinches on the ice.
			float dy = max(1.0,h-3.6);
			float star = atan(x,dy);
			float wedge = abs(mod(star+.185,.37)-.185);
			float cut = (1.0-smoothstep(.06,.165,wedge))*(1.0-smoothstep(.72,.96,abs(star)));
			cut *= smoothstep(4.6,6.4,h)*(1.0-smoothstep(10.2,11.66,h+abs(x)*.96));
			reflectance += mix(vec3(.02,.47,.33),vec3(.05,.21,.57),abs(star))*cut*graze*.78;
			float edge = exp(-abs(wedge-.115)*9.0);
			reflectance += vec3(.17,.70,.92)*edge*cut*graze*.26;
		}
		// The front dial is four metres nearer than the fan.
		float face = (-10.34-p.y)/v.z;
		if (face>0.0) {
			vec2 hit = vec2(p.x+face*v.x,face*v.y);
			vec2 dial = hit-vec2(0.0,5.18);
			float r = length(dial);
			float ring = exp(-abs(r-1.07)*5.5)*.55;
			float spoke = pow(abs(cos(4.0*atan(dial.y,dial.x+.0001))),4.0);
			float star = spoke*smoothstep(.18,.42,r)*(1.0-smoothstep(.45,.95,r))*.45+exp(-r*r*3.5)*.40;
			float post = exp(-abs(abs(hit.x)-2.03)*8.0)*(1.0-smoothstep(3.95,4.09,hit.y));
			float lamp = exp(-length(vec2(abs(hit.x)-2.03,hit.y-4.73))*5.0);
			reflectance += vec3(1.0,.53,.13)*((ring+star)*graze+.61*post+lamp*2.0);
		}
	}
	// Intersect the mirror ray with the same folded curtain radii as
	// the alpine veil. The mirrored bands shift with the observer.
	float t = still ? 0.0 : TIME;
	float azimuth = atan(v.x,-v.z+.00001);
	for (int i=0; i<2; i++) {
		float layer = float(i);
		float pleat = 4.0*azimuth+.761*sin(7.0*azimuth+layer*2.372)+1.13*layer;
		float radius = 67.0+layer*5.6+5.67*cos(pleat)+1.83*sin(11.0*azimuth+layer);
		float proj = dot(p,v.xz);
		float horiz = max(.001,dot(v.xz,v.xz));
		float dist = (sqrt(max(0.0,proj*proj+horiz*(radius*radius-dot(p,p))))-proj)/horiz;
		vec2 hit = p+dist*v.xz;
		float a = atan(hit.x,-hit.y+.00001);
		float y = 21.14+layer*6.71+3.71*sin(pleat)+2.05*cos(9.0*a+layer*1.64);
		y += 1.41*sin(6.0*a+t*.088+layer)+.51*cos(14.0*a-t*.122);
		float h = (dist*v.y-y)/35.1-.073-.033*cos(13.0*a+t*.053+layer);
		float flute = .76+.10*sin(47.0*a-t*.053+ripple*.5)+.045*sin(89.0*a+layer+ripple);
		float glow = smoothstep(-.035,.019,h)*exp(-max(0.0,h)*4.65)+.29*exp(-abs(h)*38.0);
		vec3 polar = mix(vec3(.016,.72,.57),vec3(.37,.085,.89),smoothstep(.0,.45,h+.148*cos(6.0*a)));
		reflectance += polar*flute*glow;
	}
	ALBEDO = vec3(.006,.015,.026);
	METALLIC = .58;
	ROUGHNESS = .08;
	CLEARCOAT = .78;
	CLEARCOAT_ROUGHNESS = .092;
	EMISSION = reflectance;
	ALPHA = (.81+.04*ripple)*(1.0-smoothstep(.53,.95,v.y));
}
