extends Node3D
## The Rooftop Circuit's road and everything beside it: rails, the launch,
## boost pads and cans, the start gantry, stands with a crowd, boards and lamps.
## All of it is placed along circuit_track.gd, so road and race cannot differ.
const Track = preload("res://game/scale/activities/neon/circuit_track.gd")
const KIT := preload("res://assets/props/minigames/neon_circuit.glb")

const RAIL_LEFT := Color("22e0ff")
const RAIL_RIGHT := Color("ff3f8e")
const SHIRTS := [Color("ff4b74"), Color("ffb531"), Color("35d3e6"), Color("f6efe0"), Color("8d6bff"), Color("45e0a0")]

# UV is in metres right of the middle and along the lap. UV2 holds half the
# width and the racing line.
const ASPHALT := """
shader_type spatial;
uniform vec4 karts[6];
uniform float glow[6];
uniform float lap;
varying vec2 ground;
void vertex() { ground = VERTEX.xz; }
float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031,0.1030,0.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void fragment() {
	float edge = UV2.x-abs(UV.x);
	float blur = min(fwidth(UV.x)+fwidth(UV.y)*0.25,0.6);
	float grain = (hash21(floor(ground*14.0))-0.5)*(1.0-smoothstep(0.03,0.16,fwidth(ground.x)+fwidth(ground.y)));
	float worn = exp(-pow((UV.x-UV2.y)/1.5,2.0));
	vec3 tar = vec3(0.060,0.071,0.135)*(1.0+0.35*grain)*(1.0-0.42*worn);
	// Wide plates across the road give the eye something to measure speed by.
	float plate = step(0.5,fract(UV.y/16.0));
	tar *= 0.90+0.20*plate;
	vec3 rail = UV.x < 0.0 ? vec3(0.02,0.72,1.0) : vec3(1.0,0.05,0.36);
	vec3 light = rail*(0.30*exp(-edge*1.1)+0.05*exp(-edge*0.32));
	float line = 1.0-smoothstep(0.09,0.09+blur,abs(edge-1.25));
	light += vec3(0.75,0.82,1.0)*line*0.62;
	float dash = step(fract(UV.y/9.0),0.42)*(1.0-smoothstep(0.08,0.08+blur,abs(UV.x)));
	light += vec3(0.75,0.82,1.0)*dash*0.55;
	// The start line: three rows of checks.
	float from = min(UV.y,lap-UV.y);
	if (from < 1.5) {
		vec2 check = floor(vec2(UV.x,UV.y+30.0)/1.0);
		float white = mod(check.x+check.y,2.0);
		tar = mix(vec3(0.02),vec3(0.9,0.88,0.82),abs(white));
		light = tar*0.5;
	}
	for (int i = 0; i < 6; i++) {
		vec2 d = ground-karts[i].xy;
		float s = sin(karts[i].z);
		float c = cos(karts[i].z);
		vec2 own = vec2(d.x*c-d.y*s,d.x*s+d.y*c);
		float r = length(own/vec2(1.12,1.62));
		float lift = karts[i].w;
		float shade = (1.0-smoothstep(0.55,1.15+lift*0.25,r))*(0.82-min(0.5,lift*0.16));
		tar *= 1.0-shade;
		light *= 1.0-shade;
		light += mix(vec3(0.0,0.35,0.6),vec3(1.0,0.42,0.05),glow[i])*(0.10+0.7*glow[i])*exp(-max(0.0,r-0.9)*3.2)*step(0.9,r);
	}
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(tar) : tar;
	EMISSION = OUTPUT_IS_SRGB ? sqrt(light) : light;
	ROUGHNESS = 0.42;
	METALLIC = 0.12;
	SPECULAR = 0.5;
}
"""
# Vertex colour is the paint, its alpha how much it shines. UV.y runs along
# the lap; UV.x picks a pattern: 1 kerb stones, 2 panels.
const RAILS := """
shader_type spatial;
render_mode cull_disabled;
void fragment() {
	vec3 paint = COLOR.rgb;
	float shine = COLOR.a;
	float far = clamp(fwidth(UV.y)*0.5,0.0,1.0);
	if (UV.x > 0.5 && UV.x < 1.5) {
		float stone = mix(step(0.5,fract(UV.y/3.0)),0.5,smoothstep(0.3,1.0,far));
		paint = mix(vec3(0.92,0.10,0.18),vec3(0.96,0.92,0.84),stone);
		shine = 0.34;
	} else if (UV.x > 1.5) {
		float span = fract(UV.y/12.0);
		float panel = step(0.04,span)*step(span,0.96);
		paint = mix(vec3(0.02,0.03,0.08),paint,panel);
		float mark = step(0.40,span)*step(span,0.60);
		float bars = step(0.5,fract(span*25.0));
		paint = mix(paint,vec3(1.0,0.70,0.20),mark*bars*(1.0-smoothstep(0.2,0.8,far)));
		shine += mark*bars*0.4;
	}
	vec3 tone = pow(paint,vec3(2.2));
	ALBEDO = OUTPUT_IS_SRGB ? paint : tone;
	EMISSION = (OUTPUT_IS_SRGB ? paint : tone)*shine*1.7;
	ROUGHNESS = 0.42;
	METALLIC = 0.1;
}
"""
const ARROWS := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float clock;
uniform float hit;
uniform float ramp;
void fragment() {
	// UV.x from -1 to 1 across, UV.y in metres against the way of travel.
	float w = fract(UV.y*0.42-abs(UV.x)*0.62+clock*1.5);
	float bar = smoothstep(0.42,0.50,w)*(1.0-smoothstep(0.86,0.94,w));
	float side = smoothstep(0.90,0.94,abs(UV.x));
	vec3 hue = mix(vec3(0.10,0.86,1.0),vec3(1.0,0.78,0.20),max(hit,ramp));
	vec3 col = mix(vec3(0.05,0.07,0.20),hue,max(bar,side));
	col += hue*hit*0.5;
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2))*(1.0+0.9*max(bar,side));
}
"""
# Each fan jumps in its own time, higher while the karts pass and at the end.
const CHEER := """
shader_type spatial;
uniform vec3 skin : source_color;
uniform float shirt;
uniform float clock;
uniform float joy;
varying vec3 dye;
void vertex() {
	float beat = abs(sin(clock*(4.6+INSTANCE_CUSTOM.y)+INSTANCE_CUSTOM.x*6.28));
	VERTEX.y += beat*(0.05+0.30*joy);
	VERTEX.x += sin(clock*3.1+INSTANCE_CUSTOM.x*9.0)*0.10*VERTEX.y*joy;
	dye = mix(skin,INSTANCE_CUSTOM.zzz*0.0+COLOR.rgb,shirt);
}
void fragment() {
	ALBEDO = dye;
	EMISSION = dye*0.32;
	ROUGHNESS = 0.7;
}
"""

var track: Track = Track.shared() as Track
var asphalt: ShaderMaterial
var lamps: Array[MeshInstance3D] = []
var cans: Array[MeshInstance3D] = []
var _pads: Array[ShaderMaterial] = []
var _ramp: ShaderMaterial
var _crowd: Array[ShaderMaterial] = []
var _blimp: MeshInstance3D
var _low := false
var _calm := false
var _parts := {}
var _joy := 0.0
var _lamp_paint := {}


func setup(low: bool, calm: bool) -> void:
	_low = low
	_calm = calm
	var kit := KIT.instantiate()
	for piece: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
		_parts[piece.name] = piece.mesh
	kit.free()
	track.prepare()
	_road()
	_launch()
	_pads_and_cans()
	_start()
	_beside_the_road()
	_blimp = _one("Blimp", Transform3D.IDENTITY)
	advance(0.0, 0.0, null)


static func shader(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material


func _show(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _one(title: String, pose: Transform3D) -> MeshInstance3D:
	var part := _show(_parts[title], null)
	part.name = title
	part.transform = pose
	return part


func _many(title: String, poses: Array[Transform3D]) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _parts[title] if title in _parts else null
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
	var part := MultiMeshInstance3D.new()
	part.name = title + "Row"
	part.multimesh = batch
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


# ---- the road ----

## The outline of one rail, from the road's edge outwards and down: metres past
## the edge, height, paint, pattern. A pair of points makes one face.
static func _rail_shape(neon: Color) -> Array:
	var wall := Color("2c3f86", 0.10)
	var back := Color("1a2350", 0.06)
	return [
		[-0.85, 0.005, 0.0, 0.10, Color.WHITE, 1.0],
		[0.0, 0.10, 0.10, 1.02, wall, 2.0],
		[0.08, 1.02, 0.10, 1.22, Color(neon, 1.0), 0.0],
		[0.10, 1.22, 0.42, 1.22, Color(neon, 1.0), 0.0],
		[0.42, 1.22, 0.42, 1.02, Color(neon, 1.0), 0.0],
		[0.42, 1.02, 0.62, -0.55, back, 0.0],
		[0.62, -0.55, 0.62, -0.75, Color("ffb23c", 0.7), 0.0],
		[0.62, -0.75, -2.4, -1.5, back, 0.0]]


## Rails, kerbs and the slab under the road as one surface. `zoom` and `every`
## make the lighter copy that stands in the hall.
static func rails(track: Track, zoom := 1.0, every := 1, with_road := false) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var paints := PackedColorArray()
	var marks := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows := ceili(float(track.count) / every)
	var faces := []
	for side: float in [-1.0, 1.0]:
		for shape: Array in _rail_shape(RAIL_LEFT if side < 0.0 else RAIL_RIGHT):
			faces.append([side] + shape)
	if with_road:
		faces.append([1.0, 0.0, 0.0, 0.0, 0.0, Color("333c66", 0.10), -1.0])
	var wide := faces.size() * 2
	for row in rows + 1:
		var i := (row * every) % track.count
		var metres := i * track.step
		var middle := Vector3(track.points[i].x, track.heights[i], track.points[i].y)
		var way := track.tangents[i]
		var across := Vector3(-way.y, -track.banks[i], way.x)
		var lift := guard(track, metres)
		for face: Array in faces:
			var side: float = face[0]
			var a: Vector3
			var b: Vector3
			if face[6] < 0.0:
				a = middle - across * track.widths[i]
				b = middle + across * track.widths[i]
			else:
				var edge := middle + across * side * track.widths[i]
				a = edge + across * side * face[1] + Vector3.UP * (face[2] + (lift if face[2] > 0.05 else 0.0))
				b = edge + across * side * face[3] + Vector3.UP * (face[4] + (lift if face[4] > 0.05 else 0.0))
			var normal := (b - a).cross(Vector3(way.x, track.slopes[i], way.y)).normalized() * side
			points.append_array([a * zoom, b * zoom])
			normals.append_array([normal, normal])
			paints.append_array([face[5], face[5]])
			var run := metres if row < rows else track.length
			marks.append_array([Vector2(maxf(0.0, face[6]), run), Vector2(maxf(0.0, face[6]), run)])
		if row:
			for f in faces.size():
				var p := (row - 1) * wide + f * 2
				var q := row * wide + f * 2
				indices.append_array([p, q, p + 1, p + 1, q, q + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = paints
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The rails rise with the launch and come down again after it.
static func guard(track: Track, metres: float) -> float:
	var d := track.past_lip(metres)
	return track.ramp(metres) if d <= 0.0 else Track.RAMP_HEIGHT * (1.0 - smoothstep(0.0, 26.0, d))


func _road() -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var marks := PackedVector2Array()
	var hints := PackedVector2Array()
	var indices := PackedInt32Array()
	const COLUMNS := 4
	for row in track.count + 1:
		var i := row % track.count
		var way := track.tangents[i]
		var across := Vector3(-way.y, -track.banks[i], way.x)
		var normal := across.cross(Vector3(way.x, track.slopes[i], way.y)).normalized()
		var middle := Vector3(track.points[i].x, track.heights[i], track.points[i].y)
		for k in COLUMNS + 1:
			var lateral := track.widths[i] * (2.0 * k / COLUMNS - 1.0)
			points.append(middle + across * lateral)
			normals.append(normal)
			marks.append(Vector2(lateral, row * track.step))
			hints.append(Vector2(track.widths[i], track.line[i]))
		if row:
			for k in COLUMNS:
				var p := (row - 1) * (COLUMNS + 1) + k
				var q := p + COLUMNS + 1
				indices.append_array([p, q, p + 1, p + 1, q, q + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = marks
	arrays[Mesh.ARRAY_TEX_UV2] = hints
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	asphalt = shader(ASPHALT)
	asphalt.set_shader_parameter(&"lap", track.length)
	_show(mesh, asphalt).name = "Road"
	mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rails(track))
	_show(mesh, shader(RAILS)).name = "Rails"


## A strip lying on the road from one place to another, over the launch too.
func _strip(from: float, to: float, side: float, half: float, lift: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := ceili((to - from) / 1.0)
	var last := []
	for i in steps + 1:
		var metres := lerpf(from, to, float(i) / steps)
		var row := []
		for s: float in [-1.0, 1.0]:
			var p := track.at(metres, side + s * half)
			row.append(Vector3(p.x, track.height_at(metres, side + s * half) + lift, p.y))
		if i:
			var u := from + (to - from) * float(i - 1) / steps - to
			var v := metres - to
			for corner: Array in [[last[0], -1.0, u], [row[0], -1.0, v], [last[1], 1.0, u], [last[1], 1.0, u], [row[0], -1.0, v], [row[1], 1.0, v]]:
				tool.set_uv(Vector2(corner[1], -corner[2]))
				tool.add_vertex(corner[0])
		last = row
	return tool.commit()


func _launch() -> void:
	_ramp = shader(ARROWS)
	_ramp.set_shader_parameter(&"ramp", 1.0)
	var half := track.width_at(track.lip) - 0.1
	_show(_strip(track.lip - Track.RAMP_LENGTH, track.lip - 0.01, 0.0, half, 0.02), _ramp).name = "Launch"
	# The drop behind the lip.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := []
	for s: float in [-1.0, 1.0]:
		var p := track.at(track.lip, s * half)
		var top := track.height_at(track.lip - 0.01, s * half)
		corners.append_array([Vector3(p.x, top, p.y), Vector3(p.x, top - Track.RAMP_HEIGHT, p.y)])
	for k: int in [0, 1, 2, 2, 1, 3]:
		tool.add_vertex(corners[k])
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("ffb23c")
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	_show(tool.commit(), dark)
	var under := track.pose(track.lip)
	_one("Hoop", _upright(under, 0.0))


func _pads_and_cans() -> void:
	for pad in track.pads:
		var paint := shader(ARROWS)
		_pads.append(paint)
		_show(_strip(pad.x - Track.PAD_LENGTH / 2, pad.x + Track.PAD_LENGTH / 2, pad.y, Track.PAD_HALF, 0.02), paint)
	for can in track.cans:
		var pose := track.pose(can.x, can.y)
		pose.origin += Vector3.UP * 1.05
		cans.append(_one("Can", pose))


## Level ground beside a place on the lap; -Z still points along the lap.
func _upright(pose: Transform3D, right: float) -> Transform3D:
	var back := Vector3(pose.basis.z.x, 0, pose.basis.z.z).normalized()
	var axes := Basis(Vector3.UP.cross(back), Vector3.UP, back)
	return Transform3D(axes, pose.origin + axes.x * right)


func _place(metres: float, past_edge: float, side: float) -> Transform3D:
	var pose := track.pose(metres)
	pose.origin.y -= track.ramp(metres)
	var spot := _upright(pose, side * (track.width_at(metres) + past_edge))
	spot.origin.y -= side * track.width_at(metres) * track.bank_at(metres)
	return spot


func _start() -> void:
	var gate := _upright(track.pose(0.0), 0.0)
	_one("StartGantry", gate)
	for i in 4:
		var lamp := _show(_parts["StartLamp"], null)
		lamp.transform = gate * Transform3D(Basis.IDENTITY, Vector3((i - 1.5) * 1.7, 5.52, 0.56))
		lamps.append(lamp)
	for title: String in ["off", "red", "green"]:
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = {"off": Color("2a3152"), "red": Color("ff3a4d"), "green": Color("5bffb0")}[title]
		_lamp_paint[title] = paint
	var boxes: Array[Transform3D] = []
	for row in 6:
		var spot := track.pose(-5.0 - 4.6 * row, 2.9 if row % 2 else -2.9)
		boxes.append(spot)
	_many("GridBox", boxes)


func _beside_the_road() -> void:
	var stands: Array[Transform3D] = []
	# Both sides of the start, the outside of the hairpins, the landing.
	for metres: float in [-52, -39, -26, -13, 14, 27, 40, 53]:
		stands.append(_place(metres, 1.5, 1.0))
	for metres: float in [-39, -26, 27, 40]:
		stands.append(_place(metres, 1.5, -1.0) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	for lap: float in [0.315, 0.332, 0.349, 0.742, 0.757, 0.772]:
		stands.append(_place(lap * track.length, 1.5, 1.0))
	for lap: float in [0.545, 0.556]:
		stands.append(_place(lap * track.length, 1.5, -1.0) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	_many("Stand", stands)
	_fill(stands)
	var boards: Array[Transform3D] = []
	var tyres: Array[Transform3D] = []
	var lamps_at: Array[Transform3D] = []
	var piers: Array[Transform3D] = []
	var last_board := -100.0
	var i := 0
	while i < track.count:
		var metres := i * track.step
		var bend := track.bends[i]
		var side := -signf(bend)
		if absf(bend) > 0.017 and metres - last_board > 13.0:
			last_board = metres
			var pose := _place(metres, 1.6, side)
			if not _taken(pose.origin, stands, 9.0):
				# Face the karts that come towards it.
				pose.basis = pose.basis * Basis(Vector3.UP, side * 0.35)
				pose.origin.y += 0.75
				boards.append(pose if bend > 0.0 else pose * Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 3.5, 0)))
				if absf(bend) > 0.026:
					tyres.append(_place(metres + 5.0, 1.2, side))
					tyres[-1].origin.y += 0.5
		if i % 24 == 6:
			var pole := 1.0 if (i / 24) % 2 else -1.0
			var pose := _place(metres, 1.3, pole)
			if not _taken(pose.origin, stands, 7.5) and absf(track.past_lip(metres)) > 24.0:
				lamps_at.append(pose if pole > 0.0 else pose * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
		# Piers down to the city, except over the arena's own roof.
		var hall := track.points[i] * Track.SCALE - Vector2(1.0, -2.5)
		if i % 20 == 0 and (hall / Vector2(33.0, 25.5)).length() > 1.0:
			var pier := _upright(track.pose(metres), 0.0)
			pier.origin.y -= 48.0
			piers.append(Transform3D(pier.basis * Basis.from_scale(Vector3(3.4, 93.0, 1.5)), pier.origin))
		i += 1
	_many("ArrowBoard", boards)
	_many("Tyres", tyres)
	_many("Mast", lamps_at)
	var horns: Array[Transform3D] = []
	for spot: Array in [[8.0, 1.0], [8.0, -1.0], [track.lip - 24.0, 1.0], [track.lip - 24.0, -1.0], [track.lip + 60.0, 1.0]]:
		horns.append(_place(spot[0], 2.2, spot[1]))
	_many("Speaker", horns)
	var pillar := BoxMesh.new()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("222c5a")
	stone.roughness = 0.5
	pillar.material = stone
	_parts["Pier"] = pillar
	_many("Pier", piers)


func _taken(at: Vector3, others: Array[Transform3D], reach: float) -> bool:
	for other in others:
		if other.origin.distance_to(at) < reach:
			return true
	return false


func _fill(stands: Array[Transform3D]) -> void:
	var luck := RandomNumberGenerator.new()
	luck.seed = 24
	var seats: Array[Transform3D] = []
	for stand in stands:
		for step in 4:
			for seat in 12:
				if luck.randf() < (0.45 if _low else 0.14):
					continue
				var at := Vector3(0.9 + step * 1.25 - 0.1, 0.8 + step * 0.72, (seat - 5.5) * 0.98)
				seats.append(stand * Transform3D(Basis(Vector3.UP, PI / 2 + luck.randf_range(-0.4, 0.4)) * luck.randf_range(0.92, 1.12), at))
	var mesh: ArrayMesh = _parts["Fan"].duplicate()
	for surface in mesh.get_surface_count():
		var paint := shader(CHEER)
		var skin: bool = mesh.surface_get_material(surface).resource_name == "Fan face"
		paint.set_shader_parameter(&"skin", Color("ffc79a"))
		paint.set_shader_parameter(&"shirt", 0.0 if skin else 1.0)
		mesh.surface_set_material(surface, paint)
		_crowd.append(paint)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = seats.size()
	for i in seats.size():
		batch.set_instance_transform(i, seats[i])
		batch.set_instance_color(i, SHIRTS[luck.randi() % SHIRTS.size()])
		batch.set_instance_custom_data(i, Color(luck.randf(), luck.randf() * 2.0, 0, 0))
	var part := MultiMeshInstance3D.new()
	part.name = "Crowd"
	part.multimesh = batch
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


# ---- what moves ----

func advance(clock: float, delta: float, race) -> void:
	var beat := 0.0 if _calm else clock
	_ramp.set_shader_parameter(&"clock", beat)
	for i in _pads.size():
		_pads[i].set_shader_parameter(&"clock", beat)
		_pads[i].set_shader_parameter(&"hit", race.pad_glow[i] if race else 0.0)
	var want := 0.25
	var red := 0
	var green := false
	if race:
		var me = race.karts[0]
		if race.phase == race.Phase.DONE or race.clock < 4.0 and race.phase == race.Phase.RACE:
			want = 1.0
		elif absf(wrapf(me.metres, -track.length / 2, track.length / 2)) < 90.0:
			want = 0.8
		red = clampi(ceili(race.clock + 3.0) + 1, 0, 3) if race.phase == race.Phase.GRID else 0
		green = race.phase != race.Phase.GRID
		for i in cans.size():
			cans[i].visible = race.can_wait[i] <= 0.0
			if not _calm:
				cans[i].rotation.y = clock * 2.2 + i
	_joy = lerpf(_joy, want * (0.3 if _calm else 1.0), 1.0 - exp(-delta * 3.0))
	for paint in _crowd:
		paint.set_shader_parameter(&"clock", clock)
		paint.set_shader_parameter(&"joy", _joy)
	for i in lamps.size():
		lamps[i].material_override = _lamp_paint["green" if green else "red" if i < red else "off"]
	# The airship circles over the arena.
	var turn := (0.0 if _calm else clock * 0.045) + 0.7
	var middle := Vector3(5.0, 140.0, -10.0)
	_blimp.position = middle + Vector3(cos(turn) * 95.0, 4.0 * sin(turn * 3.0), sin(turn) * 85.0)
	_blimp.basis = Basis(Vector3.UP, -turn + PI) * 1.9
