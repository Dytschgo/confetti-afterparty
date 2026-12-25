extends Node3D
## Glassworks view. The stage keeps its camera, environment and key lights.
## Add to the stage, call setup once, then pass the trial's delta to present.
const Trials = preload("res://game/scale/activities/foundry/trials.gd")
const Props = preload("res://game/scale/activities/room_props.gd")
const MODEL = preload("res://assets/props/minigames/foundry_glassworks.glb")
const BOARD_C := Vector3(-0.45, -0.35, -10.0)
const PITCH := 1.1
const LIP := Vector3(0.65, 0.20, 0)
const TIP := -76.0 * PI / 180.0
const TIP_TIME := 0.15
const FALL_TIME := 0.07

# Imported tubes have normals but no UVs. A moving temperature field in
# mesh space follows the glass through the ladle, sight glass and furnace.
const MOLTEN_SHADER := """
shader_type spatial;
render_mode fog_disabled;
uniform float age;
uniform float energy = 1.0;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 1.45);
	float y = local_pos.y * 8.0 + age * 1.65;
	float x = dot(local_pos.xz, vec2(17.0, 12.0));
	float swirl = sin(y + x + 0.73 * sin(y * 0.69 - x * 1.42));
	float filaments = sin(2.7 * x - 0.77 * y + 1.4 * swirl);
	float temp = 0.51 + 0.23 * swirl + 0.13 * filaments + 0.08 * sin(age * 1.31 + x);
	float core = smoothstep(0.73, 1.07, facing + 0.14 * (temp - 0.5));
	vec3 amber = mix(vec3(0.53, 0.028, 0.002), vec3(1.0, 0.29, 0.012), temp);
	vec3 melt = mix(amber, vec3(1.45, 0.85, 0.34) + vec3(0.36, 0.31, 0.39) * temp, core);
	melt = mix(melt, vec3(0.59, 0.046, 0.003), fresnel);
	float glint = pow(max(dot(n, normalize(vec3(-0.58, 0.26, 0.77))), 0.0), 42.0);
	vec3 radiance = energy * (melt * (0.74 + 0.29 * temp) + vec3(0.42, 0.29, 0.12) * glint);
	ALBEDO = mix(vec3(0.19, 0.028, 0.004), vec3(0.07, 0.012, 0.003), fresnel);
	EMISSION = OUTPUT_IS_SRGB ? pow(radiance, vec3(0.4545)) : radiance;
	ROUGHNESS = 0.22;
	METALLIC = 0.18;
}
"""

# Flow UVs run from N to S or N to E along the carved centreline. A single
# continuous surface avoids both a seam and a double-bright patch at the bend.
const CHANNEL := """
shader_type spatial;
render_mode fog_disabled;
uniform float age;
uniform float guide;
uniform float level;
uniform float heat;
uniform bool backwards;
void fragment() {
	float path = backwards ? 1.0-UV.x : UV.x;
	float edge = abs(UV.y*2.0-1.0);
	float lit = 1.0-smoothstep(level-0.025,level+0.025,path);
	float core = 1.0-smoothstep(0.05,0.78,edge);
	vec3 dark = vec3(0.029,0.009,0.018)*(0.3+0.7*core);
	vec3 warm = vec3(0.75,0.143,0.023)*(0.27+0.73*core);
	float ripple = 0.5 + 0.5 * sin(11.0 * path - age * 2.4 + 2.0 * sin(UV.y * 7.0 + age));
	vec3 glass = mix(vec3(0.93,0.102,0.006),vec3(1.55,0.88,0.39),core);
	glass += vec3(0.21,0.19,0.16) * ripple * core;
	vec3 c = mix(mix(dark,warm,guide),glass*heat,lit);
	ALBEDO = vec3(0.046, 0.012, 0.008);
	ROUGHNESS = mix(0.61, 0.21, lit);
	EMISSION = OUTPUT_IS_SRGB ? pow(c,vec3(0.4545)) : c;
}
"""

var _trial: Trials
var _quiet := false
var _tiles: Array[Node3D] = []
var _goal := PackedInt32Array()
var _phase := PackedFloat32Array()
var _grooves: Array[ShaderMaterial] = []
var _bridges: Array[MeshInstance3D] = []
var _bridge_glass := ShaderMaterial.new()
var _cursor: MeshInstance3D
var _blocked: MeshInstance3D
var _marker: StandardMaterial3D
var _pot: Node3D
var _bearing: Node3D
var _rest: Vector3
var _stream: Node3D
var _inlet: Node3D
var _heart: StandardMaterial3D
var _rays: StandardMaterial3D
var _lamp := OmniLight3D.new()
var _feed_glass := ShaderMaterial.new()
var _feed_clock := 0.0
var _pour_age := 0.0
var _settle := 0.0


