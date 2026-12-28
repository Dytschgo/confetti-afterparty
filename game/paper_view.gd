extends Node3D

const PAPER_ATLAS = preload("res://assets/art/confetti-pieces.png")
const PAPER_SHADER = preload("res://game/confetti.gdshader")
# The last two silhouettes use an opaque crop of the torn square's tissue texture.
const ATLAS_REGIONS := [
	Rect2i(82, 265, 484, 172),
	Rect2i(744, 160, 372, 357),
	Rect2i(112, 731, 411, 420),
	Rect2i(665, 784, 525, 308),
	Rect2i(808, 216, 248, 248),
	Rect2i(808, 216, 248, 248),
]
const SHAPE_MIX := [0, 1, 4, 2, 3, 5, 0, 2, 1, 3, 4, 5]
const COLORS := [Color("#ff526a"), Color("#ffe373"), Color("#4cf2cb"),
	Color("#ff83d5"), Color("#98eb76"), Color("#79adff"), Color("#ff984b")]
const FLOOR_HEIGHT := 0.016
const BANK_PAPER_SCALE := 1.68
const HIDDEN := Transform3D(Vector3(0.001, 0, 0), Vector3(0, 0.001, 0), Vector3(0, 0, 0.001), Vector3(0, -8, 0))
const EFFECT_LIMIT := 256
const FOIL_DELAY := 4.0
const FOIL_LAST := 10
var _foil_left := -1
var _foil_time := 0.0
var _foil_active := false

var chunks: Array[MultiMesh] = []
var chunk_for := PackedInt32Array()
var slot_for := PackedInt32Array()
var piece_aspects := PackedVector2Array()
var quad := QuadMesh.new()
var effects: MultiMesh
var packed_effects: MultiMesh
var flies: Array[Dictionary] = []
var intake_flights := 0
var _supports := {}
var _above := {}
var _heights := {}
var _settling := {}
## Paper the fan carries without a flight of its own: when it lands, and which.
var _arrivals: Array[Vector2] = []
var _wind := 0.0
var field
var show_static := false
var low := false:
	set(enabled):
		low = enabled
		var shader_material := quad.material as ShaderMaterial
		if shader_material != null:
			shader_material.set_shader_parameter("paper_scale", 1.12 if low else 1.0)
			shader_material.set_shader_parameter("steady_foil", low)

func setup(source, low_graphics: bool, excluded := Callable()) -> void:
	field = source
	low = low_graphics
	quad.size = Vector2(1, 1)
	quad.subdivide_width = 1
	var mat := ShaderMaterial.new()
	mat.shader = PAPER_SHADER
	mat.set_shader_parameter("paper_atlas", PAPER_ATLAS)
	mat.set_shader_parameter("paper_scale", 1.12 if low else 1.0)
	mat.set_shader_parameter("steady_foil", low)
	var atlas_size := PAPER_ATLAS.get_size()
	var atlas_regions := PackedVector4Array()
	for region: Rect2i in ATLAS_REGIONS:
		var origin := Vector2(region.position) / atlas_size
		var span := Vector2(region.size) / atlas_size
		atlas_regions.append(Vector4(origin.x, origin.y, span.x, span.y))
		piece_aspects.append(Vector2(region.size) / float(maxi(region.size.x, region.size.y)))
	mat.set_shader_parameter("atlas_regions", atlas_regions)
	quad.material = mat
	quad.orientation = PlaneMesh.FACE_Y
	chunk_for.resize(field.points.size())
	chunk_for.fill(-1)
	slot_for.resize(field.points.size())
	if not excluded.is_valid() and field.points.size() == field.DANCE and field.pile_begin < field.DANCE:
		_index_dance_hills()
	for cell in field.bins:
		var ids: PackedInt32Array = field.bins[cell]
		if excluded.is_valid():
			var loose := PackedInt32Array()
			for id in ids:
				if not excluded.call(id):
					loose.append(id)
			ids = loose
		if ids.is_empty():
			continue
		var batch := make_batch(ids.size())
		var chunk := chunks.size()
		chunks.append(batch)
		for slot in ids.size():
			var id := ids[slot]
			chunk_for[id] = chunk
			slot_for[id] = slot
			write_resting_piece(batch, slot, id)
	effects = make_batch(EFFECT_LIMIT)
	effects.visible_instance_count = 0

