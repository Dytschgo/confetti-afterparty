extends Node3D
## The ruined forecourt of the Confetti Works: a wet cobblestone plaza with a
## gilded compass star, ringed by broken factory walls, banded chimneys and a
## shattered clockwheel under a violet storm and a purple eclipse.
## Call build() once after setting the quality flags; step() drives weather.

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")

const Meshes = preload("res://game/factory/boss/boss_meshes.gd")
const CLOCK_SCENE := preload("res://game/factory/boss/assets/boss_clockwheel.glb")
const GEARS_SCENE := preload("res://game/factory/boss/assets/boss_gears.glb")
const CHIMNEY_SCENE := preload("res://game/factory/boss/assets/boss_chimney.glb")
const MOUNTAINS_SCENE := preload("res://game/factory/boss/assets/boss_mountains.glb")
const RUIN_SCENE := preload("res://game/factory/boss/assets/ruin_facade.glb")

## Radius the player may walk. The floor and colliders extend well past it.
const WALK_RADIUS := 25.2
## Keep an escape lane along the wall, even during a committed lunge.
const BOSS_RADIUS := 21.0
const EDGE_RADIUS := 26.0
const RUIN_RADIUS := 38.0
## Direction from the arena centre toward the eclipse (behind the Proprietor
## as seen from the player's spawn at +Z).
const ECLIPSE_DIR := Vector3(0.34, 1.03, -1.0)
const ECLIPSE_DISTANCE := 420.0
## Where it stands once the fight is won: lower, a morning sun over the ruins.
const MORNING_DIR := Vector3(0.34, 0.70, -1.0)
const STRIKE_DURATION := 0.54

const FLOOR_SHADER := """
shader_type spatial;
uniform float flash = 0.0;
uniform vec3 eclipse_dir;
uniform float dawn = 0.0;
varying vec3 world_pos;

float hash1(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), u.x),
		mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Compatibility has no screen-space reflections. Project reflected rays
// onto the same 20-bay ring as the masonry, with gaps for the clock and gears.
float window_light(vec2 origin, vec3 ray) {
	vec2 d = ray.xz / max(length(ray.xz), 0.001);
	float b = dot(d, origin);
	float dist = sqrt(max(0.0, b * b + 1444.0 - dot(origin, origin))) - b;
	vec2 hit = origin + d * dist;
	float sector = atan(hit.y, hit.x) * 3.183099;
	float bay = mod(floor(sector + 0.5), 20.0);
	float h = dist * ray.y / max(length(ray.xz), 0.001);
	float pane = abs(fract(3.0 * sector + 0.5) - 0.5);
	float arch = length(vec2(pane * 3.92, max(0.0, h - 5.6)));
	float glow = (1.0 - smoothstep(0.62, 1.6, arch)) * smoothstep(0.3, 1.8, h);
	return (bay == 13.0 || bay == 17.0) ? 0.0 : glow;
}

void fragment() {
	vec2 xz = world_pos.xz;
	// Offset courses, slightly rounded corners and individual chipped bevels.
	vec2 p = xz * vec2(1.26, 1.91);
	p.x += floor(p.y) * 0.5 + hash1(vec2(floor(p.y), 2.0)) * 0.2;
	vec2 cell = floor(p);
	vec2 tile_pos = fract(p) - 0.5;
	float tone = hash1(cell);
	float grain = vnoise(xz * 19.0);
	vec2 q = abs(tile_pos) - vec2(0.412, 0.38);
	float edge = 0.105 - length(max(q, vec2(0.0))) - min(max(q.x, q.y), 0.0);
	edge += 0.028 * (grain - 0.5);
	float aa = min(0.085, fwidth(edge));
	float face = smoothstep(-aa, 0.038 + aa, edge);
	float bevel = (1.0 - smoothstep(0.0, 0.103 + aa, edge)) * face;
	float wet = smoothstep(0.34, 0.64, vnoise(xz * 0.29) * 0.72 + vnoise(xz * 0.9) * 0.28);
	vec2 chips = vec2(grain, vnoise(xz * 11.0 + 1.3)) - 0.5;
	vec2 slope = sign(tile_pos) * smoothstep(vec2(0.32), vec2(0.49), abs(tile_pos)) * bevel * 0.53;
	slope += tile_pos * 0.072 + chips * 0.092 + vec2(tone - 0.5, hash1(cell + 11.0) - 0.5) * 0.055;
	slope = mix(slope, chips * 0.031, wet);
	vec3 normal_ws = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal_ws);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 ray = reflect(-eye, normal_ws);
	float glancing = pow(1.0 - clamp(dot(eye, normal_ws), 0.0, 1.0), 3.0);
	float lamps = window_light(xz, ray);
	float corona = exp(-abs(length(ray - eclipse_dir) - 0.09) * 19.0);
	float streak = pow(max(0.0, dot(ray, normalize(vec3(-0.78, 0.52, -1.0)))), 34.0);
	vec3 reflection = vec3(1.0, 0.43, 0.12) * lamps * 0.73;
	reflection += mix(vec3(0.66, 0.41, 1.0), vec3(1.0, 0.62, 0.23), dawn) * (1.4 * corona + 0.09 * streak);
	reflection += vec3(0.64, 0.38, 1.0) * flash * (0.16 + streak * 1.65);
	vec3 stone = mix(vec3(0.055, 0.042, 0.086), vec3(0.155, 0.127, 0.18), tone);
	ALBEDO = mix(vec3(0.018, 0.012, 0.026), stone, face) * (0.85 + grain * 0.26 - wet * 0.38);
	ROUGHNESS = mix(0.22 + tone * 0.14 + (1.0 - face) * 0.39, 0.065, wet);
	METALLIC = mix(0.22, 0.11, wet);
	SPECULAR = 0.68;
	EMISSION = reflection * (0.16 + wet * 0.79) * (0.34 + glancing) * max(face, wet);
}
"""

