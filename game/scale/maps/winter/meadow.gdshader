shader_type spatial;
// Snow on the firs outside. It goes from the shore upward as the hall wakes.
uniform vec3 snow : source_color;
uniform vec3 green : source_color;
uniform float season = 1.0;
varying float line;
varying float height;
void vertex() {
	vec3 at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 foot = (MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	height = at.y-foot.y;
	line = fract(sin(dot(foot.xz,vec2(12.98,78.23)))*4375.85);
}
void fragment() {
	float gone = smoothstep(0.0,0.30,season*1.7-line*0.55-height*0.075);
	ALBEDO = mix(snow,green,gone);
	ROUGHNESS = 0.78;
}
