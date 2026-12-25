shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Water pouring from the brass scuppers under the window rail.
uniform float flow = 0.0;
uniform float clock = 0.0;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment() {
	// UV.x runs along the sill in metres, UV.y falls from 0 to 1.
	float jet = abs(fract(UV.x/0.62)-0.5)*2.0;
	float wide = mix(0.42,1.05,UV.y);
	float n = noise(vec2(UV.x*9.0,UV.y*2.2-clock*4.2));
	float strand = noise(vec2(UV.x*26.0,UV.y*1.5-clock*5.0));
	float sheet = 1.0-smoothstep(wide*0.55,wide,jet+0.25*(n-0.5));
	float front = 1.0-smoothstep(flow*1.6-0.25,flow*1.6,UV.y);
	float foam = smoothstep(0.42,0.85,strand*0.6+n*0.5+UV.y*0.22);
	ALBEDO = mix(vec3(0.06,0.50,0.58),vec3(0.92,0.99,0.98),foam);
	EMISSION = vec3(0.05,0.17,0.18)+vec3(0.18)*foam;
	ROUGHNESS = 0.2;
	ALPHA = sheet*front*mix(0.45,0.88,foam)*smoothstep(0.0,0.05,flow);
}
