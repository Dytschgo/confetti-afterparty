extends Node3D
## Shared 3D presentation stage for the three Midnight Circuit minigames.
## All geometry, lighting, sky dome, and Camera3D stay strictly in LOCAL space
## so the host can place the parent arcade node anywhere outside the main hall.

const Trials = preload("res://game/scale/activities/neon/trials.gd")
const DrumsView = preload("res://game/scale/activities/neon/stage_drums.gd")
const KartView = preload("res://game/scale/activities/neon/stage_kart.gd")
const PinballView = preload("res://game/scale/activities/neon/stage_pinball.gd")
const SHELL := preload("res://assets/props/rebuild/neon_console_shell.glb")
const ThemeUi = preload("res://ui/ui_theme.gd")

const CYAN := Color("38f6ff")
const MAGENTA := Color("ff4499")
const GOLD := Color("ffd15c")
const MINT := Color("58ffbe")
const AMBER := Color("ff9345")
const IVORY := Color("f7f3e9")
const SLATE := Color("1a233d")
const METAL := Color("2d3b5e")
const DEEP := Color("090e20")

const SKY_DOME_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, depth_draw_never;
uniform bool circuit;
uniform bool low_quality;
uniform float view_sign;
varying vec3 local_dir;

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	local_dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(local_dir);
	// Compose in display colours so the LDR and HDR skies have the same gradient.
	float h = d.y;
	vec3 col = mix(vec3(0.97,0.24,0.51), vec3(0.28,0.12,0.57), smoothstep(-0.02,0.15,h));
	col = mix(col, vec3(0.061,0.055,0.26), smoothstep(0.10,0.37,h));
	col = mix(col, vec3(0.015,0.019,0.087), smoothstep(0.27,0.87,h));
	vec3 sun_dir = normalize(vec3(-0.31,0.112,view_sign));
	float sun = length(d - sun_dir);
	col += vec3(0.42,0.36,0.015) * exp(-sun * 4.2);
	col += vec3(0.32,0.22,0.03) * exp(-abs(h) * 24.0);
	if (circuit) {
		float stripes = smoothstep(0.06,0.28,fract(h * 82.0)) + smoothstep(0.09,0.14,h);
		float disc = (1.0 - smoothstep(0.077,0.079,sun)) * min(1.0,stripes);
		col = mix(col, mix(vec3(1.0,0.28,0.42),vec3(1.0,0.92,0.46),smoothstep(0.03,0.18,h)),disc);
		// Two distant layers beyond the modelled towers, continuous around the seam.
		float az = atan(d.x,d.z + 0.00001) / 6.2831853 + 0.5;
		float back = hash21(vec2(floor(az * 173.0),2.0)) * 0.072;
		float front = hash21(vec2(floor(az * 107.0),4.0)) * 0.051 - 0.013;
		col = mix(vec3(0.40,0.19,0.48), col, smoothstep(back-0.002,back,h));
		col = mix(vec3(0.152,0.115,0.34), col, smoothstep(front-0.002,front,h));
	} else {
		col *= vec3(0.32,0.33,0.59);
	}
	col = mix(vec3(0.022,0.034,0.105),col,smoothstep(-0.23,0.0,h));
	vec2 p = d.xz / (max(h,0.0) + 0.52) * (low_quality ? 26.0 : 41.0);
	float seed = hash21(floor(p));
	float star = 1.0 - smoothstep(0.018,0.063 + min(0.10,length(fwidth(p))),length(fract(p)-0.5));
	col += vec3(0.73,0.91,1.0) * star * step(0.926,seed) * smoothstep(0.075,0.24,h);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