# Brief, staggered highlights use only the paper already drawn on the
# floor. No new markers, navigation information or hidden geometry.
func finish_light(delta: float, searching: bool) -> void:
	var left: int = field.left
	if not searching or left != _foil_left or left < 1 or left > FOIL_LAST:
		_foil_left = left
		_foil_time = 0.0
		if _foil_active:
			(quad.material as ShaderMaterial).set_shader_parameter("foil_clock",-1.0)
			_foil_active = false
		return
	_foil_time += delta
	if _foil_time >= FOIL_DELAY:
		_foil_active = true
		(quad.material as ShaderMaterial).set_shader_parameter("foil_clock",_foil_time - FOIL_DELAY)

func make_batch(count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	add_child(node)
	return batch

func set_packed_flight_mesh(mesh: Mesh) -> void:
	# The packed trial owns its own settlement. Restore its loose layer before drawing.
	_supports.clear()
	_above.clear()
	_settling.clear()
	var changed := _heights.keys()
	_heights.clear()
	for id in changed:
		write_resting_piece(chunks[chunk_for[id]],slot_for[id],id)
	if packed_effects == null:
		packed_effects = make_batch(EFFECT_LIMIT)
		packed_effects.visible_instance_count = 0
	packed_effects.mesh = mesh

func picked_packed(ids: PackedInt32Array, art_by_id: Dictionary) -> void:
	for id in ids:
		if flies.size() >= EFFECT_LIMIT:
			break
		var art: Dictionary = art_by_id[id]
		append_intake(id, art.origin, art)

func append_intake(id: int, origin: Vector3, packed_art := {}) -> void:
	var lane := (float((id * 17) % 23) / 22.0 - 0.5) * 2.0
	var fly := {"id": id, "intake_origin": origin, "time": 0.0,
		"duration": 0.30 + (id % 11) * 0.013, "lane": lane}
	if not packed_art.is_empty():
		fly.packed_art = packed_art
	flies.append(fly)
	intake_flights += 1

func paper_shape(id: int) -> int:
	return SHAPE_MIX[(id * 7 + (id >> 4)) % SHAPE_MIX.size()]

func set_paper_art(batch: MultiMesh, slot: int, id: int, lifted: float) -> void:
	var color_index := (id * 73 + floori(id / 7.0) * 17 + floori(id / 97.0)) % COLORS.size()
	var in_bank: bool = field.bank_papers.has(id)
	var fold := (0.25 + float((id * 3) % 7) * 0.10) * lerpf(0.004, 0.048 if in_bank else 0.023, lifted)
	var brightness := lerpf(0.84, 1.0, float((id * 11) % 13) / 12.0)
	batch.set_instance_color(slot, COLORS[color_index])
	# A negative w flags resting floor tissue. Keep the exact seam height in y.
	# Flights, bank pieces and the fan's 240 IDs retain their original data.
	var relief := lifted
	if batch != effects and not in_bank and id < field.pile_begin and field.heights[id] == 0.0 and lifted == 0.0:
		relief = -fold * 250.0
	var charged: bool = show_static and not field.cling.is_empty() and field.cling[id]!=0
	batch.set_instance_custom_data(slot, Color(float(paper_shape(id))+(6.0 if charged else 0.0), fold, brightness, relief))

func write_resting_piece(batch: MultiMesh, slot: int, id: int) -> void:
	var elevation: float = _heights.get(id,field.heights[id])
	var lifted := smoothstep(0.012, 0.18, elevation)
	set_paper_art(batch, slot, id, lifted)
	var pose := paper_transform(id, field.points[id], FLOOR_HEIGHT + elevation, paper_pitch(id, lifted)) if field.alive[id] else HIDDEN
	batch.set_instance_transform(slot, pose)

# A scrap's support is the surviving share of its original neighbours. The
# saved mask therefore reproduces the same slope in any collection order.
func _index_dance_hills() -> void:
	const R := 0.32
	for id in field.pile_begin:
		if not field.alive[id] or field.heights[id] <= 0.0:
			continue
		var point: Vector2 = field.points[id]
		var first: Vector2i = field.key(point - Vector2.ONE * R)
		var last: Vector2i = field.key(point + Vector2.ONE * R)
		var base := PackedInt32Array()
		for x in range(first.x,last.x+1):
			for z in range(first.y,last.y+1):
				for other in field.bins.get(Vector2i(x,z),[]):
					if other >= field.pile_begin or other == id or point.distance_squared_to(field.points[other]) > R*R:
						continue
					base.append(other)
					if not _above.has(other):
						_above[other] = []
					_above[other].append(id)
		if not base.is_empty():
			_supports[id] = base
			_heights[id] = _rest_height(id)

func _rest_height(id: int) -> float:
	var base: PackedInt32Array = _supports[id]
	var live := 0
	for other in base:
		live += field.alive[other]
	return field.heights[id] * (float(live) / base.size())

func _settle(delta: float) -> void:
	for id in _settling.keys():
		var fall: Vector3 = _settling[id]
		fall.z = minf(1.0,fall.z + delta / (0.16 + (id % 7) * 0.016))
		_heights[id] = lerpf(fall.x,fall.y,smoothstep(0.0,1.0,fall.z))
		if fall.z >= 1.0:
			_settling.erase(id)
			_heights[id] = _rest_height(id)
		else:
			_settling[id] = fall
		write_resting_piece(chunks[chunk_for[id]],slot_for[id],id)

func paper_pitch(id: int, lifted: float) -> float:
	var pitch_range := 1.72 if field.bank_papers.has(id) else 1.04
	return (float((id * 17) % 19) / 18.0 - 0.5) * lerpf(0.14, pitch_range, lifted)

func paper_transform(id: int, point: Vector2, height := FLOOR_HEIGHT, tilt := 0.0) -> Transform3D:
	var shape := paper_shape(id)
	var size := piece_aspects[shape] * (0.082 + float(id % 11) * 0.0054)
	# Preserve the long silhouette while giving strips enough width to read at a distance.
	if shape == 0 or shape == 3:
		size *= 1.24
	var in_bank: bool = field.bank_papers.has(id)
	if in_bank:
		size *= BANK_PAPER_SCALE
	var scaled := Basis.IDENTITY.scaled(Vector3(size.x, 1.0, size.y))
	var yaw := Basis(Vector3.UP, id * 2.137)
	var angled := yaw * Basis(Vector3.RIGHT, tilt) if in_bank else yaw.rotated(Vector3.RIGHT, tilt)
	return Transform3D(angled * scaled, Vector3(point.x, height + (id % 7) * 0.001, point.y))

func hide_piece(id: int) -> void:
	if chunk_for[id] >= 0:
		chunks[chunk_for[id]].set_instance_transform(slot_for[id], HIDDEN)

func picked(ids: PackedInt32Array, toward: Vector2, impacts := {}, into_intake := false, cluster := PackedInt32Array()) -> void:
	var limit := EFFECT_LIMIT if into_intake else (18 if low else 48)
	var nearby := {}
	for id in ids:
		if _above.has(id):
			for other in _above[id]:
				if field.alive[other]:
					nearby[other] = true
		_settling.erase(id)
		hide_piece(id)
		# Keep paths already on screen and suppress excess flights after removing their resting art.
		if flies.size() >= limit:
			continue
		var point: Vector2 = field.points[id]
		var height: float = FLOOR_HEIGHT + _heights.get(id,field.heights[id])
		if into_intake:
			var origin: Vector3 = impacts.get(id, Vector3(point.x, height + (id % 7) * 0.001, point.y))
			append_intake(id, origin)
			if cluster.has(id):
				var seed: Vector2 = field.points[cluster[0]]
				var lead := Vector3(seed.x,FLOOR_HEIGHT+field.heights[cluster[0]]+0.19,seed.y)
				flies.back().cluster = lead.lerp(origin,0.13)
				flies.back().duration = 0.36+cluster.find(id)*0.008
				flies.back().lane *= 0.24
		else:
			var origin: Vector3 = impacts.get(id, Vector3(point.x, height, point.y))
			flies.append({"id": id, "origin": Vector2(origin.x, origin.z), "target": toward, "time": 0.0,
				"duration": 0.25 + (id % 7) * 0.011, "arc": 0.39, "settle": false,
				"origin_height": origin.y, "target_height": FLOOR_HEIGHT + 0.10})
	for id in nearby:
		_settling[id] = Vector3(_heights[id],_rest_height(id),0.0)

func gust() -> void:
	for id in range(field.pile_begin, field.points.size()):
		hide_piece(id)
		if not field.alive[id] or (low and id % 3 != 0):
			continue
		if flies.size() >= EFFECT_LIMIT:
			continue
		flies.append({"id": id, "origin": field.points[id], "target": field.lane_destination(id), "time": -float(id % 17) * 0.035,
			"duration": 1.15 + (id % 17) * 0.062, "arc": 0.85 + (id % 9) * 0.17, "settle": true,
			"origin_height": FLOOR_HEIGHT + field.heights[id], "target_height": FLOOR_HEIGHT})

## A gust the player aimed. The field already holds the new places. A sample of
## the paper flies there in sight, the rest is laid down along the way.
func blow(ids: PackedInt32Array, origins: PackedVector3Array, seconds: float) -> void:
	_settling.clear()
	_supports.clear()
	_above.clear()
	_heights.clear()
	_index_dance_hills()
	_arrivals.clear()
	_wind = 0.0
	var every := maxi(1, ceili(ids.size() / (80.0 if low else 220.0)))
	for i in ids.size():
		var id := ids[i]
		hide_piece(id)
		var start := float(i % 13) / 13.0 * seconds * 0.25
		if i % every == 0 and flies.size() < EFFECT_LIMIT:
			flies.append({"id": id, "origin": Vector2(origins[i].x, origins[i].z), "target": field.points[id], "time": -start,
				"duration": seconds * (0.55 + 0.15 * float(i % 7) / 7.0), "arc": 0.5 + (id % 9) * 0.13, "settle": true, "land": true,
				"origin_height": origins[i].y + FLOOR_HEIGHT, "target_height": FLOOR_HEIGHT + field.heights[id]})
		else:
			_arrivals.append(Vector2(seconds * (0.5 + 0.42 * float(i % 17) / 17.0), id))
	_arrivals.sort()
	_arrivals.reverse()

func _land(delta: float) -> void:
	_wind += delta
	while not _arrivals.is_empty() and _arrivals[-1].x <= _wind:
		var id := int(_arrivals.pop_back().y)
		write_resting_piece(chunks[chunk_for[id]], slot_for[id], id)

func settle_pile() -> void:
	flies.clear()
	intake_flights = 0
	effects.visible_instance_count = 0
	if packed_effects != null:
		packed_effects.visible_instance_count = 0
	for id in range(field.pile_begin, field.points.size()):
		write_resting_piece(chunks[chunk_for[id]], slot_for[id], id)

func cancel_intake() -> void:
	if intake_flights > 0:
		animate(0.0)

# Preserve the full-size world flight even when the visible tool is
# projected close to the eye. The enlarged mouth sits on exactly the
# same screen ray as the rendered intake, through turns and full load.
static func flight_socket(mouth: Transform3D, eye: Vector3, scale_factor: float) -> Transform3D:
	if scale_factor==1.0:
		return mouth
	return Transform3D(mouth.basis.scaled(Vector3.ONE/scale_factor),eye+(mouth.origin-eye)/scale_factor)


func animate(delta: float, intake: Node3D = null, tool_scale := 1.0) -> void:
	if not _settling.is_empty():
		_settle(delta)
	if not _arrivals.is_empty():
		_land(delta)
	if flies.is_empty() and effects.visible_instance_count == 0 and (packed_effects == null or packed_effects.visible_instance_count == 0):
		return
	var slot := 0
	var packed_slot := 0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := to_local(camera.global_position) if camera != null else Vector3.ZERO
	var player := Vector2(eye.x, eye.z)
	var socket := Transform3D.IDENTITY
	if intake != null and intake_flights>0:
		socket = flight_socket(global_transform.affine_inverse()*intake.global_transform,eye,tool_scale)
	for index in range(flies.size() - 1, -1, -1):
		var fly := flies[index]
		fly.time += delta
		if fly.has("intake_origin"):
			if intake == null or fly.time >= fly.duration:
				flies.remove_at(index)
				intake_flights -= 1
				continue
			var pose := intake_pose(fly, socket)
			if fly.has("packed_art"):
				packed_effects.set_instance_custom_data(packed_slot, fly.packed_art.art)
				packed_effects.set_instance_transform(packed_slot, pose)
				packed_slot += 1
				continue
			set_paper_art(effects, slot, fly.id, smoothstep(0.012, 0.18, pose.origin.y - FLOOR_HEIGHT))
			effects.set_instance_transform(slot, pose)
			slot += 1
			continue
		if fly.time >= fly.duration and fly.has("land"):
			write_resting_piece(chunks[chunk_for[fly.id]], slot_for[fly.id], fly.id)
			flies.remove_at(index)
			continue
		if fly.time >= fly.duration and not fly.settle:
			flies.remove_at(index)
			continue
		var t := clampf(fly.time / fly.duration, 0.0, 1.0)
		var travel := 1.0 - pow(1.0 - t, 1.45) if fly.settle else ease(t, 1.45)
		var point: Vector2 = fly.origin.lerp(fly.target, travel)
		point.x += sin(t * TAU + fly.id) * sin(t * PI) * 0.23
		var arc: float = fly.arc
		if fly.settle:
			# Skim the floor past the player, then let the wind lift the paper downstream.
			# Only the lift changes, so both endpoints and the full paper size stay intact.
			var distance := point.distance_to(player)
			arc = lerpf(0.16, arc, smoothstep(1.25, 4.75, distance))
		var height := lerpf(float(fly.origin_height), float(fly.target_height), travel if fly.settle else t) + sin(t * PI) * arc
		var lifted := smoothstep(0.012, 0.18, height - FLOOR_HEIGHT)
		var tilt := paper_pitch(fly.id, lifted) + sin(t * PI) * sin(t * 18.0)
		set_paper_art(effects, slot, fly.id, lifted)
		effects.set_instance_transform(slot, paper_transform(fly.id, point, height, tilt))
		slot += 1
	effects.visible_instance_count = slot
	if packed_effects != null:
		packed_effects.visible_instance_count = packed_slot

func intake_pose(fly: Dictionary, socket: Transform3D) -> Transform3D:
	var t := float(fly.time) / float(fly.duration)
	var origin: Vector3 = fly.intake_origin
	var lane: float = fly.lane
	var lift := lerpf(0.12, 0.61, smoothstep(0.25, 2.75, origin.distance_to(socket.origin)))
	var kickoff := origin + Vector3.UP * lift + socket.basis.x * lane * 0.34
	if fly.has("cluster"):
		kickoff = fly.cluster+Vector3.UP*lift
	var mouth := socket * Vector3(lane * 0.13, 0.0, 0.0)
	var approach := socket * Vector3(lane * 0.51, -0.09, -0.34)
	var position := origin.bezier_interpolate(kickoff, approach, mouth, ease(t, 1.33))
	var scale_value := 1.0 - smoothstep(0.74, 1.0, t)
	if fly.has("packed_art"):
		var basis: Basis = fly.packed_art.basis
		return Transform3D(basis.rotated(Vector3.RIGHT, t * (2.7 + absf(lane))).scaled(Vector3.ONE * scale_value), position)
	var lifted := smoothstep(0.012, 0.18, position.y - FLOOR_HEIGHT)
	var tilt := paper_pitch(fly.id, lifted) + t * (2.7 + absf(lane)) + lane * sin(t * TAU)
	var pose := paper_transform(fly.id, Vector2(position.x, position.z), position.y, tilt)
	pose.origin = position
	# Collapse the silhouette into the opening in its last few frames.
	pose.basis = pose.basis.scaled(Vector3.ONE * scale_value)
	return pose

