// Same projection on tile and tissue. Elevation moves the projected shadows
// across a crest, keeping the visible cut attached to the room.
uniform int venue = 0;
uniform bool quiet_light = false;

// Sunrise Ballroom, set by sunrise_morning.gd. The defaults are the finished
// morning, so a floor without that node is never left in the dark.
uniform vec2 sun_slope = vec2(0.287, 0.424); // Metres across and up for each metre north.
uniform vec2 morning = vec2(1.0); // Colour of the hour, strength of the sun.
uniform float curtains = 1.0; // 0 drawn, 1 open. Only the two outermost north bays have them.
uniform vec3 lustres = vec3(1.0); // Three chandeliers, north to south.

// Follow the ray from this scrap back to the north wall at z = -11 and ask what
// it passes there: arch, fan of glazing bars, door, organ or a drawn curtain.
float window_sun(vec3 pos) {
	float run = pos.z + 11.0;
	vec2 at = pos.xy + sun_slope * run;
	float soft = 0.018 + 0.0065 * run;
	if (at.y > 7.4) {
		// Over the cornice the gable stands open to the sky below the vault.
		return smoothstep(-soft, soft, at.y - 8.0) * smoothstep(-soft, soft, 0.965 - length(vec2(at.x / 13.15, (at.y - 7.93) / 3.4)));
	}
	if (at.y < 1.06 - soft || at.y > 6.71 + soft) {
		return 0.0;
	}
	float bay = floor(at.x / 3.7142857 + 0.5);
	float u = at.x - bay * 3.7142857;
	float across = abs(u);
	float v = at.y - 5.15;
	float light = smoothstep(-soft, soft, at.y - 1.06);
	light *= 1.0 - smoothstep(-soft, soft, (v < 0.0 ? across : length(vec2(u, v))) - 1.56);
	float bar = abs(v) - 0.05;
	if (v > 0.0) {
		bar = min(bar, min(across, min(abs(across * 0.5 - v * 0.8660254), abs(across * 0.8660254 - v * 0.5))) - 0.03);
	}
	light *= mix(1.0, smoothstep(-soft, soft, bar), clamp(0.16 / (soft + 0.04), 0.0, 1.0));
	if (abs(bay) < 1.5) {
		// The Winter door, the organ's pipes and the wire coupe on the bar.
		float top = bay == 0.0 ? 3.75 : (bay < 0.0 ? 4.10 - 0.62 * across : 1.95);
		light *= smoothstep(-soft, soft, at.y - top);
	} else if (abs(bay) > 2.5) {
		// Two velvet halves draw back to the posts.
		light *= smoothstep(-soft, soft, mix(-0.12, 1.38, curtains) - across);
	}
	return light;
}

vec3 ballroom_light(vec3 pos) {
	vec3 shade = mix(vec3(-1.42, -1.16, -0.52), vec3(-0.42, -0.44, -0.50), morning.x);
	vec3 gold = mix(vec3(1.05, 0.10, -0.62), vec3(1.22, 0.86, 0.36), morning.x);
	vec3 light = shade;
	if (lustres.x + lustres.z > 0.0) {
		vec3 away = vec3(pos.z + 7.33, pos.z, pos.z - 7.33);
		vec3 pools = exp(-0.085 * (away * away + pos.x * pos.x)) * lustres;
		light += vec3(1.45, 0.98, 0.36) * (pools.x + pools.y + pools.z) * (1.0 - 0.36 * morning.x);
	}
	return mix(light, max(gold, light), clamp(window_sun(pos) * morning.y, 0.0, 1.0));
}

