shader_type spatial;
render_mode cull_disabled;
// The cherry's crown. All winter it carries snow. When the garden wakes, the
// snow lets go from the trunk outward and the blossom shows its own colour.
uniform vec3 tint : source_color;
uniform float bloom = 1.0;
uniform float shine = 0.0;
uniform float rough = 0.6;
varying vec3 at;
varying vec3 room_normal;
void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	room_normal = normalize(mat3(MODEL_MATRIX)*NORMAL);
}
float grain(vec3 p) {
	vec3 i = floor(p);
	return fract(sin(dot(i,vec3(12.99,78.23,37.72)))*43758.5453);
}
void fragment() {
	float away = length(at-vec3(-2.83,3.6,-5.30))/3.9;
	float turn = grain(at*9.0)*0.16;
	float open = smoothstep(0.0,0.16,bloom*1.32-away-turn);
	float up = 0.5+0.5*normalize(room_normal).y;
	// Snow keeps the light and shade of the flower it lies on.
	float tone = clamp(dot(tint,vec3(0.25,0.6,0.15)),0.0,1.0);
	vec3 snow = mix(vec3(0.42,0.53,0.78),vec3(0.90,0.94,1.0),clamp(up*0.75+tone*0.35,0.0,1.0));
	float edge = open*(1.0-open)*4.0;
	ALBEDO = mix(snow,tint,open);
	EMISSION = mix(snow*0.07,tint*shine,open)+vec3(1.0,0.62,0.44)*edge*0.45;
	ROUGHNESS = mix(0.8,rough,open);
}
