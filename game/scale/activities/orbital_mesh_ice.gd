extends Node3D
## Drop-in Ice Belt renderer for orrery_space.gd's Glider. Trials owns all motion
## and scoring. The imported meshes are already in camera units facing -Z.
const Trials = preload("res://game/scale/orrery_trials.gd")
const ART = preload("res://assets/props/minigames/orbital_ice.glb")
const KEEL := Vector3(0, -1.28, -6.9)
const ALIGNMENT := 1.05
const BELT_LENGTH := 42.0
const GATE_TAIL := 4.0

# The same view-space reflection lights cut facets on both the ring and
# the instanced comets. Only the ice is transparent, never the brass trim.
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

const TARGET_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform float strength;
void fragment() {
	vec2 p = (UV-0.5)*4.6;
	float radius = length(p);
	float edge = abs(radius-1.74);
	float aa = min(fwidth(radius),0.095);
	float stroke = 1.0-smoothstep(0.012,0.028+aa,edge);
	float halo = 0.59*exp(-edge*8.5);
	float axis = min(abs(p.x),abs(p.y));
	float marks = (1.0-smoothstep(0.0,0.028+aa,axis))
		* (1.0-smoothstep(0.084,0.11+aa,abs(radius-1.94)));
	vec3 gold = vec3(1.0,0.52,0.045);
	ALBEDO = (OUTPUT_IS_SRGB ? sqrt(gold) : gold) * 1.48;
	ALPHA = min(1.0,halo+stroke+marks)*strength;
}
"""

const PLASMA_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform vec3 tint : source_color;
uniform float flow;
varying float tail;
void vertex() {
	// Each imported plume has its own centre but shares the same nozzle plane.
	tail = clamp(VERTEX.z/0.31,0.0,1.0);
	VERTEX.z *= 3.6;
	VERTEX.x += (VERTEX.x-sign(VERTEX.x)*0.34)*tail*0.72;
	VERTEX.y *= 1.0+tail*0.72;
}
void fragment() {
	float core = 1.0-smoothstep(0.04,0.52,tail);
	float ripple = 0.84+0.16*cos(tail*23.0-flow);
	vec3 plasma = mix(tint,vec3(0.81,0.97,1.0),core);
	ALBEDO = plasma*(1.28+0.34*core);
	ALPHA = ripple*(1.0-smoothstep(0.32,1.0,tail));
}
"""

# The trial accepts the keel even when a wing extends past the 1.1175 bore.
# Clear only the intersecting arc, in gate-local units, including on misses.
# After crossing, a radial wave consumes the old ring behind the ship.
const GATE_SHADER := """
shader_type spatial;
uniform vec3 enamel : source_color;
uniform float metal;
uniform bool lamp;
uniform vec2 keel;
uniform float charge;
varying vec3 local_pos;

void vertex() {
    local_pos = VERTEX;
}

void fragment() {
    float dz = abs(local_pos.z - keel.y - 0.19);
    float clear_radius = 1.045 * (1.0 - smoothstep(1.35, 2.65, dz));
    float gap = length(local_pos.xy - vec2(keel.x, 0.0)) - clear_radius;
    float wave = 1.02 + 0.68 * smoothstep(0.9, 4.0, -keel.y);
    float edge = min(gap, length(local_pos.xy) - wave);
    if (edge < 0.0) { discard; }
    vec3 cyan = vec3(0.18, 0.98, 1.0);
    vec3 amber = vec3(1.0, 0.45, 0.055);
    vec3 signal_color = charge > 0.0 ? cyan : amber;
    vec3 paint = lamp ? signal_color : enamel;
    float pulse = max(0.0, charge - 1.0);
    float flash = 1.0 - smoothstep(0.0, 0.052, edge);
    ALBEDO = paint;
    ROUGHNESS = 0.26;
    METALLIC = metal;
    EMISSION = paint * (lamp ? 1.16 : 0.42) + signal_color * (pulse + flash);
    // ICE_FACETS
}
"""

var _keel: Node3D
var _craft: MeshInstance3D
var _jets: MeshInstance3D
var _glows: Array[ShaderMaterial] = []
var _stones: Array[Node3D] = []
var _halo: Node3D
var _gate: MeshInstance3D
var _past: MeshInstance3D
var _gate_x := 0.0
var _last_score := 0
var _crossings := 0
var _passed := false
var _rails: MultiMesh
var _rocks: Array[MultiMesh] = []
var _field: Array[Transform3D] = []
var _axes: Array[Vector3] = []
var _last_shift := -1.0
var _rivals: Array[MeshInstance3D] = []
var _trails: Array[MeshInstance3D] = []
var _streaks: MultiMesh
var _target := ShaderMaterial.new()
var _plasma := Shader.new()
var _streams: Array[ShaderMaterial] = []


