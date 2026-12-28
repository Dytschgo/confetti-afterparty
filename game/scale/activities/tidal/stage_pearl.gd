extends "res://game/scale/activities/tidal/stage.gd"
## Pearl Current view: a brass-framed glass tank on a shell-badged cabinet.
## Model plane (x, y) maps to local (x, TANK_Y + y, 0). The layout node is
## rebuilt whenever the model advances to the next shell.

const Props = preload("res://game/scale/activities/room_props.gd")
const CABINET = preload("res://assets/props/rebuild/tidal_pearl_console.glb")
const Model = preload("res://game/scale/activities/tidal/pearl_current.gd")
const KIT = preload("res://assets/props/minigames/tidal_pearl.glb")
# Frame, plinth, scallop badges, gauge and its needle, built around the exact
# clear tank volume below (scripts/blender/polish_tidal.py).
const SHOWCASE = preload("res://assets/props/rebuild/tidal_pearl_showcase.glb")
const GAUGE := Vector3(4.0, 0.41, 1.32)

# The trough, rotor faces and rail occupy separate depth bands. All gameplay
# coordinates remain in model units, even under the scaled observatory parent.
const RAIL_Z := -0.43
const HINGE := Vector3(0.0, 0.27, -0.47)
const SEAT := HINGE + Vector3(0.0, 0.0, 0.374)
const OPEN_ANGLE := -1.43
const TIP := 0.32
const TANK_Y := 1.0
const DEPTH := 0.9

const NACRE := """
shader_type spatial;
void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float film = 0.5 + 0.5 * cos(10.0 * edge + 2.7 * n.y + 1.1 * n.x);
	vec3 tint = mix(vec3(0.45, 0.93, 1.0), vec3(1.0, 0.46, 0.78), film);
	vec3 pearl = mix(vec3(1.0, 0.89, 0.70), tint, 0.25 + 0.72 * smoothstep(0.02, 0.6, edge));
	float gleam = pow(max(dot(n, normalize(vec3(-0.42, 0.51, 0.75))), 0.0), 68.0);
	ALBEDO = pearl * mix(vec3(1.0), COLOR.rgb, 0.42);
	EMISSION = pearl * (0.24 + 0.56 * edge) + vec3(1.0, 0.96, 0.89) * gleam;
	ROUGHNESS = 0.19;
	METALLIC = 0.19;
}
"""

const GLAZING := """
shader_type spatial;
render_mode blend_mix, depth_draw_never;
void fragment() {
	vec2 p = UV - 0.5;
	float border = smoothstep(0.455, 0.5, max(abs(p.x), abs(p.y)));
	float x = p.x - p.y * 0.23 + 0.21 * VIEW.x;
	float stripe = 1.0 - smoothstep(0.012, 0.055, abs(x + 0.28));
	stripe += 0.76 * (1.0 - smoothstep(0.001, 0.009, abs(x + 0.22)));
	stripe += 0.62 * (1.0 - smoothstep(0.018, 0.07, abs(x - 0.32)));
	float sheen = stripe * (0.25 + 0.75 * smoothstep(-0.34, 0.46, p.y));
	ALBEDO = vec3(0.32, 0.77, 0.91);
	EMISSION = vec3(0.38, 0.78, 0.96) * (0.36 + sheen);
	ROUGHNESS = 0.09;
	ALPHA = 0.022 + 0.14 * border + 0.085 * sheen;
}
"""

var _pearl: MeshInstance3D
var _halo: MeshInstance3D
var _carriage := Node3D.new()
var _nozzle := Node3D.new()
var _stream: MeshInstance3D
var _stream_mat := ShaderMaterial.new()
var _water := ShaderMaterial.new()
var _jet_phase := 0.0
var _meshes: Dictionary = {}
var _fins: Array[Node3D] = []
var _bubbles: Array[MeshInstance3D] = []
var _capture_time := -1.0
var _capture_from := Vector3.ZERO
var _capture_angle := 0.0
var _guide: Array[MeshInstance3D] = []
var _needle: Node3D
var _layout := Node3D.new()
var _layout_level := -1
var _shell_lid: Node3D
var _shell_root: Node3D
var _shell_at := Vector2.ZERO
var _streaks: Array[MeshInstance3D] = []
var _back_fish: Array[Node3D] = []
var _cam := Vector3(0.0, 3.4, 9.6)


