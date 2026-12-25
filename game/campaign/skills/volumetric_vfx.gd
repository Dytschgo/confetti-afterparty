class_name VolumetricVfx
extends RefCounted
## Shared optical effects. Cache programs and unit meshes, but keep uniforms
## local to each cast. The replay clock is the only source of animation.

const LEVELS := [0.18, 0.52, 0.92, 1.0, 0.67, 0.34, 0.12]
const COMMON := """
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform vec4 core_color : source_color;
uniform vec4 rim_color : source_color;
uniform float intensity = 1.0;
uniform float scroll_speed = 1.0;
uniform float u_time = 0.0;
uniform float u_alpha = 1.0;
uniform bool u_reduced_motion = false;

float effect_phase() {
	return u_reduced_motion ? 0.0 : u_time * scroll_speed;
}

// Integer angular frequencies keep the two sides of the UV seam identical.
float wisps(float a, float h, float t) {
	float curl = sin(a * 3.0 + h * 9.0 - t);
	float drift = sin(a * 7.0 - h * 15.0 + 1.3 * t + 1.7 * curl);
	float dust = sin(a * 23.0 + h * 37.0 - 1.8 * t + drift * 2.0);
	return 0.48 + curl * 0.22 + drift * 0.18 + dust * 0.12;
}
"""

const BEAM := """
uniform float fresnel_power = 1.6;
uniform float axial_fade = 1.0;
uniform float twist = 0.0;
uniform bool ribbon = false;
uniform vec4 shaft_axis = vec4(0.0);
uniform vec3 entry = vec3(0.0);
uniform vec3 heading = vec3(0.0);
uniform float distance_m = 0.0;
uniform float camera_clearance = 0.0;
varying float track;

void vertex() {
	// CylinderMesh reserves the bottom half of the UV atlas for its caps.
	if (dot(shaft_axis.xyz, shaft_axis.xyz) > 0.0) {
		UV.y = dot(VERTEX, shaft_axis.xyz) + shaft_axis.w;
	} else if (!ribbon) {
		UV.y *= 2.0;
	}
	track = dot((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - entry, heading);
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float feather = pow(facing, fresnel_power);
	float h = clamp(UV.y, 0.0, 1.0);
	float ends = smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(0.08, 1.0, h));
	// Keep the joins of short, batched segments continuous. Free-standing
	// shafts always fade to zero, including the less tapered orbital beams.
	float taper = smoothstep(0.0, 0.045, h) * (1.0 - smoothstep(0.94, 1.0, h));
	float envelope = axial_fade > 0.0 ? mix(taper, ends, axial_fade) : 1.0;
	if (camera_clearance > 0.0) {
		envelope *= smoothstep(0.4 * camera_clearance, camera_clearance, -VERTEX.z);
	}
	if (distance_m > 0.0) {
		envelope *= smoothstep(0.0, 0.26, min(track, distance_m - track));
	}
	if (ribbon) {
		envelope *= smoothstep(0.0, 0.24, UV.x) * (1.0 - smoothstep(0.55, 1.0, UV.x));
	}
	float t = effect_phase();
	float a = UV.x * TAU + h * twist;
	float mist = wisps(a, h, t);
	// Absolute distance from the shaft axis gives a filament on either side.
	float across = ribbon ? abs(UV.x * 2.0 - 1.0) : sqrt(max(0.0, 1.0 - facing * facing));
	float along = distance_m > 0.0 ? track : h * 8.0;
	float separation = 0.23 + 0.045 * sin(along * 1.6 - t);
	float twin = 1.0 - smoothstep(0.015, 0.115 + min(fwidth(across), 0.16), abs(across - separation));
	float spiral = pow(max(0.0, cos(a * 3.0 + along * 3.4 - t * 1.8 + mist)), 14.0);
	float threads = pow(max(0.0, cos(a * 11.0 + 4.0 * mist - t)), 10.0);
	float core_mask = 1.0 - smoothstep(0.26, 0.72, across);
	vec3 plasma = core_color.rgb * (core_mask * (0.61 + mist * 0.31) + twin * 0.91);
	vec3 rim = rim_color.rgb * (0.32 + mist * 0.44 + (1.0 - core_mask) * 0.64);
	vec3 streaks = mix(rim_color.rgb, core_color.rgb, 0.56) * (spiral * 0.81 + threads * 0.38);
	ALBEDO = (plasma + rim + streaks) * COLOR.rgb * intensity;
	ALPHA = u_alpha * COLOR.a * feather * envelope;
}
"""

