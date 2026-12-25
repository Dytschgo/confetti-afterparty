extends "res://game/scale/activities/tidal/stage.gd"
## Whale Gallery. The model owns aim, field of view and photographic composition.
## All dimensions here are local to the activity, including the mapped hall.

const Props = preload("res://game/scale/activities/room_props.gd")
const Gallery = preload("res://assets/props/minigames/tidal_whale.glb")
const Whales = preload("res://game/scale/activities/tidal/whale_gallery.gd")
const EYE := Vector3(0.0, 1.6, 0.0)
const GALLERY_LAYER := 1 << 19
# Scale each subject AND its eye-relative position by the same factor. Every
# point projects identically, but even at the turns the four sweeps stay apart.
const LANES := [1.30, 1.0, 0.80, 0.54]
const STOCK_LENGTH := 3.30
const STROKE := 0.72

# Keep the GLB countershading, eye details and morph targets intact.
const SILVER_EDGE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.1);
	float skylight = smoothstep(-0.65, 0.92, (INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	ALBEDO = mix(vec3(0.08, 0.36, 0.62), vec3(0.48, 0.98, 1.0), skylight);
	ALPHA = edge * (0.30 + 0.52 * skylight);
}
"""

var _creatures: Array[Node3D] = []
var _bodies: Array[MeshInstance3D] = []
var _flukes: Array[Node3D] = []
var _pectorals: Array[Node3D] = []
var _manta_wings: Array[Node3D] = []
var _turtle_flippers: Array[Node3D] = []
var _receivers: Array[Node3D] = []
var _needles: Array[Node3D] = []
var _echoes: Array[Node3D] = []
var _schools: Array[Node3D] = []
var _school_fish: Array[Node3D] = []


func fog_density() -> float:
	return 0.009


func build() -> void:
	# A dedicated optical layer keeps the hall's glazing, furniture and
	# attract-mode animals out of the lens without modifying the live room.
	if mapped:
		camera.environment = _environment()
		_build_dome_and_light()
	camera.cull_mask = GALLERY_LAYER
	_build_bay()
	_build_seabed()
	_creatures.append(_sculpted_whale(false))
	_creatures.append(_sculpted_whale(true))
	_creatures.append(_manta())
	_creatures.append(_turtle())
	var edge := ShaderMaterial.new()
	edge.shader = Shader.new()
	edge.shader.code = SILVER_EDGE
	for subject in _creatures:
		for mesh in subject.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = edge
	_build_schools()
	bubbles(self, Vector3(0.0, -2.0, -42.0), Vector3(33.0, 11.0, 14.0), 165)
	for item in find_children("*", "GeometryInstance3D", true, false):
		(item as GeometryInstance3D).layers = GALLERY_LAYER
	for lamp in find_children("*", "Light3D", true, false):
		(lamp as Light3D).light_cull_mask = GALLERY_LAYER


func _subject(part: String, i: int, size := 1.0) -> Node3D:
	var pivot := Node3D.new()
	add_child(pivot)
	Props.place(pivot, Gallery, Vector3.ZERO, size * LANES[i], 0.0, part)
	return pivot


func _sculpted_whale(calf: bool) -> Node3D:
	var size := Whales.SIZES[1] / Whales.SIZES[0] if calf else 1.0
	var pivot := _subject("Whale", 1 if calf else 0, size)
	var body := pivot.find_child("WhaleBody", true, false) as MeshInstance3D
	body.extra_cull_margin = 1.0
	_bodies.append(body)
	_flukes.append(pivot.find_child("TailFluke", true, false) as Node3D)
	for part in ["PectoralL", "PectoralR"]:
		_pectorals.append(pivot.find_child(part, true, false) as Node3D)
	return pivot


func _manta() -> Node3D:
	var pivot := _subject("Manta", 2)
	for part in ["WingL", "WingR"]:
		_manta_wings.append(pivot.find_child(part, true, false) as Node3D)
	return pivot


func _turtle() -> Node3D:
	var pivot := _subject("Turtle", 3)
	for part in ["ForeL", "ForeR", "HindL", "HindR"]:
		_turtle_flippers.append(pivot.find_child(part, true, false) as Node3D)
	return pivot


func _build_bay() -> void:
	# The receivers ride on the lens carriage. No fixed sill, ribs or lamp
	# posts can sweep through the frame when aiming down at the ray.
	for i in 2:
		var receiver := Props.place(camera, Gallery, Vector3.ZERO, 1.0, 0.0, "Hydrophone")
		_receivers.append(receiver)
		_needles.append(receiver.find_child("TuningNeedle", true, false) as Node3D)


func _build_seabed() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(210.0, 210.0)
	var sand := _dome_mat.duplicate() as ShaderMaterial
	sand.set_shader_parameter("seabed", true)
	sand.set_shader_parameter("eye_height", EYE.y + 9.0)
	_water_passes.append(sand)
	solid(self, floor_mesh, Vector3(0.0, -9.0, 0.0), sand)
	var caustic := _reef_light(0.68, 0.26)
	# Even the fully extended adult stays nearer than 54 m. Leave the band
	# behind it for shoals, then the listening posts and finally the reef.
	for side: float in [-1.0, 1.0]:
		var arch := Vector3(25.0 * side, -9.0, -66.0)
		var reef := Props.place(self, Gallery, arch, 1.25 if side < 0.0 else 1.1, -side * 0.24, "KelpArch")
		for part in reef.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).material_overlay = caustic
		var at := Vector3(13.0 * side, -3.0, -60.0)
		var post := Props.place(self, Gallery, at, 1.0, -side * 0.21, "AcousticBeacon")
		_echoes.append(post.find_child("EchoRings", true, false) as Node3D)
	_shafts([Vector3(-42, -14, -61), Vector3(-25, -13, -62), Vector3(-18, -12, -59),
		Vector3(-4, -13, -69), Vector3(11, -13, -60), Vector3(16, -13, -63),
		Vector3(31, -14, -61), Vector3(47, -12, -58)], 57.0, 6.3, 0.16)


func _build_schools() -> void:
	for k in 3:
		var school := Node3D.new()
		add_child(school)
		_schools.append(school)
		var count := 4 if low else 9
		for f in count:
			var one := fish(school, 0.68, k)
			var a := float(f) * 2.399
			one.position = Vector3(sin(a) * 1.4, cos(a * 1.7) * 0.8, cos(a) * 1.4)
			one.set_meta("phase", a)
			_school_fish.append(one)


func _viewfinder() -> void:
	camera.position = EYE
	camera.rotation = Vector3(game.pitch, -game.yaw, 0.0)
	camera.fov = game.fov
	# Work in half-frame heights at one metre, so zoom cannot enlarge the
	# hardware over the viewfinder brackets. Keep the two dials circular.
	var frame := get_viewport().get_visible_rect().size
	var aspect := frame.x / maxf(frame.y, 1.0)
	game.aspect = aspect
	var half_h := tan(deg_to_rad(camera.fov) * 0.5)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var unit := half_h * minf(1.0, aspect / Whales.ASPECT)
		_receivers[i].scale = Vector3.ONE * (0.70 * unit)
		_receivers[i].position = Vector3(side * (aspect * half_h - 0.22 * unit), -0.84 * half_h, -1.0)
	_needles[0].rotation.z = -2.1 * game.yaw / Whales.YAW_LIMIT
	_needles[1].rotation.z = lerpf(-2.1, 2.1, inverse_lerp(Whales.TIGHT, Whales.WIDE, camera.fov))


func _stroke(i: int, t: float) -> void:
	# The two morphs use y = +/- STROKE * u^2, u = 1 at the fluke joint.
	# Match both displacement and tangent there, then feather the foil.
	var phase := t * (1.68 + 0.47 * i) + 2.2 * i
	var beat := sin(phase)
	_bodies[i].set_blend_shape_value(0, maxf(0.0, beat))
	_bodies[i].set_blend_shape_value(1, maxf(0.0, -beat))
	var lift := STROKE * beat
	_flukes[i].position.y = lift
	_flukes[i].rotation.x = -atan(2.0 * lift / STOCK_LENGTH) + 0.17 * cos(phase)
	for j in 2:
		var side := -1.0 if j == 0 else 1.0
		var paddle := phase * 0.62 + side * 0.17
		_pectorals[i * 2 + j].rotation = Vector3(
			0.06 * cos(paddle), side * 0.07 * cos(paddle), side * 0.21 * sin(paddle))


func animate(delta: float) -> void:
	_viewfinder()
	var t := clock
	for i in _creatures.size():
		var node := _creatures[i]
		var rel: Vector3 = game.subject_pos(i)
		node.position = EYE + rel * LANES[i]
		var head: Vector3 = game.subject_heading(i)
		# Near a vertical turn retain the last bearing instead of asking
		# looking_at for a basis parallel to UP. Never snap on an input flush.
		if head.x * head.x + head.z * head.z > 0.0001:
			head.y *= 0.35
			var target := Basis.looking_at(head.normalized(), Vector3.UP)
			if not node.has_meta("oriented"):
				node.basis = target
				node.set_meta("oriented", true)
			elif delta > 0.0:
				node.basis = node.basis.orthonormalized().slerp(target, 1.0 - exp(-3.0 * delta))
	for i in _bodies.size():
		_stroke(i, t)
	for wing in _manta_wings:
		wing.rotation.z = signf(wing.position.x) * sin(t * 1.6) * 0.42
	for flipper in _turtle_flippers:
		var side := signf(flipper.position.x)
		var front := flipper.position.z < 0.0
		var sweep := t * (1.3 if front else 2.0)
		var reach := 0.42 if front else 0.21
		flipper.rotation = Vector3(0.0, side * sin(sweep) * reach, side * cos(sweep) * 0.24)
	for i in _echoes.size():
		_echoes[i].scale = Vector3.ONE * (1.0 + 0.12 * sin(t * 1.8 + i * PI))
	for k in _schools.size():
		var w := t * (0.16 + float(k) * 0.05) + float(k) * 2.1
		var school := _schools[k]
		var radius := 8.0 + float(k) * 3.0
		school.position = Vector3(sin(w) * radius, -4.5 + k * 6.5 + sin(w * 2.0), -56.0 + cos(w) * 0.5)
		var ahead := Vector3(radius * cos(w), 2.0 * cos(2.0 * w), -0.5 * sin(w))
		school.basis = Basis.looking_at(ahead, Vector3.UP)
	for one in _school_fish:
		var ph: float = one.get_meta("phase")
		one.rotation.y = PI * 0.5 + sin(t * 4.0 + ph) * 0.15