func setup(trial: Trials, low: bool, reduced: bool) -> void:
	_trial = trial
	_quiet = reduced
	position = BOARD_C
	var model := Props.place(self, MODEL)
	_pot = model.find_child("PourLadle", true, false) as Node3D
	_rest = _pot.position
	_bearing = model.find_child("Bearing", true, false) as Node3D
	_stream = model.find_child("PourStream", true, false) as Node3D
	_inlet = model.find_child("MouldInlet", true, false) as Node3D
	_cursor = model.find_child("SelectionFrame", true, false) as MeshInstance3D
	_blocked = model.find_child("BlockedFrame", true, false) as MeshInstance3D
	_marker = _local_material(_blocked, Color("ff4f14"))
	_heart = _local_material(model.find_child("SunHeart", true, false), Color("ffb737"))
	_rays = _local_material(model.find_child("SunRays", true, false), Color("ff7319"))
	_lamp.position = _inlet.position + Vector3(0, 0, 1.2)
	_lamp.light_color = Color("ffbe6a")
	_lamp.omni_range = 6.0
	_lamp.omni_attenuation = 1.4
	add_child(_lamp)
	if not low:
		var amber := OmniLight3D.new()
		amber.position = _rest + Vector3(0, 0.3, 0.8)
		amber.light_color = Color("ff9a52")
		amber.light_energy = 1.1
		amber.omni_range = 5.0
		add_child(amber)
	_build_tiles(model)
	_build_spout()
	present(0.0)


func _local_material(part: MeshInstance3D, tint: Color) -> StandardMaterial3D:
	var mat := part.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = tint
	part.material_override = mat
	return mat


func _cell(i: int) -> Vector3:
	return Vector3((i % Trials.COLS - 2) * PITCH, (1 - i / Trials.COLS) * PITCH, 0.05)


func _build_tiles(model: Node3D) -> void:
	var shader := Shader.new()
	shader.code = CHANNEL
	var bridge := model.find_child("GlassBridge", true, false) as MeshInstance3D
	_feed_glass.shader = Shader.new()
	_feed_glass.shader.code = MOLTEN_SHADER
	_bridge_glass.shader = _feed_glass.shader
	(_stream as MeshInstance3D).material_override = _feed_glass
	(_inlet as MeshInstance3D).material_override = _bridge_glass
	for i in Trials.COLS * Trials.ROWS:
		var kind := "Straight" if _trial.kind_at(i) == Trials.Tile.STRAIGHT else "Corner"
		var stone := model.find_child("Tile" + kind, true, false).duplicate() as MeshInstance3D
		var insert := model.find_child("Glass" + kind, true, false).duplicate() as MeshInstance3D
		add_child(stone)
		stone.add_child(insert)
		stone.position = _cell(i)
		_tiles.append(stone)
		_goal.append(_trial.turns[i])
		_phase.append(_trial.turns[i])
		var mat := ShaderMaterial.new()
		mat.shader = shader
		insert.material_override = mat
		_grooves.append(mat)
		var link := bridge.duplicate() as MeshInstance3D
		link.material_override = _bridge_glass
		add_child(link)
		_bridges.append(link)
	# The two junctions are spare library pieces. Trials currently uses two-port tiles.
	for kind in ["Straight", "Corner", "Tee", "Cross"]:
		model.find_child("Tile" + kind, true, false).free()
		model.find_child("Glass" + kind, true, false).free()
	bridge.free()


# The ladle rests 0.42 above the north mouth. Bring the sight glass
# forward of the brass frame and both selection outlines at this junction.
func _build_spout() -> void:
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("754023")
	bronze.metallic = 0.78
	bronze.roughness = 0.31
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc166")
	gold.metallic = 0.75
	gold.roughness = 0.22
	gold.emission_enabled = true
	gold.emission = Color("e57a2a")
	gold.emission_energy_multiplier = 0.22
	var mouth := _cell(0) + Vector3(0, 0.5, 0.24)
	var height := _rest.y - 0.41 - mouth.y
	var crown := mouth + Vector3.UP * (height - 0.14)
	# Flared socket, turned lips and a recessed barrel behind the hot thread.
	_spout_piece(mouth, height, 0.15, 0.12, bronze)
	_spout_piece(crown, 0.14, 0.25, 0.16, bronze)
	_spout_piece(crown + Vector3.UP * 0.105, 0.032, 0.254, 0.25, gold)
	_spout_piece(crown - Vector3.UP * 0.016, 0.033, 0.19, 0.18, gold)
	_spout_piece(mouth, 0.10, 0.155, 0.209, bronze)
	_spout_piece(mouth, 0.028, 0.205, 0.216, gold)
	_spout_piece(mouth + Vector3.UP * 0.09, 0.023, 0.164, 0.172, gold)
	var thread := mouth + Vector3.BACK * 0.176
	_spout_piece(thread, height - 0.085, 0.095, 0.073, _feed_glass)
	_spout_piece(thread - Vector3.UP * 0.084, 0.084, 0.073, 0.012, _feed_glass)


func _spout_piece(base: Vector3, height: float, top: float, bottom: float, mat: Material) -> void:
	var tube := CylinderMesh.new()
	tube.height = height
	tube.top_radius = top
	tube.bottom_radius = bottom
	tube.radial_segments = 28
	tube.rings = 1
	var piece := MeshInstance3D.new()
	piece.mesh = tube
	piece.material_override = mat
	piece.position = base + Vector3.UP * height * 0.5
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)