func fog_density() -> float:
	return 0.006


func dome_colours() -> Array[Color]:
	return [Color("1e3e63"), Color("0a1222")]


func build() -> void:
	if mapped:
		# The active tank shares the jellyfish cylinder's centre. Restore it on exit.
		Props.mute_attract(self, live_room, ["MoonJellies"])
	else:
		_build_room()
		Props.place(self, CABINET, Vector3(-6.35, -0.79, 0.66), 1.4, 0.38)
	var kit := KIT.instantiate()
	for child in kit.find_children("*", "MeshInstance3D", true, false):
		_meshes[child.name] = (child as MeshInstance3D).mesh
	kit.free()
	_build_tank()
	_build_carriage()
	add_child(_layout)
	_pearl = _part(self, &"NautilusPearl", Vector3.ZERO)
	# Only the nacre surface changes. The inset brass spiral and jewel remain.
	var pearl_mat := ShaderMaterial.new()
	pearl_mat.shader = Shader.new()
	pearl_mat.shader.code = NACRE
	_pearl.set_surface_override_material(0, pearl_mat)
	var aura := ShaderMaterial.new()
	aura.shader = Shader.new()
	aura.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = mix(vec3(1.0, 0.81, 0.54), vec3(0.32, 0.89, 1.0), r);
	ALPHA = 0.46 * exp(-4.8 * r * r) * (1.0 - smoothstep(0.78, 1.0, r));
}
"""
	var halo_mesh := QuadMesh.new()
	halo_mesh.size = Vector2.ONE * Model.PEARL_R * 5.4
	_halo = solid(self, halo_mesh, Vector3.ZERO, aura)
	_rebuild_layout()


func _part(host: Node3D, id: StringName, at: Vector3, size := Vector3.ONE) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.name = id
	result.mesh = _meshes[id]
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	result.position = at
	result.scale = size
	host.add_child(result)
	return result


func _w(p: Vector2, z := 0.0) -> Vector3:
	return Vector3(p.x, TANK_Y + p.y, z)


func _build_room() -> void:
	# Gallery wall behind the tank: navy panelling, brass picture rail, sconces.
	box(self, Vector3(22.0, 10.0, 0.3), Vector3(0.0, 4.0, -3.2), paint(NAVY, 0.1, 0.6))
	for x in [-8.0, -5.4, 5.4, 8.0]:
		var px: float = x
		box(self, Vector3(0.14, 8.0, 0.1), Vector3(px, 4.0, -3.0), brass())
	box(self, Vector3(22.0, 0.12, 0.12), Vector3(0.0, 7.4, -3.0), brass())
	box(self, Vector3(22.0, 0.3, 14.0), Vector3(0.0, -0.95, 2.0), paint(Color("223049"), 0.2, 0.35))
	for side in [-1.0, 1.0]:
		var sx: float = side * 6.6
		ball(self, 0.26, Vector3(sx, 5.6, -2.9), paint(Color("fff0cc"), 0.0, 0.2, true), 12)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("ffd8a0")
		lamp.light_energy = 1.0
		lamp.omni_range = 7.0
		lamp.position = Vector3(sx, 5.6, -2.2)
		add_child(lamp)
	var key := SpotLight3D.new()
	key.light_color = Color("d9f2ff")
	key.light_energy = 2.2
	key.spot_range = 14.0
	key.spot_angle = 38.0
	key.position = Vector3(0.0, 10.0, 2.0)
	key.rotation = Vector3(-1.4, 0.0, 0.0)
	add_child(key)


func _build_tank() -> void:
	var w := Model.RIGHT - Model.LEFT
	var h := Model.CEILING - Model.FLOOR
	var mid := Vector3(0.0, TANK_Y + h * 0.5, 0.0)
	var showcase := Props.place(self, SHOWCASE)
	_needle = showcase.find_child("GaugeNeedle", true, false) as Node3D
	_needle.position = GAUGE
	# Three shell badges on their gilt cups and a small one as the crest,
	# echoing the collectors inside. Hinge down, fluted face to the player.
	for badge: Vector4 in [Vector4(-2.365, 0.10, 1.32, 0.58), Vector4(0.0, 0.10, 1.32, 0.58),
			Vector4(2.10, 0.10, 1.32, 0.58), Vector4(0.0, 6.135, 1.085, 0.46)]:
		var shell := _part(self, &"ScallopLid", Vector3(badge.x, badge.y, badge.z))
		shell.basis = Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3.ONE * badge.w)
	# Sand, back reef wall and glass.
	var sand := box(self, Vector3(w, 0.1, DEPTH * 2.0), Vector3(0.0, TANK_Y - 0.05, 0.0), paint(SAND, 0.0, 0.9))
	sand.material_overlay = _reef_light(3.4, 0.3)
	_backdrop(w, h)
	var front := ShaderMaterial.new()
	front.shader = Shader.new()
	front.shader.code = GLAZING
	front.render_priority = 2
	var pane_mesh := QuadMesh.new()
	pane_mesh.size = Vector2(w, h)
	solid(self, pane_mesh, Vector3(0.0, mid.y, DEPTH + 0.015), front)
	if not low:
		for side: float in [-1.0, 1.0]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(side * w * 0.38, mid.y + side * h * 0.39, 1.5)
			lamp.light_color = Color("ffb668") if side < 0.0 else Color("65f7ff")
			lamp.light_energy = 0.78
			lamp.omni_range = 4.8 * scale.x
			add_child(lamp)
	var pane := Vector3(0.03, h, DEPTH * 2.0)
	box(self, pane, Vector3(Model.LEFT - 0.015, mid.y, 0.0), glass(GLASS, 0.1))
	box(self, pane, Vector3(Model.RIGHT + 0.015, mid.y, 0.0), glass(GLASS, 0.1))
	# Brass rail the jet carriage rides on.
	_part(self, &"RollerTrack", Vector3(0.0, TANK_Y + 0.033, RAIL_Z + 0.156))


func _backdrop(w: float, h: float) -> void:
	# An opaque backing avoids sorting another transparent volume through the
	# glass conduit rims. Light shafts fade toward the ocean floor.
	_water.shader = Shader.new()
	_water.shader.code = """
