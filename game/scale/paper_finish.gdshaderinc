// Signed packets carry finish 1..8 from paper_finish.gd. Work only on
// the exposed folds. Paper underneath retains the hall's original dyes.
// The game clock stops behind menus. At zero there is no drifting motion.
uniform float finish_clock = 0.0;
uniform float rush = 0.0;
uniform vec4 tug = vec4(0.0); // world xz, brush radius, +hold or -release

vec3 finish_fold(int kind, vec3 dye, vec2 p, vec2 uv, float seed, bool top, inout vec3 offset) {
	float t = finish_clock;
	float motion = float(t>0.0);
	float rim = smoothstep(0.58,0.93,max(abs(uv.x),abs(uv.y)));
	float shine = 0.5+0.5*sin(3.0*t+seed*5.0+p.x*1.9+p.y*0.8);
	float slip = seed*0.159155;
	if (kind==1) {
		// Creased gold leaf with a moving reflection across a stack.
		float glint = smoothstep(0.68,0.99,shine+uv.x*0.13);
		vec3 gold = mix(vec3(0.91,0.33,0.026),vec3(1.42,0.93,0.15),0.36+slip*0.57);
		return mix(dye,mix(gold,vec3(1.65,1.42,0.72),glint*0.90),0.80);
	}
	if (kind==2 || kind==3 || kind==7) {
		float hold = 0.0;
		float pop = 0.0;
		if (tug.z>0.0) {
			float focus = 1.0-smoothstep(0.25,1.04,distance(p,tug.xy)/tug.z);
			hold = focus*max(0.0,tug.w);
			pop = focus*max(0.0,-tug.w);
		}
		if (kind==2) {
			float vein = abs(fract(p.x*1.4+p.y*1.9+0.36*abs(fract(p.x*2.45-p.y*1.6)-0.5))-0.5);
			float fissure = 1.0-smoothstep(0.01,0.04+0.13*hold,vein);
			vec3 ice = mix(vec3(0.08,0.47,0.88),vec3(0.80,1.28,1.48),0.26+0.48*slip+0.26*rim);
			ice = mix(ice,vec3(0.025,0.16,0.32),fissure*(0.45+0.55*hold));
			offset.y += motion*pop*0.072*(0.75+0.25*slip);
			return mix(dye,ice,0.77)+vec3(0.40,0.72,0.95)*pop;
		}
		// Flatten the base, then peel the upstream corners away from it.
		float corner = smoothstep(0.03,0.99,0.5*(uv.x+uv.y)+0.40);
		offset.y *= 0.38;
		offset.y += motion*(corner*hold*(0.046+0.023*sin(30.0*t+seed))+pop*0.065);
		float band = sin(p.x*6.6+2.3*sin(2.4*p.y+1.5*t)-2.4*t+uv.x*0.35);
		float line = smoothstep(0.82,1.0,band)*smoothstep(0.21,0.93,shine);
		vec3 dye_wet = kind==7 ? vec3(0.012,0.34,0.38) : vec3(0.018,0.24,0.47);
		vec3 sheen = vec3(0.35,0.85,1.0)*(0.47*line+0.36*hold+0.41*pop+0.18*rim*slip);
		return mix(dye*0.52,dye_wet,0.54)+sheen;
	}
	if (kind==4) {
		// Two foil faces interrupted by a narrow seam of current.
		float line = abs(fract(p.y*0.94+p.x*0.5+0.45*abs(fract(p.x*1.7-p.y*0.91)-0.5)-t*0.3)-0.5);
		vec3 foil = mix(vec3(0.15,0.024,0.46),vec3(0.88,0.08,0.86),slip);
		foil = mix(foil,vec3(0.33,1.40,1.65),1.0-smoothstep(0.008,0.066,line));
		return mix(dye,foil,0.82)+vec3(0.13,0.02,0.18)*rim;
	}
	if (kind==5 || kind==6) {
		bool ember = kind==6;
		// Only selected top sheets lift. Their shadow and collection
		// footprint stay rooted in the same bank.
		if (top && slip<0.22) {
			// Neighbouring slips share an updraft. Mirror the centre of
			// the fold in PaperFinish.lift for aiming and flight origins.
			float angle = t*(ember ? 3.5 : 1.6)+seed*2.0+p.x*1.35+p.y*1.15;
			float lift = 0.5-0.5*cos(angle);
			offset.y += motion*(0.055+lift*(ember ? 0.33+0.11*rush : 0.46));
			offset.xz += motion*vec2(sin(angle),cos(angle))*0.026;
			offset.y += motion*uv.x*0.024*sin(angle+seed);
		}
		vec3 shell = ember ? mix(vec3(0.42,0.018,0.003),vec3(1.42,0.32,0.018),shine) :
			mix(vec3(0.12,0.046,0.42),vec3(0.12,0.64,1.06),shine);
		if (top && slip<0.22) {
			shell += ember ? vec3(0.84,0.56,0.10) : vec3(0.38,0.76,0.99);
		}
		return mix(dye,shell,0.80)+rim*0.06;
	}
	// The Express gust runs along the windrows in time with the coaches.
	float gust = smoothstep(0.15,0.99,sin(p.y*3.55-t*4.0+sin(p.x)));
	if (top) {
		offset.z += motion*(0.017+0.052*rush)*gust;
		offset.y += motion*gust*(0.018+0.06*rush)*(0.5+uv.y*0.5);
	}
	return mix(dye,mix(vec3(0.58,0.12,0.024),vec3(1.3,0.88,0.38),0.24+0.52*gust+0.22*slip),0.66);
}
