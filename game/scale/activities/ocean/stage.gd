extends Node3D
## All sets use the same enamel, brass and signal glass. Bake fittings into
## their moving part so only a handful of transforms change during play.
const Art = preload("res://game/scale/maps/ocean/fittings.gd")
const Trials = preload("trials.gd")
const INK := Color("102f44")
const IRON := Color("31536a")
const TEAL := Color("107f86")
const BLUE := Color("1b6290")
const RED := Color("f55a3f")
const GOLD := Color("ffb647")
const MILK := Color("fff1d6")
const FOAM := Color("9af4e9")
const GREEN := Color("62ffd1")
const DECK := Color("91a8a6")
const LAYER := 1 << 19
const SUN_BEARING := Vector3(-0.40, 0.11, -1.0)
const COASTAL_SKY := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;
uniform vec3 sun_dir;
varying vec3 bearing;
void vertex() {
	bearing = VERTEX;
}
void fragment() {
	vec3 ray = normalize(bearing);
	float height = smoothstep(0.0, 0.165, ray.y);
	vec3 blue = mix(vec3(0.41, 0.78, 0.96), vec3(0.055, 0.37, 0.78),
			smoothstep(0.06, 0.44, ray.y));
	vec3 sky = mix(vec3(1.0, 0.882, 0.735), blue, height);
	float radius = length(ray - sun_dir);
	float glow = 0.44 * exp(-radius * radius * 18.0) + 0.68 * exp(-radius * 14.0);
	sky = mix(sky, vec3(1.0, 0.81, 0.53), glow * smoothstep(0.0, 0.07, ray.y));
	sky = mix(sky, vec3(1.0, 0.993, 0.865), 1.0 - smoothstep(0.035, 0.038, radius));
	ALBEDO = OUTPUT_IS_SRGB ? sky : pow(sky, vec3(2.2));
}
"""
const SEA_NOISE := """
float salt(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
// Value and both first derivatives of the cubic interpolation.
vec3 noise_gradient(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 s = f * f * (3.0 - 2.0 * f);
	float a = salt(i);
	float b = salt(i + vec2(1.0, 0.0)) - a;
	float c = salt(i + vec2(0.0, 1.0)) - a;
	float d = salt(i + vec2(1.0)) - a - b - c;
	return vec3(a + b*s.x + c*s.y + d*s.x*s.y,
			6.0 * f * (1.0 - f) * (vec2(b, c) + d * s.yx));
}
"""
const WATER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform float clock;
uniform float strength;
uniform float sea_origin = 42.0;
uniform vec3 sun_dir;
uniform bool open_sea = false;
// One 15 m chart row per skerry. zw identifies a nearby arch, if any.
uniform vec4 shore_rows[64];
uniform vec2 island_centre;
varying vec2 chart;
varying vec2 swell_slope;
#ifdef RAMP
// A breaking wave drawn as a raised piece of this same sea. UV.x runs from
// the foot of the climb over the lip at 0.8 and down the back. UV.y is height.
uniform vec2 ramp_at;
varying vec2 ramp;
varying vec2 ramp_slope;
#endif
""" + SEA_NOISE + """
void vertex() {
	// Preserve the exact Trials.wave() displacement under hulls and marks.
#ifdef RAMP
	chart = ramp_at + vec2(VERTEX.x, -VERTEX.z);
	ramp = UV;
	ramp_slope = vec2(-NORMAL.x, NORMAL.z) / max(0.2, NORMAL.y);
#else
	chart = vec2(VERTEX.x, sea_origin - VERTEX.z);
#endif
	vec2 k = vec2(0.24, 0.76);
	vec2 l = vec2(0.79, -0.33);
	float a = dot(chart, k) - clock * 1.44;
	float b = dot(chart, l) + clock * 1.15;
	VERTEX.y += strength * (0.17 * sin(a) + 0.087 * sin(b));
	swell_slope = strength * (0.17 * cos(a) * k + 0.087 * cos(b) * l);
}

// Suppress each octave as its wavelength approaches the pixel footprint.
vec3 wave(vec2 p, vec2 k, float phase, float amplitude, float footprint) {
	float angle = dot(p, k) + phase;
	float filter_weight = 1.0 - smoothstep(0.85, 3.0, length(k) * footprint);
	return amplitude * filter_weight * vec3(sin(angle), k * cos(angle));
}

float coast_distance(vec2 p) {
	int row = int(clamp(floor((p.y + 1.5) / 15.0), 0.0, 63.0));
	vec4 marks = shore_rows[row];
	vec2 pier = abs(p - marks.zw);
	pier.x = max(abs(pier.x - 9.3) - 1.7, 0.0);
	float shore = min(length(p - marks.xy) - 2.25, length(pier) - 1.56);
	return min(shore, length((p - island_centre) * vec2(0.94, 1.03)) - 9.1);
}

void fragment() {
	// Use course metres even in a rotated, half-scale harbour. +log is -Z.
	mat3 local_to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	vec3 eye = normalize(transpose(local_to_view) * VIEW);
	float metres = length(VERTEX) / length(MODEL_MATRIX[0].xyz);
	float pixel = length(fwidth(chart));
	float detail = 1.0 - smoothstep(0.075, 0.52, pixel);
	float t = clock;
	vec3 u = noise_gradient(chart * 0.39 + vec2(0.08, -0.12) * t);
	vec3 v = noise_gradient(chart * 0.53 + vec2(6.4, 9.1) - vec2(0.13, 0.05) * t);
	vec2 p = chart + 1.32 * (vec2(u.x, v.x) - 0.5);
	vec3 chop = wave(p, vec2(1.19, 0.39), -1.58*t, 0.065, pixel)
			+ wave(p, vec2(0.84, 1.98), 2.31*t + 1.8, 0.036, pixel)
			+ wave(p, vec2(-2.15, 3.19), -3.14*t + 4.7, 0.021, pixel)
			+ wave(p, vec2(-6.29, -2.67), -4.05*t + 0.9, 0.010, pixel)
			+ wave(p, vec2(4.07, -11.82), 5.38*t + 2.6, 0.0046, pixel);
	// Chain rule through the two noise fields, including the warp scale.
	vec2 slope = chop.yz + 1.32 * (chop.y * 0.39 * u.yz + chop.z * 0.53 * v.yz);
	// Short, crossed capillary ripples break up the specular lobe.
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec3 micro = noise_gradient(turn * p * 4.7 + vec2(0.47, -0.61) * t);
	slope += 0.098 * detail * (transpose(turn) * micro.yz);
	slope = 0.38 * swell_slope + slope * mix(0.18, 1.0, strength);
	slope *= 1.0 - smoothstep(28.0, 96.0, metres);
#ifdef RAMP
	slope = slope * (1.0 - 0.45*ramp.y) + ramp_slope;
#endif
	vec3 n = normalize(vec3(-slope.x, 1.0, slope.y));
	NORMAL = normalize(local_to_view * n);
	vec3 reflected = reflect(-VIEW, NORMAL);
	float facing = clamp(dot(VIEW, NORMAL), 0.0, 1.0);
	float fresnel = 0.065 + 0.58 * pow(1.0 - facing, 4.0);
	float shore = open_sea ? coast_distance(chart) : 100.0;
	float shoal = 1.0 - smoothstep(0.0, 5.8, shore);
	float bank = noise_gradient(chart * 0.095 + vec2(2.6, 5.8)).x;
	float depth_mix = clamp(0.13 + 0.91*eye.y + 0.48*(bank-0.5) + 0.38*shoal
			+ strength * (0.65*chop.x + 0.32*dot(n, sun_dir)), 0.0, 1.0);
	vec3 sea = mix(vec3(0.0235, 0.2314, 0.3608), vec3(0.0706, 0.60, 0.6588), depth_mix);
	vec3 haze = vec3(1.0, 0.882, 0.735);
	float sky_height = max(0.0, 2.0 * facing * n.y - eye.y);
	vec3 low_sky = mix(vec3(0.48, 0.79, 0.93), haze, 1.0 - smoothstep(0.04, 0.34, eye.y));
	vec3 sky = mix(low_sky, vec3(0.27, 0.68, 0.93), smoothstep(0.0, 0.31, sky_height));
	sea = mix(sea, sky, fresnel);
	// A broad gold reflection under a much tighter broken specular path.
	float sun = clamp(dot(reflected, normalize(local_to_view * sun_dir)), 0.0, 1.0);
	float flash = 0.29 * pow(sun, 64.0) + 1.07 * pow(sun, 560.0) * detail;
	sea += vec3(1.0, 0.79, 0.43) * flash * mix(0.24, 1.0, strength);
	float bubbles = micro.x;
	float steep = smoothstep(0.14, 0.27, length(slope));
	float crest = smoothstep(0.036, 0.085, chop.x) * steep * strength;
	float wash = 1.0 - smoothstep(-0.35, 0.88, shore + 1.35 * (u.x - 0.5));
	float foam = smoothstep(0.53, 0.76, bubbles + 0.15 * (v.x - 0.5));
	sea = mix(sea, vec3(0.91, 1.0, 0.975), detail * max(crest, wash*0.82) * foam);
#ifdef RAMP
	// Light through the thin head of the wave, streaks drawn up its face and
	// a torn white lip that tumbles down the back.
	sea = mix(sea, vec3(0.13, 0.80, 0.77), 0.72 * smoothstep(0.10, 0.85, ramp.y));
	float streak = noise_gradient(vec2(chart.x*5.2 + 1.6*u.x, chart.y*0.7 + 1.1*v.x + t*0.9)).x;
	float froth = 0.55*bubbles + 0.45*noise_gradient(chart*2.3 + vec2(0.0, t*0.7)).x;
	float drawn = smoothstep(0.60, 0.80, streak) * smoothstep(0.08, 0.55, ramp.y);
	float lip = smoothstep(0.58, 0.88, ramp.y + 0.34*(froth - 0.5));
	float tumble = smoothstep(0.80, 0.86, ramp.x) * smoothstep(0.02, 0.22, ramp.y) * smoothstep(0.30, 0.55, froth);
	float white = max(max(0.62*drawn, lip), tumble);
	sea = mix(sea, mix(vec3(0.60, 0.93, 0.92), vec3(0.97, 1.0, 0.985), froth*0.7 + 0.45*lip), white);
#endif
	sea = mix(sea, haze, smoothstep(42.0, 101.0, metres));
	ALBEDO = OUTPUT_IS_SRGB ? sea : pow(sea, vec3(2.2));
}
"""

var game: Trials
var low := false
var camera := Camera3D.new()
var clock := 0.0
var _enamel := StandardMaterial3D.new()
var _glass := StandardMaterial3D.new()
var _surface := SurfaceTool.new()
var _dome: MeshInstance3D
var _water: ShaderMaterial
var _strength := 0.0
var _frame := Vector2.ZERO
var _lens := 42.0

var mapped := false
var live_room: Node3D

func setup(trial: Trials, cheap: bool, room: Node3D = null) -> void:
	game = trial
	low = cheap
	live_room = room
	mapped = is_instance_valid(room)
	if mapped:
		const ORIGINS := [Vector3(-5.35,0.19,1.4), Vector3(-5.15,0.24,-19.05), Vector3(10.8,-1.04,-86.35)]
		const ANGLES := [0.0, 0.0, PI]
		const SCALES := [0.48, 0.7, 0.5]
		transform = Transform3D(Basis(Vector3.UP,ANGLES[trial.site]).scaled(Vector3.ONE*SCALES[trial.site]),ORIGINS[trial.site])
	for material: StandardMaterial3D in [_enamel, _glass]:
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_enamel.roughness = 0.39
	_enamel.metallic = 0.09
	_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("ffe1bb")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c4e3ff")
	sky.ambient_light_energy = 0.56
	var harbour := trial.site == Trials.Site.ISLAND
	camera.environment = null if mapped and not harbour else sky
	camera.near = 0.12
	camera.far = 155.0
	camera.cull_mask = (1 | LAYER) if mapped and not harbour else LAYER
	add_child(camera)
	camera.make_current()
	if harbour or not mapped:
		var sphere := SphereMesh.new()
		sphere.radius = 151.0
		sphere.height = 302.0
		sphere.radial_segments = 32
		sphere.rings = 16
		_dome = part("CoastalSky", sphere)
		var sky_paint := ShaderMaterial.new()
		sky_paint.shader = Shader.new()
		sky_paint.shader.code = COASTAL_SKY
		sky_paint.set_shader_parameter("sun_dir", SUN_BEARING.normalized())
		_dome.material_override = sky_paint
	# Low sun catches the seaward edges. A high, much softer key keeps
	# the facing paint, cargo labels and striped tower legible against it.
	_daylight(SUN_BEARING, Color("ffda9e"), 1.02, 1.15)
	_daylight(Vector3(0.56, 0.87, 0.62), Color("fff3e2"), 0.72, 0.48)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	build()
	present(0.0)

func _daylight(bearing: Vector3, tint: Color, energy: float, specular: float) -> void:
	var light := DirectionalLight3D.new()
	light.light_cull_mask = LAYER
	light.light_color = tint
	light.light_energy = energy
	light.light_specular = specular
	light.basis = Basis.looking_at(-bearing.normalized())
	add_child(light)

func build() -> void:
	pass

func animate(_dt: float) -> void:
	pass

func frame(eye: Vector3, focus: Vector3, lens: float, parallel := false) -> void:
	camera.position = eye
	camera.basis = Basis.looking_at(focus - eye)
	_lens = lens
	if parallel:
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL

func present(delta: float) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var sailing := game.site == Trials.Site.ISLAND
	if (sailing or _frame != viewport_size) and viewport_size.x > 0 and viewport_size.y > 0:
		_frame = viewport_size
		var fit := maxf(1.0, 1.53 * _frame.y / _frame.x)
		if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
			camera.size = _lens * fit
		else:
			var kick := 4.0 * game.surge if sailing and not game.reduced else 0.0
			camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad((_lens + kick) * 0.5)) * fit))
	if not game.reduced:
		clock = game.age
		if _water:
			_water.set_shader_parameter("clock", clock)
	animate(clampf(delta, 0.0, 1.0))
	if _dome:
		_dome.position = camera.position

