extends Node3D
## The ship, stones and gunsight all use a single focal plane. Only the
## decorative asteroid belt has parallax, so a shot never leads a target.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_ice.glb")
const KEEL := Vector3(0, -1.28, -6.9)
const GOLD := Color("ff9a26")
const HOT := ["ff7147", "ffba31", "fff098", "ff9d27", "ff6528", "fffbcf", "ffb422", "fff488"]
const COLD := ["1e2d4d", "425981", "112240", "2b4570", "4c7098", "172339", "101a31", "344b72"]

# Also used by the Pavilion's ice wing.
const FROST := """
float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.5);
vec3 reflected = reflect(-VIEW,NORMAL);
float glint = pow(max(dot(reflected,normalize(vec3(-0.56,0.67,0.48))),0.0),56.0);
float band = 1.0-smoothstep(0.016,0.087,abs(reflected.y+0.33*reflected.x-0.32));
vec3 frost = vec3(0.095,0.78,1.0)*(rim*1.25+band*0.24)+vec3(0.87,0.98,1.0)*glint;
EMISSION += frost;
ROUGHNESS = 0.15;
ALPHA = min(1.0,0.68+0.31*rim+glint);
"""

const COMET_SHADER := """
shader_type spatial;
render_mode depth_prepass_alpha;
void fragment() {
	float facet = clamp(0.5+dot(NORMAL,vec3(-0.25,0.4,0.1)),0.0,1.0);
	vec3 ice = mix(vec3(0.012,0.048,0.21),vec3(0.15,0.66,0.88),facet*facet);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(ice) : ice;
	EMISSION = ice*(0.27+0.36*facet);
	METALLIC = 0.24;
""" + FROST + """
}
"""

var _keel: Node3D
var _craft: MeshInstance3D
var _jets: MeshInstance3D
var _crown: MeshInstance3D
var _target := Node3D.new()
var _heart: MeshInstance3D
var _halo: ShaderMaterial
var _armour: Array[MeshInstance3D] = []
var _clock := 0.0
var _belt: MultiMesh
var _drift: Array[Transform3D] = []


func setup(scene, low: bool) -> void:
	_keel = ART.instantiate() as Node3D
	add_child(_keel)
	for part in _keel.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_craft = _keel.get_node("Skiff")
	_jets = _keel.get_node("TwinPlumes")
	_jets.reparent(_craft, false)
	_craft.scale = Vector3.ONE * 0.83
	for side: float in [-1.0, 1.0]:
		scene.glow(_craft, Vector3(side * 0.34, 0.20, 0.74), 0.79, Color("75fbff"), 0.25, 0.78)
	# Repurpose the engraved racing gate as a gyroscope around the live core.
	_crown = _keel.get_node("IceGate")
	add_child(_target)
	_crown.reparent(_target, false)
	_crown.scale = Vector3.ONE * 0.48
	_build_belt(_keel.get_node("Comet1").mesh, low)
	for part in _keel.get_children():
		if part != _craft:
			part.free()
	var enamel := StandardMaterial3D.new()
	enamel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	enamel.vertex_color_use_as_albedo = true
	enamel.vertex_color_is_srgb = true
	enamel.cull_mode = BaseMaterial3D.CULL_DISABLED
	_heart = scene.solid(_target, _stone(true), Vector3.ZERO, enamel)
	_halo = scene.glow(_target, Vector3(0, 0, -0.34), 3.6, GOLD, 0.47, 1.0)
	var guards := _stone(false)
	for i in 3:
		_armour.append(scene.solid(self, guards, Vector3.ZERO, enamel))
	# Wash back the planet and loose ice, keeping the near gems in full light.
	var filter := QuadMesh.new()
	filter.size = Vector2(42, 9)
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color("06102d95")
	scene.solid(self, filter, Vector3(0, 0, -9), glass)


