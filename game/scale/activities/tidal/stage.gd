extends Node3D
## Shared local-space toolkit for the Tidal Observatory views: the owned
## Camera3D (with its own Environment, so the host's world is untouched), an
## underwater dome, lights and simple-hotel-style material helpers.
## Site views extend this and override build() and animate().

const ThemeUi = preload("res://ui/ui_theme.gd")
const School = preload("res://game/scale/reef_school.gd")

const BRASS := Color("d4a84f")
const BRASS_DARK := Color("8a6428")
const TEAL := Color("0f4656")
const SEA := Color("1f7491")
const DEEP := Color("06182a")
const NAVY := Color("12263f")
const CREAM := Color("efe4cc")
const PEARL := Color("f6efe2")
const SHELL := Color("f4b2bf")
const CORAL := Color("ff7a66")
const LILAC := Color("c39bff")
const KELP := Color("4f9a5a")
const GLASS := Color("bfe9ff")
const WINE := Color("7a2840")
const SAND := Color("d9c393")

# All water passes share the presentation clock, including the static reduced-motion pose.
const CAUSTICS := """
float caustics(vec2 p, float t) {
	vec2 q = p + 0.48 * sin(p.yx * 1.3 + vec2(t, -t));
	q += 0.24 * cos(q.yx * 2.2 + t * 0.7);
	float a = sin(q.x * 2.4 + t) + sin(q.y * 2.1 - t);
	float b = sin(dot(q, vec2(1.7, -1.6)) - t * 0.6);
	float ridge = abs(a + 0.72 * b);
	return 0.62 * exp(-ridge * 6.0) + 0.38 * exp(-ridge * 1.8);
}
"""

# The floor converges to the very same view-ray colour as the dome well
# before its outer edge. This also works at the scaled gallery's far plane.
const DOME_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 surface;
uniform vec3 abyss;
uniform float tide;
uniform bool low_quality;
uniform bool seabed = false;
uniform float eye_height;
varying vec3 point;
""" + CAUSTICS + """
void vertex() {
	point = VERTEX;
}

void fragment() {
	vec3 ray = seabed ? vec3(point.x, -eye_height, point.z) : point;
	vec3 d = normalize(ray);
	float t = tide * 0.36;
	float h = d.y + 0.018 * sin(4.7 * d.x + d.z * 2.0);
	vec3 blue = mix(abyss, vec3(0.035, 0.37, 0.56), smoothstep(-0.48, 0.14, h));
	vec3 col = mix(blue, surface, smoothstep(-0.05, 0.68, h));
	if (!low_quality) {
		vec2 wave = d.xz / (0.25 + max(0.0, d.y));
		float sun = max(dot(d, normalize(vec3(-0.42, 0.64, -0.69))), 0.0);
		col += vec3(0.42, 0.34, 0.21) * pow(sun, 13.0);
		col += vec3(0.26, 0.24, 0.17) * caustics(wave * 9.0, t) * smoothstep(0.19, 0.72, h);
	}
	if (seabed) {
		vec2 p = point.xz;
		float swell = sin(dot(p, vec2(0.23, 0.46)) + sin(p.x * 0.31));
		float sand = sin(3.4 * p.y + 2.0 * swell + 1.7 * sin(p.x * 0.65));
		vec3 bed = mix(vec3(0.055, 0.19, 0.29), vec3(0.21, 0.47, 0.52), 0.52 + 0.28 * swell + 0.12 * sand);
		bed += vec3(0.18, 0.30, 0.24) * caustics(p * 0.68, t);
		float dist = length(ray) + 3.5 * swell;
		col = mix(bed, col, smoothstep(14.0, 88.0, dist));
	}
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
}
"""

const REEF_LIGHT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform float tide;
uniform mat4 to_stage;
uniform float frequency;
uniform float intensity;
varying vec3 pos;
""" + CAUSTICS + """
void vertex() {
	pos = (to_stage * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = (pos.xz + vec2(0.31, 0.14) * pos.y) * frequency;
	float lattice = caustics(uv, tide * 0.36);
	float pool = 0.62 + 0.38 * sin(uv.x * 0.73 + sin(uv.y * 0.84) + tide * 0.13);
	ALBEDO = vec3(0.35, 0.88, 0.94);
	ALPHA = lattice * pool * intensity;
}
"""

