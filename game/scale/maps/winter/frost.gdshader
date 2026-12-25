shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// Snow laid over models that keep their own materials. thaw.gd takes it off
// again once their corner of the garden is in bloom.
#include "res://game/scale/maps/winter/thaw.gdshaderinc"
varying vec3 room_point;
varying vec3 room_normal;
void vertex() {
	room_point = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	room_normal = normalize(mat3(MODEL_MATRIX)*NORMAL);
	VERTEX += NORMAL*0.002;
}
void fragment() {
	float cold = 1.0-thaw_at(room_point.xz);
	float up = normalize(room_normal).y;
	// Only what faces up gathers grains. A post gets an even rime.
	float grain = mix(0.5,frost_grain(room_point.xz*7.0),smoothstep(0.25,0.75,up));
	float cap = smoothstep(0.22,0.66,up+(grain-0.5)*0.45);
	float left = smoothstep(0.08,0.42,cold*1.25-grain*0.45);
	ALBEDO = mix(vec3(0.62,0.74,0.92),vec3(0.90,0.94,1.0),cap);
	EMISSION = ALBEDO*0.10;
	ROUGHNESS = 0.82;
	ALPHA = left*mix(0.20,0.96,cap);
}