func setup(scene, low: bool) -> void:
	_keel = ART.instantiate() as Node3D
	add_child(_keel)
	for part in _keel.find_children("*", "MeshInstance3D", true, false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_craft = _keel.find_child("Skiff", true, false) as MeshInstance3D
	_jets = _keel.find_child("TwinPlumes", true, false) as MeshInstance3D
	_jets.reparent(_craft, false)
	_plasma.code = PLASMA_SHADER
	_ignite(_jets, Color("37dcff"))
	_build_pack(scene, low)
	for side in [-1.0, 1.0]:
		var nozzle := Vector3(side * 0.34, 0.20, 0.74)
		_glows.append(scene.glow(_craft, nozzle, 0.74, Color("75fbff"), 0.25, 0.7))
	_halo = _keel.find_child("ShieldHalo", true, false) as Node3D
	for i in 3:
		_stones.append(_keel.find_child("Shield%d" % (i + 1), true, false) as Node3D)

	_gate = _keel.find_child("IceGate", true, false) as MeshInstance3D
	_gate.reparent(self, false)
	_past = MeshInstance3D.new()
	_past.mesh = _gate.mesh
	_past.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_past.hide()
	add_child(_past)
	var shader := Shader.new()
	shader.code = GATE_SHADER
	var glass := Shader.new()
	glass.code = GATE_SHADER.replace("// ICE_FACETS", FROST)
	_target.shader = Shader.new()
	_target.shader.code = TARGET_SHADER
	var dial := QuadMesh.new()
	dial.size = Vector2.ONE * 4.6
	scene.solid(_gate, dial, Vector3(0, 0, -0.13), _target)
	for i in _gate.mesh.get_surface_count():
		var paint := _gate.mesh.surface_get_material(i) as BaseMaterial3D
		var icy := paint.resource_name in ["Aquamarine", "Hoarfrost", "GlacialBlue"]
		for ring: MeshInstance3D in [_gate, _past]:
			var mat := ShaderMaterial.new()
			mat.shader = glass if icy else shader
			mat.set_shader_parameter(&"enamel", paint.albedo_color)
			mat.set_shader_parameter(&"metal", paint.metallic)
			mat.set_shader_parameter(&"lamp", paint.resource_name.begins_with("GateSignal"))
			ring.set_surface_override_material(i, mat)

	var guide := BoxMesh.new()
	guide.size = Vector3(0.023, 0.015, 1.38)
	guide.material = scene.paint(Color("5ac7e5"), true)
	_rails = _batch(guide, 80)
	_belt(52 if low else 146)


func _ignite(jets: MeshInstance3D, tint: Color) -> void:
	var material := ShaderMaterial.new()
	material.shader = _plasma
	material.set_shader_parameter(&"tint", tint)
	jets.material_override = material
	jets.extra_cull_margin = 1.0
	_streams.append(material)


func _build_pack(scene, low: bool) -> void:
	for ink: Color in [Color("5cffe0"), Color("ff529d"), Color("ffbd41")]:
		var glider: MeshInstance3D = scene.solid(self, _craft.mesh, Vector3.ZERO, null)
		glider.scale = Vector3.ONE * 0.78
		var paint := StandardMaterial3D.new()
		paint.albedo_color = ink
		paint.emission_enabled = true
		paint.emission = ink
		paint.emission_energy_multiplier = 0.75
		for i in glider.mesh.get_surface_count():
			if glider.mesh.surface_get_material(i).resource_name in ["Porcelain", "Peacock", "Hoarfrost", "Ion"]:
				glider.set_surface_override_material(i, paint)
		_rivals.append(glider)
		var trail: MeshInstance3D = scene.solid(glider, _jets.mesh, _jets.position, null)
		_ignite(trail, ink)
		_trails.append(trail)
		if not low:
			for side: float in [-1.0, 1.0]:
				scene.glow(glider, _jets.position + Vector3.RIGHT * side * 0.34, 0.54, ink, 0.08, 0.5)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.018, 0.018, 1)
	streak.material = scene.paint(Color("b8faff"), true)
	_streaks = _batch(streak, 12 if low else 28)


func _batch(mesh: Mesh, count: int, material: Material = null) -> MultiMesh:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.mesh = mesh
	data.instance_count = count
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = data
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return data


