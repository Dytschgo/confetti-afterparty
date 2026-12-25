extends Node3D
## Local-space Rooftop Circuit presentation. Geometry and suspension share
## the same two road triangles per sample, including the banked room course.

const Props = preload("res://game/scale/activities/room_props.gd")
const KART = preload("res://assets/props/minigames/neon_kart.glb")
const SKYLINE := preload("res://assets/props/rebuild/neon_skyline_kit.glb")
const Trials = preload("res://game/scale/activities/neon/trials.gd")

# Blender kit coordinates are in metres, facing -Z. Wheel origins are at the hubs.
const HUBS := [Vector3(-0.625, 0, -0.62), Vector3(0.625, 0, -0.62),
		Vector3(-0.625, 0, 0.62), Vector3(0.625, 0, 0.62)]
const WHEEL_NAMES := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const STEERING_AXIS := Vector3(0, 0.68, -0.276)
const TREAD_STEP := TAU / 48.0

# UV is in metres across and along the road. UV2.x measures distance to
# the nearest arch, so the reflections follow both layouts and their banks.
const ASPHALT := """
shader_type spatial;
uniform float half_width;
uniform vec2 player;
uniform vec2 rival_a;
uniform vec2 rival_b;
uniform vec2 rival_c;
uniform float nitro;
varying vec2 ground;
void vertex() {
	ground = VERTEX.xz;
}
float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void fragment() {
	float footprint = length(fwidth(ground));
	float grain = (hash21(floor(ground*54.0))-0.5) * (1.0-smoothstep(0.009,0.045,footprint));
	float puddle = sin(ground.x*2.1 + sin(ground.y*1.7))*cos(ground.y*3.8+ground.x);
	float wheel_rut = abs(abs(UV.x-0.15*sin(UV.y*0.26))-0.625);
	float wear = 1.0-smoothstep(0.065,0.22,wheel_rut);
	float wet = 0.54 + 0.13*puddle + 0.36*grain + 0.10*wear;
	float grazing = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	float edge = max(half_width-abs(UV.x),0.0);
	vec3 rail = mix(vec3(0.015,0.72,1.0),vec3(1.0,0.035,0.35),step(0.0,UV.x));
	float bounce = 0.36*exp(-edge*3.9)+0.105*exp(-edge*1.08);
	float sheen = exp(-abs(edge-0.51+0.11*puddle)*5.5) * wet;
	float arch = exp(-UV2.x*0.72) * (0.38+0.62*wet);
	float line = 1.0 - smoothstep(0.027,0.035+min(fwidth(UV.x),0.12),abs(edge-0.21));
	vec3 glow = rail * (bounce + sheen*(0.12 + 0.45*grazing) + line*0.47);
	glow += mix(vec3(0.16,0.29,0.65),vec3(0.79,0.40,0.12),smoothstep(1.9,4.2,abs(UV.x)))
		* arch * (0.18+grazing*0.33);
	glow += vec3(0.052,0.041,0.135)*grazing*wet;
	vec3 tar = vec3(0.018,0.026,0.056)*(0.90+grain*0.78+0.09*puddle-0.13*wear);
	float player_dist = distance(ground,player);
	float pack_dist = min(distance(ground,rival_a),min(distance(ground,rival_b),distance(ground,rival_c)));
	float contact = smoothstep(0.38,1.24,min(pack_dist,player_dist));
	tar *= mix(0.18,1.0,contact);
	glow *= mix(0.15,1.0,contact);
	glow += mix(vec3(0.01,0.54,0.91),vec3(1.0,0.37,0.03),nitro)
		* (0.10+nitro*0.21)*exp(-abs(player_dist-0.79)*4.3);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(tar) : tar;
	EMISSION = OUTPUT_IS_SRGB ? sqrt(glow) : glow;
	ROUGHNESS = 0.52-0.34*wet;
	METALLIC = 0.21;
	SPECULAR = 0.58;
}
"""

