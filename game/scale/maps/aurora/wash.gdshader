shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The colour of one hall runs over the clean ice from the door of the Works
// and pushes the colour of the hall before it out over the edge.
uniform vec3 now = vec3(0.0);
uniform vec3 before = vec3(0.0);
uniform float reach = 0.0;   // metres the new colour has run
uniform float lit = 0.0;
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 p = at-vec2(0.0,-10.0);
	float r = length(p)+0.8*sin(atan(p.y,p.x)*9.0)*smoothstep(2.0,12.0,length(p));
	float in_now = 1.0-smoothstep(reach-3.5,reach,r);
	float crest = exp(-pow((r-reach+2.0)*0.42,2.0));
	float pool = 0.10+0.34*exp(-length(p)*0.085);
	float streak = 0.86+0.14*sin(at.x*2.3+1.7*sin(at.y*0.8));
	ALBEDO = (mix(before,now,in_now)*pool+now*crest*0.55)*streak*lit;
}
