extends SubViewportContainer
## Plays a skill over a patch of confetti, for shop cards. This is the cast the
## player gets in the rooms: same effect scene, same stage, same reach. The
## three built-in tools, which have no effect scene, sweep the same paper.

const Skills = preload("res://game/campaign/skill_registry.gd")
const Cast = preload("res://game/campaign/skills/skill_cast.gd")
const P = preload("ui_theme.gd")
const PIECES := 1100
const REST := 0.7
const FLIGHT := 0.55
const PAPER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float u_t = -1.0;
uniform vec3 u_bag;
varying vec3 tint;
void vertex() {
	// CUSTOM: seconds until this piece is taken (negative stays), and a spin.
	float k = INSTANCE_CUSTOM.x < 0.0 ? 0.0 : clamp((u_t - INSTANCE_CUSTOM.x) / 0.55, 0.0, 1.0);
	k = k * k * (3.0 - 2.0 * k);
	float a = INSTANCE_CUSTOM.y * 6.2832 + k * 9.0;
	vec3 local = VERTEX * (1.0 - 0.9 * k);
	local = vec3(local.x * cos(a) - local.z * sin(a), local.y, local.x * sin(a) + local.z * cos(a));
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 at = mix(home, u_bag, k) + vec3(0.0, length(u_bag - home) * 0.34 * sin(k * 3.1416), 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at + mat3(MODEL_MATRIX) * local, 1.0)).xyz;
	tint = pow(COLOR.rgb, vec3(2.2)) * 0.82;
	if (k >= 1.0) { VERTEX = vec3(0.0); }
}
void fragment() { ALBEDO = tint; }
"""

var reduced_motion := false
var _view := SubViewport.new()
var _stage := Node3D.new()
var _camera := Camera3D.new()
var _paper := MultiMesh.new()
var _ink := ShaderMaterial.new()
var _ring := MeshInstance3D.new()
var _ring_ink := StandardMaterial3D.new()
var _fx: Node3D
var _sky: Environment
var _key := ""
var _id := ""
var _reach := 3.0
var _length := 2.0
var _clock := 0.0


func _init() -> void:
	name = "SkillPreview"
	stretch = true
	focus_mode = FOCUS_NONE
	mouse_filter = MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_view.size = Vector2i(222, 150)
	add_child(_view)
	_view.add_child(_stage)
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("0b1418")
	# The floor fades into the card instead of ending at a hard horizon.
	sky.fog_enabled = true
	sky.fog_mode = Environment.FOG_MODE_DEPTH
	sky.fog_light_color = Color("0b1418")
	sky.fog_depth_curve = 1.4
	_sky = sky
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("5d7a86")
	sky.ambient_light_energy = 0.8
	sky.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	sky.glow_enabled = true
	sky.glow_intensity = 0.5
	var world := WorldEnvironment.new()
	world.environment = sky
	_stage.add_child(world)
	var key := DirectionalLight3D.new()
	key.light_color = Color("ffe2b0")
	key.light_energy = 1.1
	key.rotation = Vector3(-0.9, -0.6, 0.0)
	_stage.add_child(key)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var slab := StandardMaterial3D.new()
	slab.albedo_color = Color("182a30")
	slab.roughness = 0.7
	plane.material = slab
	ground.mesh = plane
	_stage.add_child(ground)
	var shader := Shader.new()
	shader.code = PAPER
	_ink.shader = shader
	var flake := PlaneMesh.new()
	flake.size = Vector2.ONE
	flake.material = _ink
	_paper.transform_format = MultiMesh.TRANSFORM_3D
	_paper.use_colors = true
	_paper.use_custom_data = true
	_paper.mesh = flake
	_paper.instance_count = PIECES
	var scatter := MultiMeshInstance3D.new()
	scatter.multimesh = _paper
	scatter.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 60, 120))
	_stage.add_child(scatter)
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.94
	hoop.outer_radius = 1.0
	_ring_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.mesh = hoop
	_ring.material_override = _ring_ink
	_stage.add_child(_ring)
	_camera.fov = 40
	_stage.add_child(_camera)
	set_process(false)


## False until the menu has finished preparing this skill's model, so opening
## the shop never waits on it. Repeated calls with the same skill do nothing.
func display(id: String, stage: int, level_reach := 0.0) -> bool:
	if Skills.is_plugin(id) and Skills.plan_cast(get_tree(), id) != null:
		clear()
		return false
	show()
	set_process(true)
	var key := "%s/%d/%s/%s" % [id, stage, level_reach, reduced_motion]
	if key == _key:
		return true
	_key = key
	_id = id
	_drop()
	_clock = 0.0
	if Skills.is_plugin(id):
		_plugin(id, stage)
	else:
		_built_in(id, stage, level_reach)
	_pose(0.0)
	return true


func clear() -> void:
	hide()
	set_process(false)
	_key = ""
	_drop()


func _drop() -> void:
	if _fx:
		_fx.free()
		_fx = null


func _plugin(id: String, stage: int) -> void:
	_ring.hide()
	var radius := Skills.stage_radius(id, stage)
	var spots: Array[Vector3] = []
	var result := {"hit": Vector3.ZERO, "radius": radius}
	match Skills.mechanic(id):
		"chain":
			var hop: float = Skills.Prism.HOP_RANGE[stage] * 0.42
			var count: int = Skills.Prism.BOUNCES[stage]
			radius = Skills.Prism.SPLASH_RADIUS[stage]
			for i in count:
				var turn := i * 2.39996
				spots.append(Vector3(cos(turn), 0, sin(turn)) * hop * (0.35 + sqrt(float(i) / count)))
			_reach = hop * 1.35 + radius
			result.chain = spots
			result.hit = spots[0]
		"corridor":
			var span: float = Skills.Express.CORRIDOR_LENGTH[stage]
			radius = Skills.Express.CORRIDOR_WIDTH[stage] * 0.5
			var way := Vector3(0.94, 0, 0.34)
			result.merge({"start": way * span * -0.5, "end": way * span * 0.5, "width": radius * 2.0})
			_reach = span * 0.42
		"swarm":
			for i in stage:
				var turn := TAU * i / stage
				spots.append(Vector3(sin(turn), 0, cos(turn)) * (0.0 if stage == 1 else 1.25 + stage * 0.37))
			_reach = radius + 2.2 + stage * 0.37
		_:
			spots.append(Vector3.ZERO)
			_reach = radius
	_frame()
	_fx = Skills.spawn_vfx(id, _stage, result.hit, stage, radius, _bag(), reduced_motion)
	if not _fx:
		return
	# The stage scrubs the effect itself, so it loops and never frees itself.
	_fx.set_process(false)
	_fx.set("auto_free", false)
	Cast.shape(_fx, id, result, radius)
	_length = float(_fx.get("duration"))
	if Skills.mechanic(id) == "swarm":
		_length = minf(_length, 4.0)
	var impact: float = _fx.call("impact_time") if _fx.has_method("impact_time") else _length * 0.3
	_scatter(func(at: Vector3) -> float:
		if result.has("start"):
			var along := (at - Vector3(result.start)).dot((Vector3(result.end) - Vector3(result.start)).normalized())
			var near := Geometry3D.get_closest_point_to_segment(at, result.start, result.end)
			return _length * (0.18 + 0.6 * along / (_reach / 0.42)) if near.distance_to(at) <= radius else -1.0
		for i in spots.size():
			if spots[i].distance_to(at) <= radius:
				return _length * (0.1 + 0.55 * i / spots.size()) if spots.size() > 1 else impact
		return -1.0)


## Shockwave empties its circle at once. Overdrive and Magnet keep sweeping:
## faster in the same circle, or in a wider one.
func _built_in(id: String, stage: int, reach: float) -> void:
	_reach = maxf(1.2, reach) if reach > 0.0 else 2.6
	_length = 1.8 if id == "shock" else 2.6
	_ring_ink.albedo_color = Skills.spec(id).get("accent", P.TEAL_LIGHT)
	_ring.show()
	_frame()
	var pace := 0.55 if id == "overdrive" else 0.8
	_scatter(func(at: Vector3) -> float:
		var r := at.length() / _reach
		if r > 1.0:
			return -1.0
		if id == "shock":
			return 0.15 + 0.45 * r
		return fmod(absf(at.x * 7.3 + at.z * 3.1), 1.0) * _length * pace)


func _bag() -> Vector3:
	return _camera.position + Vector3(0, -0.42, 0) * _camera.position.length()


func _frame() -> void:
	var back := (_reach + 0.7) * 2.1
	_camera.position = Vector3(0, back * 0.52, back * 0.9)
	_camera.look_at_from_position(_camera.position, Vector3(0, _reach * 0.28, 0))
	_sky.fog_depth_begin = back * 1.15
	_sky.fog_depth_end = back * 2.6
	_ink.set_shader_parameter("u_bag", _bag())


## when(position) is the second a piece leaves the floor, or -1 to stay.
func _scatter(when: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var spread := _reach * 2.2
	var size := 0.07 + _reach * 0.045
	var palette := [Color("f1a7b5"), Color("9bdccb"), Color("f4d79a"), Color("a9c5ee"), Color("f3ead8")]
	for i in PIECES:
		var at := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 0.75)) * spread
		at.y = 0.02 + rng.randf() * 0.04
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.4, 0.4)))
		_paper.set_instance_transform(i, Transform3D(tilt.scaled(Vector3.ONE * size * rng.randf_range(0.7, 1.3)), at))
		_paper.set_instance_color(i, palette[rng.randi() % palette.size()])
		_paper.set_instance_custom_data(i, Color(when.call(Vector3(at.x, 0, at.z)), rng.randf(), 0, 0))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += minf(delta, 0.1)
	if _clock >= _length + FLIGHT + REST:
		_clock = 0.0
	_pose(_clock)


func _pose(t: float) -> void:
	_ink.set_shader_parameter("u_t", t)
	if _fx:
		_fx.call("step_visual", t)
	elif _ring.visible:
		var grow := 1.0 if _id != "shock" else clampf(t / 0.6, 0.02, 1.0)
		_ring.scale = Vector3(_reach * grow, _reach * 0.4, _reach * grow)
		_ring_ink.albedo_color.a = 1.0 - smoothstep(_length * 0.7, _length, t)