## The same courses on Low: tone and joints only, no noise and no reflections.
const LOW_FLOOR_SHADER := """
shader_type spatial;
varying vec2 xz;

float hash1(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = xz * vec2(1.26, 1.91);
	p.x += floor(p.y) * 0.5 + hash1(vec2(floor(p.y), 2.0)) * 0.2;
	vec2 rim = 0.5 - abs(fract(p) - 0.5);
	vec2 wide = fwidth(xz) * vec2(1.26, 1.91);
	vec2 face = smoothstep(vec2(0.02), vec2(0.06) + wide, rim);
	// Far away a course is thinner than a pixel. Then only its mean is left.
	float far = smoothstep(0.25, 0.9, max(wide.x, wide.y));
	float stone = mix(mix(0.62, 1.32, hash1(floor(p))) * mix(0.45, 1.0, face.x * face.y), 0.86, far);
	ALBEDO = vec3(0.16, 0.14, 0.22) * stone;
	ROUGHNESS = 0.34;
	METALLIC = 0.1;
}
"""

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.2, 0.12, 0.33, 1.0);
uniform vec4 lit : source_color = vec4(0.58, 0.42, 0.85, 1.0);
uniform float flash = 0.0;
uniform float drift = 0.004;
varying vec3 dir;

// Hash integer lattice corners identically from either neighbouring cell.
// A sin(dot(...)) hash can round differently at shared edges on the GPU.
float hash1(vec2 p) {
	uvec2 cell = uvec2(ivec2(p));
	uint h = cell.x * 1597334677u ^ cell.y * 3812015801u;
	h = (h ^ (h >> 16u)) * 2246822519u;
	return float(h ^ (h >> 13u)) / 4294967295.0;
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), u.x),
		mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += vnoise(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	vec2 uv = d.xz / (d.y + 0.28) * 1.3 + vec2(TIME * drift, TIME * drift * 0.4);
	float n = fbm(uv * 1.4);
	float cover = smoothstep(0.36, 0.82, n);
	vec3 col = mix(tint.rgb, lit.rgb, smoothstep(0.55, 0.95, n));
	col += flash * vec3(0.6, 0.45, 1.0) * cover;
	ALBEDO = col;
	ALPHA = cover * smoothstep(-0.02, 0.16, d.y) * 0.9;
}
"""

const ECLIPSE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float sunrise = 0.0;
uniform float pulse = 0.0;
uniform float spin_speed = 0.15;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float disc = 1.0 - smoothstep(0.42, 0.432, r);
	float outside = max(r - 0.43, 0.0);
	float rays = 0.75 + 0.25 * sin(atan(p.y, p.x) * 22.0 + TIME * spin_speed);
	float corona = exp(-outside * 7.5) * (1.0 - disc) * rays;
	float ring = exp(-abs(r - 0.434) * 70.0);
	vec3 violet = vec3(0.72, 0.45, 1.0);
	vec3 gold = vec3(1.0, 0.8, 0.42);
	// The eclipse passes: the dark disc turns into the morning sun, below the
	// point where glow would wash its edge away.
	vec3 rim_col = mix(violet, gold, sunrise * 0.85);
	vec3 disc_col = mix(vec3(0.015, 0.008, 0.03), vec3(1.5, 0.98, 0.42), smoothstep(0.25, 1.0, sunrise));
	float swell = 1.0 + pulse + sunrise * 0.5;
	vec3 col = disc_col * disc + rim_col * (corona * 1.5 + ring * 2.4) * swell + gold * ring * sunrise * 0.8;
	ALBEDO = col;
	ALPHA = clamp(disc + corona * 1.3 + ring, 0.0, 1.0) * (1.0 - smoothstep(0.9, 1.0, r));
}
"""

