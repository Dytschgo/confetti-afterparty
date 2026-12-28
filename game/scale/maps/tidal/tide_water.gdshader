shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;
// The tide on the floor: one glassy roller, a shallow sheet behind it and wet
// foam lines where the paper came to rest.
#include "res://game/scale/maps/tidal/tide_front.gdshaderinc"
uniform bool simple = false;
varying vec2 at;
varying float submerged;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
// Thin foam cells: bright where two noise fields cross.
float lace(vec2 p) {
	float a = abs(noise(p)-0.5);
	float b = abs(noise(p*1.9+7.3)-0.5);
	return 1.0-smoothstep(0.02,0.17,min(a,b*1.25));
}
void vertex() {
	at = VERTEX.xz;
	VERTEX.y = tide_height(at);
	submerged = smoothstep(-0.25,0.45,tide_height(CAMERA_POSITION_WORLD.xz)-CAMERA_POSITION_WORLD.y);
}
void fragment() {
	vec2 uv = (at-floor_rect.xy)/floor_rect.zw;
	float s = head-tide_reach(at);
	float edge = s-0.13*noise(at*3.1+clock*0.4)-0.05*noise(at*9.0);
	if (edge < 0.0 || texture(floor_mask,uv).r < 0.5) {
		discard;
	}
	float e = 0.09;
	float h = tide_height(at);
	// Nothing rises any more far behind the front, so the film lies flat there.
	bool live = s < 16.0;
	vec2 slope = live ? vec2(tide_height(at+vec2(e,0))-h,tide_height(at+vec2(0,e))-h)/e : vec2(0.0);
	float film = smoothstep(9.0,16.0,s);
	vec2 p = at*vec2(1.0,0.8);
	float flow = clock*0.55*(turn > 1.5 ? -sign(at.x) : side);
	if (!simple && live) {
		vec2 q = p*2.6-vec2(flow*2.0,0.0);
		float n = noise(q);
		slope += 0.16*(1.0-0.8*film)*vec2(noise(q+vec2(0.35,0.0))-n,noise(q+vec2(0.0,0.35))-n)/0.35;
	}
	vec3 normal = normalize(vec3(-slope.x,1.0,-slope.y));
	NORMAL = normalize((VIEW_MATRIX*vec4(normal,0.0)).xyz);
	float face = max(0.0,dot(NORMAL,VIEW));
	float rim = pow(1.0-face,4.0);
	float roller = smoothstep(0.10,max(0.75,crest),h);
	// Foam: the toe, the lip, streaks pulled down the back, and lace behind.
	float toe = 1.0-smoothstep(0.02,0.20,edge);
	float lip = smoothstep(0.42,0.86,s)*(1.0-smoothstep(0.86,1.45,s));
	float along = turn > 2.5 ? length(at-HUB) : at.y;
	float tear = s < 1.5 ? noise(vec2(along*3.3,s*1.5-clock*0.5)) : 0.0;
	float web = s < 30.0 ? lace(at*1.7-vec2(flow*0.6,0.0)) : 0.0;
	float foam = toe*0.8+lip*(0.38+0.62*smoothstep(0.30,0.64,tear));
	// Streaks run up the glassy face; lace only trails behind the lip.
	if (s < 0.8) {
		float streams = noise(vec2(along*7.0+s*1.5,s*2.2+clock*0.8));
		foam += smoothstep(0.53,0.86,streams)*0.45*(1.0-smoothstep(0.3,0.8,s));
		foam += web*0.32*smoothstep(0.35,0.8,s);
	}
	// Paint the face in vertical metres. A floor-space pattern alone turns
	// into long flat streaks when the wave stands up.
	if (s < 1.5 && h > 0.25) {
		vec2 face_uv = vec2(along,h+clock*0.85);
		float froth = lace(face_uv*2.1+tear);
		float breaker = smoothstep(0.24,0.76,s+0.30*(tear-0.5));
		foam += (0.14+0.54*breaker)*froth;
		foam += 0.4*breaker*smoothstep(0.42,0.76,noise(face_uv*3.4));
	}
	foam += web*0.62*smoothstep(0.7,1.5,s)*exp(-max(s-1.5,0.0)*0.26);
	// The strand lines the paper lies on stay wet the longest.
	float strand = at.x+12.95+1.7*(1.0-cos(at.y*0.29))*0.5+0.34*sin(at.y*1.27);
	float wave = turn > 1.5 ? sin(length(at-HUB)*6.2831853/2.9+0.7*sin(at.x*0.5+at.y*0.3))
		: sin(strand*6.2831853/2.9+0.6*sin(at.y*0.55));
	float line = pow(0.5+0.5*side*wave,7.0);
	foam += web*line*0.5*(1.0-smoothstep(12.0,30.0,s));
	foam = clamp(foam,0.0,1.0)*(1.0-drain);
	vec3 deep = vec3(0.003,0.065,0.16);
	vec3 lit = vec3(0.02,0.44,0.50);
	vec3 water = mix(deep,lit,clamp(roller*roller*0.9+rim*0.35+0.10*film+0.06,0.0,1.0));
	ALBEDO = mix(water,vec3(0.90,0.98,0.97),foam);
	// Light shines through the thin top of the roller.
	EMISSION = vec3(0.01,0.24,0.28)*roller*0.45+vec3(0.16,0.21,0.21)*foam;
	ROUGHNESS = mix(0.06,0.55,foam);
	SPECULAR = 0.65;
	float body = mix(0.42,0.90,roller)+0.35*rim+0.32*smoothstep(0.18,0.9,h)*(1.0-roller);
	body = mix(body,0.12+0.25*rim,film)*(1.0-drain);
	// Looking through the underside, keep the next mark and route visible.
	float through = (1.0-0.64*submerged)*smoothstep(0.05,0.42,length(VERTEX));
	ALPHA = clamp(max(body,foam*0.94),0.0,1.0)*smoothstep(0.0,0.06,edge)*through;
}