const SHAFT_LIGHT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform float tide;
uniform float intensity;
varying float phase;
void vertex() {
	phase = dot(MODEL_MATRIX[3].xz, vec2(0.87, 0.43));
	VERTEX.x += 0.016 * VERTEX.y * sin(tide * 0.23 + phase);
}
void fragment() {
	// CylinderMesh reserves the lower half of the UV sheet for its caps.
	float h = 1.0 - 2.0 * UV.y;
	float centre = max(dot(normalize(NORMAL), VIEW), 0.0);
	float veil = smoothstep(0.0, 0.37, h) * (1.0 - smoothstep(0.82, 1.0, h));
	float drift = tide * 0.34 + phase;
	float ripple = sin(UV.x * 62.832 + drift + 0.7 * sin(h * 4.0 - drift));
	ALBEDO = vec3(0.42, 0.94, 1.0);
	ALPHA = intensity * veil * centre * centre * (0.78 + 0.14 * ripple + 0.08 * sin(drift));
}
"""

var camera := Camera3D.new()
var game
var low := false
var quiet := false
var clock := 0.0
var _paints := {}
var _dome: MeshInstance3D
var _dome_mat: ShaderMaterial
var _water_passes: Array[ShaderMaterial] = []
var _fish_skin: ShaderMaterial
var _fish_mesh: Mesh
var _fish_count := 0


var mapped := false
var live_room: Node3D

func setup(model, is_low: bool, reduced: bool, room: Node3D = null, site := 0) -> void:
	game = model
	low = is_low
	quiet = reduced
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	live_room = room
	mapped = is_instance_valid(room)
	if mapped:
		const ORIGINS := [Vector3(-9.7,2.15,-3.4), Vector3(0,1.47,-1.3), Vector3(23.4,0.22,1.2)]
		const ANGLES := [-PI / 2, 0, -PI / 2]
		const SCALES := [0.44, 0.34, 0.45]
		transform = Transform3D(Basis(Vector3.UP,ANGLES[site]).scaled(Vector3.ONE*SCALES[site]),ORIGINS[site])
	camera.fov = 52.0
	camera.near = 0.08
	camera.far = 160.0
	camera.environment = null if mapped else _environment()
	add_child(camera)
	camera.make_current()
	if not mapped:
		_build_dome_and_light()
	build()
	present(0.0)


func _environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = DEEP
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("6fb6d6")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("165d7a")
	env.fog_density = fog_density() / scale.x
	env.fog_sky_affect = 0.0
	return env


## Views tune underwater haze per site.
func fog_density() -> float:
	return 0.018


func dome_colours() -> Array[Color]:
	return [Color("53e4dc"), Color("070f33")]


func _build_dome_and_light() -> void:
	var dome := SphereMesh.new()
	dome.radius = 120.0
	dome.height = 240.0
	dome.radial_segments = 16 if low else 32
	dome.rings = 10 if low else 18
	_dome_mat = _water_pass(DOME_SHADER)
	var tones := dome_colours()
	_dome_mat.set_shader_parameter("surface", Vector3(tones[0].r, tones[0].g, tones[0].b))
	_dome_mat.set_shader_parameter("abyss", Vector3(tones[1].r, tones[1].g, tones[1].b))
	_dome_mat.set_shader_parameter("low_quality", low)
	_dome = solid(self, dome, Vector3.ZERO, _dome_mat)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("cdeeff")
	sun.light_energy = 1.05
	sun.shadow_enabled = false
	sun.rotation = Vector3(-1.05, 0.35, 0.0)
	add_child(sun)
	if not low:
		var bounce := DirectionalLight3D.new()
		bounce.light_color = Color("ffcf8a")
		bounce.light_energy = 0.32
		bounce.shadow_enabled = false
		bounce.rotation = Vector3(0.45, 2.6, 0.0)
		add_child(bounce)


func _water_pass(code: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = code
	_water_passes.append(mat)
	return mat


func _reef_light(frequency: float, intensity: float) -> ShaderMaterial:
	var mat := _water_pass(REEF_LIGHT)
	mat.set_shader_parameter("to_stage", global_transform.affine_inverse())
	mat.set_shader_parameter("frequency", frequency)
	mat.set_shader_parameter("intensity", intensity)
	return mat


# Open ends and a soft view-angle falloff avoid the glowing pipe silhouette.
func _shafts(feet: Array[Vector3], height: float, radius: float, intensity: float) -> void:
	if low:
		return
	var mat := _water_pass(SHAFT_LIGHT)
	mat.set_shader_parameter("intensity", intensity)
	for i in feet.size():
		var width := radius * (0.72 + 0.32 * sin(i * 2.4))
		var lean := 0.29 + 0.04 * cos(i * 1.6)
		var axis := Vector3(-sin(lean), cos(lean), 0.0)
		var beam := cyl(self, width * 0.29, width, height, feet[i] + axis * height * 0.5, mat, 24)
		var mesh := beam.mesh as CylinderMesh
		mesh.cap_top = false
		mesh.cap_bottom = false
		beam.rotation.z = lean


## Overridden by each site view.
func build() -> void:
	pass


## Gameplay transitions use delta even when the ambient clock is still.
func animate(_delta: float) -> void:
	pass


func present(delta: float) -> void:
	var step := 0.0 if quiet else delta
	clock = fmod(clock + step, 3600.0)
	if step > 0.0:
		for mat in _water_passes:
			mat.set_shader_parameter("tide", clock)
		if _fish_skin:
			_fish_skin.set_shader_parameter("seconds", clock)
	animate(delta)
	if _dome:
		_dome.position = camera.position


func aim(pos: Vector3, target: Vector3) -> void:
	var dir := target - pos
	dir = Vector3.FORWARD if dir.length_squared() < 0.0001 else dir.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	camera.transform = Transform3D(Basis.looking_at(dir, up), pos)


func paint(ink: Color, metallic := 0.0, roughness := 0.55, lit := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%d" % [ink.to_html(), metallic, roughness, 1 if lit else 0]
	if not _paints.has(key):
		_paints[key] = own_paint(ink, metallic, roughness, lit)
	return _paints[key]


func own_paint(ink: Color, metallic := 0.0, roughness := 0.55, lit := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = ink
	if lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.metallic = metallic
		m.roughness = roughness
	return m


func brass() -> StandardMaterial3D:
	return paint(BRASS, 0.75, 0.32)


func glass(tint := GLASS, alpha := 0.16) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.1
	m.roughness = 0.05
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func glow(ink: Color, alpha := 0.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(ink.r, ink.g, ink.b, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_fog = true
	return m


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


func cyl(host: Node3D, top: float, bottom: float, h: float, at: Vector3, material: Material, segs := 20) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = h
	mesh.radial_segments = mini(segs, 12) if low else segs
	mesh.rings = 1
	return solid(host, mesh, at, material)


func ball(host: Node3D, radius: float, at: Vector3, material: Material, segs := 18) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = mini(segs, 10) if low else segs
	mesh.rings = maxi(4, (mini(segs, 10) if low else segs) / 2)
	return solid(host, mesh, at, material)


func pod(host: Node3D, radius: float, length: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = maxf(length, radius * 2.0)
	mesh.radial_segments = 10 if low else 18
	mesh.rings = 4 if low else 8
	return solid(host, mesh, at, material)


func hoop(host: Node3D, radius: float, tube: float, at: Vector3, material: Material, segs := 32) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = maxf(0.005, radius - tube * 0.5)
	mesh.outer_radius = radius + tube * 0.5
	mesh.rings = mini(segs, 16) if low else segs
	mesh.ring_segments = 6 if low else 10
	return solid(host, mesh, at, material)


func tag(host: Node3D, text: String, at: Vector3, height: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = ThemeUi.font(700, false, 1)
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.outline_size = 8
	label.outline_modulate = Color("07121e")
	label.modulate = tint
	label.shaded = false
	label.double_sided = true
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = at
	host.add_child(label)
	return label


## A scalloped shell: fan of flattened ribs on a hinge at its back (-Z).
## Returns [root, lid]; rotate lid.rotation.x negative to open the front.
func scallop(host: Node3D, radius: float, at: Vector3, tint: Color) -> Array[Node3D]:
	var root := Node3D.new()
	root.position = at
	host.add_child(root)
	var lower := Node3D.new()
	root.add_child(lower)
	var lid := Node3D.new()
	lid.position = Vector3(0.0, radius * 0.1, -radius * 0.55)
	root.add_child(lid)
	var ribs := 5 if low else 9
	var inner := paint(tint.lightened(0.35), 0.15, 0.35)
	var outer := paint(tint, 0.2, 0.4)
	for i in ribs:
		var a := lerpf(-1.1, 1.1, float(i) / float(ribs - 1))
		for half in 2:
			var parent := lower if half == 0 else lid
			var rib := pod(parent, radius * 0.17, radius * 1.15, Vector3.ZERO, outer if half == 1 else inner)
			rib.scale = Vector3(1.0, 1.0, 0.45)
			var arm := Vector3(sin(a), 0.0, cos(a)) * radius * 0.5
			if half == 0:
				rib.position = Vector3(arm.x, 0.0, arm.z - radius * 0.55)
				rib.rotation = Vector3(PI * 0.5, a, 0.0)
			else:
				rib.position = Vector3(arm.x, radius * 0.06, arm.z)
				rib.rotation = Vector3(PI * 0.5, a, 0.0)
	cyl(root, radius * 0.18, radius * 0.18, radius * 0.25, Vector3(0.0, 0.0, -radius * 0.55), paint(tint.darkened(0.2), 0.2, 0.4), 10).rotation = Vector3(0.0, 0.0, PI * 0.5)
	return [root, lid]


## Ambient rising bubbles inside a box volume (omitted on low or reduced motion).
func bubbles(host: Node3D, at: Vector3, extent: Vector3, amount := 40) -> CPUParticles3D:
	if low or quiet:
		return null
	var p := CPUParticles3D.new()
	p.amount = amount
	p.local_coords = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.color_ramp = Gradient.new()
	p.color_ramp.offsets = PackedFloat32Array([0.0, 0.18, 0.73, 1.0])
	p.color_ramp.colors = PackedColorArray([Color.TRANSPARENT, Color("a0fff4"), Color("66d9ff"), Color.TRANSPARENT])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extent
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3(0.0, 0.35, 0.0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.8
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var mesh := SphereMesh.new()
	mesh.radius = 0.04
	mesh.height = 0.08
	mesh.radial_segments = 6
	mesh.rings = 3
	p.mesh = mesh
	var film := glow(Color("dcfff8"), 0.52)
	film.vertex_color_use_as_albedo = true
	p.material_override = film
	p.position = at
	host.add_child(p)
	return p


## One of the hall's three sculpted reef fish (0 clownfish, 1 blue tang,
## 2 butterflyfish) in its swimming shader. Local +X is the nose.
func fish(host: Node3D, length: float, species: int) -> Node3D:
	if not _fish_skin:
		var kit := School.FISH_KIT.instantiate()
		_fish_mesh = (kit.find_child("ReefFishTrioLow" if low else "ReefFishTrio", true, false) as MeshInstance3D).mesh
		kit.free()
		_fish_skin = ShaderMaterial.new()
		_fish_skin.shader = Shader.new()
		_fish_skin.shader.code = School.SKIN
	# The skin picks its species and beat from per-instance data.
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_custom_data = true
	one.mesh = _fish_mesh
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * length * 1.08), Vector3.ZERO))
	one.set_instance_custom_data(0, Color(species, 7.4 + 0.58 * (_fish_count % 5), 2.27 * _fish_count, 1.0))
	_fish_count += 1
	var swimmer := MultiMeshInstance3D.new()
	swimmer.multimesh = one
	swimmer.material_override = _fish_skin
	swimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(swimmer)
	return swimmer