"""

var camera := Camera3D.new()
var _trial: Trials
var _low := false
var _quiet := false
var _clock := 0.0
var _paints := {}
var _sky_dome: MeshInstance3D
var _drums: Node3D
var _kart: Node3D
var _pinball: Node3D


var mapped := false
var live_room: Node3D

func setup(trial: Trials, low: bool, reduced: bool, room: Node3D = null) -> void:
	_trial = trial
	_low = low
	_quiet = reduced
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	live_room = room
	mapped = is_instance_valid(room)
	if mapped:
		const ORIGINS := [Vector3(-4.55,1.052,-9.39), Vector3.ZERO, Vector3(19.94,1.62,-0.5)]
		const ANGLES := [0, 0, -PI / 2]
		const SCALES := [0.49, Trials.Race.Track.SCALE, 0.72]
		transform = Transform3D(Basis(Vector3.UP,ANGLES[trial.site]).scaled(Vector3.ONE*SCALES[trial.site]),ORIGINS[trial.site])
	camera.fov = 48.0
	camera.near = 0.035 if mapped and trial.site == Trials.Site.KART else 0.12
	camera.far = 175.0 if trial.site != Trials.Site.KART or mapped else 900.0
	add_child(camera)
	camera.make_current()
	_setup_environment()
	if not mapped or trial.site == Trials.Site.KART:
		_build_sky_and_light()
	if trial.site != Trials.Site.KART:
		_stage_spots()
	match trial.site:
		Trials.Site.DRUMS:
			_drums = DrumsView.new()
			add_child(_drums)
			_drums.setup(self, trial, low, reduced)
		Trials.Site.KART:
			_kart = KartView.new()
			add_child(_kart)
			_kart.setup(self, trial, low, reduced)
		Trials.Site.PINBALL:
			_pinball = PinballView.new()
			add_child(_pinball)
			_pinball.setup(self, trial, low, reduced)
	present(0.0)


func _setup_environment() -> void:
	# Camera-local settings also leave the explorer's WorldEnvironment untouched.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = DEEP
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("aaaee9")
	env.ambient_light_energy = 0.42
	env.glow_enabled = not _low
	env.glow_intensity = 0.68
	env.glow_bloom = 0.062
	env.glow_hdr_threshold = 0.86
	if _trial.site == Trials.Site.KART:
		env.fog_enabled = true
		env.fog_light_color = Color("614ba1")
		env.fog_density = 0.0045 if mapped else 0.0009
		env.fog_sky_affect = 0.0
	camera.environment = env


func _stage_spots() -> void:
	var drums := _trial.site == Trials.Site.DRUMS
	for side: float in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(3.8 * side, 5.3, -2.6) if drums else Vector3(4.6 * side, 6.5, -3.2)
		var focus := Vector3(side * 0.92, 0.42, 0.48)
		spot.basis = Basis.looking_at(focus - spot.position, Vector3.UP)
		spot.spot_range = (10.0 if drums else 13.0) * scale.x
		spot.spot_angle = 31.0 if drums else 37.0
		spot.spot_attenuation = 0.84
		spot.spot_angle_attenuation = 1.6
		spot.light_color = CYAN if side < 0.0 else MAGENTA
		spot.light_energy = 4.4 * scale.x
		spot.light_specular = 1.25
		add_child(spot)


func _build_sky_and_light() -> void:
	var dome := SphereMesh.new()
	dome.radius = 108.0 / scale.x if mapped else (800.0 if _trial.site == Trials.Site.KART else 152.0)
	dome.height = dome.radius * 2.0
	dome.radial_segments = 16 if _low else 28
	dome.rings = 10 if _low else 16
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SKY_DOME_SHADER
	mat.set_shader_parameter("circuit", _trial.site == Trials.Site.KART)
	mat.set_shader_parameter("view_sign", 1.0 if mapped else -1.0)
	mat.set_shader_parameter("low_quality", _low)
	_sky_dome = solid(self, dome, Vector3.ZERO, mat)
	if mapped:
		return # The hall supplies the key and fill lights.
	var key := DirectionalLight3D.new()
	key.light_color = Color("e8f2ff")
	key.light_energy = 1.12
	key.shadow_enabled = false
	key.rotation = Vector3(-0.92, 0.55, 0.0)
	add_child(key)
	if not _low:
		var rim := DirectionalLight3D.new()
		rim.light_color = Color("ad78ff")
		rim.light_energy = 0.93
		rim.shadow_enabled = false
		rim.rotation = Vector3(-0.35, -2.25, 0.0)
		add_child(rim)


## A camera pose straight from a game, never rolled and never smoothed again.
func place_camera(pose: Transform3D) -> void:
	camera.transform = pose
	if _sky_dome:
		_sky_dome.position = pose.origin


## The kart race between two ticks. The other games are drawn by present().
func draw(between: float, delta: float) -> void:
	if not _quiet:
		_clock += delta
	if _kart:
		_kart.draw(between, _clock, delta)


func aim_camera(pos: Vector3, target: Vector3) -> void:
	var dir := target - pos
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	camera.transform = Transform3D(Basis.looking_at(dir, up), pos)
	if _sky_dome:
		_sky_dome.position = pos


func paint(ink: Color, lit := false, metallic := 0.40, roughness := 0.30) -> StandardMaterial3D:
	var key := "%s|%d|%.2f|%.2f" % [ink.to_html(), 1 if lit else 0, metallic, roughness]
	if not _paints.has(key):
		_paints[key] = unique_paint(ink, lit, metallic, roughness)
	return _paints[key]


func unique_paint(ink: Color, lit := false, metallic := 0.40, roughness := 0.30) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = ink
	if lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.metallic = metallic
		m.roughness = roughness
		if _trial.site != Trials.Site.KART and metallic > 0.2:
			m.clearcoat_enabled = not _low
			m.clearcoat = 0.48
			m.clearcoat_roughness = 0.22
	return m


func glow_mat(ink: Color, alpha := 0.32) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(ink.r, ink.g, ink.b, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func cabinet(host: Node3D, variant: String, at: Vector3, yaw := 0.0, size := 1.0) -> void:
	sculpt(host,SHELL,variant,Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),at))


func sculpt(host: Node3D, art: PackedScene, variant: String, pose: Transform3D) -> void:
	var model := art.instantiate()
	var shell := model.find_child(variant,true,false) as MeshInstance3D
	var piece := MeshInstance3D.new()
	piece.name = variant
	piece.mesh = shell.mesh
	piece.transform = pose
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(piece)
	model.free()


func solid(host: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
	return part


func box(host: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return solid(host, mesh, at, material)


func cyl(host: Node3D, r_top: float, r_bot: float, h: float, at: Vector3, material: Material, segs := 20) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bot
	mesh.height = h
	mesh.radial_segments = mini(segs, 14) if _low else segs
	mesh.rings = 1
	return solid(host, mesh, at, material)


func ring(host: Node3D, radius: float, tube: float, at: Vector3, material: Material, segs := 32) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, radius - tube * 0.5)
	mesh.outer_radius = radius + tube * 0.5
	mesh.rings = mini(segs, 18) if _low else segs
	mesh.ring_segments = 6 if _low else 8
	return solid(host, mesh, at, material)


func tag(host: Node3D, text: String, at: Vector3, height: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = ThemeUi.font(700, true, 1)
	label.font_size = 72
	label.pixel_size = height / 72.0
	label.outline_size = 10
	label.outline_modulate = Color("060a18")
	label.modulate = tint
	label.shaded = false
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = at
	host.add_child(label)
	return label


func present(delta: float) -> void:
	if not _quiet:
		_clock += delta
	match _trial.site:
		Trials.Site.DRUMS:
			if _drums:
				_drums.present(_trial, _clock, delta)
		Trials.Site.KART:
			if _kart:
				_kart.present(_trial, _clock, delta)
		Trials.Site.PINBALL:
			if _pinball:
				_pinball.present(_trial, _clock, delta)