shader_type spatial;
render_mode unshaded;
uniform float drift;
void fragment() {
	float y = 1.0 - UV.y;
	float x = UV.x * 21.0 + y * 3.9;
	float axis = x + drift + 0.13 * sin(2.7 * x - drift);
	float rays = pow(max(sin(axis), 0.0), 4.0) * (0.6 + 0.4 * sin(axis * 1.63 - drift));
	rays += 0.38 * pow(max(sin(3.4 * axis + drift), 0.0), 7.0);
	vec3 sea = mix(vec3(0.022, 0.056, 0.16), vec3(0.04, 0.34, 0.47), smoothstep(0.0, 0.84, y));
	sea = mix(sea, vec3(0.19, 0.71, 0.73), smoothstep(0.68, 1.1, y));
	sea += vec3(0.20, 0.27, 0.24) * smoothstep(0.05, 1.0, y) * rays;
	ALBEDO = OUTPUT_IS_SRGB ? sea : pow(sea, vec3(2.2));
}
"""
	var panel := QuadMesh.new()
	panel.size = Vector2(w, h)
	var back := solid(self, panel, Vector3(0.0, TANK_Y + h * 0.5, -DEPTH), _water)
	back.name = "Water"
	# Keep the living reef behind the rearmost carriage face (-0.591).
	var beds := [Vector2(-3.67, 1.23), Vector2(3.65, 1.05), Vector2(-0.57, 0.55),
		Vector2(-2.7, 0.45), Vector2(1.46, 0.42), Vector2(0.22, 0.33)]
	for i in (3 if low else beds.size()):
		var bed: Vector2 = beds[i]
		var base := _w(Vector2(bed.x, 0.0), -0.74)
		_part(self, &"ReefPillar", base, Vector3(0.9, bed.y, 0.32))
		var size := 0.68 + 0.16 * bed.y
		_part(self, &"SeaAnemone", base + Vector3.UP * bed.y * 1.1, Vector3(size, size, 0.36))
	for i in (2 if low else 4):
		var f := fish(self, 0.3, i % 3)
		f.position = _w(Vector2(0.0, 2.15 + float(i) * 0.8), -0.79)
		_back_fish.append(f)
	if not low:
		var film := glow(Color("aafaff"), 0.26)
		for i in 22:
			var x := 3.85 * sin(float(i) * 2.4)
			_bubbles.append(ball(self, 0.017 + 0.012 * (i % 3), _w(Vector2(x, 0.0), -0.58), film, 8))


func _build_carriage() -> void:
	add_child(_carriage)
	_part(_carriage, &"JetCarriage", Vector3.ZERO)
	_nozzle.position = Vector3.UP * 0.12
	_carriage.add_child(_nozzle)
	_part(_nozzle, &"JetNozzle", Vector3.ZERO)
	_stream_mat.shader = Shader.new()
	_stream_mat.shader.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float pressure;
uniform float phase;
void fragment() {
	float t = 1.0-UV.y;
	float x = (UV.x*2.0-1.0)/(0.13+0.87*t);
	float roll = t*18.0-phase*TAU;
	float strand = abs(x-0.13*sin(roll)*t);
	float jet = (1.0-smoothstep(0.0,0.62,strand))*(1.0-0.68*t);
	float lobe = abs(strand-0.63-0.08*sin(roll+3.0*x));
	float curl = (1.0-smoothstep(0.0,0.15,lobe))*(0.5+0.3*cos(roll*2.0));
	ALBEDO = mix(vec3(0.14,0.68,0.92),vec3(0.77,1.0,0.98),jet);
	ALPHA = pressure*(jet*0.54+curl*0.35)*(1.0-smoothstep(0.63,1.0,t));
}
"""
	var plume := QuadMesh.new()
	plume.size = Vector2(2.0,1.0)
	_stream = solid(_nozzle, plume, Vector3.ZERO, _stream_mat)
	var guide_mat := glow(Color("ffe7a8"), 0.63)
	for i in (6 if low else 12):
		_guide.append(ball(_nozzle, 0.032, Vector3.ZERO, guide_mat, 8))


