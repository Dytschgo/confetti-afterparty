shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform float phase = 0.0;
uniform bool fine = true;
varying float layer;

void vertex() {
	layer = UV2.x;
	float a = UV.x * 6.2831853;
	VERTEX.y += 1.41*sin(6.0*a+phase*.088+layer) + .51*cos(14.0*a-phase*.122);
}

void fragment() {
	float t = phase*.053;
	float a = UV.x*6.2831853;
	float y = UV.y;
	float u = a + .021*sin(7.0*a + layer + .8*t) + .008*sin(19.0*a - t) + .015*t;
	float inner = .073+.033*cos(13.0*u+t+layer)+.021*sin(37.0*u-2.0*t);
	float h = y-inner;
	float ray = .68+.18*sin(173.0*u-t)+.11*cos(309.0*u+layer);
	if (fine) {
		float fade = 1.0-smoothstep(.001,.005,fwidth(u));
		ray += fade*(.084*sin(828.0*u+2.1*t)+.053*cos(1274.0*u-t));
	}
	float energy = .61+.21*sin(4.0*u+t+2.9*layer)+.19*cos(11.0*u-t);
	float skirt = exp(-abs(h)*34.0);
	float column = smoothstep(-.06,.018,h)*exp(-max(0.0,h)*4.75);
	float tint = smoothstep(.0,.59,h+.19*cos(u*6.0+layer+t)+.056*layer);
	vec3 green = mix(vec3(.02,.88,.49),vec3(.02,.67,.97),.5+.5*cos(3.0*u+layer));
	vec3 purple = mix(vec3(.28,.139,.98),vec3(.71,.22,.91),.5+.5*sin(4.0*u+t));
	ALBEDO = mix(green,purple,tint)*(ray*column+skirt*.23);
	ALPHA = (.94-.18*layer)*energy*smoothstep(0.0,.052,y)*(1.0-smoothstep(.64,1.0,y));
}