vec3 venue_wash(vec3 pos, float time) {
	if (venue == 0) {
		return ballroom_light(pos);
	}
	float t = quiet_light ? 0.0 : time;
	vec2 p = pos.xz + pos.y * vec2(0.44, -0.22);
	if (venue == 1) {
		vec2 panes = abs(fract(vec2(p.x*0.26+p.y*0.095, p.y*0.29) + 0.18) - 0.5);
		float sun = 1.0-smoothstep(0.36,0.495,max(panes.x,panes.y));
		float beam = smoothstep(-6.0,7.0,p.x-p.y*0.55);
		vec3 glass = vec3(0.41,0.85,1.0);
		// Shadows of overlapping fern fronds below the conservatory glass.
		float stem = sin(p.y*1.7+p.x*0.83+0.21*sin(t*0.63));
		float leaves = sin(p.x*7.3+p.y*2.8+4.2*abs(stem)+0.39*sin(t*0.85));
		sun *= 1.0-0.68*(1.0-smoothstep(0.12,0.88,abs(stem)))*smoothstep(-0.42,0.42,leaves);
		return glass*(0.22+1.04*sun)*mix(vec3(0.42,1.,0.82),vec3(1.),beam);
	}
	if (venue == 4) {
		float limb = length(p*vec2(1.,0.81)-vec2(1.6*sin(t*0.24),0.35))-6.3;
		float ring = 1.0-smoothstep(0.02,0.72,abs(limb));
		return vec3(0.21,0.48,0.92)*smoothstep(-2.8,1.5,limb)+vec3(0.76,0.93,1.0)*ring;
	}
	if (venue == 6) {
		float fire_flicker = 0.81 + 0.12*sin(1.72*t+p.y) + 0.07*sin(3.46*t-p.x);
		float fire = 1.0-smoothstep(0.3,4.3,abs(p.x + sin(p.y*0.5)*1.3));
		return vec3(1.0,0.28,0.045)*fire_flicker*(fire*0.50+smoothstep(-1.0,10.0,-p.y)*0.68);
	}
	if (venue == 2 || venue == 7) {
		vec2 flow = p*1.6 + vec2(sin(p.y*1.25+t*0.42),cos(1.55*p.x-t*0.38));
		float net = abs(sin(flow.x+t*0.43)+cos(flow.y+t*0.29));
		float focus = 1.0-smoothstep(0.02,0.22,net);
		if (venue==2) {
			float beacon = 1.0-smoothstep(0.22,1.82,abs(p.x-(p.y+10.0)*sin(t*0.46)*0.91));
			return vec3(0.11,0.58,0.72)*(0.25+0.4*focus)+vec3(1.0,0.75,0.33)*beacon;
		}
		float shaft = sin(p.x*1.35+p.y*0.42+0.7*sin(p.y*0.81+t*0.38)+t*0.35);
		return vec3(0.24,0.91,1.0)*(0.21+0.66*smoothstep(-0.83,0.85,shaft)+0.83*focus);
	}
	if (venue == 8) {
		// Station arches cast fixed bands. The carriage reflection moves separately.
		float sweep = abs(fract((p.x+0.36*p.y)*0.16)-0.5);
		return vec3(1.0,0.67,0.28)*(1.0-smoothstep(0.14,0.30,sweep))*(0.35+0.55*smoothstep(-8.0,8.0,-p.y));
	}
	float speed = venue==3 ? 0.63 : 0.25;
	float u = p.x + 0.32*p.y + 3.7*sin(t*speed+p.y*0.21);
	float v = p.x - 0.36*p.y - 4.4*cos(t*speed*0.85);
	float l = 1.0-smoothstep(0.15,3.0,abs(u+3.0));
	float r = 1.0-smoothstep(0.15,3.0,abs(v-3.0));
	if (venue == 3) {
		// The arena is dark between its two beams, and they are deep in colour.
		l = 1.0-smoothstep(0.3,5.2,abs(u+3.6));
		r = 1.0-smoothstep(0.3,5.2,abs(v-3.6));
		return vec3(-0.72,-0.70,-0.30)*(1.0-0.75*max(l,r)) + vec3(-0.75,0.12,0.95)*l + vec3(0.72,-0.85,0.32)*r;
	}
	if (venue == 5) {
		return vec3(0.06,1.0,0.66)*l + vec3(0.16,0.52,1.0)*r;
	}
	return vec3(0.12,0.55,1.0)*l + vec3(1.0,0.17,0.60)*r;
}

uniform vec4 pulse = vec4(0.0);
uniform float wave_extent = 0.0;
vec3 pulse_light(vec3 pos) {
	if (pulse.w <= 0.0) { return vec3(0.0); }
	float front = abs(length(pos.xz - pulse.xz) - wave_extent);
	return (vec3(0.16,0.87,1.0)*exp(-front*front*22.0)
		+ vec3(0.44,0.92,0.93)*exp(-front*front*680.0))*pulse.w;
}

// A compact pool follows real picks. A single warm wave crosses the room
// when the last piece is collected, leaving the deck at its original level.
uniform vec4 intake = vec4(0.0);
// A sweep takes columns within a horizontal disc. Trace that exact disc
// across the exposed tissue and tile so the footprint follows every step.
uniform vec4 brush = vec4(0.0);
uniform float last_clear = -1.0;
vec3 work_light(vec3 pos) {
	vec3 light = vec3(0.0);
	if (brush.w > 0.0) {
		float edge = length(pos.xz - brush.xy) - brush.z;
		float aa = clamp(fwidth(edge),0.003,0.032);
		float line = 1.0-smoothstep(0.008,0.016+aa,abs(edge));
		float fringe = 1.0-smoothstep(0.0,0.11,abs(edge));
		light = vec3(0.11,0.85,0.71)*brush.w*(0.80*line+0.21*fringe);
	}
	if (intake.w>0.0) {
		vec3 offset = pos-intake.xyz;
		offset.y *= 0.55;
		float d = dot(offset,offset);
		light += vec3(0.20,0.72,0.86) * intake.w * (0.35*exp(-1.1*d)+0.09*exp(-0.16*d));
	}
	if (last_clear>=0.0) {
		float d = length(pos.xz-intake.xz)-last_clear*14.0;
		light += vec3(1.0,0.63,0.16)*0.7*exp(-0.45*d*d)*(1.0-smoothstep(1.9,2.55,last_clear));
	}
	return light;
}
