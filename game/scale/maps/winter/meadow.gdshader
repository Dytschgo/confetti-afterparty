shader_type spatial;
// Snow on the firs outside. It goes from the shore upward as the hall wakes.
render_mode cull_disabled;
uniform vec3 sunlit : source_color;
uniform vec3 shaded : source_color;
uniform float season = 1.0;
varying flat vec3 dye;
varying flat vec3 kind;
varying flat vec3 glow;
varying float line;
varying float height;
void vertex() {
	dye = CUSTOM2.rgb;
	kind = CUSTOM0.rgb;
	glow = CUSTOM1.rgb;
	vec3 at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	vec3 foot = (MODEL_MATRIX*vec4(0.0,0.0,0.0,1.0)).xyz;
	height = at.y-foot.y;
	line = fract(sin(dot(foot.xz,vec2(12.98,78.23)))*4375.85);
}
void fragment() {
	// Both snow paints are pale. The bark and needles stay dark.
	if (dye.r > 0.5) {
		if (!FRONT_FACING) discard;
		float gone = smoothstep(0.0,0.30,season*1.7-line*0.55-height*0.075);
		ALBEDO = mix(dye,dye.r > dye.b ? sunlit : shaded,gone);
		ROUGHNESS = 0.78;
	} else {
		ALBEDO = dye;
		METALLIC = kind.r;
		ROUGHNESS = kind.g;
		SPECULAR = kind.b;
		EMISSION = glow;
	}
}