func _rebuild_layout() -> void:
	for child in _layout.get_children():
		child.free()
	_streaks.clear()
	_fins.clear()
	_capture_time = -1.0
	_layout_level = game.level
	var plan: Dictionary = game.layout()
	for item in plan["shelves"]:
		var r: Rect2 = item
		var centre := _w(r.get_center(), -0.04)
		_part(_layout, &"CollectorShelf", centre, Vector3(r.size.x, r.size.y, 1.08))
		if r.position.y > 3.5:
			# Suspension stays sit behind the free flight plane and outside the lid.
			for side in [-1.0, 1.0]:
				var x: float = centre.x + side * (r.size.x * 0.5 - 0.09)
				var length := Model.CEILING - r.end.y
				var at := _w(Vector2(x, r.end.y + length * 0.5), -0.49)
				_part(_layout, &"SuspensionStay", at, Vector3(1.0,length,1.0))
	for item in plan["rocks"]:
		var rock: Vector3 = item
		var at := _w(Vector2(rock.x, rock.y), 0.04)
		var size := Vector3.ONE * rock.z
		_part(_layout, &"BrassSpindleGate", at, size)
		_fins.append(_part(_layout, &"PivotFins", at, size))
		_part(_layout, &"GlassConduit", at + Vector3.BACK * rock.z * 0.32, size)
	var band: Rect2 = plan["band"]
	if band.size.x > 0.0:
		var streak_mat := glow(Color("8fe8ff"), 0.29)
		for k in (4 if low else 9):
			var y := band.position.y + band.size.y * (0.15 + 0.7 * fmod(float(k) * 0.618, 1.0))
			var s := box(_layout, Vector3(0.9, 0.025, 0.025), _w(Vector2(0.0, y), -0.25), streak_mat)
			s.set_meta("offset", float(k) * 1.37)
			_streaks.append(s)
	_shell_at = plan["shell"]
	_shell_root = Node3D.new()
	_shell_root.name = "Collector"
	_shell_root.position = _w(_shell_at)
	_layout.add_child(_shell_root)
	_part(_shell_root, &"ScallopCradle", HINGE)
	_shell_lid = _part(_shell_root, &"ScallopLid", HINGE)
	_shell_lid.rotation.x = OPEN_ANGLE * smoothstep(0.0, 1.0, game.shell_open())


