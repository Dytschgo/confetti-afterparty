shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;

// Sky seen between the steel ribs. Keep the moon fixed at infinity as the
// player crosses the ground. The closer ridges and town are real geometry.
uniform bool detailed = true;
uniform bool shimmer = false;
varying vec3 location;

void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float salt(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Vary the height and brightness independently. The narrow fringe stays
// green while the long vertical rays diffuse through teal into violet.
vec3 curtain(float x, float height, float time, float offset) {
	float fold = x + 0.036*sin(x*13.0+time+offset);
	float base = 0.295 + offset*0.095 + 0.086*sin(4.1*fold+time*0.37+offset)
		+ 0.031*cos(10.0*fold-time*0.43);
	float h = height-base;
	float threads = 0.73+0.18*sin(fold*54.0+time);
	if (detailed) {
		threads += 0.09*sin(155.0*fold+time*2.3)+0.06*cos(228.0*x-time);
	}
	float falloff = exp(-max(h,0.0)*(8.4+2.6*sin(fold*17.0)));
	float fringe = smoothstep(-0.018,0.03,h)*falloff;
	vec3 tint = mix(vec3(0.016,0.91,0.41), vec3(0.009,0.46,0.70), smoothstep(0.02,0.129,h));
	tint = mix(tint,vec3(0.44,0.064,0.87),smoothstep(0.11,0.24,h));
	return tint*threads*(fringe+0.084*exp(-abs(h)*24.0));
}

void fragment() {
	vec3 v = normalize(location - CAMERA_POSITION_WORLD);
	float sky = smoothstep(0.02, 0.75, v.y);
	vec3 col = mix(vec3(0.012,0.034,0.139), vec3(0.0015,0.004,0.032), sky);
	float drift = shimmer ? TIME*0.19 : 0.0;
	float azimuth = atan(v.x,-v.z);
	float window = smoothstep(-0.83,0.37,-v.z);
	col += window*curtain(azimuth,v.y,drift,0.0);
	if (detailed) {
		col += 0.47*window*curtain(azimuth+0.32,v.y,drift,1.33);
	}
	float moon = length(v - normalize(vec3(0.42,0.37,-1.0)));
	float aa = max(fwidth(moon),0.0004);
	col += vec3(0.18,0.27,0.42)*exp(-14.0*moon);
	col += vec3(0.87,0.90,0.78)*(1.0-smoothstep(0.049-aa,0.049+aa,moon));
	vec2 plane = v.xz / max(0.32, v.y + 0.40);
	if (detailed) {
		vec2 s = plane * 49.0;
		float occurrence = salt(floor(s));
		float radius = length(fract(s) - 0.5);
		float pixel = max(length(fwidth(s))*0.42,0.008);
		float star = (1.0-smoothstep(0.027-pixel,0.027+pixel,radius)) * min(1.0,0.045/pixel);
		col += vec3(0.72,0.80,0.94)*star*smoothstep(0.78,1.0,occurrence)*smoothstep(0.02,0.23,v.y);
	}
	ALBEDO = OUTPUT_IS_SRGB ? pow(col,vec3(0.454545)) : col;
}
