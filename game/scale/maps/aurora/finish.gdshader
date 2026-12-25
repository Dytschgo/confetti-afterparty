shader_type spatial;
render_mode cull_disabled;
uniform float phase = 0.0;
uniform bool fine = true;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

float mote(vec3 p) {
	p = fract(p * vec3(.1031,.1030,.0973));
	p += dot(p,p.yxz+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	vec3 dye = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb,vec3(2.2));
	float kind = COLOR.a;
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
	vec3 n = normalize(face);
	if (!FRONT_FACING) { NORMAL = -NORMAL; n = -n; }
	float rim = pow(max(0.0,1.0-abs(dot(n,eye))),3.0);
	vec3 mirror = reflect(-eye,n);
	ALBEDO = dye;
	METALLIC = .08;
	ROUGHNESS = .53;
	EMISSION = dye*.105;
	if (kind < .25) {
		// A blue bounce off the snow on the underside of ledges.
		EMISSION += vec3(.016,.044,.082)*max(0.0,-n.y) + dye*.13*rim;
	} else if (kind < .50) {
		// Bright cuts in the gilt catch both the horizon and the window line.
		float strip = 1.0-smoothstep(.02,.27,abs(mirror.y-.16));
		float sky = smoothstep(.38,.86,mirror.y);
		METALLIC = .55;
		ROUGHNESS = .26;
		EMISSION = dye*(.23+.30*strip+.23*rim) + vec3(.064,.105,.164)*sky;
	} else if (kind < .57) {
		// Lamp glass: a hot heart that deepens to amber toward the rim, as
		// in the lanterns of the Midnight Express.
		float facing = clamp(abs(dot(n,eye)),0.0,1.0);
		vec3 tint = pow(COLOR.rgb,vec3(2.2));
		vec3 glass = mix(tint*tint*vec3(.92,.72,.62),tint,smoothstep(.05,.62,facing));
		glass = mix(glass,mix(tint,vec3(1.0,.97,.86),.72),smoothstep(.6,.97,facing));
		ALBEDO = vec3(0.0);
		METALLIC = 0.0;
		SPECULAR = 0.0;
		EMISSION = OUTPUT_IS_SRGB ? pow(glass,vec3(.4545)) : glass;
	} else if (kind < .70) {
		float filigree = .92+.08*sin(3.0*world.y+world.x*.6);
		ALBEDO = dye*.19;
		EMISSION = dye*filigree;
		ROUGHNESS = .21;
	} else if (kind < .88) {
		// True facets give each shard a different mirror direction. Thin
		// internal bands, inclusions and catchlights continue across facets.
		vec3 p = world*vec3(1.0,.39,1.0) + n*.035;
		float angle = 4.1*p.x-3.8*p.z+2.7*p.y + .75*sin(p.z*2.7+p.y*.87);
		float gleam = .5+.5*sin(angle+mirror.y*4.2+phase*.22);
		float prism = pow(gleam,5.0);
		float sheen = smoothstep(.28,.99,abs(mirror.y));
		float inclusion = 0.0;
		float seam = 0.0;
		if (fine) {
			vec3 cell = world*5.4+n*.012;
			vec3 f = fract(cell)-.5;
			float speck = mote(floor(cell));
			inclusion = smoothstep(.72,.93,speck)*(1.0-smoothstep(.015,.092,length(f)));
			float fault = sin(angle*2.18+sin(world.y*4.85-p.z)+mirror.x*1.4);
			seam = (1.0-smoothstep(0.0,.046+fwidth(fault),abs(fault)))*prism;
		}
		vec3 aurora = mix(vec3(.02,.29,.74),vec3(.024,.99,.77),gleam);
		ALBEDO = dye*.61;
		ROUGHNESS = .14;
		METALLIC = .28;
		EMISSION = dye*(.23+.26*sheen) + aurora*(.13+.28*prism)
			+ vec3(.55,.88,1.0)*(.53*rim+.82*inclusion+.31*seam);
	} else {
		float frost = fine ? .07*mote(floor(world*61.0)) : 0.0;
		ALBEDO = dye*(.91+frost);
		ROUGHNESS = .87;
		EMISSION = vec3(.075,.14,.24) + .16*rim*dye;
	}
}