func _animate_jet() -> void:
	_carriage.position = _w(Vector2(game.carriage, Model.NOZZLE_Y - 0.12), RAIL_Z)
	_nozzle.rotation.z = -game.swing
	var p: float = game.pressure
	_needle.rotation.z = lerpf(1.2, -1.2, p)
	# Pressure changes force, not reach. Shorten and narrow the visible plume
	# at the side pane, allowing for the radius normal to the spray axis.
	var dir: Vector2 = game.jet_dir()
	var room: float = Model.RIGHT - game.carriage if dir.x > 0.0 else game.carriage - Model.LEFT
	var reach := Model.JET_REACH - Model.SOURCE_DEPTH
	var radius := minf(0.52, (room - absf(dir.x) * TIP) * 0.66)
	var jet_end := minf(reach, (room - 0.02 - dir.y * radius) / maxf(absf(dir.x), 0.001))
	var length := maxf(0.001, jet_end - TIP)
	_stream.visible = p > 0.01 and not game.in_shell
	_stream.scale = Vector3(radius, length, 0.055)
	_stream.position.y = TIP + length * 0.5
	_stream_mat.set_shader_parameter("pressure",p)
	_stream_mat.set_shader_parameter("phase",_jet_phase)
	for i in _guide.size():
		var bead := _guide[i]
		var phase := fposmod(float(i) / _guide.size() + _jet_phase, 1.0)
		bead.position.y = TIP + phase * length
		bead.scale = Vector3.ONE * maxf(0.001, minf(1.0, length * 2.0) * sin(PI * phase))
		bead.visible = not game.in_shell and phase > 0.01 and phase < 0.99


func _free_position(at: Vector2) -> Vector3:
	# Fast skims can cross the open mouth without scoring. Glide out in front
	# of the scalloped lip there, retaining the exact simulation X and Y.
	var rel := at - _shell_at
	var side := 1.0 - smoothstep(0.8, 1.16, absf(rel.x))
	var height := 1.0 - smoothstep(0.7, 1.0, absf(rel.y - 0.48))
	return _w(at, 0.44 * side * height)


