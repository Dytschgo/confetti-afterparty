extends Node3D
## Shared 3D presentation stage for the three Midnight Express minigames.
## Owns the local-space Camera3D, alpine starry-aurora sky dome, warm Art Deco
## lighting, gentle snowfall MultiMesh, and shared architectural/prop builders.
## The playable layouts use local space at their matching room exhibits.

const Trials = preload("res://game/scale/activities/express/trials.gd")
const JunctionView = preload("res://game/scale/activities/express/stage_junction.gd")
const VelvetView = preload("res://game/scale/activities/express/stage_velvet.gd")
const SummitView = preload("res://game/scale/activities/express/stage_summit.gd")
const SHELL = preload("res://assets/props/rebuild/express_console_shell.glb")
const ThemeUi = preload("res://ui/ui_theme.gd")

# -- Art Deco Train Hotel & Alpine Aurora Palette ------------------------------
const GOLD := Color("f2c55c")
const BRASS := Color("c6893c")
const TEAL := Color("126668")
const JADE := Color("24908c")
const BURGUNDY := Color("6e1c2e")
const CRIMSON := Color("c42838")
const VELVET := Color("491321")
const MAHOGANY := Color("3e2118")
const IVORY := Color("f8eed8")
const WARM_LAMP := Color("ffd482")
const AMBER := Color("ff9e4a")
const MINT := Color("5effcf")
const AURORA_GREEN := Color("2ef2a2")
const AURORA_VIOLET := Color("a454ff")
const SNOW := Color("eef6ff")
const ICE_BLUE := Color("88b7e6")
const SLATE_BLUE := Color("14203b")
const DEEP_NIGHT := Color("070c1e")
const IRON := Color("242c3c")

const CONFETTI_PALETTE: Array[Color] = [
	Color("ff4c93"),
	Color("38e8ff"),
	Color("ffd452"),
	Color("64ffbf"),
	Color("ff884d"),
	Color("b36bff"),
]

const SKY_AURORA_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, depth_draw_never;
uniform vec3 zenith : source_color;
uniform vec3 horizon : source_color;
uniform float phase;
uniform bool low_quality;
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
	float up = clamp(d.y, -1.0, 1.0);
	float h = clamp(up * 0.5 + 0.5, 0.0, 1.0);
	vec3 col = mix(horizon * 0.62, zenith, smoothstep(0.46, 0.92, h));
	float frost_glow = exp(-abs(up - 0.02) * 8.0);
	col += vec3(0.12, 0.24, 0.42) * frost_glow * 0.45;
	// Sweeping alpine Aurora Borealis across the northern sky dome.
	if (up > 0.04) {
		float az = atan(d.x, -d.z);
		float wave1 = sin(az * 3.1 + phase * 0.35 + up * 4.2);
		float wave2 = cos(az * 5.7 - phase * 0.24 + sin(az * 2.0) * 1.4);
		float band_y = 0.24 + 0.07 * wave1 + 0.03 * wave2;
		float curtain = exp(-abs(up - band_y) * 14.0);
		float rays = 0.55 + 0.45 * sin(az * 28.0 + phase * 0.7 + wave1 * 2.5);
		float north_mask = smoothstep(-0.2, 0.85, -d.z + 0.45);
		vec3 aurora_col = mix(vec3(0.10, 0.96, 0.64), vec3(0.68, 0.30, 0.98), clamp((up - 0.16) * 2.4, 0.0, 1.0));
		col += aurora_col * curtain * rays * north_mask * (low_quality ? 0.38 : 0.62);
	}
	// Moon disc and soft lunar halo.
	vec3 moon_dir = normalize(vec3(0.32, 0.36, -0.87));
	float mdot = max(dot(d, moon_dir), 0.0);
	col += vec3(0.85, 0.92, 1.0) * smoothstep(0.9985, 0.9994, mdot) * 0.95;
	col += vec3(0.28, 0.42, 0.65) * pow(mdot, 28.0) * 0.35;
	// Crisp alpine starfield on full preset.
	if (!low_quality && up > 0.08) {
		vec2 sky_uv = d.xz / (up + 0.38) * 16.0;
		vec2 cell = floor(sky_uv);
		float s = hash21(cell);
		vec2 f = fract(sky_uv) - 0.5;
		float star = step(0.952, s) * (1.0 - smoothstep(0.03, 0.15, length(f))) * smoothstep(0.08, 0.26, up);
		col += vec3(0.84, 0.92, 1.0) * star * 0.72;
	}
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(col, vec3(0.0)), vec3(0.4545)) : col;
}
"""

const AURORA_RIBBON_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, fog_disabled, depth_draw_never;
uniform float phase;
uniform float boost;

void vertex() {
	float u = UV.x;
	VERTEX.z += 1.4 * sin(u * 7.5 + phase * 0.45);
	VERTEX.y += 0.65 * cos(u * 5.2 - phase * 0.32);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float ray = 0.62 + 0.24 * sin(u * 68.0 + phase * 0.85) + 0.14 * cos(u * 134.0 - phase * 0.55);
	float vert_env = smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.22, 0.96, v));
	float edge_env = smoothstep(0.0, 0.12, min(u, 1.0 - u));
	vec3 col = mix(vec3(0.12, 0.98, 0.66), vec3(0.66, 0.28, 0.98), smoothstep(0.12, 0.76, v));
	col = mix(col, vec3(1.0, 0.84, 0.40), boost * 0.42 * (1.0 - v));
	vec3 out_col = col * ray * (0.68 + boost * 0.35);
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(out_col, vec3(0.0)), vec3(0.4545)) : out_col;
	ALPHA = vert_env * edge_env * (0.52 + boost * 0.24);
}
"""

