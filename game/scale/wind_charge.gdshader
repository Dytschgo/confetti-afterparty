shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	float h = 1.0-UV.y;
	float helix = fract(2.0*UV.x-2.7*h);
	float seam = abs(helix-0.5);
	float arc = smoothstep(0.0,0.35,fract(h*2.7));
	float streak = 1.0-smoothstep(0.015,0.055,seam);
	float glow = 1.0-smoothstep(0.0,0.23,seam);
	ALBEDO = mix(vec3(0.02,0.69,1.0),vec3(0.77,1.0,0.94),streak);
	ALPHA = (0.19*glow+0.67*streak)*arc*smoothstep(0.0,0.15,h)*(1.0-smoothstep(0.8,1.0,h));
}
