shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// The marked way through a tide: a gold ribbon on the floor. A piece that is
// swept, or that the water has reached, goes out. UV.x counts the pieces.
uniform sampler2D lit : filter_nearest, repeat_disable; // one texel a piece
uniform float pieces = 40.0;
uniform float clock = 0.0;
uniform bool dashed = false;

void fragment() {
	float on = texture(lit,vec2((floor(UV.x)+0.5)/pieces,0.5)).r;
	float side = abs(UV.y*2.0-1.0);
	float edge = smoothstep(0.98,0.90,side);
	float border = edge*smoothstep(0.70,0.80,side);
	// Arrow heads that glide forward.
	float step_at = fract(UV.x*(dashed ? 1.0 : 0.5)+side*0.28-clock*0.7);
	float head = smoothstep(0.0,0.06,step_at)*(1.0-smoothstep(0.34,0.42,step_at))*smoothstep(0.72,0.60,side);
	float body = dashed ? head*0.80 : max(max(border*0.95,head*0.92),0.34*edge);
	ALBEDO = mix(vec3(0.80,0.26,0.01),vec3(1.0,0.56,0.04),max(head,border));
	ALPHA = clamp(body*on,0.0,1.0);
}