func sea(level: float, open_water := false) -> void:
	_strength = 0.0 if game.reduced else (1.0 if open_water else 0.19)
	_water = ShaderMaterial.new()
	_water.shader = Shader.new()
	_water.shader.code = WATER
	_water.set_shader_parameter("strength", _strength)
	_water.set_shader_parameter("sun_dir", SUN_BEARING.normalized())
	_water.set_shader_parameter("open_sea", open_water)
	var plane := PlaneMesh.new()
	plane.size = Vector2(224, 236)
	plane.subdivide_width = 78 if low or not open_water else 188
	plane.subdivide_depth = 92 if low or not open_water else 236
	var water := part("Water", plane)
	water.position = Vector3(0, level, -42)
	water.material_override = _water

# Match the two travelling waves in the water mesh using local coordinates.
func swell(x: float, distance: float) -> float:
	return _strength * Trials.wave(x, distance, clock)

func part(title: String, mesh: Mesh, bright := false, parent: Node3D = null) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = title
	piece.mesh = mesh
	piece.material_override = _glass if bright else _enamel
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.layers = LAYER
	if parent:
		parent.add_child(piece)
	else:
		add_child(piece)
	return piece

func sculpt(art: PackedScene, title: String, pose: Transform3D, variant := "") -> MeshInstance3D:
	return Art.art_instance(self,art,title,pose,variant,LAYER)

