shader_type spatial;
render_mode blend_add, unshaded, cull_back, depth_draw_never, fog_disabled;
// A cyan-pearl rim pass chained after the shared whale skin. The vertex
// stroke is the skin's own, so the rim rides the same flukes and fins.
// layout.gd copies the skin's "cycle" here every frame.
uniform float cycle;
uniform bool calf;
varying vec3 sea_position;
varying vec3 sea_normal;

void vertex() {
	float u = clamp((-VERTEX.x+0.65)/5.7,0.0,1.0);
	float wave = cycle - 2.9*u;
	float reach = smoothstep(0.85,2.85,abs(VERTEX.z))*smoothstep(-1.8,0.75,VERTEX.x);
	VERTEX.y += 1.14*u*u*sin(wave) + reach*0.48*sin(0.62*cycle+VERTEX.z*0.17);
	VERTEX.z += 0.13*u*sin(0.54*cycle-u);
	float slope = -0.2*(2.0*u*sin(wave)-2.9*u*u*cos(wave));
	NORMAL.x -= slope*NORMAL.y;
	// Sit a hair proud of the skin so the rim never z-fights it.
	VERTEX += normalize(NORMAL)*0.014;
	sea_normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	sea_position = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(sea_normal);
	vec3 to_eye = CAMERA_POSITION_WORLD-sea_position;
	vec3 eye = normalize(to_eye);
	float rim = pow(1.0-clamp(abs(dot(n,eye)),0.0,1.0),2.6);
	// Light falls from the surface: the back and flanks catch the most.
	float top = clamp(n.y*0.5+0.5,0.0,1.0);
	vec3 pearl = mix(vec3(0.42,0.94,1.0),vec3(1.0,0.96,0.90),0.45*top);
	float fade = 1.0-smoothstep(32.0,58.0,length(to_eye));
	ALBEDO = pearl*rim*(0.30+0.45*top)*(calf ? 0.85 : 1.0)*fade;
}