const AURA := """
uniform float rim_power = 2.0;
uniform bool open_wall = false;
void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power);
	float h = open_wall ? UV.y * 2.0 : UV.y;
	float fade = smoothstep(0.0, 0.32, facing);
	if (open_wall) {
		fade *= smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.76, 1.0, h));
	}
	float t = effect_phase();
	float a = UV.x * TAU + h * 3.0;
	float haze = wisps(a, h, t);
	float band = pow(max(0.0, cos(a * 4.0 + 1.8 * haze - t)), 6.0);
	ALBEDO = mix(core_color.rgb, rim_color.rgb, smoothstep(0.0, 0.68, rim))
		* intensity * (0.52 + 0.68 * haze + 0.42 * band);
	ALPHA = u_alpha * fade * (0.045 + 0.85 * rim + (open_wall ? 0.19 * band : 0.0));
}
"""

const POOL := """
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = effect_phase();
	float ripple = sin(26.0 * r - t + 1.4 * sin(p.x * 8.0 + t) * cos(p.y * 11.0 - t));
	float caustic = pow(max(0.0, ripple), 5.0);
	float radial = 1.0 - smoothstep(0.0, 1.0, r);
	ALBEDO = mix(core_color.rgb, rim_color.rgb, smoothstep(0.0, 0.82, r))
		* intensity * (0.9 + 0.07 * sin(t) + 0.25 * caustic);
	ALPHA = u_alpha * radial * radial;
}
"""

const REFRACTION := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform float distortion_strength = 0.055;
uniform float rim_intensity = 2.6;
uniform float chromatic_split = 0.018;
uniform float u_strength = 1.0;
uniform float u_alpha = 1.0;
uniform float u_time = 0.0;
uniform bool u_reduced_motion = false;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float facing = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 2.4);
	float t = u_reduced_motion ? 0.0 : u_time;
	float wave = 0.91 + 0.09 * sin(34.0 * facing - 8.0 * t);
	// Project the tangent-plane component, keeping a circular lens off axis.
	vec2 radial = (n - v * dot(n, v)).xy * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0);
	vec2 bend = radial * (0.34 + 0.66 * (1.0 - facing)) * wave * u_strength;
	vec2 center_uv = SCREEN_UV - bend * distortion_strength;
	vec2 split_uv = bend * chromatic_split;
	vec2 inset = vec2(0.5) / VIEWPORT_SIZE;
	vec2 limit = vec2(1.0) - inset;
	vec3 scene;
	scene.r = textureLod(screen_tex, clamp(center_uv - split_uv, inset, limit), 0.0).r;
	scene.g = textureLod(screen_tex, clamp(center_uv, inset, limit), 0.0).g;
	scene.b = textureLod(screen_tex, clamp(center_uv + split_uv, inset, limit), 0.0).b;
	ALBEDO = scene + tint.rgb * rim_intensity * fresnel * wave;
	ALPHA = clamp(u_alpha * u_strength * (0.52 + 0.48 * fresnel), 0.0, 1.0);
}
"""

const CRATER := """
uniform float crack_scale = 6.5;
uniform float u_crack_open : hint_range(0.0, 1.0) = 1.0;

