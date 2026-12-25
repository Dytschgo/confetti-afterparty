shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
// Scraps thrown out of a wagon door. INSTANCE_CUSTOM: birth phase, sideways
// aim (-1..1), throw (0..1), tumble seed. Local +Z points into the hall.
uniform float clock = -1.0;   // seconds since the doors opened
uniform float close = 0.0;    // no scrap is born after this
uniform float near_throw = 3.6;
uniform float far_throw = 18.0;
uniform float sideways = 3.2;
uniform float ground = 0.35;
const float CYCLE = 2.3;
varying vec3 dye;

void vertex() {
	float born = INSTANCE_CUSTOM.x*CYCLE;
	born += floor((clock-born)/CYCLE)*CYCLE;
	// Two thirds tumble down close to the wagon, the rest flies far.
	float throwing = mix(near_throw,far_throw,INSTANCE_CUSTOM.z*INSTANCE_CUSTOM.z);
	float life = min(CYCLE*0.98,0.9+throwing*0.075);
	float u = (clock-born)/life;
	float alive = step(0.0,born)*step(born,close)*step(0.0,u)*step(u,1.0);
	float seed = INSTANCE_CUSTOM.w;
	float aim = INSTANCE_CUSTOM.y;
	vec3 from = vec3(aim*0.92,1.55+1.05*fract(seed*7.31),0.75);
	vec3 to = vec3(aim*(1.0+sideways*INSTANCE_CUSTOM.z*1.5),ground,throwing);
	vec3 at = mix(from,to,vec3(u));
	at.y += 4.0*(0.45+throwing*0.115)*u*(1.0-u);
	at.x += 0.16*sin(clock*3.1+seed*40.0)*u;
	float a = seed*6.283+u*(5.0+7.0*fract(seed*3.7));
	float b = seed*17.0+u*4.0;
	mat3 turn = mat3(vec3(cos(a),0.0,-sin(a)),vec3(0.0,1.0,0.0),vec3(sin(a),0.0,cos(a)))
		*mat3(vec3(1.0,0.0,0.0),vec3(0.0,cos(b),sin(b)),vec3(0.0,-sin(b),cos(b)));
	float grow = smoothstep(0.0,0.05,u)*(1.0-smoothstep(0.93,1.0,u))*alive;
	VERTEX = at+turn*(VERTEX*grow*(0.75+1.35*fract(seed*5.3)));
	NORMAL = normalize(turn*NORMAL);
	dye = COLOR.rgb;
}

void fragment() {
	ALBEDO = dye;
	ROUGHNESS = 0.8;
	EMISSION = dye*0.10;
}
