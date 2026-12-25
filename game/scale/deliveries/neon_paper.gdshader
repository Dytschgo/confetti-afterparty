shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, shadows_disabled, skip_vertex_transform;

// Every scrap of one encore in one draw. The path is a function of the show's
// clock, so nothing is simulated and a paused hall holds the paper still.
uniform float clock = -100.0;
uniform float lift = 2.4;
uniform bool calm = false;
varying vec3 dye;

void vertex() {
	// Transform: muzzle in the origin, landing place in the first column.
	vec3 muzzle = MODEL_MATRIX[3].xyz;
	vec3 land = MODEL_MATRIX[0].xyz;
	float seed = INSTANCE_CUSTOM.y;
	float t = (clock - INSTANCE_CUSTOM.x) / max(0.2, INSTANCE_CUSTOM.z);
	float alive = step(0.0, t) * step(t, 1.0);
	// Out of the barrel fast, then the air stops it and it sinks.
	float out_run = 1.0 - pow(1.0 - clamp(t, 0.0, 1.0), 2.1);
	vec3 p = mix(muzzle, land, out_run);
	p.y = mix(muzzle.y, land.y, pow(clamp(t, 0.0, 1.0), 2.6)) + lift * (0.6 + 0.8 * seed) * sin(3.14159 * out_run) * (1.0 - 0.35 * t);
	float drift = calm ? 0.0 : 0.30 * t * (1.0 - t);
	p.x += drift * sin(clock * 5.0 + seed * 40.0);
	p.z += drift * cos(clock * 4.3 + seed * 57.0);
	float a = seed * 50.0 + (calm ? 0.0 : clock * (4.0 + 5.0 * fract(seed * 7.0)));
	float b = seed * 91.0 + (calm ? 0.0 : clock * (3.0 + 4.0 * fract(seed * 13.0)));
	mat3 ry = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	mat3 rx = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(b), sin(b)), vec3(0.0, -sin(b), cos(b)));
	mat3 turn = ry * rx;
	// Small where it leaves the barrel and never a wall in front of the eyes.
	float size = alive * smoothstep(0.0, 0.10, t) * (0.055 + 0.05 * fract(seed * 23.0));
	size *= smoothstep(0.5, 2.2, distance(p, CAMERA_POSITION_WORLD));
	VERTEX = (VIEW_MATRIX * vec4(p + turn * (VERTEX * size), 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * turn * NORMAL);
	dye = COLOR.rgb;
}

void fragment() {
	vec3 paint = OUTPUT_IS_SRGB ? dye : pow(dye, vec3(2.2));
	ALBEDO = paint;
	ROUGHNESS = 0.6;
	EMISSION = paint * 0.42;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
