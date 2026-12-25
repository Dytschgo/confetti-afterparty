shader_type spatial;
render_mode specular_disabled;
// Old silver. Looks a mirror ray up in one picture of this room, taken from
// its middle, on the walls of the room itself. Nothing is drawn twice.
uniform sampler2D room_view : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 half_room = vec3(8.84, 2.64, 9.84);
uniform vec3 centre = vec3(0.0, 2.64, 0.0);
uniform vec3 taken_from = vec3(0.0, 1.7, 0.6);
uniform float light = 1.0;
varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = reflect(normalize(world - eye), normalize(facing));
	vec3 from = world - centre;
	vec3 far = max((half_room - from) / ray, (-half_room - from) / ray);
	vec3 hit = world + ray * min(far.x, min(far.y, far.z)) - taken_from;
	vec3 d = normalize(hit);
	vec2 at = vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
	// The seam of the panorama has no useful derivatives of its own.
	vec3 seen = textureLod(room_view, at, 0.6).rgb;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.0);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	EMISSION = seen * vec3(0.86, 0.88, 0.84) * light + vec3(0.02, 0.024, 0.022) + rim * 0.05;
}
