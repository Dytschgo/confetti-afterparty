shader_type spatial;
#include "res://game/scale/stage_light.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_opaque;

// One instance of the static mesh is a packet of 12 independently addressed
// scraps. UV.x indexes a scrap within the packet. All three biased integers
// fit exactly in Compatibility binary16 attributes, even at ID 99,999,999.
uniform vec4 palette[7];
uniform sampler2D paper_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 atlas_regions[6];
uniform bool use_atlas = true;
uniform bool airborne = false;
uniform bool shaped_floor = false;
uniform int foil_luck = 0;
uniform int stride = 1;
uniform int salt = 0;
uniform float spacing = 0.007;
uniform float paper_scale = 1.0;
varying vec2 paper_uv;
varying vec3 tint;
varying flat int shape_id;
varying vec3 world_normal;
varying vec3 paper_position;
varying vec2 flight_trim;
// Seconds since the crucible of the Foundry began to pour, below 0 when none
// has. Fresh paper glows as it lands and cools to its own dye.
uniform float pour_age = -1.0;
uniform float pour_seconds = 10.0;
uniform float pour_back = 0.0; // 1: from the far end of the channel
varying float pour_heat;

// foundry_recipe.gd, front() and bare(): when the load reaches this spot, and
// where nothing is poured.
float fresh_heat(vec2 p) {
	float along = clamp(p.y,-7.0,3.4);
	vec2 off = vec2(p.x-1.3-1.3*cos((along+7.0)*0.302077),p.y-along);
	float way = mix(0.8*(along+7.0),3.0+0.8*(3.4-along),pour_back)+sqrt(dot(off,off)+5.76)-2.4;
	float tongue = 1.15*sin(0.62*p.x+1.3*sin(0.45*p.y))+0.55*sin(1.15*p.y-0.85*p.x);
	float since = pour_age-pour_seconds*clamp((way+tongue*smoothstep(0.5,5.0,way))/37.0,0.0,1.0);
	float free = smoothstep(1.35,1.9,distance(p,vec2(7.05,1.85)))*smoothstep(1.35,1.9,distance(p,vec2(-5.95,-1.85)))
		*smoothstep(1.35,1.9,distance(p,vec2(0.05,-6.45)))*smoothstep(1.2,1.8,distance(p,vec2(4.4,2.0)));
	// The steep front leans ahead of its own cells, so it is lit a little early.
	return free*smoothstep(-0.5,-0.1,since)*exp(-0.42*max(since,0.0));
}

#include "res://game/buried/floor_shape.gdshaderinc"
#include "res://game/scale/paper_finish.gdshaderinc"

uint mix_bits(uint x) {
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x ^= x >> 16u;
	return x;
}