func _turn_tiles(delta: float) -> void:
	for i in _tiles.size():
		# An unwrapped clockwise phase handles repeat presses and 3 -> 0.
		_goal[i] += posmod(_trial.turns[i] - _goal[i], 4)
		if _quiet or _pour_age >= TIP_TIME:
			_phase[i] = _goal[i]
		else:
			_phase[i] = move_toward(_phase[i], _goal[i], delta * 8.0)
		var whole := floorf(_phase[i])
		var angle := whole + smoothstep(0.0, 1.0, _phase[i] - whole)
		_tiles[i].rotation.z = -angle * PI * 0.5


func _pour(delta: float) -> float:
	if _trial.flow < 0.0:
		_pour_age = 0.0
	else:
		_pour_age += delta
	# Even a closed first tile enters cooling on the first tick. Let that
	# short failed pour reach the rim before retracting the ladle.
	var released := 0.0
	if _trial.cooling > 0.0:
		released = minf(Trials.COOL_TIME - _trial.cooling, maxf(0.0, _pour_age - 0.32))
	elif _trial.won:
		released = _settle
	var tip := smoothstep(0.0, TIP_TIME, _pour_age)
	tip *= 1.0 - smoothstep(FALL_TIME, FALL_TIME + 0.24, released)
	_pot.rotation.z = TIP * tip
	# Slide the bearing on its rail so the fully tipped lip is directly above N.
	_pot.position = _rest - Vector3.RIGHT * LIP.rotated(Vector3.BACK, TIP).x * tip
	_bearing.position = _pot.position
	var start := _pot.transform * LIP
	var end := _cell(0) + Vector3(0, 0.5, 0.43)
	var head := smoothstep(TIP_TIME, TIP_TIME + FALL_TIME, _pour_age)
	var tail := smoothstep(0.0, FALL_TIME, released)
	_stream.visible = head > tail
	if _stream.visible:
		var drop := end - start
		var axis := Vector3.DOWN.cross(drop).normalized()
		_stream.position = start.lerp(end, tail)
		_stream.basis = Basis(axis, Vector3.DOWN.angle_to(drop))
		_stream.scale = Vector3(1, drop.length() * (head - tail), 1)
	# Catch up to the trial before even the shortest successful path ends.
	return minf(_trial.flow, maxf(0.0, _pour_age - TIP_TIME - FALL_TIME) * Trials.FLOW_RATE * 1.18)


func _show_path(flow: float) -> void:
	var g := _trial
	var heat := 1.0
	if g.cooling > 0.0:
		heat = lerpf(0.16, 1.0, g.cooling / Trials.COOL_TIME)
	_bridge_glass.set_shader_parameter("energy", heat)
	for i in _tiles.size():
		var k := g.channel.find(i)
		var glass := _grooves[i]
		var guide := 0.0
		var amount := -0.03
		var link := _bridges[i]
		link.visible = false
		if k >= 0:
			guide = 0.88 if g.open else 0.49
			var north := 1 << g.turns[i]
			glass.set_shader_parameter("backwards", g.channel_in[k] != north)
			amount = lerpf(-0.03, 1.03, clampf(flow - k, 0.0, 1.0))
			if flow >= k + 1 and k + 1 < g.channel.size():
				var offset := _cell(g.channel[k + 1]) - _cell(i)
				link.position = _cell(i) + offset * 0.5 + Vector3(0, 0, 0.157)
				link.rotation.z = 0.0 if offset.x == 0.0 else PI * 0.5
				link.visible = true
		glass.set_shader_parameter("guide", guide)
		glass.set_shader_parameter("level", amount)
		glass.set_shader_parameter("heat", heat)
		if amount > 0.0:
			glass.set_shader_parameter("age", _feed_clock)
	_inlet.visible = g.open and flow >= g.channel.size()


func present(delta: float) -> float:
	var g := _trial
	if g.won:
		_settle += delta
	var flow := _pour(delta)
	_turn_tiles(delta)
	_show_path(flow)
	if not _quiet:
		_feed_clock += delta
		_feed_glass.set_shader_parameter("age", _feed_clock)
		_bridge_glass.set_shader_parameter("age", _feed_clock)
	_feed_glass.set_shader_parameter("energy", 1.18 if _stream.visible else 0.87)
	_cursor.visible = not g.won
	_cursor.position = _cell(g.cursor.y * Trials.COLS + g.cursor.x) + Vector3.BACK * 0.32
	_blocked.visible = g.blocked >= 0 and not g.won
	if _blocked.visible:
		_blocked.position = _cell(g.blocked) + Vector3.BACK * 0.26
		_marker.emission_energy_multiplier = 1.8 if g.cooling > 0.0 else 0.95
	var glow := smoothstep(0.0, 1.5, _settle)
	_heart.emission_energy_multiplier = 0.06 + smoothstep(0.0, 0.72, g.cast) + glow * 0.55
	_rays.emission_energy_multiplier = 0.06 + smoothstep(0.36, 1.0, g.cast) + glow * 0.8
	_lamp.light_energy = g.cast * 1.2 + glow * 1.4
	return glow