var camera := Camera3D.new()
var _trial: Trials
var _low := false
var _quiet := false
var _clock := 0.0
var _paints := {}
var _sky_dome: MeshInstance3D
var _sky_mat: ShaderMaterial
var _snow_mmi: MultiMeshInstance3D
var _snow_mm: MultiMesh
var _snow_seeds: Array[Vector4] = []
var _junction: Node3D
var _velvet: Node3D
var _summit: Node3D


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
		const ORIGINS := [Vector3(-18.45,0.87,-0.5), Vector3(14.6,0.69,-0.5), Vector3(25.0,1.65,12.45)]
		const ANGLES := [PI / 2, -PI / 2, 0]
		const SCALES := [0.36, 0.42, 0.105]
		transform = Transform3D(Basis(Vector3.UP,ANGLES[trial.site]).scaled(Vector3.ONE*SCALES[trial.site]),ORIGINS[trial.site])
	camera.fov = 50.0
	camera.near = 0.10
	camera.far = 260.0
	add_child(camera)
	camera.make_current()
	if not mapped:
		_build_sky_and_light()
		_build_snow()
	match trial.site:
		Trials.Site.JUNCTION:
			_junction = JunctionView.new()
			add_child(_junction)
			_junction.setup(self, trial, low, reduced)
		Trials.Site.VELVET:
			_velvet = VelvetView.new()
			add_child(_velvet)
			_velvet.setup(self, trial, low, reduced)
		Trials.Site.SUMMIT:
			_summit = SummitView.new()
			add_child(_summit)
			_summit.setup(self, trial, low, reduced)
	present(0.0)


func _build_sky_and_light() -> void:
	var dome := SphereMesh.new()
	dome.radius = 210.0
	dome.height = 420.0
	dome.radial_segments = 16 if _low else 28
	dome.rings = 10 if _low else 16
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = Shader.new()
	_sky_mat.shader.code = SKY_AURORA_SHADER
	_sky_mat.set_shader_parameter("zenith", Color("04091b"))
	_sky_mat.set_shader_parameter("horizon", Color("12244a"))
	_sky_mat.set_shader_parameter("phase", 0.0)
	_sky_mat.set_shader_parameter("low_quality", _low)
	_sky_dome = solid(self, dome, Vector3.ZERO, _sky_mat)
	# Warm gilded hotel/lantern key light.
	var key := DirectionalLight3D.new()
	key.light_color = Color("ffe6bf")
	key.light_energy = 1.32
	key.shadow_enabled = false
	key.rotation = Vector3(-0.88, 0.52, 0.0)
	add_child(key)
	# Cool alpine aurora rim fill on standard preset.
	if not _low:
		var rim := DirectionalLight3D.new()
		rim.light_color = Color("6ae6d8")
		rim.light_energy = 0.56
		rim.shadow_enabled = false
		rim.rotation = Vector3(-0.32, -2.35, 0.0)
		add_child(rim)


func _build_snow() -> void:
	var count := 36 if _low else 96
	_snow_mm = MultiMesh.new()
	_snow_mm.transform_format = MultiMesh.TRANSFORM_3D
	var flake := BoxMesh.new()
	flake.size = Vector3(0.075, 0.075, 0.075)
	_snow_mm.mesh = flake
	_snow_mm.instance_count = count
	_snow_seeds.clear()
	for i in count:
		var f := float(i)
		var sx := fposmod(sin(f * 12.9898) * 43758.5453, 1.0)
		var sy := fposmod(sin(f * 78.233 + 1.3) * 23421.631, 1.0)
		var sz := fposmod(sin(f * 37.719 + 2.7) * 19283.417, 1.0)
		var sp := 0.7 + 0.6 * fposmod(sin(f * 91.13) * 15731.743, 1.0)
		_snow_seeds.append(Vector4(sx, sy, sz, sp))
	_snow_mmi = MultiMeshInstance3D.new()
	_snow_mmi.multimesh = _snow_mm
	_snow_mmi.material_override = paint(SNOW, true)
	_snow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_snow_mmi)


func _update_snow(anchor: Vector3) -> void:
	if not _snow_mm:
		return
	var count := _snow_seeds.size()
	var t := 0.0 if _quiet else _clock
	var span_x := 22.0
	var span_y := 13.0
	var span_z := 22.0
	for i in count:
		var s := _snow_seeds[i]
		var rx := (s.x - 0.5) * span_x + sin(t * 0.7 * s.w + float(i)) * 0.45
		var ry := fposmod(s.y * span_y - t * 1.15 * s.w, span_y) - 3.5
		var rz := (s.z - 0.5) * span_z - 5.0
		var pos := anchor + Vector3(rx, ry, rz)
		var sc := 0.65 + 0.55 * s.w
		_snow_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), pos))