void vertex() {
	// The flight mesh fans from a single centre into a unit square. Read
	// its perimeter before floor_outline bends the rim into each silhouette.
	flight_trim = vec2(0.0);
	if (airborne) {
		flight_trim = vec2(float(int(INSTANCE_CUSTOM.z) >> 3), max(abs(VERTEX.x), abs(VERTEX.z)));
	}
	int ordinal = airborne ? 0 : int(UV.x + 0.5);
	int z_bits = abs(int(INSTANCE_CUSTOM.z));
	int head = ((z_bits & 7) << 24) + ((int(INSTANCE_CUSTOM.y) + 2048) << 12) + int(INSTANCE_CUSTOM.x) + 2048;
	int packet = int(INSTANCE_CUSTOM.w);
	int finish = INSTANCE_CUSTOM.z<0.0 ? 1 + (z_bits >> 9) + ((packet >> 10) << 2) : 0;
	packet &= 1023;
	if (ordinal >= (packet & 15)) {
		VERTEX = vec3(0.0);
		tint = vec3(0.0);
		paper_uv = vec2(0.0);
		shape_id = 0;
		world_normal = vec3(0., 1., 0.);
	} else {
		int identity = head - ordinal * stride;
		uint h = mix_bits(uint(identity) ^ uint(salt));
		uint v = mix_bits(h + 173u);
		shape_id = int(h % 6u);
		int color = int((h >> 8u) % 7u);
		// Carry the local dye distribution into the air. Each ID uses the
		// same decision before, during and after a pause or reload.
		if (int((v >> 20u) & 15u) < (packet >> 7)) {
			color = (packet >> 4) & 7;
		}
		float span = (0.082 + 0.0054 * float((h >> 16u) % 11u)) * 0.5 * paper_scale;
		if (shape_id == 0 || shape_id == 3) {
			span *= 1.24;
		}
		float phase = float(h & 1023u) * (6.2831853 / 1023.0);
		vec2 p = floor_outline(shape_id, VERTEX.xz, phase);
		float y = MODEL_MATRIX[3].y - float(ordinal)*spacing;
		float tilt = airborne ? 0.56 : smoothstep(0.0, 0.12, y) * 0.91;
		float fold = (float(v & 255u) / 255.0 - 0.5) * tilt;
		vec3 q = vec3(p.x, fold * abs(p.x), p.y);
		float spin = 6.2831853 * float(v >> 16u) / 65535.0;
		float a = sin(spin);
		float b = cos(spin);
		float lean = (float((v >> 8u) & 255u) / 255.0 - 0.5) * 2.0 * tilt;
		float c = cos(lean);
		float s = sin(lean);
		mat3 pose = mat3(vec3(b,0.,-a),vec3(a*s,c,b*s),vec3(a*c,-s,b*c));
		VERTEX = pose * q * span;
		if (!airborne) {
			// Four staggered positions per 10 cm column. Hash jitter breaks rows.
			// Removing one layer renumbers all packet ordinals. An address
			// anchored in ID space keeps surviving scraps still during a pull.
			int corner = (identity / stride) % 4;
			vec2 side = vec2(float(corner % 2), float(corner / 2)) - vec2(0.5);
			vec2 jitter = vec2(float((h >> 24u) & 255u), float((v >> 4u) & 255u)) / 255.0 - vec2(0.5);
			// Keep the full silhouette inside the hall. The low-detail scalloped
			// square has a 104 mm corner radius at its largest size.
			vec2 wall = vec2(12.0, 10.0) - vec2(0.112);
			vec2 cell = MODEL_MATRIX[3].xz;
			vec2 offset = side * 0.05 + jitter * 0.035;
			// The few window stacks have their own physical hit cells.
			if (abs(cell.x) > 12.0) { wall.x = 12.48; }
			// Contoured floors reserve the complete silhouette in the
			// physical recipe, including corners well outside the old deck.
			VERTEX.xz += shaped_floor ? offset : clamp(cell + offset, -wall, wall) - cell;
			VERTEX.y += max(0.004, y) - MODEL_MATRIX[3].y;
		}
		world_normal = (MODEL_MATRIX * vec4(pose * normalize(vec3(-fold * sign(p.x), 1.0, 0.0)), 0.0)).xyz;
		paper_uv = clamp(p * 0.5 + 0.5, vec2(0.0), vec2(1.0));
		float light = 0.84 + 0.16 * float((h >> 10u) & 255u) / 255.0;
		float wash = float(finish==0 ? (z_bits >> 3) : 64+((z_bits >> 3) & 63))*0.01;
		float strength = float(packet >> 7) / 16.0;
		vec3 dye = filter_paper_dye(palette[color].rgb, palette[(packet >> 4) & 7].rgb, strength,
			span, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
		if (finish!=0) {
			dye = finish_fold(finish,dye,MODEL_MATRIX[3].xz,p,phase,ordinal==0 && !airborne,VERTEX);
		}
		// Show the equipped find rate even when a distant heap skips pieces.
		if (foil_luck > 0 && int(h % 100u) < foil_luck) {
			dye = mix(vec3(1.0,0.48,0.065),vec3(1.6,1.25,0.48),paper_uv.x);
		}
		tint = dye * light * (airborne ? 1.12 : wash);
	}
	paper_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	pour_heat = pour_age >= 0.0 ? fresh_heat(paper_position.xz) : 0.0;
}

void fragment() {
	vec3 paper = vec3(1.0);
	if (use_atlas) {
		vec4 region = atlas_regions[min(shape_id, 4)];
		paper = mix(vec3(1.0), texture(paper_atlas, region.xy + paper_uv * region.zw).rgb, 0.54);
	}
	vec3 n = normalize(world_normal);
	n = FRONT_FACING ? n : -n;
	// Thin tissue transmits light on the reverse side of a tumbling fold.
	float light = 0.84 + 0.20 * abs(dot(n, normalize(vec3(0.35, 0.86, 0.37))));
	vec3 pool = venue_wash(paper_position, TIME);
	// The foot of an exposed cut receives less skylight than the crest.
	float bounce = airborne ? 1.0 : 0.92 + 0.08*smoothstep(0.0,0.38,paper_position.y);
	// The low morning sun leaves the troughs in blue shade, so one bank reads
	// apart from the next.
	if (venue == 0 && !airborne) {
		bounce = mix(0.76, 1.05, smoothstep(0.02, 0.85, paper_position.y));
	}
	// Broad moving foil glints on selected folds, with distance fade to
	// keep the distant banks from sparkling at subpixel scale.
	vec3 glint = vec3(0.0);
	if (!quiet_light) {
		vec3 ray = normalize(vec3(0.38,0.84,0.30)+normalize(CAMERA_POSITION_WORLD-paper_position));
		float shine = smoothstep(0.958,0.998,dot(n,ray));
		float falloff = 1.0-smoothstep(2.0,9.0,length(VERTEX));
		glint = max(vec3(0.0),0.20+0.38*pool)*shine*falloff;
	}
	vec3 lamp = airborne ? vec3(0.0) : work_light(paper_position);
	ALBEDO = (tint * paper * light * (0.90 + 0.34*pool) + 0.066*max(pool,vec3(0.0)))*bounce + lamp + glint;
	if (venue == 7) {
		// Transmitted sea light darkens the troughs without bleaching the dyes.
		float exposure = smoothstep(0.16,1.42,pool.b);
		vec3 water = mix(vec3(0.44,0.61,0.83),vec3(0.98,1.06,1.0),exposure);
		ALBEDO = (ALBEDO-lamp)*water+lamp;
	}
	if ((venue == 1 || venue == 7 || (venue == 3 && !quiet_light)) && !airborne) {
		// The brush crosses bright conservatory panes even on Low, with foil glints off.
		// Limit the brightest channel after adding the lamp. Scale all three to keep the dye.
		// Keep the brush's dark surroundings and the later pulse ink intact.
		float peak = max(max(ALBEDO.r,ALBEDO.g),ALBEDO.b);
		float excess = max(peak-0.80,0.0);
		// Single reciprocal for (0.8 + 0.2 * excess / (0.2 + excess)) / peak.
		ALBEDO *= (0.16+excess)/(0.16+excess+excess*excess);
	}
	if (pour_heat > 0.004) {
		// Cherry red to straw yellow. Folds keep their own shade, so each
		// scrap stays readable while the pile is still hot.
		float shade = dot(ALBEDO,vec3(0.35,0.45,0.20));
		vec3 ember = mix(vec3(0.62,0.022,0.004),vec3(1.0,0.13,0.008),smoothstep(0.08,0.50,pour_heat));
		ember = mix(ember,vec3(1.0,0.47,0.055),smoothstep(0.50,1.0,pour_heat));
		ALBEDO = mix(ALBEDO,ember*(0.40+1.25*shade),smoothstep(0.0,0.45,pour_heat)*0.93);
	}
	if (pulse.w > 0.0) {
		// Paint the wave into the paper instead of clipping the bright folds.
		// A narrow indigo leading edge separates it from the work light.
		float offset = length(paper_position.xz - pulse.xz) - wave_extent;
		float stroke = 1.0-smoothstep(0.026,0.067,abs(offset));
		float lead = 1.0-smoothstep(0.047,0.116,abs(offset-0.053));
		float halo = 1.0-smoothstep(0.0,0.26,abs(offset));
		vec3 glow = mix(vec3(0.06,0.80,0.96),vec3(0.68,1.0,1.0),stroke);
		vec3 band = mix(ALBEDO,glow,0.48*halo);
		band = mix(band,vec3(0.11,0.045,0.26),0.77*lead);
		band = mix(band,glow,0.92*stroke);
		ALBEDO = mix(ALBEDO,band,pulse.w);
	}
	if (airborne && flight_trim.x > 19.5) {
		// Polished sea glass at low tide, capped with white foam at
		// high tide. The caustic moves with the fold, never with TIME.
		float crest = (flight_trim.x-20.0)*0.0625;
		float facing = quiet_light ? 0.55 : abs(n.y);
		float band = flight_trim.y-0.26*facing;
		float caustic = 1.0-smoothstep(0.04,0.19,abs(band-0.32));
		vec3 glass = mix(vec3(0.018,0.27,0.52),vec3(0.05,0.96,0.69),crest);
		vec3 foam = mix(vec3(0.43,0.93,1.0),vec3(1.0),crest);
		vec3 current = mix(glass,foam,max(caustic,0.62*smoothstep(0.48,0.72,flight_trim.y)));
		ALBEDO = mix(mix(ALBEDO,current,0.82),vec3(0.009,0.09,0.20),smoothstep(0.76,0.97,flight_trim.y));
	} else if (airborne && flight_trim.x > 2.5) {
		// The forge heats from red copper to a white-hot centre. A dark
		// fired scale around the rim keeps each ember distinct on gold foil.
		float heat = clamp((flight_trim.x-3.0)*0.0625,0.0,1.0);
		float facet = quiet_light ? 0.42 : abs(n.y);
		float seam = smoothstep(0.18,0.61,flight_trim.y);
		vec3 coal = mix(vec3(0.89,0.055,0.018),vec3(1.0,0.44,0.025),heat);
		vec3 hearth = mix(vec3(1.0,0.42,0.055),vec3(1.0,1.0,0.86),heat);
		vec3 ember = mix(hearth,coal,seam*(1.0-0.26*facet));
		vec3 shell = mix(ALBEDO,ember,0.56+0.40*heat);
		float edge = smoothstep(0.72,0.96,flight_trim.y);
		ALBEDO = mix(shell,vec3(0.16,0.012,0.034),edge);
	} else if (airborne && flight_trim.x > 0.5) {
		// Ice over a dark enamel edge reads against both dense, bright
		// banks and cleared tiles. The glint follows the actual tumbling
		// fold, so a pause freezes it without running a second clock.
		vec3 ice = flight_trim.x < 1.5 ? vec3(0.08,1.0,0.88) : vec3(0.56,0.46,1.0);
		float gleam = quiet_light ? 0.36 : smoothstep(0.24,0.92,abs(n.y));
		vec3 facet = mix(ice,vec3(0.95,1.0,1.0),gleam*0.81);
		vec3 core = mix(ALBEDO,facet,0.85);
		float rim = smoothstep(0.47,0.69,flight_trim.y);
		float ink = smoothstep(0.78,0.95,flight_trim.y);
		ALBEDO = mix(mix(core,vec3(0.92,1.0,1.0),rim),vec3(0.022,0.035,0.15),ink);
	} else if (airborne && (venue == 0 || venue == 1)) {
		// The opening halls mix loose and flying scraps of identical dye.
		// Outline just the lifted IDs. The pre-bend fan coordinate follows
		// even the strip and scallop silhouettes, with no extra geometry.
		float lip = smoothstep(0.61,0.76,flight_trim.y);
		float dark_rim = smoothstep(0.78,0.92,flight_trim.y);
		vec3 folded = mix(ALBEDO,vec3(0.91,1.0,0.94),lip);
		ALBEDO = mix(folded,vec3(0.025,0.061,0.106),dark_rim);
	}
}
