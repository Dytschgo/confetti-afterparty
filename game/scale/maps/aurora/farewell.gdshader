shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
// One hall in the sky. COLOR.a says what a surface is: 1 star, 0.7 line,
// 0.3 the ribbon of light that carries the sign.
uniform vec3 tint = vec3(1.0);
uniform float lit = 0.0;     // 0 dark, 1 burning
uniform float drawn = 1.0;   // how far the lines have been drawn
uniform float ribbon = 1.0;  // the light it rose on, gone once it is seated
uniform float bold = 1.0;    // small signs burn brighter
uniform float phase = 0.0;

void fragment() {
	vec2 p = UV*2.0-1.0;
	vec3 light;
	if (COLOR.a > 0.9) {
		float r = length(p);
		float cross_ray = exp(-abs(p.x)*16.0)*exp(-abs(p.y)*2.6)+exp(-abs(p.y)*16.0)*exp(-abs(p.x)*2.6);
		light = mix(tint,vec3(1.0),0.65)*(exp(-r*r*22.0)*1.5+cross_ray*0.42)*(1.0-smoothstep(0.7,1.0,r));
		light *= smoothstep(COLOR.r-0.04,COLOR.r,drawn);
	} else if (COLOR.a > 0.5) {
		float core = exp(-p.y*p.y*26.0);
		float glow = exp(-p.y*p.y*4.0)*(1.0-smoothstep(0.75,1.0,abs(p.y)));
		light = mix(tint,vec3(1.0),0.22)*core*1.35+tint*glow*0.75;
		light *= smoothstep(COLOR.r-0.02,COLOR.r,drawn);
	} else {
		float a = p.x*3.2+0.35*sin(UV.y*5.0+phase*0.5);
		float ray = 0.66+0.22*sin(a*7.0+phase*0.3)+0.12*sin(a*17.0-phase*0.2);
		float side = 1.0-smoothstep(0.25,1.0,abs(p.x));
		float up = smoothstep(0.0,0.10,UV.y)*exp(-UV.y*1.7)*(1.0-smoothstep(0.75,1.0,UV.y));
		light = tint*ray*side*up*0.75*ribbon;
	}
	ALBEDO = light*lit*(COLOR.a > 0.5 ? bold : 1.0);
}
