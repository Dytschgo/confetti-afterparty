shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// The lit way over the clean floor to the Confetti Works. UV.y runs in metres.
uniform float phase = 0.0;
uniform float lit = 0.0;
uniform float reach = 10.0;

void fragment() {
	float x = abs(UV.x*2.0-1.0);
	float m = UV.y-phase*1.1;
	float wedge = fract(m*0.72+x*0.42);
	float mark = smoothstep(0.0,0.05,wedge)*(1.0-smoothstep(0.20,0.27,wedge))*(1.0-smoothstep(0.52,0.62,x));
	float edge = exp(-pow((x-0.80)*15.0,2.0));
	float wash = (1.0-smoothstep(0.0,0.95,x))*0.10;
	float ends = smoothstep(0.5,2.4,UV.y)*(1.0-smoothstep(reach-1.1,reach,UV.y));
	ALBEDO = mix(vec3(0.96,0.56,0.10),vec3(1.0,0.82,0.38),mark);
	ALPHA = clamp(mark*0.92+edge*0.80+wash*2.0,0.0,1.0)*lit*ends;
}