const FLAME := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled;
uniform float power;
varying float tail;
void vertex() {
	tail = VERTEX.y+0.5;
}
void fragment() {
	vec3 tint = mix(vec3(0.044,0.66,1.0),vec3(1.0,0.34,0.022),power);
	float core = 1.0-smoothstep(0.0,0.64,tail);
	vec3 col = mix(tint,vec3(0.87,0.99,1.0),core*0.88);
	ALBEDO = (OUTPUT_IS_SRGB ? sqrt(col) : col)*(1.35+power);
	ALPHA = (1.0-smoothstep(0.47,1.0,tail))*(0.75+0.25*power);
}
"""

const DECK := """
shader_type spatial;
render_mode unshaded;
varying vec2 deck_pos;
void vertex() {
	deck_pos = VERTEX.xz;
}
void fragment() {
	vec2 p = deck_pos/5.0;
	vec2 dist = abs(fract(p+0.5)-0.5);
	vec2 aa = min(fwidth(p),vec2(0.16));
	vec2 joint = 1.0-smoothstep(vec2(0.003),vec2(0.009)+aa,dist);
	vec2 spill = exp(-dist*16.0);
	float seam = max(joint.x,joint.y);
	float panel = fract(dot(floor(p),vec2(0.618,0.347)));
	vec3 tint = mix(vec3(0.13,0.59,1.0),vec3(0.77,0.12,0.86),0.5+0.5*sin(p.x*0.47+p.y*0.51));
	vec3 col = vec3(0.042,0.051,0.148) + vec3(0.029,0.034,0.084)*panel;
	col += tint * (0.36*seam + 0.1*max(spill.x,spill.y) + 0.62*joint.x*joint.y)
		* (1.0-smoothstep(0.035,0.16,max(aa.x,aa.y)));
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
"""

const CITY := """
shader_type spatial;
render_mode unshaded;
varying vec3 block;
varying vec4 facade;
void vertex() {
	block = VERTEX;
	facade = INSTANCE_CUSTOM;
}
void fragment() {
	vec2 p = vec2(block.x + block.z,block.y+0.5)*facade.xy;
	vec2 cell = floor(p);
	vec2 inset = abs(fract(p)-0.5);
	vec2 aa = min(fwidth(p),vec2(0.32));
	vec2 pane = 1.0-smoothstep(vec2(0.25,0.18),vec2(0.33,0.27)+aa,inset);
	float seed = fract(52.982 * fract(dot(cell,vec2(0.06711,0.005837))+facade.z));
	vec3 tint = mix(vec3(0.21,0.89,1.0),vec3(1.0,0.36,0.66),step(0.33,facade.z));
	tint = mix(tint,vec3(1.0,0.76,0.32),step(0.66,facade.z));
	float rib = 1.0-smoothstep(0.009,0.024,abs(fract(block.x+block.z+0.5)-0.5));
	float crown = smoothstep(0.0,0.16,0.18-(0.5-block.y)*facade.y);
	float windows = pane.x*pane.y*step(0.42,seed)*(0.32+seed*0.55);
	vec3 col = vec3(0.043,0.055,0.146) + tint * (windows+rib*0.47+crown*0.67);
	col = mix(col,vec3(1.0,0.45,0.26),facade.w);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
}
"""

const RAMP_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform float clock;
void fragment() {
	// UV.x in [-1, 1] across width, UV.y in [0, 1] from approach to lip.
	float chev = fract(UV.y * 5.0 - abs(UV.x) * 1.15 - clock * 2.4);
	float bar = smoothstep(0.55, 0.72, chev) * (1.0 - smoothstep(0.84, 0.94, chev));
	float side_trim = smoothstep(0.84, 0.94, abs(UV.x));
	float lip = smoothstep(0.90, 0.99, UV.y);
	vec3 base = vec3(0.06, 0.09, 0.22);
	vec3 cyan = vec3(0.18, 0.92, 1.0);
	vec3 gold = vec3(1.0, 0.80, 0.24);
	vec3 col = base + mix(cyan, gold, UV.y) * (bar * 0.88 + 0.16);
	col = mix(col, cyan, side_trim * 0.92);
	col = mix(col, gold * 1.35, lip);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
}
"""

const HURDLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float clock;
void fragment() {
	float scan = 0.55 + 0.45 * sin(UV.y * 28.0 - clock * 9.0);
	float bars = smoothstep(0.72, 0.95, abs(sin(UV.y * 9.4247)));
	float edge = smoothstep(0.0, 0.08, UV.x) * smoothstep(0.0, 0.08, 1.0 - UV.x);
	vec3 col = mix(vec3(1.0, 0.18, 0.58), vec3(1.0, 0.78, 0.22), bars);
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col, vec3(2.2));
	ALPHA = edge * (0.20 * scan + 0.62 * bars);
}
"""

var _stage
var _low := false
var _quiet := false
var _meshes := {}
var _centers := PackedVector3Array()
var _across := PackedVector3Array()
var _left := PackedVector2Array()
var _right := PackedVector2Array()
var _planes: Array[Plane] = []
var _kart := Node3D.new()
var _body := Node3D.new()
var _steering: MeshInstance3D
var _wheels: Array[MeshInstance3D] = []
var _radius := 0.0
var _roll := 0.0
var _exhausts: Array[MeshInstance3D] = []
var _exhaust_mat: ShaderMaterial
var _asphalt: ShaderMaterial
var _ramp_mat: ShaderMaterial
var _hurdle_mat: ShaderMaterial
var _rings: Array[MeshInstance3D] = []
var _arrow: MeshInstance3D
var _gates: Array[Node3D] = []
var _gate_mats: Array[StandardMaterial3D] = []
var _gate_beacons: Array[MeshInstance3D] = []
var _pad_mats: Array[StandardMaterial3D] = []
var _cam_pos := Vector3.ZERO
var _cam_target := Vector3.ZERO
var _cam_ready := false
var _cam_air := 0.0
var _rivals: Array[Node3D] = []
var _rival_wheels: Array[MeshInstance3D] = []
var _rival_lines := PackedFloat32Array([-2.25, 0.0, 2.25])
var _cam_forward := Vector3.FORWARD


func setup(stage, trial: Trials, low: bool, reduced: bool) -> void:
	_stage = stage
	_low = low
	_quiet = reduced
	var kit := KART.instantiate()
	for piece: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		_meshes[piece.name] = piece.mesh
	kit.free()
	if stage.mapped:
		# The room bakes the display kart into the deck on Low/reduced motion.
		# Mute the old deck and gantry for the race and restore both on exit.
		Props.mute_attract(self, stage.live_room, ["PaceKart", "RooftopCircuit", "MidnightSky"])
	else:
		_build_skyline()
	_build_city_blocks()
	_build_track_mesh(trial)
	_build_boost_pads()
	_build_jumps(trial)
	_build_gates()
	_build_kart()
	_build_rivals()
	present(trial, 0.0, 0.0)


func _part(host: Node3D, title: StringName, at := Vector3.ZERO) -> MeshInstance3D:
	var part: MeshInstance3D = _stage.solid(host, _meshes[title], at, null)
	part.name = title
	return part


func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _frame(sample: int) -> Transform3D:
	var prev := posmod(sample - 1, _centers.size())
	var next := (sample + 1) % _centers.size()
	var back := _centers[next].direction_to(_centers[prev])
	var up := back.cross(_across[sample]).normalized()
	return Transform3D(Basis(up.cross(back), up, back), _centers[sample])


func _shader(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material


func _build_track_mesh(trial: Trials) -> void:
	var n := trial.track_points.size()
	var hw := Trials.KART_HALF_WIDTH
	for i in n:
		var p := trial.track_points[i]
		var r := trial.track_rights[i]
		var bank := trial.road_bank(i)
		var center := Vector3(p.x, trial.rooftop_height(i), p.y)
		_centers.append(center)
		_across.append(Vector3(r.x, -tan(bank), r.y))
		_left.append(p - r * hw)
		_right.append(p + r * hw)

	var arch_distances := PackedFloat32Array()
	for i in n:
		var nearest := trial.track_length
		for sample in Trials.KART_GATE_SAMPLES:
			var distance := absf(trial.track_metres[i] - trial.track_metres[sample])
			nearest = minf(nearest, minf(distance, trial.track_length - distance))
		arch_distances.append(nearest)
	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dash := SurfaceTool.new()
	dash.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var j := (i + 1) % n
		var a := _centers[i] - hw * _across[i]
		var b := _centers[i] + hw * _across[i]
		var c := _centers[j] + hw * _across[j]
		var d := _centers[j] - hw * _across[j]
		var corners := [a, b, c, d]
		for corner: int in [0, 2, 1, 0, 3, 2]:
			var sample := i if corner < 2 else j
			var lateral := hw if corner == 1 or corner == 2 else -hw
			var metres := trial.track_length if sample == 0 and corner >= 2 else trial.track_metres[sample]
			road.set_uv(Vector2(lateral, metres))
			road.set_uv2(Vector2(arch_distances[sample], 0.0))
			road.add_vertex(corners[corner])
		# Use explicit up normals independently of Godot's clockwise winding.
		_planes.append(Plane((b-a).cross(c-a).normalized(), a))
		_planes.append(Plane((c-a).cross(d-a).normalized(), a))
		if i % 2 == 0 and i > 1 and i < n-2 and not _near_pad(i):
			# Short dashes stay entirely on the first triangle.
			for uv: Vector2 in [Vector2(-1, 0.1), Vector2(1, 0.47), Vector2(1, 0.1),
					Vector2(-1, 0.1), Vector2(-1, 0.47), Vector2(1, 0.47)]:
				var v := _centers[i].lerp(_centers[j], uv.y) + _across[i] * uv.x * 0.083
				dash.add_vertex(_on_plane(v, _planes[2*i]) + Vector3.UP * 0.002)
	road.generate_normals()
	dash.generate_normals()
	_asphalt = _shader(ASPHALT)
	_asphalt.set_shader_parameter(&"half_width", hw)
	_stage.solid(self, road.commit(), Vector3.ZERO, _asphalt)
	_stage.solid(self, dash.commit(), Vector3.ZERO, _stage.paint(Color("bedaff"), true))
	for title in ["CurbL", "CurbR", "BarrierL", "BarrierR"]:
		_build_edge(title)
	_build_pylons()
	if not trial.rooftop:
		_stage.box(self, Vector3(96, 2.2, 114), Vector3(26, -1.18, -10),
				_shader(DECK))


func _near_pad(i: int) -> bool:
	for sample in Trials.KART_BOOST_SAMPLES:
		if absi(i - sample) <= 2:
			return true
	return false


func _build_edge(title: StringName) -> void:
	# Warp both ends of each Blender module to the exact section boundaries.
	# Batch the entire loop by material, avoiding hundreds of separate draws.
	var source: Mesh = _meshes[title]
	var ribbon := ArrayMesh.new()
	var count := _centers.size()
	for surface in source.get_surface_count():
		var data := source.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		strip.set_smooth_group(-1)
		for i in count:
			var j := (i + 1) % count
			for idx in indices:
				var p := points[idx]
				var start := _centers[i] + p.x * _across[i]
				var end := _centers[j] + p.x * _across[j]
				strip.add_vertex(start.lerp(end, 0.5 - p.z) + Vector3.UP * p.y)
		strip.generate_normals()
		strip.index()
		strip.set_material(source.surface_get_material(surface))
		strip.commit(ribbon)
	var edge: MeshInstance3D = _stage.solid(self, ribbon, Vector3.ZERO, null)
	edge.name = title


func _build_pylons() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _meshes[&"Pylon"]
	var poses: Array[Transform3D] = []
	for i in range(0, _centers.size(), 8 if _low else 4):
		var clear := true
		for sample in Trials.KART_GATE_SAMPLES:
			if absi(i - sample) < 2:
				clear = false
		if clear:
			var frame := _frame(i)
			for side: float in [-1.0, 1.0]:
				poses.append(Transform3D(frame.basis, frame.origin + side * _across[i] * 4.64))
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
	var posts := MultiMeshInstance3D.new()
	posts.multimesh = batch
	posts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(posts)


func _on_plane(p: Vector3, plane: Plane) -> Vector3:
	return p - Vector3.UP * (plane.distance_to(p) / plane.normal.y)


func _road_plane(p: Vector2, hint: int) -> Plane:
	# kart_seg is the nearest sample, which can be ahead of a contact patch.
	# Search on both sides and wrap over the start seam, even when reversing.
	for offset in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5]:
		var i := posmod(hint + int(offset), _centers.size())
		var j := (i + 1) % _centers.size()
		# The sample lines bound a strip. Its diagonal splits the two faces.
		if (_right[i] - _left[i]).cross(p - _left[i]) > 0.00001:
			continue
		if (_right[j] - _left[j]).cross(p - _left[j]) < -0.00001:
			continue
		var first := (_right[j] - _left[i]).cross(p - _left[i]) >= 0.0
		return _planes[2*i if first else 2*i+1]
	return _planes[2*hint]


func _paint_face(tool: SurfaceTool, face: PackedVector2Array, plane: Plane, lift: float) -> void:
	# Both input polygons are convex. Fan the clipped face in road winding.
	for i in range(1, face.size() - 1):
		var a := face[0]
		var b := face[i]
		var c := face[i+1]
		var area := (b - a).cross(c - a)
		if absf(area) < 0.000001:
			continue
		for p: Vector2 in ([a, b, c] if area > 0 else [a, c, b]):
			tool.set_normal(plane.normal)
			tool.add_vertex(_on_plane(Vector3(p.x, 0, p.y), plane) + Vector3.UP * lift)


func _paint_on_road(title: StringName, sample: int) -> MeshInstance3D:
	# Paint has no physical thickness. Clip the top faces to the asphalt
	# triangles so they cannot bridge a crest or disappear into the bank.
	var frame := _frame(sample)
	var source: Mesh = _meshes[title]
	var inlay := ArrayMesh.new()
	var faces: Array[PackedVector2Array] = []
	var planes: Array[Plane] = []
	for offset in range(-4, 4):
		var i := posmod(sample + offset, _centers.size())
		var j := (i + 1) % _centers.size()
		faces.append(PackedVector2Array([_left[i], _right[j], _right[i]]))
		faces.append(PackedVector2Array([_left[i], _left[j], _right[j]]))
		planes.append(_planes[2*i])
		planes.append(_planes[2*i+1])
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in range(0, indices.size(), 3):
			if normals[indices[t]].y < 0.9:
				continue
			var lift := 0.001 + points[indices[t]].y * 0.16
			var triangle := PackedVector2Array()
			for corner in 3:
				var v := points[indices[t+corner]]
				triangle.append(_xz(frame * Vector3(v.x, 0, v.z)))
			for i in faces.size():
				for polygon in Geometry2D.intersect_polygons(triangle, faces[i]):
					_paint_face(tool, polygon, planes[i], lift)
		tool.set_material(source.surface_get_material(surface))
		tool.index()
		tool.commit(inlay)
	var part: MeshInstance3D = _stage.solid(self, inlay, Vector3.ZERO, null)
	part.name = title
	return part


func _build_skyline() -> void:
	# Tower bases stay below the course with their crowns around the starting view.
	var towers := [
		Vector3(-24.0,-33.0,-42.0),Vector3(-26.0,-32.0,4.0),
		Vector3(28.0,-35.0,-76.0),Vector3(82.0,-34.0,-34.0),
		Vector3(84.0,-33.0,18.0),Vector3(24.0,-34.0,56.0),
		Vector3(-18.0,-33.0,42.0),Vector3(24.0,-29.0,-14.0)]
	var limit := 4 if _low else towers.size()
	var height := [38.0,32.0,46.0,48.0,38.0,40.0,34.0,22.0]
	var tower_height := [22.9,26.0,20.1,25.2,24.4,28.5,22.6]
	for i in limit:
		var variant := i%7
		var axes := Basis(Vector3.UP,float(i)*0.72)*Basis.from_scale(
			Vector3(3.25,height[i]/tower_height[variant],3.68))
		_stage.sculpt(self,SKYLINE,"Tower%d" % variant,Transform3D(axes,towers[i]))


func _build_city_blocks() -> void:
	# In the hall, place this layer beyond the existing modelled skyline.
	# A single draw handles every setback, lantern, spire and beacon.
	var count := 16 if _low else 24
	var blocks := MultiMesh.new()
	blocks.transform_format = MultiMesh.TRANSFORM_3D
	blocks.use_custom_data = true
	blocks.mesh = BoxMesh.new()
	blocks.instance_count = count * 5
	var origin := Vector3(26, -29, -10)
	var unit := 1.0
	if _stage.mapped:
		unit = 1.0 / _stage.scale.x
		origin = _stage.transform.affine_inverse() * Vector3(0, -11, 0)
	for i in count:
		var angle := TAU * (i + 0.34) / count
		var radius := (57.0 if _stage.mapped else 70.0) + 12.0 * (i % 2)
		var axis := Basis(Vector3.UP, angle)
		var base := origin + axis.z * radius * unit
		var width := 6.7 + 3.7 * absf(sin(i * 3.77))
		var height := (19.0 if _stage.mapped else 33.0) + 13.0 * absf(sin(i * 1.37 + 0.9))
		var tint := fposmod(0.618 * i + 0.17, 1.0)
		var levels := [Vector2(width, height), Vector2(width*0.74, 2.2 + i%4),
				Vector2(width*0.47, 1.43), Vector2(0.17, 1.8 + i%5), Vector2(0.47, 0.47)]
		for j in levels.size():
			var level: Vector2 = levels[j]
			var size := Vector3(level.x, level.y, level.x) * unit
			var at := base + Vector3.UP * size.y * 0.5
			var index := i*5 + j
			blocks.set_instance_transform(index, Transform3D(axis * Basis.from_scale(size), at))
			blocks.set_instance_custom_data(index, Color(roundf(level.x), roundf(level.y), tint, float(j == 4)))
			base.y += size.y
	var district := MultiMeshInstance3D.new()
	district.multimesh = blocks
	district.material_override = _shader(CITY)
	district.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(district)


func _build_boost_pads() -> void:
	for sample in Trials.KART_BOOST_SAMPLES:
		_paint_on_road(&"BoostPad", sample)
		var arrows := _paint_on_road(&"BoostChevrons", sample)
		var glow: StandardMaterial3D = _stage.unique_paint(_stage.CYAN, true)
		arrows.material_override = glow
		_pad_mats.append(glow)


func _road_pose_at(trial: Trials, metres: float) -> Transform3D:
	var m := fposmod(metres, trial.track_length)
	var j := maxi(0, trial.track_metres.bsearch(m, false) - 1)
	var k := (j + 1) % _centers.size()
	var seg_len := maxf(0.001, trial.track_points[j].distance_to(trial.track_points[k]))
	var w := clampf((m - trial.track_metres[j]) / seg_len, 0.0, 1.0)
	var p2 := trial.track_points[j].lerp(trial.track_points[k], w)
	var fwd := trial.track_tangents[j].lerp(trial.track_tangents[k], w).normalized()
	var road := _road_plane(p2, j)
	var center := _on_plane(Vector3(p2.x, 0, p2.y), road)
	return Transform3D(_surface_axes(fwd, road.normal), center)


func _build_jumps(trial: Trials) -> void:
	_ramp_mat = _shader(RAMP_SHADER)
	_hurdle_mat = _shader(HURDLE_SHADER)
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var skirts := SurfaceTool.new()
	skirts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var landing := SurfaceTool.new()
	landing.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := Trials.KART_HALF_WIDTH - 0.18
	var pylon_mat: StandardMaterial3D = _stage.paint(_stage.METAL, false, 0.6, 0.25)
	var neon_pink: StandardMaterial3D = _stage.paint(_stage.MAGENTA, true)
	var neon_gold: StandardMaterial3D = _stage.paint(_stage.GOLD, true)

	for sample in Trials.KART_JUMPS:
		var lip_m := trial.track_metres[sample]
		# 1. Curved launch ramp + short smooth back slope, exact match to Trials.ramp_profile.
		var slices := 14
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_gl := Vector3.ZERO
		var prev_gr := Vector3.ZERO
		var prev_v := 0.0
		for s in slices + 1:
			var frac := float(s) / float(slices)
			var d := lerpf(-Trials.RAMP_LENGTH, Trials.RAMP_BACK, frac)
			var h := Trials.ramp_profile(d).x
			var pose := _road_pose_at(trial, lip_m + d)
			var gl := pose.origin - pose.basis.x * hw
			var gr := pose.origin + pose.basis.x * hw
			var tl := gl + pose.basis.y * (h + 0.015)
			var tr := gr + pose.basis.y * (h + 0.015)
			var v := clampf((d + Trials.RAMP_LENGTH) / Trials.RAMP_LENGTH, 0.0, 1.0)
			if s > 0:
				# Top ramp deck
				deck.set_uv(Vector2(-1.0, prev_v)); deck.add_vertex(prev_l)
				deck.set_uv(Vector2(1.0, v)); deck.add_vertex(tr)
				deck.set_uv(Vector2(1.0, prev_v)); deck.add_vertex(prev_r)
				deck.set_uv(Vector2(-1.0, prev_v)); deck.add_vertex(prev_l)
				deck.set_uv(Vector2(-1.0, v)); deck.add_vertex(tl)
				deck.set_uv(Vector2(1.0, v)); deck.add_vertex(tr)
				# Left & right side skirts connecting deck cleanly to road
				for quad: Array in [
					[prev_gl, prev_l, tl, gl],
					[prev_r, prev_gr, gr, tr],
				]:
					skirts.add_vertex(quad[0]); skirts.add_vertex(quad[2]); skirts.add_vertex(quad[1])
					skirts.add_vertex(quad[0]); skirts.add_vertex(quad[3]); skirts.add_vertex(quad[2])
			prev_l = tl
			prev_r = tr
			prev_gl = gl
			prev_gr = gr
			prev_v = v

		# 2. Glowing neon laser hurdle / energy gap barrier past the ramp lip.
		var h_pose := _road_pose_at(trial, lip_m + Trials.HURDLE_DISTANCE)
		var hurdle_node := Node3D.new()
		hurdle_node.transform = h_pose
		add_child(hurdle_node)
		var span := hw * 2.0 - 0.16
		for side: float in [-1.0, 1.0]:
			_stage.box(hurdle_node, Vector3(0.28, Trials.HURDLE_HEIGHT + 0.42, 0.34),
					Vector3(side * (hw - 0.08), (Trials.HURDLE_HEIGHT + 0.42) * 0.5, 0.0), pylon_mat)
			_stage.box(hurdle_node, Vector3(0.32, 0.14, 0.38),
					Vector3(side * (hw - 0.08), Trials.HURDLE_HEIGHT + 0.44, 0.0), neon_gold)
		for bar_y: float in [0.34, 0.68, Trials.HURDLE_HEIGHT - 0.05]:
			_stage.box(hurdle_node, Vector3(span, 0.065, 0.065),
					Vector3(0.0, bar_y, 0.0), neon_gold if bar_y > 0.9 else neon_pink)
		var field_mesh := QuadMesh.new()
		field_mesh.size = Vector2(span, Trials.HURDLE_HEIGHT)
		var field: MeshInstance3D = _stage.solid(hurdle_node, field_mesh,
				Vector3(0.0, Trials.HURDLE_HEIGHT * 0.5, 0.0), _hurdle_mat)
		field.name = "HurdleField%d" % sample

		# 3. Mint-cyan landing zone stripes ahead of the hurdle.
		var land_start := Trials.HURDLE_DISTANCE + 3.4
		for stripe in 3:
			var m0 := lip_m + land_start + stripe * 2.4
			var m1 := m0 + 0.72
			var p0 := _road_pose_at(trial, m0)
			var p1 := _road_pose_at(trial, m1)
			var lw := hw * 0.72
			var a := p0.origin - p0.basis.x * lw + p0.basis.y * 0.018
			var b := p0.origin + p0.basis.x * lw + p0.basis.y * 0.018
			var c := p1.origin + p1.basis.x * lw + p1.basis.y * 0.018
			var d_pt := p1.origin - p1.basis.x * lw + p1.basis.y * 0.018
			landing.add_vertex(a); landing.add_vertex(c); landing.add_vertex(b)
			landing.add_vertex(a); landing.add_vertex(d_pt); landing.add_vertex(c)

	deck.generate_normals()
	skirts.generate_normals()
	landing.generate_normals()
	_stage.solid(self, deck.commit(), Vector3.ZERO, _ramp_mat).name = "JumpRamps"
	_stage.solid(self, skirts.commit(), Vector3.ZERO, _stage.paint(_stage.SLATE, false, 0.5, 0.35)).name = "RampSkirts"
	_stage.solid(self, landing.commit(), Vector3.ZERO, _stage.paint(_stage.MINT, true)).name = "LandingZones"


func _build_gates() -> void:
	for i in Trials.KART_GATE_SAMPLES.size():
		var sample := Trials.KART_GATE_SAMPLES[i]
		var gate := Node3D.new()
		gate.transform = _frame(sample)
		add_child(gate)
		_part(gate, &"Gantry")
		var glow: StandardMaterial3D = _stage.unique_paint(Color("22355c"), true)
		_part(gate, &"GateLights").material_override = glow
		var finish := i == Trials.KART_GATE_SAMPLES.size() - 1
		if finish:
			_part(gate, &"FinishCrown")
			_paint_on_road(&"FinishGrid", sample)
			if not _stage.mapped:
				_stage.cabinet(gate, "KartDesk", Vector3(5.86, -0.08, 0.15), -0.18, 0.91)
		# The last gate already says START / FINISH on its crown.
		if not finish:
			_stage.tag(gate, "GATE %02d" % (i + 1), Vector3(0, 4.388, 0.379), 0.435, _stage.IVORY)
		var diamond := BoxMesh.new()
		diamond.size = Vector3.ONE * 0.71
		var beacon: MeshInstance3D = _stage.solid(gate, diamond, Vector3(0, 6.17, 0), glow)
		beacon.rotation = Vector3(0.78, 0, 0.78)
		_gates.append(gate)
		_gate_mats.append(glow)
		_gate_beacons.append(beacon)


func _polish(paint: StandardMaterial3D) -> void:
	paint.rim_enabled = true
	paint.rim = 0.72
	paint.rim_tint = 0.58
	paint.clearcoat_enabled = not _low
	paint.clearcoat = 0.61
	paint.clearcoat_roughness = 0.19


func _build_kart() -> void:
	add_child(_kart)
	_kart.add_child(_body)
	for title in ["Chassis", "BucketSeat", "Pilot", "Spoiler", "Thrusters"]:
		var piece := _part(_body, title)
		for i in piece.mesh.get_surface_count():
			var source := piece.mesh.surface_get_material(i) as StandardMaterial3D
			if source and source.resource_name in ["Ultraviolet pearl", "Apricot enamel", "Titanium"]:
				var coat := source.duplicate() as StandardMaterial3D
				_polish(coat)
				piece.set_surface_override_material(i, coat)
	_steering = _part(_body, &"SteeringWheel", STEERING_AXIS)
	for title in WHEEL_NAMES:
		_wheels.append(_part(_kart, title))
	_radius = _wheels[0].mesh.get_aabb().size.y * 0.5
	_exhaust_mat = _shader(FLAME)
	var hoop: StandardMaterial3D = _stage.glow_mat(Color("a2faff"), 0.82)
	for side: float in [-1.0, 1.0]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.008
		cone.bottom_radius = 0.089
		cone.height = 1.0
		cone.radial_segments = 12
		var plume: MeshInstance3D = _stage.solid(_body, cone,
				Vector3(side * 0.227, 0.336, 1.025), _exhaust_mat)
		plume.rotation.x = PI * 0.5
		_exhausts.append(plume)
		var ring: MeshInstance3D = _stage.ring(_body, 0.115, 0.021, plume.position, hoop, 22)
		ring.rotation.x = PI * 0.5
		_rings.append(ring)
	_arrow = _part(self, &"Compass")


func _build_rivals() -> void:
	for ink: Color in [_stage.CYAN, _stage.MAGENTA, _stage.GOLD]:
		var rival := Node3D.new()
		add_child(rival)
		_rivals.append(rival)
		var enamel: StandardMaterial3D = _stage.unique_paint(ink)
		_polish(enamel)
		enamel.emission_enabled = true
		enamel.emission = ink
		enamel.emission_energy_multiplier = 0.36
		for title in ["Chassis", "Spoiler", "Pilot", "BucketSeat", "Thrusters"]:
			var part := _part(rival, title)
			for surface in part.mesh.get_surface_count():
				var material := part.mesh.surface_get_material(surface)
				if material.resource_name in ["Ultraviolet pearl", "Apricot enamel", "Pit lane", "Ice arc"]:
					part.set_surface_override_material(surface, enamel)
		_part(rival, &"SteeringWheel", STEERING_AXIS).rotation.x = -0.58
		for j in HUBS.size():
			var wheel := _part(rival, WHEEL_NAMES[j], HUBS[j] + Vector3.UP * _radius)
			_rival_wheels.append(wheel)


func _place_rivals(trial: Trials, delta: float) -> void:
	var limit := Trials.KART_HALF_WIDTH - Trials.KART_RADIUS * trial.kart_scale() - Trials.KART_SKIN
	var player_lat := trial._kart_lateral
	var min_sep := 2.30 * trial.kart_scale()
	var assigned: Array[float] = []
	for i in _rivals.size():
		var metres := fposmod(trial.rival_metres[i], trial.track_length)
		var j := maxi(0, trial.track_metres.bsearch(metres, false) - 1)
		var k := (j + 1) % _centers.size()
		var weight := (metres - trial.track_metres[j]) / maxf(0.001, trial.track_points[j].distance_to(trial.track_points[k]))
		var fwd := trial.track_tangents[j].lerp(trial.track_tangents[k], weight).normalized()
		# Independent weaving racing line for each rival across corners.
		var base_line := (i - 1) * 1.85 + 0.65 * sin(trial.rival_metres[i] * 0.11 + i * 2.1)
		var desired := clampf(base_line, -limit, limit)
		# Keep a clean passing corridor whenever near the player so rivals never clip the player kart.
		var gap := absf(trial.kart_progress - trial.rival_metres[i])
		if gap < 9.0:
			var clear_side := -1.0 if player_lat >= 0.0 else 1.0
			var safe_lat := clampf(player_lat + clear_side * min_sep, -limit, limit)
			if absf(safe_lat - player_lat) < min_sep * 0.78:
				safe_lat = clear_side * limit
			var avoid := 1.0 - smoothstep(3.8, 9.0, gap)
			desired = lerpf(desired, safe_lat, avoid)
		# Separate from earlier rivals when running side-by-side.
		for prev_idx in assigned.size():
			if absf(trial.rival_metres[i] - trial.rival_metres[prev_idx]) < 4.5:
				var diff := desired - assigned[prev_idx]
				if absf(diff) < 1.95:
					var push := 1.0 if diff >= 0.0 else -1.0
					desired = clampf(assigned[prev_idx] + push * 1.95, -limit, limit)
		var ease := 1.0 if trial.age == 0.0 else 1.0 - exp(-delta * 8.0)
		_rival_lines[i] = clampf(lerpf(_rival_lines[i], desired, ease), -limit, limit)
		assigned.append(_rival_lines[i])
		var lateral := _rival_lines[i]
		var pos := trial.track_points[j].lerp(trial.track_points[k], weight) + Vector2(-fwd.y, fwd.x) * lateral
		var road := _road_plane(pos, j)
		var r_jump := trial.rival_jump(metres)
		var air_h := r_jump.x * (0.45 if _quiet else 1.0)
		var air_p := r_jump.y * (0.45 if _quiet else 1.0)
		var center := _on_plane(Vector3(pos.x, 0, pos.y), road) + road.normal * air_h
		var axes := _surface_axes(fwd, road.normal) * Basis(Vector3.RIGHT, air_p)
		_rivals[i].transform = Transform3D(axes, center)
		for wheel in 4:
			_rival_wheels[i*4 + wheel].rotation.x = -trial.rival_metres[i] / _radius


func _surface_axes(forward: Vector2, up: Vector3) -> Basis:
	var back := Vector3(-forward.x, forward.dot(_xz(up)) / up.y, -forward.y).normalized()
	return Basis(up.cross(back).normalized(), up, back)


func _place_kart(trial: Trials, delta: float) -> void:
	var size := trial.kart_scale()
	var fwd := trial.kart_forward()
	var pos := trial.kart_pos
	var road := _road_plane(pos, trial.kart_seg)
	var ground := _on_plane(Vector3(pos.x, 0, pos.y), road)
	# Fit the chassis to the four road contacts so pitch/roll vary smoothly over face seams.
	var axes := _surface_axes(fwd, road.normal)
	var contacts := PackedVector3Array()
	for hub: Vector3 in HUBS:
		var at := ground + axes * hub * size
		contacts.append(_on_plane(at, _road_plane(_xz(at), trial.kart_seg)))
	var back := (contacts[2] - contacts[0]) + (contacts[3] - contacts[1])
	var right := (contacts[1] - contacts[0]) + (contacts[3] - contacts[2])
	axes = _surface_axes(fwd, back.cross(right).normalized())
	var air_height := trial.kart_air * (0.5 if _quiet else 1.0)
	var center := ground + axes.y * air_height
	_kart.transform = Transform3D(axes.scaled(Vector3.ONE * size), center)
	var steer := clampf(trial.kart_steer, -1.0, 1.0)
	var bank := 0.0 if _quiet else -steer * clampf(absf(trial.kart_speed) / 20.0, 0.0, 1.0) * 0.067
	var pitch := trial.kart_pitch * (0.45 if _quiet else 1.0)
	var squash := 0.0 if _quiet else -0.12 * sin(PI * clampf(trial.kart_landing, 0.0, 1.0))
	_body.position.y = squash
	_body.rotation = Vector3(pitch, 0.0, bank)
	_steering.basis = Basis(Vector3.RIGHT, -0.58) * Basis(Vector3.BACK, -steer * 0.68)

	if trial.age == 0.0:
		_roll = 0.0
	elif not trial.won and not trial.failed:
		# Positive velocity travels toward -Z. Roll around the steered local X.
		_roll = fposmod(_roll - trial.kart_speed * clampf(delta, 0.0, 0.1) / (_radius * size), TAU)
	# Compensate for the tiny change in support height between tread facets.
	var support := _radius * cos(wrapf(_roll, -TREAD_STEP * 0.5, TREAD_STEP * 0.5))
	var inverse := _kart.transform.affine_inverse()
	var air_blend := smoothstep(0.02, 0.25, air_height)
	for i in _wheels.size():
		var turn := -steer * 0.38 if i < 2 else 0.0
		var hub_local: Vector3 = HUBS[i]
		var local_air := hub_local + Vector3.UP * (_radius - 0.10 * air_blend)
		var local_pos := local_air
		var local_basis := Basis(Vector3.RIGHT, pitch * 0.65) * Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, _roll)
		if air_blend < 0.999:
			var at: Vector3 = _kart.transform * hub_local
			var plane := _road_plane(_xz(at), trial.kart_seg)
			var hub := plane.project(at) + plane.normal * support * size
			var wheel_axes := _surface_axes(fwd, plane.normal) * Basis(Vector3.UP, turn)
			var ground_pos := inverse * hub
			var ground_basis := axes.transposed() * wheel_axes * Basis(Vector3.RIGHT, _roll)
			local_pos = ground_pos.lerp(local_air, air_blend)
			local_basis = ground_basis.slerp(local_basis, air_blend)
		_wheels[i].transform = Transform3D(local_basis, local_pos)
	_arrow.position = center + axes.y * 1.72 * size


func _drive_effects(trial: Trials, surge: float) -> void:
	var speed := clampf(trial.kart_speed / 19.0, 0.0, 1.3)
	var length := 0.18 + speed * 0.55 + surge * 0.78
	_asphalt.set_shader_parameter(&"player", _xz(_kart.position))
	_asphalt.set_shader_parameter(&"rival_a", _xz(_rivals[0].position))
	_asphalt.set_shader_parameter(&"rival_b", _xz(_rivals[1].position))
	_asphalt.set_shader_parameter(&"rival_c", _xz(_rivals[2].position))
	_asphalt.set_shader_parameter(&"nitro", surge)
	_exhaust_mat.set_shader_parameter(&"power", surge)
	var phase := 0.32 if _quiet else 0.5 - 0.5 * cos(trial.age * 15.0)
	for outlet in _exhausts.size():
		var plume := _exhausts[outlet]
		var ring := _rings[outlet]
		# Render the same materials at idle, acceleration and full boost.
		plume.visible = not trial.won and not trial.failed
		ring.visible = plume.visible
		if not plume.visible:
			continue
		var nozzle := _kart.transform * _body.transform * Vector3(plume.position.x, 0.336, 1.025)
		var tip := nozzle + _kart.basis.z * length
		var reach := length
		for edge: PackedVector2Array in [_left, _right]:
			for offset in range(-4, 5):
				var i := posmod(trial.kart_seg + offset, edge.size())
				var hit: Variant = Geometry2D.segment_intersects_segment(
						_xz(nozzle), _xz(tip), edge[i], edge[(i+1) % edge.size()])
				if hit != null:
					reach = minf(reach, length * _xz(nozzle).distance_to(hit) /
							_xz(nozzle).distance_to(_xz(tip)))
		reach = maxf(reach, 0.001)
		# The mesh scales around its midpoint. Lock its broad end to the outlet.
		plume.scale = Vector3(1.0 + surge * 0.4, reach, 1.0 + surge * 0.4)
		plume.position.z = 1.025 + reach * 0.5
		ring.position.z = 1.025 + reach * surge * phase * 0.86
		ring.scale = Vector3.ONE * (1.0 + surge * (0.58 - 0.83 * phase))
	_arrow.visible = not trial.won and not trial.failed
	if _arrow.visible:
		var to_gate := trial.kart_gate_pos(trial.score) - _xz(_kart.position)
		if to_gate.length_squared() > 0.01:
			_arrow.rotation.y = atan2(-to_gate.x, -to_gate.y)


func present(trial: Trials, clock: float, delta: float) -> void:
	if _ramp_mat:
		_ramp_mat.set_shader_parameter(&"clock", 0.0 if _quiet else clock)
	if _hurdle_mat:
		_hurdle_mat.set_shader_parameter(&"clock", 0.0 if _quiet else clock)
	_place_kart(trial, delta)
	_place_rivals(trial, delta)
	_drive_effects(trial, maxf(trial.kart_surge, trial.kart_landing * 0.72))
	for i in _pad_mats.size():
		_pad_mats[i].albedo_color = _stage.CYAN.lerp(_stage.GOLD, trial.kart_pad_glow[i])
	for i in _gate_mats.size():
		var passed := i < trial.score or trial.won
		var active := not passed and i == trial.score
		var tint: Color = _stage.GOLD if active else Color("284375")
		_gate_mats[i].albedo_color = _stage.MINT if passed else tint
		_gate_beacons[i].visible = active
		if active and not _quiet:
			_gate_beacons[i].rotation.y = clock * 1.6
			_gate_beacons[i].position.y = 6.17 + 0.2 * sin(clock * 2.4)

	var forward := -_kart.basis.z.normalized()
	# The host presents a zero-duration frame on each key edge. Only a grid
	# reset may snap the camera. Smooth heading independently of road speed
	# so acceleration never adds a second, unintended change in chase distance.
	var surge := 0.0 if _quiet else trial.kart_surge
	var reset := not _cam_ready or trial.age == 0.0
	var k := 1.0 if reset else 1.0 - exp(-delta * (7.5 if _quiet else 12.0))
	_cam_forward = _cam_forward.lerp(forward, k).normalized()
	var target_air := trial.kart_air * (0.25 if _quiet else 0.45)
	_cam_air = target_air if reset else lerpf(_cam_air, target_air, 1.0 - exp(-delta * 7.5))
	var base_pos := _kart.position - Vector3.UP * (trial.kart_air * (0.5 if _quiet else 1.0) - _cam_air)
	_cam_pos = base_pos - _cam_forward * (6.65 + 0.65 * surge) + Vector3.UP * (3.15 + 0.25 * _cam_air)
	_cam_target = _kart.position + _cam_forward * 4.8 + Vector3.UP * 0.95
	_stage.camera.fov = 48.0 + 5.5 * surge
	_cam_ready = true
	_stage.aim_camera(_cam_pos, _cam_target)
	# When reversing or brushing a rail, cut away only an arch that would
	# obscure the vehicle or intersect the camera's near plane.
	for gate in _gates:
		var inv := gate.transform.inverse()
		var eye := inv * _cam_pos
		var focus := inv * (_kart.position + Vector3.UP * 0.75)
		var depth := 0.84 if _stage.mapped else 0.52
		var crossing := eye.lerp(focus, clampf(eye.z / (eye.z - focus.z), 0.0, 1.0)) \
				if not is_equal_approx(eye.z, focus.z) else eye
		gate.visible = absf(crossing.z) > depth or absf(crossing.x) > 5.35 or (
				absf(crossing.x) < 4.0 and crossing.y < minf(3.76, 6.85 - absf(crossing.x)))
