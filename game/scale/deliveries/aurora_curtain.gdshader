shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// A wall of northern light. UV.x runs along the hem, UV.y from hem to sky.
uniform vec2 across = vec2(1.0,0.0);
uniform vec2 ends = vec2(-20.0,20.0);
uniform float along = 0.0;   // metres already crossed
uniform float lift = 0.0;    // metres between hem and floor
uniform float height = 15.0;
uniform float power = 0.0;
uniform float phase = 0.0;
uniform float ring = 0.0;    // 1 = closed to a column round the centre
uniform vec2 centre = vec2(0.0);
uniform vec3 low_tint = vec3(0.05,1.0,0.62);
uniform vec3 high_tint = vec3(0.5,0.2,1.0);
varying float run;

float hem(float u) {
	return 1.15*sin(0.36*u)+0.45*sin(0.91*u);
}

void vertex() {
	float u = mix(ends.x,ends.y,UV.x);
	float v = UV.y;
	// The hem stays exactly on the landing line. The silk above it billows.
	float sway = v*(1.5*sin(0.23*u+phase*0.7)+0.8*sin(0.61*u-phase*0.93));
	float s = along+hem(u)+sway;
	vec2 at = across*s+vec2(across.y,-across.x)*u;
	VERTEX = vec3(at.x,lift+v*height,at.y);
	run = u;
	if (ring > 0.5) {
		float a = UV.x*TAU;
		// The pattern runs up one side and back down the other, so that it closes.
		run = abs(UV.x-0.5)*(6.0+3.2*along);
		float r = along+0.20*sin(5.0*a+phase*0.6)+0.10*sin(9.0*a-phase*0.5)+v*(0.5*sin(3.0*a+phase*0.4)+0.6);
		VERTEX = vec3(centre.x+r*cos(a),lift+v*height,centre.y+r*sin(a));
	}
}

void fragment() {
	float v = UV.y;
	float a = run+0.5*sin(run*0.8+phase*0.5)+phase*0.12;
	float ray = 0.60+0.22*sin(a*5.1)+0.14*sin(a*11.7-phase*0.4);
	float fade = 1.0-smoothstep(0.02,0.12,fwidth(a));
	ray += fade*0.10*sin(a*29.0+phase*0.8);
	float fold = 0.70+0.30*sin(run*0.72-phase*0.35);
	// A column is seen from the far side of the hall, over the roofs.
	float body = exp(-v*mix(1.9,0.9,ring))*smoothstep(0.0,0.02,v)*(1.0-smoothstep(mix(0.45,0.60,ring),1.0,v));
	float seam = exp(-v*52.0);
	vec3 tint = mix(low_tint,high_tint,smoothstep(0.08,0.55,v+0.10*sin(run*0.5+phase*0.2)));
	float edge = max(ring,smoothstep(0.0,0.07,min(UV.x,1.0-UV.x)));
	// Walking through the light only warms the picture. It never blinds.
	float close = smoothstep(0.6,5.5,length(VERTEX));
	// Laid over the picture, not added to it: pale paper keeps its colour and
	// the light keeps its own.
	ALBEDO = tint*(0.80+0.55*ray)+mix(low_tint,vec3(1.0),0.55)*seam*0.8;
	ALPHA = clamp(body*(0.25+0.85*ray)*fold+seam*0.85,0.0,0.92)*edge*power*mix(0.12,1.0,close);
}