func bake(title: String, bright := false, parent: Node3D = null) -> MeshInstance3D:
	_surface.index()
	var piece := part(title, _surface.commit(), bright, parent)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return piece

func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
	_surface.set_color(ink)
	_surface.set_normal((c - a).cross(d - b).normalized())
	for p: Vector3 in [a, c, b, a, d, c]:
		_surface.add_vertex(p)

func triangle(a: Vector3, b: Vector3, c: Vector3, ink: Color) -> void:
	_surface.set_color(ink)
	_surface.set_normal((b - a).cross(c - a).normalized())
	_surface.add_vertex(a)
	_surface.add_vertex(c)
	_surface.add_vertex(b)

func box(at: Vector3, size: Vector3, ink: Color, axes := Basis.IDENTITY) -> void:
	var x := axes.x * size.x * 0.5
	var y := axes.y * size.y * 0.5
	var z := axes.z * size.z * 0.5
	for side: int in [-1, 1]:
		var p := at + side * z
		var u := x * side
		face(p - u - y, p + u - y, p + u + y, p - u + y, ink)
		p = at + side * x
		u = y * side
		face(p - u - z, p + u - z, p + u + z, p - u + z, ink)
		p = at + side * y
		u = z * side
		face(p - u - x, p + u - x, p + u + x, p - u + x, ink)

func beam(a: Vector3, b: Vector3, width: float, ink: Color) -> void:
	var span := b - a
	var up := Vector3.RIGHT if absf(span.normalized().y) > 0.96 else Vector3.UP
	box((a + b) * 0.5, Vector3(width, width, span.length() + 0.01), ink, Basis.looking_at(span, up))

func rod(a: Vector3, b: Vector3, radius: float, ink: Color, tip := -1.0, sides := 0) -> void:
	var axis := (b - a).normalized()
	var spoke := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.96 else Vector3.UP).normalized()
	var n := sides if sides > 0 else (8 if low else 14)
	var end_radius := radius if tip < 0.0 else tip
	for i in n:
		var u := spoke.rotated(axis, TAU * i / n)
		var v := spoke.rotated(axis, TAU * (i + 1) / n)
		face(a + u * radius, a + v * radius, b + v * end_radius, b + u * end_radius, ink)
		triangle(a, a + v * radius, a + u * radius, ink)
		triangle(b, b + u * end_radius, b + v * end_radius, ink)
