shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://game/scale/maps/tidal/tide_front.gdshaderinc"
varying float immersion;

// Sample the moving surface once per corner, at the actual lens (including
// the height of any paper underfoot). Dry cameras rasterize no fragments.
void vertex() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec2 uv = (eye.xz-floor_rect.xy)/floor_rect.zw;
	float wet = textureLod(floor_mask,uv,0.0).r;
	float over = tide_height(eye.xz)-eye.y;
	immersion = smoothstep(-0.22,0.65,over)*smoothstep(0.4,0.8,wet);
	POSITION = vec4(VERTEX.xy*2.0*step(0.001,immersion),1.0,1.0);
}

void fragment() {
	// A translucent shaft of daylight above, deep blue at the feet.
	// Leave the centre, the gold trail and the HUD clear for steering.
	vec2 p = UV-0.5;
	float rays = 0.5+0.5*sin(31.0*p.x+4.0*p.y+clock*1.4+sin(16.0*p.x-clock));
	float sun = pow(1.0-UV.y,3.0)*(0.6+0.4*rays);
	ALBEDO = mix(vec3(0.001,0.046,0.13),vec3(0.03,0.48,0.52),sun);
	ALPHA = immersion*(0.34+0.66*dot(p,p));
}
