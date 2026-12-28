shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Loose scraps that ride the roller and trail behind it. One batch: every
// scrap finds its own place from the front, so nothing is written per frame.
#include "res://game/scale/maps/tidal/tide_front.gdshaderinc"
varying vec3 dye;

void vertex() {
	float z = mix(-11.0,11.0,INSTANCE_CUSTOM.y);
	float lag = 0.87+7.15*INSTANCE_CUSTOM.x*INSTANCE_CUSTOM.x*INSTANCE_CUSTOM.x;
	float spin = INSTANCE_CUSTOM.z*6.2831853;
	z += 0.22*sin(clock*0.9+spin);
	lag += 0.16*sin(clock*1.7+spin*3.0);
	float run = head-lag;
	float there = 1.0;
	vec2 p = vec2((run-tide_lead(z)-12.95)*side,z);
	if (turn > 2.5) {
		// Round the tank, spread evenly over the area.
		float r = sqrt(mix(4.4,182.0,INSTANCE_CUSTOM.y))+0.2*sin(clock*0.9+spin);
		run -= 0.34*sin(r*1.27)+0.34;
		there = step(0.0,run)*step(run,ROUND);
		float a = (run/ROUND-r*TRAIL)*6.2831853;
		p = HUB+vec2(sin(a),-cos(a))*r;
	} else if (turn > 1.5) {
		float x = 12.95+tide_lead(z)-run;
		there = step(0.0,x);
		p.x = x*(fract(INSTANCE_CUSTOM.z*7.0) < 0.5 ? -1.0 : 1.0);
	}
	vec2 uv = (p-floor_rect.xy)/floor_rect.zw;
	float shown = step(0.6,textureLod(floor_mask,uv,0.0).r)*step(0.0,uv.x)*step(uv.x,1.0)*there*(1.0-drain);
	float a = spin+clock*0.7*sin(spin*5.0);
	vec3 v = VERTEX*vec3(0.044,1.0,0.031);
	v.y = 0.016*(VERTEX.x*VERTEX.z);
	v.xz = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v.xz;
	// Tilt the whole scrap into the slope. Sampling each corner directly
	// stretched a palm-sized piece into a long spike on steep water.
	float h = tide_height(p);
	vec2 axis = vec2(cos(a),sin(a));
	float slope = (tide_height(p+axis*0.045)-h)/0.045;
	float along = dot(v.xz,axis);
	float projected = along*inversesqrt(1.0+slope*slope);
	v.xz += axis*(projected-along);
	v.y += projected*slope;
	// Loose paper thrown off the lip falls back into the foam.
	float phase = fract(clock*0.91+INSTANCE_CUSTOM.z*8.0);
	float spray = smoothstep(1.3,3.0,h)*(1.0-smoothstep(0.85,1.55,lag));
	float lift = spray*phase*(1.0-phase)*(0.55+1.8*INSTANCE_CUSTOM.z);
	VERTEX = vec3(p.x,h+lift+0.018+0.012*sin(clock*3.0+spin*7.0),p.y)+v;
	if (distance(VERTEX,CAMERA_POSITION_WORLD) < 0.32) { shown = 0.0; }
	if (shown < 0.5) { VERTEX = vec3(0.0,-50.0,0.0); }
	dye = mix(COLOR.rgb,vec3(0.86,0.95,0.95),0.22);
}
void fragment() {
	ALBEDO = pow(dye,vec3(2.2));
	EMISSION = ALBEDO*0.22;
	ROUGHNESS = 0.42;
}
