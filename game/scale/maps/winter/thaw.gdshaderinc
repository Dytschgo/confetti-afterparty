// How far spring has come at a place in the garden, 0 frozen to 1 in bloom.
// thaw.gd writes these values. Untouched materials show the garden in spring.
uniform bool frozen = false;
uniform sampler2D swept : filter_linear, repeat_disable, hint_default_black;
// x, z, reach and width of the front, one per spring under the paper.
uniform vec4 warm[4];
// The valley outside follows the whole hall.
uniform float season = 1.0;
const vec2 SWEPT_FROM = vec2(-25.5,-19.5);
const vec2 SWEPT_SIZE = vec2(51.0,31.5);
// Bare paving melts the frost beside it; the flowers wait for warm water.
const float MELT = 0.58;

float thaw_at(vec2 p) {
	if (!frozen) {
		return 1.0;
	}
	float t = 0.0;
	// Red is bare paving, green is paving with paper on it at the start.
	vec2 bare = textureLod(swept,(p-SWEPT_FROM)/SWEPT_SIZE,0.0).rg;
	t = bare.r/max(bare.g,0.6)*MELT;
	for (int i=0; i<4; i++) {
		t = max(t,1.0-smoothstep(warm[i].z-warm[i].w,warm[i].z,distance(p,warm[i].xy)));
	}
	return t;
}

float frost_grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(i,vec2(127.1,311.7)),dot(i+vec2(1.0,0.0),vec2(127.1,311.7)),
		dot(i+vec2(0.0,1.0),vec2(127.1,311.7)),dot(i+vec2(1.0),vec2(127.1,311.7))))*43758.5453);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
