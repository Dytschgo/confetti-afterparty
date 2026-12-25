shader_type spatial;
// Soft bounce on the imported architecture, anchored in room coordinates.
// The importer supplies diffuse colour, wood/plaster/tile textures and finish.
uniform sampler2D grain : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float matte;
uniform float metal;
uniform bool club;
uniform vec3 fixture;
uniform int surface; // 0 floor, 1 walls, 2 ceiling
// Lobby circuits: wall lamps, back pendants, front pendants, chandelier.
// The defaults are the room as it was built, with every lamp on.
uniform vec4 lamps = vec4(1.,1.,1.,0.);
// The club wakes in quarters: x<0 z<0, x<0 z>0, x>0 z>0, x>0 z<0.
uniform float power = 1.;
uniform vec4 wake = vec4(0.);
uniform float beat = 0.;
uniform float ball = 0.;
uniform float ball_turn = 0.;
uniform float gala = 0.; // the finished lobby: a fuller sunrise, polished stone
varying vec3 room;

void vertex() {
	room = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

// The club's two colours meet over the middle of the room, never on a line.
float rose_side(float x) {
	return smoothstep(-3.2,3.2,x);
}

float falloff(vec2 offset) {
	return 1.0 / (1.0 + dot(offset,offset));
}

// A mirror ray through the floor, projected to the ceiling lamp plane.
// Abs folds all four matching fixtures onto one capsule. Never samples the scene.
vec3 fixture_sheen(vec3 eye) {
	vec2 reflected = room.xz + (room.xz-eye.xz) *
		((fixture.y-room.y) / max(.15,eye.y-room.y));
	vec2 d = abs(abs(reflected)-fixture.xz);
	if (club) {
		// Broad satin core and soft spill, broken by grout at the call site.
		vec2 tube = vec2(max(0.,d.x-1.32),d.y);
		float bloom = falloff(tube*vec2(1.3,.96));
		float core = falloff(tube*vec2(3.6,3.25));
		vec3 ink = mix(vec3(.31,.93,1.),vec3(1.,.35,.59),rose_side(reflected.x));
		return ink*(.102*core*core+.052*bloom*bloom);
	}
	float disc = falloff(d*.95);
	float crown = falloff((reflected-vec2(0.,-2.2))*.70);
	return vec3(1.,.82,.52)*(.081*disc*disc*(reflected.y<0. ? lamps.y : lamps.z)
		+.105*lamps.w*crown*crown)*(1.+.7*gala);
}

// Distances in metres on each side of the joint. Integrate a soft lip
// across a pixel footprint, fading out before subpixel grid aliasing.
vec2 honed_joint(vec2 uv, vec2 pixel) {
	vec2 signed_edge = (fract(uv*2.+.5)-.5)*(club ? 1.35 : 1.40);
	vec2 width = max(pixel,vec2(.001));
	vec2 vis = vec2(1.)-smoothstep(vec2(.014),vec2(.065),width);
	vec2 edge = abs(signed_edge);
	vec2 joint = (vec2(1.)-smoothstep(vec2(.002),vec2(.009)+.48*width,edge))*vis;
	vec2 lip = (vec2(1.)-smoothstep(vec2(.001),vec2(.006)+.45*width,abs(signed_edge-.011)))*vis;
	return vec2(max(joint.x,joint.y),max(lip.x,lip.y));
}

// Three flush rings in scripts/blender/build_floors.py. The thin outer
// and broad inner pinstripes share a limestone bed inside the perimeter.
float brushed_rim(vec2 p, vec2 pixel) {
	vec2 outer = (club ? vec2(11.34,9.70) : vec2(8.46,9.46))-p;
	vec2 inner = (club ? vec2(8.17,8.38) : vec2(4.68,7.26))-p;
	float inset = min(inner.x,inner.y);
	bool border = inset < -.5;
	vec2 band = border ? outer : inner;
	float u = min(band.x,band.y);
	float half_width = border ? (club ? .016 : .025) : (inset < .08 ? .0105 : .021);
	float centre = border ? 0. : (inset < .08 ? .0105 : .163);
	float footprint = band.x < band.y ? pixel.x : pixel.y;
	float bevel = half_width-abs(u-centre);
	return (1.-smoothstep(.001,.005+.42*footprint,bevel))*min(1.,.009/max(.001,footprint));
}

// Seven rows between the lobby picture rails. UV.x is distance along each wall.
// Narrow window pier returns have a separate local depth axis.
// Filter in unwrapped space: no derivative discontinuity at a paper seam.
vec3 palm_paper(vec3 bed, vec2 metres, float facing, inout float finish) {
	vec2 footprint = fwidth(metres);
	float px = max(footprint.x,footprint.y);
	float row = (metres.y-1.30)/.47;
	vec2 q = vec2(abs(fract(metres.x*2.+.5*floor(row))-.5)*.50,
		fract(row)*.47-.124);
	float r = length(q);
	float side = dot(q,vec2(.72,-.694));
	float fan = max(r-.259,side);
	// Two concentric hems, pleats and a lozenge matching the portrait corners.
	float rib = min(q.x,abs(.931*q.x-.365*q.y));
	float seam = min(abs(fan),max(side,abs(r-.222)));
	float stems = max(max(fan+.013,.049-r),max(r-.217,rib-.001));
	float jewel = q.x+.54*abs(q.y+.022)-.022;
	float stamp = min(min(seam,stems),jewel);
	float blur = .001+.67*px;
	float close_up = 1.-smoothstep(.006,.028,px);
	float field = (1.-smoothstep(.016,.043,px)) *
		smoothstep(1.30,1.345,metres.y)*(1.-smoothstep(4.55,4.60,metres.y));
	float silk = field*(1.-smoothstep(-blur,blur,fan));
	float gilt = field*close_up*(1.-smoothstep(.005-blur,.005+blur,stamp));
	float crown = field*close_up*(1.-smoothstep(.003-blur,.003+blur,abs(fan+.009)));
	// Keep the imported c2a483 dye and a little of the original fibre.
	vec3 honey = OUTPUT_IS_SRGB ? vec3(.761,.643,.514) : vec3(.539,.371,.227);
	vec3 stock = mix(honey*tint.rgb,bed,.17);
	float gleam = .045+.037*(1.-facing);
	finish -= .06*silk+.16*gilt;
	return stock*(1.-.035*silk-.058*gilt+gleam*crown);
}

// The mirror ball's light on whatever it meets: rows of small panes seen from
// the ball. Widened to the pixel, so far flecks fade instead of flickering.
float flecks() {
	vec3 d = normalize(room-vec3(0.,4.65,-1.));
	float lat = asin(clamp(d.y,-1.,1.))/.135;
	float line = floor(lat);
	float count = max(3.,floor(46.*cos((line+.5)*.135)));
	float along = (atan(d.x,d.z)+ball_turn)/TAU*count+.37*line;
	vec2 cell = vec2(floor(along),line);
	float own = fract(sin(dot(vec2(mod(cell.x,count),line),vec2(12.99,78.23)))*43758.5);
	vec2 q = abs(vec2(fract(along),fract(lat))-.5);
	float soft = .06+1.3*fwidth(d.y)/.135;
	float pane = (1.-smoothstep(.13-soft,.13+soft,q.x))*(1.-smoothstep(.12-soft,.12+soft,q.y));
	return pane*step(.45,own)*(.45+.55*own)*(1.-smoothstep(.16,.34,soft));
}

void fragment() {
	vec3 base = texture(grain,UV).rgb * tint.rgb;
	vec3 light = vec3(0.);
	vec2 p = abs(room.xz);
	vec2 trim = (club ? vec2(12.34,10.84) : vec2(8.84,9.84)) - p;
	float edge = min(trim.x,trim.y);
	float occ = 1.;
	float finish = matte;
	float post = abs(mod(room.z+2.,4.)-2.);
	vec3 rose = vec3(1.,.14,.39);
	vec3 aqua = vec3(.06,.84,1.);
	vec3 amber = vec3(1.,.53,.19);
	if (surface == 0) {
		occ = mix(.52,1.,smoothstep(0.,.93,edge));
		if (club) {
			// Reflected neon over the satin tile. Retain grain in the light.
			vec2 tube = (p - fixture.xz) * vec2(.45,.75);
			light += mix(aqua,rose,rose_side(room.x)) * .29 * falloff(tube);
			float apron = (1.-smoothstep(5.3,6.35,p.x)) * step(-9.1,room.z);
			light += apron * (.48*aqua*exp(-4.1*abs(room.z+9.04)) + .28*rose*exp(-1.55*abs(room.z+8.93)));
			light += .32*aqua*exp(-2.3*max(edge,0.));
			light *= .58 + 1.9*base;
		} else {
			// Dawn through four deep west bays. Penumbrae widen away from the glass.
			float x = room.x+8.84;
			float z = abs(room.z-.29*x);
			float pane = abs(mod(z,4.)-2.);
			float blur = .09 + .095*max(x,0.);
			float opening = (1.-smoothstep(1.52-blur,1.52+blur,pane)) * (1.-smoothstep(7.45,7.95,z));
			float bars = smoothstep(.012,.055+blur,abs(pane-.977));
			float cast = smoothstep(.42,1.2,x)*(1.-smoothstep(2.75,4.65,x));
			light += mix(vec3(.48,.79,1.)*.19,vec3(1.,.66,.34)*.72,gala)*opening*cast*mix(.36,1.,bars);
			light += .07*amber*falloff((p-fixture.xz)*.62)*(room.z<0. ? lamps.y : lamps.z);
			light += .13*amber*lamps.w*falloff((room.xz-vec2(0.,-2.2))*.42);
		}
		vec2 pixel = fwidth(room.xz);
		vec3 sheen = fixture_sheen(INV_VIEW_MATRIX[3].xyz);
		if (metal > .5) {
			// Expose a warm bevel in front of the room bounce, retaining
			// the imported brushed grain even in the dark perimeter zone.
			float rim = brushed_rim(p,pixel);
			light = light*.24 + vec3(1.,.73,.34)*(.185+.19*rim) + sheen*1.4;
			finish = .34-.09*rim;
		} else if (matte < .5) {
			// The limestone border is a separate material with no tile UVs.
			vec2 groove = honed_joint(UV,pixel);
			if (!club) {
				// Recover the existing quartz and slate relative to a local
				// 55 mm mip. Exclude joints and stop before distant sparkle.
				float focus = (1.-smoothstep(.009,.028,max(pixel.x,pixel.y))) *
					(1.-groove.x);
				vec3 bed = textureLod(grain,UV,4.35).rgb*tint.rgb;
				vec3 chip = clamp(base-bed,vec3(-.095),vec3(.075));
				base += chip*(.64*focus);
			}
			float joint = groove.x;
			float lip = groove.y*(1.-joint);
			occ *= 1.-.155*joint;
			light = light*(1.-.48*joint) + sheen*(1.-.89*joint)
				+ (club ? vec3(.039,.057,.061) : vec3(.069,.058,.039))*lip;
			finish += .15*joint-.044*lip;
		}
	} else if (surface == 1) {
		float h = room.y;
		occ = mix(.55,1.,smoothstep(0.,.47,min(h,5.28-h)));
		occ *= mix(.72,1.,smoothstep(.0,.74,max(trim.x,trim.y)));
		if (club) {
			// The formed ribs project 46 mm above the acoustic backing. Fade
			// light down their sides, with the felt left in shadow between them.
			float rib = smoothstep(.031,.076,edge);
			float panel = smoothstep(1.11,1.17,h)*(1.-smoothstep(4.60,4.66,h));
			float reveal = mix(1.,.24+.76*rib,panel);
			occ *= mix(1.,.72+.28*rib,panel);
			float rail = abs(h-1.025);
			light += aqua*(.48*exp(-3.6*rail)+.16*exp(-13.*rail));
			// Sconces on the two side walls, long continuous header on the end walls.
			float dy = max(0.,abs(h-2.92)-.18);
			float column = falloff(vec2(post/(.42+.25*dy),dy*1.36));
			light += .69*rose*column*(1.-smoothstep(.5,.9,trim.x));
			light += .46*rose*exp(-3.2*abs(h-4.7))*(1.-smoothstep(.4,.8,trim.y));
			light *= reveal;
		} else {
			// Only the original Troweled honey plaster is .84 rough in
			// lobby-walls.glb. The mouldings are .73, the walnut is .55.
			if (abs(matte-.84)<.002) {
				base = palm_paper(base,vec2(UV.x,h),clamp(dot(NORMAL,VIEW),0.,1.),finish);
			}
			// The gate pair uses a different pilaster pitch from the side walls.
			float dx = trim.x < .48 ? post : abs(p.x-2.10);
			float sconce = trim.x < .48 || room.z < -9.3 ? 1. : 0.;
			float dy = abs(h-2.97);
			float cone = falloff(vec2(dx/(.31+.34*dy),dy*1.2));
			light += lamps.x*sconce*amber*(.36*cone + .14*falloff(vec2(dx*2.2,dy*1.9)));
			light += .055*amber*(lamps.w+gala);
			occ *= mix(.8,1.,smoothstep(.09,.45,abs(h-1.09)));
		}
	} else {
		vec2 d = abs(p-fixture.xz);
		vec2 low = club ? vec2(1.72,2.84) : vec2(1.52,1.35);
		vec2 high = club ? vec2(10.96,9.65) : vec2(8.02,9.05);
		vec2 frame = abs(p-(high+low)*.5)-(high-low)*.5;
		float coffer = length(max(frame,vec2(0.))) + min(0.,max(frame.x,frame.y));
		occ = mix(.54,1.,smoothstep(.05,.64,abs(coffer)));
		occ *= mix(.65,1.,smoothstep(.0,.94,edge));
		if (club) {
			vec2 strip = vec2(max(0.,d.x-1.32),d.y);
			light += mix(aqua,rose,rose_side(room.x))*(.48*falloff(strip*2.1)+.24*falloff(strip*.72));
		} else {
			light += .22*amber*falloff(d*1.22)*(room.z<0. ? lamps.y : lamps.z);
			light += .40*amber*lamps.w*falloff((room.xz-vec2(0.,-2.2))*.62);
		}
	}
	if (club) {
		vec2 s = smoothstep(vec2(-1.2),vec2(1.2),room.xz);
		float woken = mix(mix(wake.x,wake.y,s.y),mix(wake.w,wake.z,s.y),s.x);
		light *= power*(1.+woken*(.16+.34*beat));
		if (surface == 0) {
			// Every second slab takes the colour of its side.
			vec2 slab = floor(UV*2.);
			float odd = abs(mod(slab.x+slab.y,2.));
			light += woken*odd*mix(aqua,rose,s.x)*(.030+.075*beat);
		}
		if (ball > 0.) {
			light += ball*flecks()*mix(vec3(.42,.92,1.),vec3(1.,.55,.74),s.x)*(surface==1 ? .46 : .30);
		}
	}
	ALBEDO = base * occ;
	EMISSION = light * (.48 + .72*base);
	ROUGHNESS = finish;
	METALLIC = metal;
}
