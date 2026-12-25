shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
// The ribbons of vacuum_airflow.gd.

const float WISPS = 6.0;
const vec3 TINT = vec3(0.71, 0.92, 1.0);
uniform float phase = 0.0;
uniform float strength = 0.0;
uniform vec3 eye = vec3(0.0);
varying float body;

vec3 wisp(float t, float lane, float index) {
	float outside = 1.0 - t;
	float curl = sin(t * PI);
	return vec3(
		lane * mix(0.53, 0.12, t) - 0.09 * outside + 0.092 * curl * sin(t * TAU + index * 1.27),
		0.16 * outside + curl * (0.13 + 0.078 * cos(t * TAU + index * 1.27)),
		-outside * (0.97 + abs(lane) * 0.14));
}

void vertex() {
	float index = floor(UV2.x + 0.5);
	float head = fract(phase + index * 0.618) * 1.24;
	float tail = clamp(head - 0.24, 0.0, 1.0);
	head = min(head, 1.0);
	float lane = (index + 0.5) / WISPS * 2.0 - 1.0;
	float t = mix(tail, head, UV.x);
	vec3 center = wisp(t, lane, index);
	vec3 tangent = wisp(t + 0.005, lane, index) - wisp(t - 0.005, lane, index);
	float taper = sin(UV.x * PI);
	vec3 across = cross(tangent, eye - center);
	VERTEX = center + across / max(length(across), 1e-7) * (0.017 * taper * UV.y);
	float fade = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.80, 1.0, t));
	body = 0.51 * strength * fade * taper;
}

void fragment() {
	ALBEDO = TINT;
	ALPHA = body;
}
