shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Loose scraps of the pour. INSTANCE_CUSTOM: moment (0..1), hop height, seed,
// 1 for a spark. On the floor each one jumps once as the load arrives there;
// at the foot of the fall (cyclic) they keep leaping while it runs.
uniform float clock = -1.0;
uniform float span = 10.0;     // seconds that the moments are spread over
uniform float close = 99.0;    // nothing jumps after this
uniform bool cyclic = false;
varying vec3 dye;

void vertex() {
	float seed = INSTANCE_CUSTOM.z;
	bool spark = INSTANCE_CUSTOM.w > 0.5;
	float life = spark ? 0.9+0.7*fract(seed*5.1) : 0.85+0.6*fract(seed*3.3);
	float born = INSTANCE_CUSTOM.x*span;
	if (cyclic) {
		born += floor((clock-born)/span)*span;
	}
	float u = (clock-born)/life;
	float alive = step(0.0,u)*step(u,1.0)*step(0.0,born)*step(born,close);
	float hop = INSTANCE_CUSTOM.y;
	float a = seed*6.2831853+u*(4.0+7.0*fract(seed*3.7));
	float b = seed*17.0+u*5.0;
	mat3 turn = mat3(vec3(cos(a),0.0,-sin(a)),vec3(0.0,1.0,0.0),vec3(sin(a),0.0,cos(a)))
		*mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(b),sin(b)),vec3(0.0,-sin(b),cos(b)));
	// The instance's own X axis points away from the channel.
	vec3 at = vec3((u-0.55)*(cyclic ? 1.0 : 0.75)*(0.5+hop),4.0*hop*u*(1.0-u*(spark ? 0.75 : 1.0)),0.12*sin(seed*50.0+u*6.0));
	at.x += cyclic ? 0.55*(0.5+hop) : 0.0;
	float grow = smoothstep(0.0,0.08,u)*(1.0-smoothstep(spark ? 0.5 : 0.86,1.0,u))*alive;
	float size = spark ? 0.32+0.25*fract(seed*7.7) : 0.8+0.9*fract(seed*7.7);
	VERTEX = at+turn*(VERTEX*grow*size);
	vec3 hot = mix(vec3(1.0,0.80,0.34),vec3(0.95,0.20,0.03),smoothstep(0.0,0.75,u));
	dye = spark ? vec3(1.0,0.78,0.36) : mix(hot,COLOR.rgb,(cyclic ? 0.0 : 0.45)*smoothstep(0.45,1.0,u));
}

void fragment() {
	ALBEDO = OUTPUT_IS_SRGB ? dye : pow(dye,vec3(2.2));
}
