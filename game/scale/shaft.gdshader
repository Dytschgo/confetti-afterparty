shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 hue : source_color;
uniform float strength;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// The side of the cone fades to zero at grazing angles and at the floor.
	float edge = smoothstep(0.04,0.94,dot(NORMAL,VIEW));
	float fade = smoothstep(0.12,2.9,world.y)*smoothstep(0.0,0.045,UV.y);
	float shaft = 0.34+0.66*exp(-UV.y*3.8);
	float stripe = sin(UV.x*62.83185 + sin(TIME*0.45 + UV.y*1.6));
	float haze = (0.9 + 0.1*stripe)*edge*fade*shaft;
	ALBEDO = hue;
	ALPHA = strength*haze*smoothstep(0.3,1.8,length(VERTEX));
}