func _belt(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 58303
	var crystal := ShaderMaterial.new()
	crystal.shader = Shader.new()
	crystal.shader.code = COMET_SHADER
	for i in 3:
		var model := _keel.find_child("Comet%d" % (i + 1), true, false) as MeshInstance3D
		_rocks.append(_batch(model.mesh, ceili(float(count - i) / 3.0), crystal))
		model.free()
	# The largest generated crystal fits in a 1.25-unit sphere. Reserve its
	# whole swept volume, including across the wrap, before it starts rolling.
	var radii: Array[float] = []
	for i in count:
		var size := rng.randf_range(0.2, 1.34)
		var radius := size * 1.25
		var point := Vector3.ZERO
		var clear := false
		for attempt in 48:
			var inner := maxf(5.7, Trials.LANE_WIDTH + 1.67 + radius + 0.05)
			var x := rng.randf_range(inner, 21.0) * (-1.0 if i % 2 else 1.0)
			point = Vector3(x, rng.randf_range(-4.4, 1.2) - 0.13 * x, rng.randf() * BELT_LENGTH)
			clear = true
			for j in _field.size():
				var offset := point - _field[j].origin
				offset.z = minf(absf(offset.z), BELT_LENGTH - absf(offset.z))
				if offset.length() < radius + radii[j]:
					clear = false
					break
			if clear:
				break
		if not clear:
			continue
		radii.append(radius)
		var shape := Vector3(0.55, 1.0, 0.69) * size
		var tilt := Basis(Vector3.FORWARD, rng.randf_range(0.0, TAU))
		_field.append(Transform3D(tilt * Basis.from_scale(shape), point))
		_axes.append(Vector3(rng.randf_range(-1, 1), 0.6, rng.randf_range(-1, 1)).normalized())
	for i in 3:
		_rocks[i].visible_instance_count = ceili(float(_field.size() - i) / 3.0)


func present(trial: Trials, reduced: bool) -> void:
	_keel.position = KEEL + Vector3.RIGHT * trial.ship_x
	# Trial.bank is already damped. Keep the roll bounded at full lock and
	# the halo level, with no smoothing delay on the scored keel position.
	_craft.rotation.z = trial.bank * (0.25 if reduced else 0.62)
	_craft.rotation.y = trial.bank * (0.12 if reduced else 0.24)
	var boost := trial.speed / 62.0 + trial.surge * 1.2
	var flare := 0.0 if reduced else absf(trial.bank) * 0.38
	_jets.scale.z = 0.15 if trial.crashed else 0.74 + boost * 0.68 + flare
	if not reduced:
		for stream in _streams:
			stream.set_shader_parameter(&"flow", trial.distance * 0.47)
	for glow in _glows:
		glow.set_shader_parameter(&"gain", 0.22 if trial.crashed else 0.64 + boost * 0.73 + flare)
	_halo.visible = trial.won and trial.shields > 0
	for i in _stones.size():
		_stones[i].visible = _halo.visible and i < trial.shields
	_present_gates(trial, reduced)
	_present_pack(trial, reduced)
	_stream(trial, reduced)


# Compress the distant stretch so the next gate is readable against the
# planet. At the keel the derivative is one, preserving the scoring plane.
func _perspective(d: float) -> float:
	return d / (1.0 + maxf(d, 0.0) / 55.0)


func _present_pack(trial: Trials, reduced: bool) -> void:
	for i in _rivals.size():
		var gap := trial.rival_distance[i] - trial.distance
		var racer := _rivals[i]
		racer.visible = gap > -4.0
		racer.scale = Vector3.ONE * (0.78 * maxf(0.001, smoothstep(-4.0, -1.4, gap)))
		var to_gate := trial.depth - gap
		var lane_x := _gate_x
		# The player may already be targeting the next arch while a rival
		# is still clearing the old one. Keep its line continuous across it.
		if _crossings > 0 and to_gate > Trials.GATE_DEPTH * 0.5:
			to_gate -= Trials.GATE_DEPTH
			lane_x = _past.position.x
		var gather := 1.0 - smoothstep(2.0, 25.0, absf(to_gate))
		var line := (i - 1) * 2.38 + 0.38 * sin(trial.rival_distance[i] * 0.13 + i)
		var gate_x := lane_x + (i - 1) * 0.32
		var x := lerpf(line, gate_x, gather)
		var rise := lerpf(0.88 + 0.32 * (i % 2), 0.0, gather)
		# Fan out above the keel before the racing lines converge at a ring.
		# The centre pilot takes the high lane. Trails inherit the glider pose.
		var passing := (1.0 - smoothstep(2.4, 8.0, absf(gap))) * (1.0 - smoothstep(2.4, 4.5, absf(x - trial.ship_x)))
		x += (i - 1) * passing * 1.12
		rise += passing * (2.15 if i == 1 else 1.38)
		racer.position = KEEL + Vector3(x, rise, -_perspective(gap))
		racer.rotation.z = (line - gate_x) * gather * (1.0 - gather) * (0.09 if reduced else 0.28)
		_trails[i].scale.z = 1.0 + trial.rival_speed[i] * 0.035
	if reduced:
		_streaks.visible_instance_count = 0
		return
	for i in _streaks.instance_count:
		var z := -2.0 - fposmod(float(i) * 11.7 - trial.distance, 35.0)
		var side := 1.0 if i % 2 else -1.0
		var at := Vector3(side * (4.45 + (i % 7) * 0.45), -1.7 + (i % 5) * 0.85, z)
		var size := Vector3(1.0, 1.0, 0.08 + trial.speed * 0.008 + trial.surge * 2.8)
		_streaks.set_instance_transform(i, Transform3D(Basis.from_scale(size), at))


func _present_gates(trial: Trials, reduced: bool) -> void:
	var crossings := trial.score + trial.misses
	if crossings > _crossings:
		_past.position.x = _gate_x
		_passed = trial.score > _last_score
	_crossings = crossings
	_last_score = trial.score
	_gate_x = trial.next_lane() * Trials.LANE_WIDTH
	_gate.visible = not trial.crashed
	var behind := Trials.GATE_DEPTH - trial.depth
	_past.visible = _gate.visible and crossings > 0 and behind < GATE_TAIL
	if _gate.visible:
		# The targeting reticle belongs to the approaching ring alone. Fade
		# it before the existing clearance cutout opens around the cockpit.
		_target.set_shader_parameter(&"strength", smoothstep(2.8, 7.0, trial.depth))
		var aligned := absf(trial.ship_x - _gate_x) <= ALIGNMENT
		_draw_gate(_gate, _gate_x, _perspective(trial.depth), trial.ship_x, float(aligned))
	if _past.visible:
		var pulse := 0.24 if reduced else 0.92 * (1.0 - smoothstep(0.0, GATE_TAIL, behind))
		_draw_gate(_past, _past.position.x, -behind, trial.ship_x, 1.0 + pulse if _passed else 0.0)


func _draw_gate(ring: MeshInstance3D, x: float, depth: float, ship_x: float, charge: float) -> void:
	ring.position = KEEL + Vector3(x, 0, -depth)
	for i in ring.mesh.get_surface_count():
		var mat := ring.get_surface_override_material(i) as ShaderMaterial
		mat.set_shader_parameter(&"keel", Vector2(ship_x - x, depth))
		mat.set_shader_parameter(&"charge", charge)


func _stream(trial: Trials, reduced: bool) -> void:
	var shift := 0.0 if reduced else trial.distance
	if shift != _last_shift:
		_last_shift = shift
		for i in _field.size():
			var pose := _field[i]
			pose.origin.z = -3.0 - fposmod(pose.origin.z - shift, BELT_LENGTH)
			pose.basis = Basis(_axes[i], shift * (0.009 + 0.002 * (i % 7))) * pose.basis
			_rocks[i % 3].set_instance_transform(floori(i / 3.0), pose)
	# Stop each guide just short of the passing bezel. Limit dash length
	# below the 2.2-unit spacing even at the final 62 m/s speed wave.
	var length := minf(2.12, 1.38 * (1.0 + trial.speed / 42.0))
	var drawn := 0
	var rings: Array[MeshInstance3D] = [_gate, _past]
	for i in 20:
		var z := -3.8 - i * 2.2 + fposmod(shift, 2.2)
		for lane in 4:
			var x := (lane - 1.5) * Trials.LANE_WIDTH
			var span := length
			for ring in rings:
				if ring.visible and absf(x - ring.position.x) < 1.7:
					span = minf(span, 2.0 * (absf(z - ring.position.z) - 0.22))
			if span <= 0.01:
				continue
			var basis := Basis.from_scale(Vector3(1, 1, span / 1.38))
			_rails.set_instance_transform(drawn, Transform3D(basis, Vector3(x, -1.77, z)))
			drawn += 1
	_rails.visible_instance_count = drawn