vec2 fracture_seed(vec2 cell) {
	vec3 q = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Distance gap between the two nearest sites vanishes on each fault line.
float fracture_gap(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 nearest = vec2(8.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			vec2 delta = offset + 0.12 + fracture_seed(cell + offset) * 0.76 - local;
			float d = dot(delta, delta);
			nearest.y = min(nearest.y, max(nearest.x, d));
			nearest.x = min(nearest.x, d);
		}
	}
	return nearest.y - nearest.x;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = effect_phase();
	float opening = clamp(u_crack_open, 0.0, 1.0);
	float edge = 1.0 - smoothstep(0.74, 1.0, r);
	float front = 1.0 - smoothstep(opening * 0.96, opening * 0.96 + 0.12, r);
	vec2 cell_uv = p * crack_scale;
	float gap = fracture_gap(cell_uv + 0.13 * sin(cell_uv.yx * 3.2));
	float angle = atan(p.y, p.x + 0.00001);
	float kink = 0.36 * sin(r * 24.0 + angle * 5.0) + 0.23 * sin(r * 63.0);
	float spoke = abs(sin(angle * 6.0 + kink)) * max(r, 0.08);
	float fault = min(gap, spoke * 1.8);
	float width = mix(0.012, 0.064, opening) * (1.0 - 0.65 * r);
	float aa = clamp(fwidth(fault), 0.002, 0.09);
	float seam = 1.0 - smoothstep(width * 0.3, width + aa, fault);
	float heat = exp(-fault * 12.0) * 0.34;
	float pulse = 0.81 + 0.19 * sin(4.0 * t - 17.0 * r + 2.0 * sin(angle * 3.0));
	float core = 1.0 - smoothstep(0.025, 0.23, r);
	vec3 molten = mix(rim_color.rgb * pulse, core_color.rgb, 1.0 - smoothstep(0.08, 0.72, r));
	ALBEDO = intensity * (molten * (seam + heat) + core_color.rgb * core);
	ALPHA = u_alpha * opening * front * edge;
}
"""

const GODRAY_FAN := """
uniform float ray_count = 14.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float t = effect_phase();
	float angle = atan(p.y, p.x + 0.00001);
	float count = max(1.0, floor(ray_count + 0.5));
	float sector = (angle / TAU + 0.5) * count + 0.035 * sin(t * 1.3);
	float seed = fract(sin(mod(floor(sector), count) * 73.13) * 331.27);
	float distance_to_axis = abs(fract(sector) - 0.5);
	float width = 0.12 + 0.27 * seed;
	float shaft = 1.0 - smoothstep(0.0, width, distance_to_axis);
	float spine = 1.0 - smoothstep(0.0, width * 0.24, distance_to_axis);
	float shimmer = 0.84 + 0.10 * sin(15.0 * r - 3.2 * t + seed * TAU)
		+ 0.06 * sin(39.0 * r - 4.5 * t + angle * 4.0);
	float envelope = smoothstep(0.025, 0.16, r) * (1.0 - smoothstep(0.32, 0.76 + seed * 0.24, r));
	vec3 color = mix(core_color.rgb, rim_color.rgb, smoothstep(0.10, 0.84, r));
	ALBEDO = intensity * (color * shaft * (0.44 + 0.56 * seed) + core_color.rgb * spine * 0.37);
	ALPHA = u_alpha * envelope * shimmer;
}
"""

static var _programs: Dictionary = {}
static var _plane: PlaneMesh
static var _sphere: SphereMesh


# A finish is immutable. Keep one per source material for the lifetime of
# the loaded model, shared by the belt and the arena. Never edit the import.
static func model_finishes(model: PackedScene) -> Dictionary:
	if not model.has_meta(&"cast_finishes"):
		model.set_meta(&"cast_finishes", {})
	return model.get_meta(&"cast_finishes")


# Parsing the spell programs on the first input can take several frames.
# Request the renderer handles while the player's equipment is loading.
static func prepare_shaders() -> void:
	for body: String in [BEAM, AURA, POOL, CRATER, GODRAY_FAN]:
		program(body, COMMON).get_rid()
	program(REFRACTION).get_rid()


static func program(body: String, prefix := "") -> Shader:
	if not _programs.has(body):
		var shader := Shader.new()
		shader.code = prefix + body
		_programs[body] = shader
	return _programs[body]


static func make_material(body: String, prefix := "") -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = program(body, prefix)
	return mat


static func _material(body: String, inner: Color, outer: Color, power: float, speed: float) -> ShaderMaterial:
	var mat := make_material(body, COMMON)
	mat.set_shader_parameter(&"core_color", inner)
	mat.set_shader_parameter(&"rim_color", outer)
	mat.set_shader_parameter(&"intensity", power)
	mat.set_shader_parameter(&"scroll_speed", speed)
	return mat


static func make_beam_material(core_color: Color, rim_color: Color, intensity: float,
		scroll_speed: float, fresnel_power: float, axial_fade: float) -> ShaderMaterial:
	var mat := _material(BEAM, core_color, rim_color, intensity, scroll_speed)
	mat.set_shader_parameter(&"fresnel_power", maxf(0.1, fresnel_power))
	mat.set_shader_parameter(&"axial_fade", clampf(axial_fade, 0.0, 1.0))
	return mat


static func make_aura_shell_material(inner_color: Color, outer_color: Color, intensity: float,
		rim_power: float, scroll_speed: float) -> ShaderMaterial:
	var mat := _material(AURA, inner_color, outer_color, intensity, scroll_speed)
	mat.set_shader_parameter(&"rim_power", maxf(0.1, rim_power))
	return mat


static func make_ground_light_pool_material(inner_color: Color, outer_color: Color,
		intensity: float, pulse_speed: float) -> ShaderMaterial:
	return _material(POOL, inner_color, outer_color, intensity, pulse_speed)


static func make_refraction_shockwave_material(tint: Color, distortion_strength: float = 0.055,
		rim_intensity: float = 2.6, chromatic_split: float = 0.018, reduced_motion: bool = false) -> ShaderMaterial:
	var mat := make_material(REFRACTION)
	mat.set_shader_parameter(&"tint", tint)
	mat.set_shader_parameter(&"distortion_strength", distortion_strength)
	mat.set_shader_parameter(&"rim_intensity", rim_intensity)
	mat.set_shader_parameter(&"chromatic_split", chromatic_split)
	mat.set_shader_parameter(&"u_strength", 1.0)
	animate(mat, 0.0, 1.0, reduced_motion)
	return mat


static func make_crater_scorch_material(hot_color: Color, ember_color: Color, intensity: float = 3.2,
		crack_scale: float = 6.5, reduced_motion: bool = false) -> ShaderMaterial:
	var mat := _material(CRATER, hot_color, ember_color, intensity, 1.0)
	mat.set_shader_parameter(&"crack_scale", maxf(0.01, crack_scale))
	mat.set_shader_parameter(&"u_crack_open", 1.0)
	animate(mat, 0.0, 1.0, reduced_motion)
	return mat


static func make_godray_fan_material(core_color: Color, rim_color: Color, intensity: float = 2.4,
		ray_count: float = 14.0, reduced_motion: bool = false) -> ShaderMaterial:
	var mat := _material(GODRAY_FAN, core_color, rim_color, intensity, 1.0)
	mat.set_shader_parameter(&"ray_count", maxf(1.0, ray_count))
	animate(mat, 0.0, 1.0, reduced_motion)
	return mat


static func animate(mat: ShaderMaterial, clock: float, opacity: float, calm: bool) -> void:
	mat.set_shader_parameter(&"u_time", clock)
	mat.set_shader_parameter(&"u_alpha", clampf(opacity, 0.0, 1.0))
	mat.set_shader_parameter(&"u_reduced_motion", calm)


static func _layer(parent: Node3D, shape: Mesh, mat: ShaderMaterial) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func pool(parent: Node3D, mat: ShaderMaterial, radius: float) -> MeshInstance3D:
	if not _plane:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2, 2)
	var node := _layer(parent, _plane, mat)
	node.scale = Vector3(radius, 1.0, radius)
	node.position.y = 0.035
	return node


static func shell(parent: Node3D, mat: ShaderMaterial, center: Vector3, size: Vector3) -> MeshInstance3D:
	if not _sphere:
		_sphere = SphereMesh.new()
		_sphere.radius = 1.0
		_sphere.height = 2.0
		_sphere.radial_segments = 32
		_sphere.rings = 16
	var node := _layer(parent, _sphere, mat)
	node.position = center
	node.scale = size
	return node


static func line_mesh(mat: ShaderMaterial) -> CylinderMesh:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.72
	tube.bottom_radius = 0.72
	tube.height = 1.0
	tube.radial_segments = 12
	tube.cap_top = false
	tube.cap_bottom = false
	tube.material = mat
	return tube


static func local_viewer(cast: Node3D) -> Vector3:
	var camera := cast.get_viewport().get_camera_3d() if cast.is_inside_tree() else null
	return cast.to_local(camera.global_position) if camera else Vector3.INF


static func floor_distance(cast: Node3D) -> float:
	var eye := local_viewer(cast)
	return Vector2(eye.x,eye.z).length() if eye.is_finite() else INF


static func line_basis(delta: Vector3, width: float) -> Basis:
	var length := delta.length()
	var forward := delta / length
	var up := Vector3.RIGHT if absf(forward.y) > 0.99 else Vector3.UP
	var right := forward.cross(up).normalized()
	return Basis(right * width, forward * (length + width * 0.35), right.cross(forward) * width)


static func key(parent: Node3D, tint: Color, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.omni_range = reach
	lamp.omni_attenuation = 0.62
	lamp.light_specular = 1.24
	lamp.light_volumetric_fog_energy = 0.36
	parent.add_child(lamp)
	return lamp


static func set_optical_levels(env: Environment) -> void:
	for i in LEVELS.size():
		env.set_glow_level(i, LEVELS[i])


## Effects a place never uses, also when the player changes the quality there.
const WITHOUT := &"without"

static func set_venue_quality(env: Environment, low: bool) -> void:
	var screen_space := not low and RenderingServer.get_current_rendering_method() == "forward_plus"
	env.glow_enabled = not low
	env.ssao_enabled = screen_space
	env.ssil_enabled = screen_space
	env.ssr_enabled = screen_space
	env.adjustment_enabled = not low
	for effect: StringName in env.get_meta(WITHOUT, []):
		env.set(effect, false)


static func configure_venue(env: Environment, low: bool, horizon := Color("ffcc94"),
		zenith := Color("7ea9e4")) -> void:
	if env.sky == null:
		var studio := ProceduralSkyMaterial.new()
		studio.sky_top_color = Color("82baff").lerp(zenith, 0.28)
		studio.sky_horizon_color = Color("ffe0ac").lerp(horizon, 0.32)
		studio.ground_horizon_color = studio.sky_horizon_color.darkened(0.15)
		studio.ground_bottom_color = Color("352335")
		studio.sky_curve = 0.22
		studio.sky_energy_multiplier = 1.25
		env.sky = Sky.new()
		env.sky.sky_material = studio
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.04
	env.tonemap_white = 6.0
	env.tonemap_agx_white = 6.0
	env.ssr_max_steps = 48
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.glow_normalized = true
	env.glow_hdr_threshold = 1.12
	env.glow_intensity = 0.42
	env.glow_bloom = 0.10
	env.glow_strength = 0.88
	env.glow_hdr_scale = 2.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	set_optical_levels(env)
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.3
	env.ssao_power = 1.25
	env.ssil_radius = 3.0
	env.ssil_intensity = 0.65
	set_venue_quality(env, low)
