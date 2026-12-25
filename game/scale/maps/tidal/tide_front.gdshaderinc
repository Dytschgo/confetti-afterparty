// The travelling front of the tide. reach() mirrors tidal_recipe.gd.
uniform float head = -4.0;      // metres the front has travelled
uniform float side = 1.0;       // 1 runs west to east, -1 east to west
uniform float turn = 0.0;       // tide number: 0 west, 1 east, 2 spring, 3 ebb
uniform float crest = 1.15;     // height of the roller
uniform float depth = 0.11;     // height of the sheet behind it
uniform float clock = 0.0;
uniform float drain = 0.0;      // 0 wet, 1 all gone
uniform sampler2D floor_mask : filter_linear, repeat_disable;
uniform sampler2D open_mask : filter_linear, repeat_disable;
uniform vec4 floor_rect;
const vec2 HUB = vec2(0.0,-1.30);
const float ROUND = 46.0;
const float TRAIL = 0.011;

float tide_lead(float z) {
	return 1.7*(1.0-cos(z*0.29))*0.5+0.34*sin(z*1.27+turn*2.1);
}
float tide_reach(vec2 p) {
	if (turn > 2.5) {
		vec2 q = p-HUB;
		float r = length(q);
		return fract(atan(q.x,-q.y)/6.2831853+r*TRAIL)*ROUND+0.34*sin(r*1.27)+0.34;
	}
	float x = turn > 1.5 ? 12.95-abs(p.x) : p.x*side+12.95;
	return x+tide_lead(p.y);
}
float tide_height(vec2 p) {
	float s = head-tide_reach(p);
	float open = textureLod(open_mask,(p-floor_rect.xy)/floor_rect.zw,0.0).r;
	float live = 0.80+0.20*sin(p.y*1.05+clock*1.3)+0.07*sin(p.y*3.4-clock*2.1);
	if (turn > 2.5) {
		// Low at the tank, where the turn is tight. It rises out of the floor
		// and sinks back into it at the seam behind the tank.
		live *= mix(0.30,1.0,smoothstep(2.0,7.0,length(p-HUB)))
			*smoothstep(0.0,5.0,head)*(1.0-smoothstep(ROUND-6.0,ROUND-0.5,head));
	} else if (turn > 1.5) {
		// The two rollers stand up where they meet, then fall.
		live *= (1.0+0.35*smoothstep(8.0,12.0,head))*(1.0-smoothstep(13.2,15.6,head));
	}
	float back = max(s-0.62,0.0);
	float roller = smoothstep(0.0,0.62,s)*exp(-back*back*0.62);
	float swell = exp(-(s-3.5)*(s-3.5)*0.9)*0.24+exp(-(s-6.2)*(s-6.2)*0.8)*0.12;
	float sheet = smoothstep(0.0,0.7,s)*(1.0-smoothstep(9.0,16.0,s));
	float body = crest*live*(roller+swell)*mix(0.42,1.0,smoothstep(0.35,1.0,open));
	return (body+depth*sheet)*(1.0-drain)+0.012;
}