# A brilliant with staggered tiers. Each triangle has a different internal
# reflection. The dark stones are bound in stepped steel bands at the girdle.
func _stone(live: bool) -> ArrayMesh:
	var part := SurfaceTool.new()
	part.begin(Mesh.PRIMITIVE_TRIANGLES)
	var palette := HOT if live else COLD
	var cut := [Vector2(0, -0.67), Vector2(0.36, -0.23), Vector2(0.44, 0.17),
		Vector2(0.32, 0.38), Vector2(0, 0.68)]
	for j in cut.size() - 1:
		for i in 8:
			var grain := (i * 3 + j * 5) % 8
			var a := _point(cut[j], i + (j % 2) * 0.5)
			var b := _point(cut[j], i + 1 + (j % 2) * 0.5)
			var c := _point(cut[j + 1], i + 1 + ((j + 1) % 2) * 0.5)
			var d := _point(cut[j + 1], i + ((j + 1) % 2) * 0.5)
			if j > 0:
				_facet(part, a, b, c, Color(palette[grain]))
			if j < cut.size() - 2:
				_facet(part, a, c, d, Color(palette[(grain + 2) % 8]))
	if not live:
		var profile := [Vector2(0.39, -0.24), Vector2(0.46, -0.16), Vector2(0.47, -0.13),
			Vector2(0.46, -0.10), Vector2(0.46, 0.10), Vector2(0.47, 0.13),
			Vector2(0.46, 0.16), Vector2(0.43, 0.27)]
		var steel := ["233353", "9eb6ce", "5c7596", "0b1429", "667f9d", "bed7ec", "465b80"]
		for j in profile.size() - 1:
			for i in 8:
				var metal := Color(steel[j]).darkened(float(i % 3) * 0.16)
				var a := _point(profile[j], i)
				var b := _point(profile[j], i + 1)
				var c := _point(profile[j + 1], i + 1)
				var d := _point(profile[j + 1], i)
				_facet(part, a, b, c, metal)
				_facet(part, a, c, d, metal)
	return part.commit()


func _point(section: Vector2, tick: float) -> Vector3:
	var angle := tick * PI * 0.25
	return Vector3(section.x * cos(angle), section.y, section.x * sin(angle))


func _facet(part: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	part.set_color(color.lightened(0.16))
	part.add_vertex(a)
	part.set_color(color.darkened(0.18))
	part.add_vertex(b)
	part.set_color(color)
	part.add_vertex(c)


func _build_belt(rock: Mesh, low: bool) -> void:
	_belt = MultiMesh.new()
	_belt.transform_format = MultiMesh.TRANSFORM_3D
	_belt.mesh = rock
	_belt.instance_count = 22 if low else 56
	var drift := MultiMeshInstance3D.new()
	drift.multimesh = _belt
	drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The far belt is unlit, with a single opaque draw on low settings.
	var frost := ShaderMaterial.new()
	frost.shader = Shader.new()
	frost.shader.code = """
shader_type spatial;
render_mode unshaded, fog_disabled;
void fragment() {
	float sparkle = max(dot(NORMAL, vec3(-0.5, 0.72, 0.47)), 0.0);
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	vec3 ice = vec3(0.014, 0.035, 0.093) + vec3(0.04, 0.26, 0.44) * sparkle;
	ice += vec3(0.11, 0.43, 0.58) * rim + vec3(0.23) * pow(sparkle, 8.0);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(ice) : ice;
}
"""
	drift.material_override = frost
	add_child(drift)
	var rng := RandomNumberGenerator.new()
	rng.seed = 58303
	for i in _belt.instance_count:
		var scale_factor := rng.randf_range(0.12, 0.70)
		var basis := Basis(Vector3.FORWARD, rng.randf_range(0, TAU)).scaled(Vector3.ONE * scale_factor)
		var x := rng.randf_range(-15.0, 15.0)
		var at := Vector3(x, rng.randf_range(-6.0, -3.0) + 0.26 * x, rng.randf_range(-22.0, -13.0))
		_drift.append(Transform3D(basis, at))
		_belt.set_instance_transform(i, _drift[i])


func present(trial: Trials, reduced: bool) -> void:
	_keel.position = KEEL + Vector3(trial.ship_x, -0.14, 0)
	var recoil := 0.0 if reduced else trial.shot_left * trial.shot_left
	_craft.position.y = -0.12 * recoil
	_craft.rotation = Vector3(0.30 + recoil * 0.26, 0.0, trial.bank * (0.10 if reduced else 0.40))
	_jets.scale.z = 0.18 if trial.crashed else 1.1 + recoil * 2.2
	var live := not trial.crashed and trial.ice_recover <= 0.0
	var lane := trial.next_lane()
	_target.visible = live
	_target.position = Vector3(lane * Trials.LANE_WIDTH, trial.ice_y, KEEL.z)
	var clock := 0.0 if reduced else trial.age
	_heart.rotation.y = clock * 1.3
	_crown.rotation = Vector3(0.48 * sin(clock * 1.8), 0.29 * cos(clock * 1.6), clock * 0.57)
	_halo.set_shader_parameter(&"gain", 0.82 + 0.14 * sin(clock * 5.0))
	for i in 3:
		var shell := _armour[i]
		shell.visible = live and i - 1 != lane
		shell.position = Vector3((i - 1) * Trials.LANE_WIDTH, trial.ice_y, KEEL.z)
		shell.rotation.y = i * 2.1 - clock * 0.61
	if clock != _clock:
		_clock = clock
		for i in _drift.size():
			var pose := _drift[i]
			pose.origin.x += 0.42 * sin(clock * 0.37 + i)
			pose.basis = pose.basis.rotated(Vector3.UP, clock * (0.14 + 0.08 * (i % 3)))
			_belt.set_instance_transform(i, pose)