const MIST_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 mist : source_color = vec4(0.55, 0.38, 0.8, 1.0);
uniform float drift = 0.02;
varying vec3 world_pos;
float hash1(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1.0, 0.0)), u.x),
		mix(hash1(i + vec2(0.0, 1.0)), hash1(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(world_pos.xz);
	float band = smoothstep(18.0, 32.0, r) * (1.0 - smoothstep(48.0, 60.0, r));
	float n = vnoise(world_pos.xz * 0.08 + vec2(TIME * drift, 0.0)) * 0.6 + vnoise(world_pos.xz * 0.23 - vec2(0.0, TIME * drift)) * 0.4;
	ALBEDO = mist.rgb;
	ALPHA = band * smoothstep(0.3, 0.8, n) * 0.38;
}
"""

var low_graphics := false
var reduced_motion := false

var _built := false
var _scheduled := false
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _cloud_mat: ShaderMaterial
var _eclipse_mat: ShaderMaterial
var _eclipse: MeshInstance3D
var _clouds: MeshInstance3D
var _mist: MeshInstance3D
var _bolts: Array[MeshInstance3D] = []
var _bolt_mat: StandardMaterial3D
var _floor_mat: ShaderMaterial
var _brickwork: Array[GeometryInstance3D] = []
var _bolt_time := 0.0
var _next_bolt := 5.0
var _storm := 1.0
var _sunrise := 0.0
var _sunrise_target := 0.0
var _smoke: Array[CPUParticles3D] = []
var _window_mat: StandardMaterial3D
var _inlay_bright: StandardMaterial3D
var _inlay_dark: StandardMaterial3D

func build() -> void:
	for part in build_steps():
		part.call()

## Direct previews and the staged fight share the same order and RNG.
## The host may claim the steps before add_child, then run one per frame.
func build_steps() -> Array[Callable]:
	if _scheduled:
		return []
	_scheduled = true
	_rng.seed = 2606
	return [_build_environment, _build_floor, _build_inlay, _build_ruins,
			_build_clockwheel, _build_gears, _build_mountains, _build_sky_objects, _finish_build]

func _finish_build() -> void:
	_built = true
	_apply_quality()

func _ready() -> void:
	if not _scheduled:
		build()

func set_quality(low: bool, reduced: bool) -> void:
	low_graphics = low
	reduced_motion = reduced
	if _built:
		_apply_quality()

func eclipse_position() -> Vector3:
	return _eclipse_dir() * ECLIPSE_DISTANCE

func _eclipse_dir() -> Vector3:
	return ECLIPSE_DIR.normalized().slerp(MORNING_DIR.normalized(), smoothstep(0.0, 1.0, _sunrise))

## Phase two: the storm gathers.
func set_storm(amount: float) -> void:
	_storm = amount
	if amount <= 1.0:
		_bolt_time = 0.0
		_next_bolt = 5.0
		for b in _bolts:
			b.visible = false

## 0 = eclipse, 1 = golden sunrise. Eases toward the target in step().
func set_sunrise(target: float, instant := false) -> void:
	_sunrise_target = clampf(target, 0.0, 1.0)
	if instant:
		_sunrise = _sunrise_target
		_apply_sky()

func flash_lightning() -> void:
	if reduced_motion or _bolts.is_empty():
		return
	# Frame the opened wings between two strikes on the eclipse side.
	# Other strikes follow the same sky arc with a fresh branching pattern.
	var start := _rng.randi_range(0, _bolts.size() - 1)
	var count := 2 if _storm > 1.0 and not low_graphics else 1
	for b in _bolts:
		b.visible = false
	for i in count:
		var bolt := _bolts[(start + i) % _bolts.size()]
		var side := -1.0 if i == 0 else 1.0
		var angle := side * _rng.randf_range(0.65, 0.85) if _storm > 1.0 else _rng.randf_range(-PI, PI)
		bolt.position = Vector3(sin(angle) * 135.0, 144.0, -cos(angle) * 135.0)
		bolt.look_at(Vector3(0, bolt.position.y, 0), Vector3.UP)
		bolt.visible = true
	_bolt_time = STRIKE_DURATION
	_next_bolt = _rng.randf_range(4.0, 8.0)

func step(delta: float) -> void:
	if not _built:
		return
	_time += delta
	if absf(_sunrise - _sunrise_target) > 0.0005:
		_sunrise = move_toward(_sunrise, _sunrise_target, delta * 0.35)
		_apply_sky()
	var flash := 0.0
	if _bolt_time > 0.0:
		_bolt_time -= delta
		flash = smoothstep(0.0, STRIKE_DURATION, _bolt_time)
		if _bolt_time <= 0.0:
			for b in _bolts:
				b.visible = false
	elif not reduced_motion and _sunrise < 0.5:
		_next_bolt -= delta * _storm
		if _next_bolt <= 0.0:
			flash_lightning()
	if _bolt_mat != null:
		_bolt_mat.albedo_color = Color(1.0, 1.0, 1.0, minf(flash * 1.6, 1.0))
	if not low_graphics:
		_floor_mat.set_shader_parameter("flash", flash)
	_inlay_bright.emission_energy_multiplier = 1.32 + flash * 0.48
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("flash", flash * 0.9)
	if _sun != null:
		_sun.light_energy = lerpf(0.55, 1.75, _sunrise) + flash * 0.9
	if _eclipse_mat != null and not reduced_motion:
		_eclipse_mat.set_shader_parameter("pulse", 0.12 * sin(_time * 0.9) + flash * 0.4)

# --- construction -------------------------------------------------------

func _build_environment() -> void:
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.07, 0.035, 0.16)
	_sky_mat.sky_horizon_color = Color(0.34, 0.2, 0.5)
	_sky_mat.ground_bottom_color = Color(0.03, 0.02, 0.05)
	_sky_mat.ground_horizon_color = Color(0.28, 0.18, 0.42)
	_sky_mat.sun_angle_max = 1.0
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.7
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 1.06
	_env.tonemap_white = 6.0
	_env.tonemap_agx_white = 6.0
	_env.adjustment_brightness = 1.02
	_env.adjustment_contrast = 1.12
	_env.adjustment_saturation = 1.18
	_env.glow_normalized = true
	_env.glow_intensity = 0.64
	_env.glow_strength = 0.92
	_env.glow_bloom = 0.16
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.glow_hdr_threshold = 1.02
	_env.glow_hdr_scale = 2.0
	Vfx.set_optical_levels(_env)
	_env.ssao_radius = 1.4
	_env.ssao_intensity = 1.85
	_env.ssao_power = 1.45
	_env.ssr_max_steps = 40
	_env.ssr_fade_in = 0.14
	_env.ssr_fade_out = 1.6
	_env.ssr_depth_tolerance = 0.25
	_env.volumetric_fog_density = 0.0026
	_env.volumetric_fog_albedo = Color(0.16, 0.11, 0.30)
	_env.volumetric_fog_emission = Color(0.02, 0.01, 0.05)
	_env.volumetric_fog_anisotropy = 0.84
	_env.volumetric_fog_sky_affect = 0.0
	# Keep the fog responsive to short-lived moving lights.
	_env.volumetric_fog_temporal_reprojection_amount = 0.62
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.3, 0.2, 0.46)
	_env.fog_density = 0.0055
	_env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.name = "ArenaEnvironment"
	world.environment = _env
	add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.name = "StormLight"
	_sun.light_color = Color(0.72, 0.6, 1.0)
	_sun.light_energy = 0.55
	# Two splits over the plaza and the foot of the ruins: as sharp near Nick as
	# four over 90 m, for half the drawing.
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.28
	_sun.directional_shadow_max_distance = 60.0
	_sun.light_angular_distance = 0.53
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(160.0), 0.0)
	add_child(_sun)
	# Warm spill from the factory windows.
	for a: float in [-2.4, -0.7, 0.9, 2.5]:
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.6, 0.28)
		lamp.light_energy = 2.2
		lamp.omni_range = 22.0
		lamp.position = Vector3(cos(a) * 33.0, 5.0, sin(a) * 33.0)
		add_child(lamp)

func _build_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "WetCobbles"
	floor_mesh.mesh = plane
	_floor_mat = _floor_shader_material()
	floor_mesh.set_meta(&"normal_material", _floor_mat)
	var low := ShaderMaterial.new()
	low.shader = Shader.new()
	low.shader.code = LOW_FLOOR_SHADER
	floor_mesh.set_meta(&"low_material", low)
	add_child(floor_mesh)
	var body := StaticBody3D.new()
	body.name = "ArenaCollision"
	add_child(body)
	var floor_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(120, 1, 120)
	floor_shape.shape = slab
	floor_shape.position = Vector3(0, -0.5, 0)
	body.add_child(floor_shape)
	# A ring of invisible walls just past the walkable edge.
	for i in 32:
		var a := TAU * float(i) / 32.0
		var wall := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(5.4, 6.0, 1.0)
		wall.shape = shape
		wall.position = Vector3(cos(a) * (EDGE_RADIUS + 0.5), 3.0, sin(a) * (EDGE_RADIUS + 0.5))
		wall.rotation.y = -a + PI * 0.5
		body.add_child(wall)

func _floor_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = FLOOR_SHADER
	var m := ShaderMaterial.new()
	m.shader = shader
	return m

func _build_inlay() -> void:
	_inlay_bright = Meshes.glow(Color(1.0, 0.69, 0.21), 1.32)
	_inlay_bright.cull_mode = BaseMaterial3D.CULL_DISABLED
	_inlay_bright.metallic = 0.8
	_inlay_bright.roughness = 0.17
	_inlay_bright.albedo_color = Color(0.85, 0.6, 0.22)
	_inlay_dark = Meshes.glow(Color(0.85, 0.45, 0.12), 0.36)
	_inlay_dark.metallic = 0.85
	_inlay_dark.roughness = 0.3
	_inlay_dark.albedo_color = Color(0.5, 0.32, 0.1)
	var y := 0.012
	var star := SurfaceTool.new()
	star.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shade := SurfaceTool.new()
	shade.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU * float(i) / 8.0 - PI * 0.5
		var long_point := i % 2 == 0
		var reach := 7.4 if long_point else 4.6
		var half := deg_to_rad(11.0 if long_point else 14.0)
		var tip := Vector3(cos(a) * reach, y, sin(a) * reach)
		var left := Vector3(cos(a - half) * 1.15, y, sin(a - half) * 1.15)
		var right := Vector3(cos(a + half) * 1.15, y, sin(a + half) * 1.15)
		var mid := Vector3(cos(a) * 0.2, y, sin(a) * 0.2)
		for v: Vector3 in [mid, left, tip]:
			star.set_normal(Vector3.UP)
			star.add_vertex(v)
		for v: Vector3 in [mid, tip, right]:
			shade.set_normal(Vector3.UP)
			shade.add_vertex(v)
	_inlay_node(star.commit(), _inlay_bright)
	_inlay_node(shade.commit(), _inlay_dark)
	for r: Vector2 in [Vector2(7.99, 8.11), Vector2(9.2, 9.29), Vector2(EDGE_RADIUS - 0.2, EDGE_RADIUS)]:
		_inlay_node(Meshes.ring(r.x, r.y, 128, 0.0, 360.0, y), _inlay_bright)
	_inlay_node(Meshes.ring(8.31, 8.92, 128, 0.0, 360.0, y * 0.8), _inlay_dark)
	# Engraved minute scale on the central astrolabe.
	var ticks := SurfaceTool.new()
	ticks.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		var a := TAU * float(i) / 96.0
		var radial := Vector3(cos(a), 0, sin(a))
		var tangent := radial.cross(Vector3.UP) * (0.072 if i % 4 == 0 else 0.033)
		var start := radial * 8.36 + Vector3.UP * 0.021
		var end := start + radial * (0.5 if i % 4 == 0 else 0.23)
		for v: Vector3 in [start - tangent, start + tangent, end]:
			ticks.set_normal(Vector3.UP)
			ticks.add_vertex(v)
	_inlay_node(ticks.commit(), _inlay_bright)
	# Sweeping arcs like the glowing lines in the concept.
	var arcs := [[13.6, 13.73, 10.0, 130.0], [13.6, 13.73, 190.0, 300.0], [19.2, 19.32, 60.0, 170.0], [19.2, 19.32, 230.0, 350.0], [22.4, 22.51, 140.0, 250.0]]
	for arc: Array in arcs:
		_inlay_node(Meshes.ring(arc[0], arc[1], 64, arc[2], arc[3], y), _inlay_bright)
	# Tick marks on the outer edge so the boundary reads clearly.
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a := TAU * float(i) / 48.0
		marks.append_from(Meshes.box(Vector3(0.12, 0.02, 0.9 if i % 4 == 0 else 0.5)), 0,
				Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a), 0, sin(a)) * (EDGE_RADIUS - 0.9) + Vector3.UP * y))
	_inlay_node(marks.commit(), _inlay_bright)

func _inlay_node(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := Meshes.mesh_node(mesh, mat, self)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _build_ruins() -> void:
	# Extract the shared meshes once. All bays share one live window
	# material without mutating the imported scene or its cached materials.
	var kit := RUIN_SCENE.instantiate()
	var arcade := (kit.find_child("Arcade", true, false) as MeshInstance3D).mesh
	var bricks := (kit.find_child("Brickwork", true, false) as MeshInstance3D).mesh
	kit.free()
	_window_mat = Meshes.glow(Color(1.0, 0.48, 0.13), 1.1)
	var glass := -1
	for i in arcade.get_surface_count():
		var mat := arcade.surface_get_material(i)
		if mat != null and mat.resource_name.begins_with("RW_Glass"):
			glass = i
	if glass >= 0:
		arcade = arcade.duplicate()
		arcade.surface_set_material(glass, _window_mat)
	# A quarter of the ring at a time, so that what is behind the camera stays
	# undrawn. Every second bay is mirrored: those need a mirrored parent.
	for quarter in 4:
		for mirrored: bool in [false, true]:
			var poses: Array[Transform3D] = []
			for i in range(quarter * 5, quarter * 5 + 5):
				var tall := _rng.randf_range(0.81, 1.32)
				if i == 13 or i == 17 or (i % 2 == 1) != mirrored:
					continue
				var a := TAU * float(i) / 20.0
				var turn := Basis(Vector3.UP, -a - PI * 0.5) * Basis.from_scale(Vector3(-1.0 if mirrored else 1.0, tall, 1.0))
				poses.append(Transform3D(turn, Vector3(cos(a) * RUIN_RADIUS, 0, sin(a) * RUIN_RADIUS)))
			var flip := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)) if mirrored else Basis.IDENTITY)
			_row(arcade, poses, flip).name = "BoilerBays%d%s" % [quarter, "Mirrored" if mirrored else ""]
			_brickwork.append(_row(bricks, poses, flip))
	_build_chimneys()

## Draws one mesh at all these places at once.
func _row(mesh: Mesh, poses: Array[Transform3D], flip := Transform3D.IDENTITY) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = poses.size()
	for i in poses.size():
		many.set_instance_transform(i, flip.affine_inverse() * poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.transform = flip
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _build_chimneys() -> void:
	var kit := CHIMNEY_SCENE.instantiate()
	var stack := (kit.find_child("BrokenStack", true, false) as MeshInstance3D).mesh
	var courses := (kit.find_child("ClinkerCourses", true, false) as MeshInstance3D).mesh
	kit.free()
	var poses: Array[Transform3D] = []
	for deg: float in [205.0, 250.0, 318.0, 345.0, 30.0, 140.0]:
		var a := deg_to_rad(deg)
		var dist := _rng.randf_range(46.0, 54.0)
		var lean := Basis.from_euler(Vector3(_rng.randf_range(-0.04, 0.04), -a - PI * 0.5, _rng.randf_range(-0.075, 0.075)))
		var chimney := Transform3D(lean * Basis.from_scale(Vector3(1, _rng.randf_range(0.87, 1.22), 1)), Vector3(cos(a) * dist, 0, sin(a) * dist))
		poses.append(chimney)
		var smoke := CPUParticles3D.new()
		smoke.position = chimney * Vector3(0, 30.4, 0)
		smoke.amount = 26
		smoke.lifetime = 7.0
		smoke.direction = Vector3(0.3, 1, 0)
		smoke.spread = 14.0
		smoke.initial_velocity_min = 2.0
		smoke.initial_velocity_max = 3.5
		smoke.gravity = Vector3(0.5, 0.2, 0)
		smoke.scale_amount_min = 4.0
		smoke.scale_amount_max = 8.0
		var puff := QuadMesh.new()
		puff.size = Vector2(1, 1)
		var puff_mat := StandardMaterial3D.new()
		puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		puff_mat.albedo_color = Color(0.25, 0.2, 0.32, 0.28)
		puff_mat.vertex_color_use_as_albedo = true
		puff_mat.albedo_texture = Meshes.soft_dot()
		puff.material = puff_mat
		smoke.mesh = puff
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
		smoke.color_ramp = fade
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(smoke)
		_smoke.append(smoke)
	_row(stack, poses)
	_brickwork.append(_row(courses, poses))

func _build_clockwheel() -> void:
	var a := deg_to_rad(300.0)
	var wheel := CLOCK_SCENE.instantiate() as Node3D
	wheel.name = "ShatteredClockwheel"
	wheel.position = Vector3(cos(a) * 41.0, 12.5, sin(a) * 41.0)
	add_child(wheel)
	# The dial is authored on +Z. Face the player so the numerals read clockwise.
	wheel.look_at(Vector3(0, 12.5, 0), Vector3.UP, true)
	wheel.rotate_object_local(Vector3.BACK, 0.16)
	for child in wheel.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_gears() -> void:
	var kit := GEARS_SCENE.instantiate()
	var a := deg_to_rad(228.0)
	for g in 2:
		var gear := kit.find_child("Flywheel" if g == 0 else "Pinion", true, false) as MeshInstance3D
		var r := 6.5 if g == 0 else 4.2
		gear.owner = null
		gear.reparent(self, false)
		gear.position = Vector3(cos(a) * (40.0 + float(g) * 3.0), r + 0.4, sin(a) * (40.0 + float(g) * 3.0)) + Vector3(float(g) * 6.0, 0, 0)
		gear.look_at(Vector3(0, gear.position.y, 0), Vector3.UP, true)
		gear.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.free()

func _build_mountains() -> void:
	var stone := Meshes.lit(Color.WHITE, 0.0, 0.95)
	stone.vertex_color_use_as_albedo = true
	var kit := MOUNTAINS_SCENE.instantiate()
	var ranges: Array[MultiMesh] = []
	for part in ["RidgeA", "RidgeB"]:
		var peaks := MultiMesh.new()
		peaks.transform_format = MultiMesh.TRANSFORM_3D
		peaks.mesh = (kit.find_child(part, true, false) as MeshInstance3D).mesh
		peaks.instance_count = 14
		ranges.append(peaks)
		var shown := MultiMeshInstance3D.new()
		shown.name = part
		shown.multimesh = peaks
		shown.material_override = stone
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shown)
	kit.free()
	for i in 28:
		var a := TAU * float(i) / 28.0 + _rng.randf_range(-0.08, 0.08)
		var dist := _rng.randf_range(150.0, 195.0)
		var h := _rng.randf_range(36.0, 78.0)
		var base := _rng.randf_range(26.0, 44.0)
		# Broadside to the arena, give or take, and every other pair turned about.
		var turn := -a - PI * 0.5 + _rng.randf_range(-0.5, 0.5) + (PI if i % 4 > 1 else 0.0)
		ranges[i % 2].set_instance_transform(i >> 1, Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(base, h, base)),
			Vector3(cos(a) * dist, -2.0, sin(a) * dist)))

func _build_sky_objects() -> void:
	var cloud_shader := Shader.new()
	cloud_shader.code = CLOUD_SHADER
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = cloud_shader
	var dome := SphereMesh.new()
	dome.radius = 600.0
	dome.height = 1200.0
	dome.radial_segments = 32
	dome.rings = 16
	dome.flip_faces = true
	_clouds = MeshInstance3D.new()
	_clouds.name = "StormClouds"
	_clouds.mesh = dome
	_clouds.material_override = _cloud_mat
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_clouds)
	var eclipse_shader := Shader.new()
	eclipse_shader.code = ECLIPSE_SHADER
	_eclipse_mat = ShaderMaterial.new()
	_eclipse_mat.shader = eclipse_shader
	_eclipse_mat.render_priority = 1
	var quad := QuadMesh.new()
	quad.size = Vector2(232, 232)
	var eclipse := MeshInstance3D.new()
	eclipse.name = "PurpleEclipse"
	eclipse.mesh = quad
	eclipse.material_override = _eclipse_mat
	eclipse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eclipse)
	_eclipse = eclipse
	_place_eclipse()
	var mist_shader := Shader.new()
	mist_shader.code = MIST_SHADER
	var mist_mat := ShaderMaterial.new()
	mist_mat.shader = mist_shader
	var mist_plane := PlaneMesh.new()
	mist_plane.size = Vector2(130, 130)
	_mist = MeshInstance3D.new()
	_mist.name = "GroundMist"
	_mist.mesh = mist_plane
	_mist.material_override = mist_mat
	_mist.position = Vector3(0, 0.7, 0)
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mist)
	_bolt_mat = Meshes.additive(Color(0.85, 0.7, 1.0, 0.0))
	_bolt_mat.render_priority = 2
	for i in 5:
		var bolt := MeshInstance3D.new()
		bolt.mesh = Meshes.bolt(_rng.randf_range(116.0, 136.0), 0.64, 40 + i)
		bolt.material_override = _bolt_mat
		bolt.visible = false
		bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bolt)
		_bolts.append(bolt)

func _apply_quality() -> void:
	var floor_mesh := get_node_or_null(^"WetCobbles") as MeshInstance3D
	if floor_mesh != null:
		var key := &"low_material" if low_graphics else &"normal_material"
		floor_mesh.material_override = floor_mesh.get_meta(key) as Material
	for detail in _brickwork:
		detail.visible = not low_graphics
	# Under this dark sky bounced light cannot be seen, and it costs half a
	# millisecond on a wide screen.
	_env.set_meta(Vfx.WITHOUT, [&"ssil_enabled"])
	Vfx.set_venue_quality(_env, low_graphics)
	_env.volumetric_fog_enabled = not low_graphics
	_sun.shadow_enabled = not low_graphics
	_clouds.visible = not low_graphics
	_mist.visible = not low_graphics
	for smoke in _smoke:
		smoke.visible = not low_graphics
		smoke.emitting = not low_graphics
		smoke.speed_scale = 0.35 if reduced_motion else 1.0
	_cloud_mat.set_shader_parameter("drift", 0.0 if reduced_motion else 0.004)
	_eclipse_mat.set_shader_parameter("spin_speed", 0.0 if reduced_motion else 0.15)
	if reduced_motion:
		_bolt_time = 0.0
		for b in _bolts:
			b.visible = false
	_apply_sky()

func _place_eclipse() -> void:
	_eclipse.position = eclipse_position()
	_eclipse.look_at(Vector3.ZERO, Vector3.UP)
	_eclipse.rotate_object_local(Vector3.UP, PI)
	_floor_mat.set_shader_parameter("eclipse_dir", _eclipse_dir())

func _apply_sky() -> void:
	var t := _sunrise
	_place_eclipse()
	# Low drops the clouds, mist and glow, so the sky itself carries the mood:
	# a taller, slightly richer violet horizon band behind the ruins.
	_sky_mat.sky_curve = 0.32 if low_graphics else 0.15
	var horizon := Color(0.42, 0.23, 0.6) if low_graphics else Color(0.34, 0.2, 0.5)
	_sky_mat.sky_top_color = Color(0.07, 0.035, 0.16).lerp(Color(0.36, 0.45, 0.74), t)
	_sky_mat.sky_horizon_color = horizon.lerp(Color(1.0, 0.68, 0.42), t)
	_sky_mat.ground_horizon_color = Color(0.28, 0.18, 0.42).lerp(Color(0.8, 0.55, 0.4), t)
	_env.fog_light_color = Color(0.3, 0.2, 0.46).lerp(Color(0.85, 0.62, 0.45), t)
	_sun.light_color = Color(0.72, 0.6, 1.0).lerp(Color(1.0, 0.82, 0.6), t)
	_floor_mat.set_shader_parameter("dawn", t)
	_eclipse_mat.set_shader_parameter("sunrise", t)
	_cloud_mat.set_shader_parameter("tint", Color(0.2, 0.12, 0.33).lerp(Color(0.80, 0.52, 0.44), t))
	_cloud_mat.set_shader_parameter("lit", Color(0.58, 0.42, 0.85).lerp(Color(1.0, 0.78, 0.55), t))
	if _window_mat != null:
		# Without glow the tonemapper clips bright windows to white; on Low keep
		# them a deeper amber at a lower energy so they still read warm.
		if low_graphics:
			_window_mat.emission = Color(1.0, 0.48, 0.14)
			_window_mat.emission_energy_multiplier = lerpf(1.15, 0.85, t)
		else:
			_window_mat.emission = Color(1.0, 0.47, 0.12)
			_window_mat.emission_energy_multiplier = lerpf(1.2, 0.74, t)
