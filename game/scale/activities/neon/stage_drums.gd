extends Node3D
## Custom 3D concert stage drum kit and reactive light show for Site 0.
## Each drum pad has its own sculpted instrument, articulated drumstick,
## overhead moving-head spotlight cone, and rear LED equalizer zone.

const Controls = preload("res://game/controls.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const KIT = preload("res://assets/props/minigames/neon_drums.glb")
const ATTRACT_KIT = preload("res://assets/props/rebuild/neon_drums.glb")
const MIC = preload("res://assets/props/rebuild/neon_stage_mic.glb")
const Trials = preload("res://game/scale/activities/neon/trials.gd")

# Node names are relative to the same authored rig on both stages.
const HEADS := ["KickShell", "SnareShell", "FloorTomShell", "CrashCymbal"]
const STICKS := ["KickBeater", "SnareStick", "TomStick", "CrashStick"]
const TAGS := [Vector3(-1.62, 0.78, 1.6), Vector3(1.03, 1.12, 1.85),
	Vector3(2.54, 1.54, 1.02), Vector3(2.09, 3.12, 0.32)]
const DEPTHS := [1.47, 0.42, 1.09]
const RAIL_Z := 2.39
const RAIL_WIDTH := 0.52
const WINDUP := 0.09

const EQ_SHADER := """
shader_type spatial;
render_mode unshaded, fog_disabled;
uniform vec4 pads;
uniform float energy;
uniform float phase;
uniform bool low_quality;

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float cols = low_quality ? 16.0 : 24.0;
	vec2 grid = uv * vec2(cols, 10.0);
	vec2 cell = floor(grid);
	vec2 f = abs(fract(grid) - 0.5);
	float tile = 1.0 - smoothstep(0.34, 0.46, max(f.x, f.y));
	float zone = floor(uv.x * 4.0);
	float drive = pads.x;
	vec3 tint = vec3(0.22, 0.96, 1.0);
	if (zone > 2.5) {
		drive = pads.w;
		tint = vec3(0.35, 1.0, 0.74);
	} else if (zone > 1.5) {
		drive = pads.z;
		tint = vec3(1.0, 0.27, 0.60);
	} else if (zone > 0.5) {
		drive = pads.y;
		tint = vec3(1.0, 0.82, 0.36);
	}
	float wave = 0.5 + 0.5 * sin(cell.x * 0.72 + phase * 2.2);
	float bar_h = 1.3 + energy * 4.2 + drive * 4.6 + wave * (0.9 + energy * 1.4);
	float lit = smoothstep(cell.y - 0.35, cell.y + 0.35, bar_h);
	vec3 base_col = vec3(0.03, 0.05, 0.12);
	vec3 cap_tint = mix(tint, vec3(1.0, 0.93, 0.68), smoothstep(6.0, 9.5, cell.y));
	float level = mix(0.10, 0.95, lit);
	vec3 linear = base_col + cap_tint * level * tile * (0.45 + 0.55 * max(drive, energy));
	ALBEDO = OUTPUT_IS_SRGB ? pow(max(linear, vec3(0.0)), vec3(0.4545)) : linear;
}
"""

var _stage
var _low := false
var _quiet := false
var _pad_colors: Array[Color] = []
var _pad_heads: Array[Node3D] = []
var _rim_mats: Array[StandardMaterial3D] = []
var _sticks: Array[Node3D] = []
var _beams: Array[Node3D] = []
var _beam_mats: Array[StandardMaterial3D] = []
var _eq_mat := ShaderMaterial.new()
var _seq_gems: Array[MeshInstance3D] = []
var _seq_mats: Array[StandardMaterial3D] = []
var _arch_mat: StandardMaterial3D
var _kit: Node3D
var _stick_rest: Array[Transform3D] = []
var _targets: Array[Vector3] = []
var _footboard: Node3D
var _strap: Node3D
var _ride: Node3D
var _rack: Array[Node3D] = []
var _hit_at := PackedFloat64Array([-2.0, -2.0, -2.0, -2.0])
var _last_glow := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _last_event := 0
var _last_misses := 0
var _was_won := false


const WING_AT := Vector3(3.9, -2.4, 1.2)
const WING_TURN := 0.35

func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_low = low
	_quiet = reduced
	_pad_colors = [stage.CYAN, stage.GOLD, stage.MAGENTA, stage.MINT]
	# The mapped origin is already on the riser. The standalone riser is 0.24 high.
	var lift := Vector3.ZERO if stage.mapped else Vector3.UP * 0.24
	stage.aim_camera(Vector3(0, 5.05, 9.55) + lift, Vector3(0, 1.68, 0.45) + lift)
	if stage.mapped:
		_hide_baked_drums(stage.live_room)
		_hang_wing()
	else:
		_build_deck()
		Props.place(self, MIC, Vector3(3.98, 0.24, -1.0), 0.45)
	_kit = Props.place(self, KIT, lift)
	_build_drums()
	_build_truss_and_wall()
	_build_sequence_rail()
	present(trial, 0.0, 0.0)


func _hide_baked_drums(room: Node3D) -> void:
	# fabrication.mount_batch appends the original GLB's material resources
	# to TheBandstand. Match by identity so the mic, guitars and riser stay put.
	var stand := room.find_child("TheBandstand", true, false) as MeshInstance3D
	if not stand:
		return
	var model := ATTRACT_KIT.instantiate()
	var drums := model as MeshInstance3D
	if not drums:
		drums = model.find_child("Drums", true, false) as MeshInstance3D
	var materials: Array[Material] = []
	for i in drums.mesh.get_surface_count():
		materials.append(drums.mesh.surface_get_material(i))
	model.free()
	var hidden := ShaderMaterial.new()
	hidden.shader = Shader.new()
	hidden.shader.code = "shader_type spatial; void fragment() { discard; }"
	var restore := {}
	for i in stand.mesh.get_surface_count():
		if stand.mesh.surface_get_material(i) in materials:
			restore[i] = stand.get_surface_override_material(i)
			stand.set_surface_override_material(i, hidden)
	tree_exiting.connect(func() -> void:
		if is_instance_valid(stand):
			for i in restore:
				stand.set_surface_override_material(i, restore[i])
	, CONNECT_ONE_SHOT)


## In the hall the way out stands right beside the stage and its lettering filled
## the edge of the picture. A drape hangs between them while the game is on.
func _hang_wing() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var folds := 88
	var points: Array[Vector3] = []
	for i in folds + 1:
		var u := float(i) / folds
		points.append(Vector3(u * 6.4, 0.0, 0.14 * sin(u * TAU * 11.0)))
	for i in folds:
		for corner: Vector2i in [Vector2i(i, 0), Vector2i(i, 1), Vector2i(i + 1, 1), Vector2i(i, 0), Vector2i(i + 1, 1), Vector2i(i + 1, 0)]:
			tool.add_vertex(points[corner.x] + Vector3.UP * 9.0 * corner.y)
	tool.generate_normals()
	var velvet := StandardMaterial3D.new()
	velvet.albedo_color = Color("4a1240")
	velvet.roughness = 0.85
	velvet.cull_mode = BaseMaterial3D.CULL_DISABLED
	var drape: MeshInstance3D = _stage.solid(self, tool.commit(), WING_AT, velvet)
	drape.name = "Wing"
	drape.rotation.y = WING_TURN


func _build_deck() -> void:
	var deck_mat: StandardMaterial3D = _stage.paint(_stage.SLATE, false, 0.32, 0.42)
	var trim_cyan: StandardMaterial3D = _stage.paint(_stage.CYAN, true)
	var trim_mag: StandardMaterial3D = _stage.paint(_stage.MAGENTA, true)
	# Main tiered concert stage platform and riser.
	_stage.box(self, Vector3(13.2, 0.44, 8.2), Vector3(0.0, -0.22, -0.2), deck_mat)
	_stage.box(self, Vector3(9.6, 0.24, 4.6), Vector3(0.0, 0.12, 0.4), _stage.paint(_stage.METAL, false, 0.36, 0.36))
	_stage.box(self, Vector3(13.2, 0.06, 0.08), Vector3(0.0, 0.02, 3.92), trim_cyan)
	_stage.box(self, Vector3(9.6, 0.05, 0.07), Vector3(0.0, 0.25, 2.72), trim_mag)
	# Flanking concert speaker stacks for depth framing.
	if not _low:
		var cab_mat: StandardMaterial3D = _stage.paint(Color("141b30"), false, 0.25, 0.55)
		var cone_mat: StandardMaterial3D = _stage.paint(Color("222f52"), false, 0.30, 0.35)
		for side: float in [-1.0, 1.0]:
			var sx: float = side * 5.65
			_stage.box(self, Vector3(1.5, 3.2, 1.3), Vector3(sx, 1.6, -1.6), cab_mat)
			for row in 2:
				var ring_m: MeshInstance3D = _stage.ring(self, 0.44, 0.06, Vector3(sx, 0.92 + row * 1.28, -0.93), trim_cyan if side < 0.0 else trim_mag, 22)
				ring_m.rotation.x = PI * 0.5
				var cone: MeshInstance3D = _stage.cyl(self, 0.36, 0.24, 0.14, Vector3(sx, 0.92 + row * 1.28, -0.98), cone_mat, 16)
				cone.rotation.x = PI * 0.5


func _build_truss_and_wall() -> void:
	var steel: StandardMaterial3D = _stage.paint(_stage.METAL, false, 0.65, 0.28)
	var wall_z := -2.12 if _stage.mapped else -3.41
	var width := 7.64 if _stage.mapped else 9.9
	var rig_y := 6.6 if _stage.mapped else 5.45
	if not _stage.mapped:
		for side: float in [-1.0, 1.0]:
			_stage.box(self, Vector3(0.28, 5.6, 0.28), Vector3(side * 5.65, 2.75, -1.25), steel)
		var frame: MeshInstance3D = _stage.box(self, Vector3(10.4, 4.1, 0.24),
			Vector3(0.0, 2.65, wall_z - 0.14), _stage.paint(_stage.DEEP, false, 0.3, 0.5))
		frame.name = "WallFrame"
		_stage.box(self, Vector3(11.6, 0.24, 0.28), Vector3(0, rig_y, -1.25), steel)
	_arch_mat = _stage.unique_paint(Color("263960"), true)
	_stage.box(self, Vector3(width, 0.075, 0.065), Vector3(0, 4.56, wall_z + 0.04), _arch_mat)
	_eq_mat.shader = Shader.new()
	_eq_mat.shader.code = EQ_SHADER
	_eq_mat.set_shader_parameter("low_quality", _low)
	var quad := QuadMesh.new()
	quad.size = Vector2(width, 3.65)
	_stage.solid(self, quad, Vector3(0, 2.65, wall_z), _eq_mat)
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = Vector3((float(i) - 1.5) * 2.06, rig_y - 0.26, -1.25)
		add_child(pivot)
		_stage.box(pivot, Vector3(0.46, 0.28, 0.42), Vector3.ZERO, steel)
		var lens_mat: StandardMaterial3D = _stage.paint(_pad_colors[i], true)
		_stage.cyl(pivot, 0.14, 0.14, 0.08, Vector3(0, -0.15, 0), lens_mat, 14)
		var beam_mat: StandardMaterial3D = _stage.glow_mat(_pad_colors[i], 0.06)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.14
		cone.bottom_radius = 0.94
		cone.height = pivot.position.distance_to(_targets[i]) - 0.19
		cone.radial_segments = 14 if _low else 22
		cone.rings = 1
		_stage.solid(pivot, cone, Vector3.DOWN * (0.19 + cone.height * 0.5), beam_mat)
		_beams.append(pivot)
		_beam_mats.append(beam_mat)


func _build_drums() -> void:
	_footboard = _kit.find_child("Footboard", true, false) as Node3D
	_strap = _kit.find_child("PedalStrap", true, false) as Node3D
	_ride = _kit.find_child("RideCymbal", true, false) as Node3D
	for name_ in ["RackTom1Shell", "RackTom2Shell"]:
		_rack.append(_kit.find_child(name_, true, false) as Node3D)
	for i in 4:
		var head := _kit.find_child(HEADS[i], true, false) as MeshInstance3D
		var stick := _kit.find_child(STICKS[i], true, false) as Node3D
		var notes := head.find_child("*Notes", true, false) as MeshInstance3D
		var rim: StandardMaterial3D = _stage.unique_paint(_pad_colors[i], true)
		rim.emission_enabled = true
		notes.material_override = rim
		_pad_heads.append(head)
		_sticks.append(stick)
		_stick_rest.append(stick.transform)
		_rim_mats.append(rim)
		var mount := head.get_parent() as Node3D
		var spot := Vector3(0, -0.14, 0.72846) if i == 3 else Vector3.ZERO
		_targets.append(_kit.transform * (mount.transform * spot))
		var key: Label3D = _stage.tag(_kit, Trials.PAD_KEYS[i], TAGS[i], 0.43, _pad_colors[i])
		Controls.sign_key(key, Trials.PAD_KEYS[i])
		var title: Label3D = _stage.tag(_kit, Trials.PAD_NAMES[i], TAGS[i] + Vector3.DOWN * 0.29, 0.20, _stage.IVORY)
		if i == 3:
			# These two hang before the wall of lights, not before a dark drum.
			key.outline_size = 34
			title.outline_size = 44


func _build_sequence_rail() -> void:
	# Fit between the mapped wedge monitors and in front of the pedal heel.
	var rail := Node3D.new()
	rail.position = Vector3(0, 0, RAIL_Z)
	rail.scale.x = RAIL_WIDTH
	_kit.add_child(rail)
	_stage.cabinet(rail, "SequenceRail", Vector3.ZERO)
	for i in 8:
		var mat: StandardMaterial3D = _stage.unique_paint(Color("222d4a"), true)
		var gem: MeshInstance3D = _stage.box(rail, Vector3(0.56, 0.065, 0.18),
			Vector3(0, 0.333, 0), mat)
		_seq_gems.append(gem)
		_seq_mats.append(mat)


func _strike_age(trial: Trials, i: int) -> float:
	# Glow can stay high after a win or be renewed by a rapid second stroke.
	# Record the actual edge; never drive mechanical travel from brightness.
	if trial.age == 0.0 and trial.pad_hit_kind[i] == 0:
		_hit_at[i] = -2.0
	elif (trial.pad_glow[i] > _last_glow[i] or (trial.won and not _was_won)
			or (trial.last_hit_pad == i and (trial.event_pulse != _last_event or trial.misses != _last_misses))):
		_hit_at[i] = trial.age
	_last_glow[i] = trial.pad_glow[i]
	return trial.age - _hit_at[i]


func _animate_pad(trial: Trials, i: int) -> void:
	var t := _strike_age(trial, i)
	var amount := 0.32 if _quiet else 1.0
	# The demo has a known downbeat. A live input lands on its audio frame.
	var lift := 1.0
	if t < 0.36:
		var elapsed := maxf(0.0, t - 0.018)
		lift = 1.0 - exp(-15.0 * elapsed) * cos(27.0 * elapsed)
	elif trial.drum_phase == Trials.DrumPhase.DEMO and trial.drum_timer < WINDUP:
		var seq := trial.current_pattern()
		if trial.drum_step < seq.size() and seq[trial.drum_step] == i:
			lift = smoothstep(0.0, WINDUP, maxf(0.0, trial.drum_timer))
	var stick := _sticks[i]
	var rest := _stick_rest[i]
	var pitch := rest.basis.get_euler().x
	stick.basis = rest.basis * Basis(Vector3.RIGHT, pitch * (lift * amount - 1.0))
	var head := _pad_heads[i]
	if i == 3:
		# First deflection is away from the tip. Both plates rotate at their
		# felt washers, leaving the stands, spindles and stick grips stationary.
		var sway := 0.0
		if not _quiet and t < 1.25:
			sway = 0.16 * exp(-4.7 * t) * sin(31.0 * t)
		head.rotation = Vector3(sway, 0, -0.31 * sway)
		_ride.rotation = Vector3(-0.42 * sway, 0, 0.22 * sway)
		return
	var pulse := amount * exp(-18.0 * t) * cos(36.0 * t) if t < 0.32 else 0.0
	if i == 0:
		# Compress toward the fixed front patch. Never change the kick radius.
		head.scale.y = 1.0 - 0.018 * pulse
		# A mechanical stop limits the board independently of the mallet rebound.
		_footboard.rotation.x = 0.045 + 0.175 * minf(lift, 1.0) * amount
		var toe := _footboard.transform * Vector3(0, 0.024, -0.54)
		var span := toe - _strap.position
		_strap.rotation.x = atan2(-span.z, -span.y)
		_strap.scale.y = span.length() / 0.18
		return
	# Move the grip with the skin, keeping the lower hoop seated in its cradle.
	var travel := 0.038 * pulse
	head.scale.y = 1.0 - travel / DEPTHS[i]
	head.position.y = -travel
	stick.position.y = rest.origin.y - travel
	if i == 2:
		for rack in _rack:
			rack.scale.y = 1.0 - 0.023 * pulse
			rack.position.y = -0.586 * 0.023 * pulse


func present(trial: Trials, clock: float, _delta: float) -> void:
	_eq_mat.set_shader_parameter("pads", Vector4(trial.pad_glow[0], trial.pad_glow[1], trial.pad_glow[2], trial.pad_glow[3]))
	_eq_mat.set_shader_parameter("energy", trial.show_energy)
	_eq_mat.set_shader_parameter("phase", 0.0 if _quiet else clock)
	_arch_mat.albedo_color = Color("24365c").lerp(_stage.GOLD, trial.show_energy)
	for i in 4:
		var g := trial.pad_glow[i]
		var wrong := trial.pad_hit_kind[i] < 0 and g > 0.05
		var base_col := _pad_colors[i]
		var active_col: Color = _stage.AMBER if wrong else base_col
		_animate_pad(trial, i)
		_rim_mats[i].albedo_color = base_col.darkened(0.24).lerp(active_col.lightened(0.54), g)
		_rim_mats[i].emission = active_col * (g * 0.6)
		# Aim along local -Y. Keep each cone on its own target until the encore.
		var beam_alpha := 0.05 + g * (0.14 if _quiet else 0.24) + trial.show_energy * 0.10
		if trial.won:
			beam_alpha = 0.15 if _quiet else 0.24
		_beam_mats[i].albedo_color = Color(active_col.r, active_col.g, active_col.b, clampf(beam_alpha, 0.04, 0.45))
		var beam := _beams[i]
		var target := _targets[i]
		if trial.won and not _quiet:
			target.x += (float(i) - 1.5) * 0.72 + 0.27 * sin(clock * 1.4 + float(i))
		var direction := beam.position.direction_to(target)
		beam.basis = Basis.looking_at(direction, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	_last_event = trial.event_pulse
	_last_misses = trial.misses
	_was_won = trial.won
	# Update front beat-sequence rail.
	var seq: Array = trial.current_pattern()
	var count := seq.size()
	var start_x := -0.5 * float(count - 1) * 0.80
	for i in 8:
		var visible_gem := i < count
		_seq_gems[i].visible = visible_gem
		if not visible_gem:
			continue
		_seq_gems[i].position.x = start_x + float(i) * 0.80
		var beat_pad: int = seq[i]
		var col := Color("202c48")
		if trial.won:
			col = _stage.MINT
		elif trial.drum_phase == Trials.DrumPhase.DEMO:
			if i < trial.drum_step:
				col = _pad_colors[beat_pad]
			else:
				col = Color("1f2b46")
		elif trial.drum_phase == Trials.DrumPhase.PLAY:
			if i < trial.drum_step:
				col = _stage.MINT
			elif i == trial.drum_step:
				col = _stage.IVORY
			else:
				col = Color("253456")
		_seq_mats[i].albedo_color = col