func _animate_collector(delta: float) -> void:
	_pearl.rotation.z = -game.pearl_spin
	if not game.in_shell:
		_capture_time = -1.0
		_shell_lid.rotation.x = OPEN_ANGLE * smoothstep(0.0, 1.0, game.shell_open())
		_pearl.position = _free_position(game.pearl)
		return
	# The rules snap to the score point, which is below the bowl, and leave
	# shell_open() at 1 even on the final win. Drive the hinge independently.
	var seat := _shell_root.position + SEAT
	if _capture_time < 0.0:
		_capture_time = 0.0
		_capture_from = _pearl.position
		_capture_angle = _shell_lid.rotation.x
		# A long frame or a staged capture may skip the last approach sample.
		if _capture_from.z < 0.43 or _capture_from.distance_to(seat) > 1.05:
			_capture_from = _free_position(_shell_at + Vector2.UP * 0.3)
	_capture_time = minf(_capture_time + delta, 2.0)
	var t := _capture_time
	var above := seat + Vector3.UP * 0.27
	var lip := Vector3(above.x, above.y, 0.44)
	_pearl.position = _capture_from.lerp(lip, smoothstep(0.0, 0.18, t))
	_pearl.position = _pearl.position.lerp(above, smoothstep(0.18, 0.39, t))
	_pearl.position = _pearl.position.lerp(seat, smoothstep(0.39, 0.6, t))
	var angle := lerpf(_capture_angle, OPEN_ANGLE, smoothstep(0.0, 0.18, t))
	_shell_lid.rotation.x = lerpf(angle, 0.0, smoothstep(0.62, 1.16, t))
	if game.won:
		_shell_lid.rotation.x += OPEN_ANGLE * smoothstep(1.4, 2.0, t)


func animate(delta: float) -> void:
	if game.level != _layout_level:
		_rebuild_layout()
	var dt := 0.0 if quiet else delta
	_jet_phase = fposmod(_jet_phase + dt * 1.6 * game.pressure, 1.0)
	_animate_jet()
	_animate_collector(delta)
	_halo.position = _pearl.position
	_halo.scale = Vector3.ONE * (1.32 if game.in_shell else 1.0)
	for i in _fins.size():
		var fin := _fins[i]
		var point := Vector2(fin.position.x, fin.position.y - TANK_Y)
		var force: Vector2 = game.jet_force(point)
		var turn := 1.0 if i % 2 == 0 else -1.0
		# Each fin mesh is centred on its static Z spindle. Integrating angular
		# speed avoids a phase jump as the moving jet reaches or leaves a gate.
		fin.rotation.z = wrapf(fin.rotation.z + turn * dt * (0.54 + force.length() * 0.33), -PI, PI)
	_water.set_shader_parameter("drift", 0.32 * sin(clock * 0.33))
	for i in _bubbles.size():
		var phase := fposmod(float(i) * 0.618 + clock * (0.08 + (i % 4) * 0.022), 1.0)
		_bubbles[i].position.y = TANK_Y + 0.08 + phase * (Model.CEILING - 0.16)
		_bubbles[i].scale = Vector3.ONE * maxf(0.01, sin(PI * phase))
	for s in _streaks:
		var off: float = s.get_meta("offset")
		var x := fposmod(clock * 1.7 + off * 2.0, Model.RIGHT - Model.LEFT) + Model.LEFT
		s.position.x = x
		s.scale.x = maxf(0.001, minf(1.0, minf(x - Model.LEFT, Model.RIGHT - x) / 0.46))
	for k in _back_fish.size():
		var f := _back_fish[k]
		var phase := clock * (0.35 + float(k) * 0.1) + float(k)
		var lane := Vector2(-3.4, 3.4)
		if _layout_level == 1 and k == 2:
			lane.x = -1.95
		elif _layout_level == 2 and k == 3:
			lane.y = -0.45
		f.position.x = lerpf(lane.x, lane.y, 0.5 + 0.5 * sin(phase))
		# Bring the nose forward during each turn so the tail clears the back pane.
		f.position.z = -0.79 + 0.125 * (1.0 - smoothstep(0.1, 0.28, absf(cos(phase))))
		f.rotation.y = PI * smoothstep(-0.22, 0.22, -cos(phase))
	var pearl_at: Vector2 = game.pearl
	# Hold the whole tank still for reduced motion.
	var want := Vector3(0.0, 3.4, 9.6)
	if not quiet:
		want.x = clampf(pearl_at.x * 0.25, -1.0, 1.0)
		want.y += clampf(pearl_at.y - 2.4, -1.0, 1.5) * 0.25
	_cam = want if delta <= 0.0 else _cam.lerp(want, 1.0 - exp(-delta * 2.0))
	camera.fov = 44.0
	aim(_cam, Vector3(_cam.x * 0.5, TANK_Y + 2.5, 0.0))
