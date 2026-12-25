shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float seconds;
varying vec3 point;
void vertex() {
	point = VERTEX;
}
void fragment() {
	float t = seconds*0.37;
	vec2 q = point.xz + vec2(0.44,-0.22)*point.y;
	vec2 flow = q*1.65 + 0.84*sin(q.yx*1.21+vec2(t,-t));
	float net = abs(sin(flow.x+t)+cos(flow.y+t*0.72));
	float caustic = 1.0-smoothstep(0.02,0.27,net);
	float shafts = sin(q.x*1.85+q.y*0.55+0.58*sin(q.y+t)+t);
	float ray = smoothstep(-0.68,0.98,shafts);
	float distance_fade = 1.0-smoothstep(9.0,25.0,length(VERTEX));
	vec3 base = COLOR.rgb;
	vec3 pools = base * mix(vec3(0.68,0.76,0.95),vec3(1.0,1.22,1.19),ray);
	pools += vec3(0.055,0.23,0.22)*caustic*(0.34+0.66*ray);
	ALBEDO = mix(base,pools,distance_fade);
}