func aim_camera(pos: Vector3, target: Vector3, roll := 0.0) -> void:
	var dir := target - pos
	if dir.length_squared() < 0.0001:
		dir = Vector3.FORWARD
	else:
		dir = dir.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var basis := Basis.looking_at(dir, up)
	if absf(roll) > 0.0001:
		basis = basis.rotated(dir, roll)
	camera.transform = Transform3D(basis, pos)
	if _sky_dome:
		_sky_dome.position = pos


func paint(ink: Color, lit := false, metallic := 0.38, roughness := 0.34) -> StandardMaterial3D:
	var key := "%s|%d|%.2f|%.2f" % [ink.to_html(), 1 if lit else 0, metallic, roughness]
	if not _paints.has(key):
		_paints[key] = unique_paint(ink, lit, metallic, roughness)
	return _paints[key]


func unique_paint(ink: Color, lit := false, metallic := 0.38, roughness := 0.34) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = ink
	if lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.metallic = metallic
		m.roughness = roughness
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


# Mahogany-and-brass signal cabinetry around a desk. It carries no controls.
func shell(host: Node3D, title: String, at := Vector3.ZERO) -> void:
	var model := SHELL.instantiate()
	var part := model.find_child(title,true,false) as MeshInstance3D
	part.get_parent().remove_child(part)
	part.owner = null
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(part)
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
	mesh.radial_segments = mini(segs, 12) if _low else segs
	mesh.rings = 1
	return solid(host, mesh, at, material)


func sphere(host: Node3D, radius: float, at: Vector3, material: Material, segs := 18) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = mini(segs, 12) if _low else segs
	mesh.rings = 6 if _low else 10
	return solid(host, mesh, at, material)


func ring(host: Node3D, radius: float, tube: float, at: Vector3, material: Material, segs := 28) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.01, radius - tube * 0.5)
	mesh.outer_radius = radius + tube * 0.5
	mesh.rings = mini(segs, 16) if _low else segs
	mesh.ring_segments = 6 if _low else 8
	return solid(host, mesh, at, material)


func tag(host: Node3D, text: String, at: Vector3, height: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = ThemeUi.font(700, true, 1)
	label.font_size = 72
	label.pixel_size = height / 72.0
	label.outline_size = 10
	label.outline_modulate = Color("0a0d1a")
	label.modulate = tint
	label.shaded = false
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = at
	host.add_child(label)
	return label


func build_aurora_ribbon(host: Node3D, at: Vector3, width: float, height: float) -> ShaderMaterial:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 24 if _low else 48
	for i in cols + 1:
		var u := float(i) / float(cols)
		var x := (u - 0.5) * width
		var arc_z := -sin(u * PI) * (width * 0.14)
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(Vector3(x, 0.0, arc_z))
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(Vector3(x, height, arc_z))
		if i > 0:
			var n := i * 2
			st.add_index(n - 2)
			st.add_index(n - 1)
			st.add_index(n)
			st.add_index(n)
			st.add_index(n - 1)
			st.add_index(n + 1)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = AURORA_RIBBON_SHADER
	mat.set_shader_parameter("phase", 0.0)
	mat.set_shader_parameter("boost", 0.0)
	var m := solid(host, st.commit(), at, mat)
	m.extra_cull_margin = 3.0
	return mat


func build_pine_tree(host: Node3D, at: Vector3, scale_f := 1.0) -> Node3D:
	var tree := Node3D.new()
	tree.position = at
	tree.scale = Vector3.ONE * scale_f
	host.add_child(tree)
	var trunk_mat := paint(MAHOGANY, false, 0.1, 0.85)
	var pine_mat := paint(Color("123836"), false, 0.08, 0.78)
	var snow_mat := paint(SNOW, false, 0.05, 0.60)
	cyl(tree, 0.14, 0.20, 0.9, Vector3(0.0, 0.45, 0.0), trunk_mat, 8)
	for tier in 3:
		var y := 1.15 + float(tier) * 0.82
		var r := 1.05 - float(tier) * 0.25
		cyl(tree, 0.04, r, 1.15, Vector3(0.0, y, 0.0), pine_mat, 10)
		cyl(tree, 0.03, r * 0.76, 0.34, Vector3(0.0, y + 0.34, 0.0), snow_mat, 10)
	return tree


func present(delta: float) -> void:
	if not _quiet and delta > 0.0:
		_clock += delta
	if _sky_mat:
		_sky_mat.set_shader_parameter("phase", 0.0 if _quiet else _clock)
	match _trial.site:
		Trials.Site.JUNCTION:
			if _junction:
				_junction.present(_trial, _clock, delta)
		Trials.Site.VELVET:
			if _velvet:
				_velvet.present(_trial, _clock, delta)
		Trials.Site.SUMMIT:
			if _summit:
				_summit.present(_trial, _clock, delta)
	_update_snow(camera.position)
