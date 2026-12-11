extends Node3D

const COLORS := [Color("#ed5359"), Color("#ffe889"), Color("#72e7d9"),
	Color("#f59aba"), Color("#fff4dc"), Color("#86afff"), Color("#f49a44")]
const HIDDEN := Transform3D(Vector3(0.001, 0, 0), Vector3(0, 0.001, 0), Vector3(0, 0, 0.001), Vector3(0, -8, 0))
const EFFECT_LIMIT := 256

var chunks: Array[MultiMesh] = []
var chunk_for := PackedInt32Array()
var slot_for := PackedInt32Array()
var quad := QuadMesh.new()
var effects: MultiMesh
var flies: Array[Dictionary] = []
var field
var low := false

func setup(source, low_graphics: bool) -> void:
	field = source
	low = low_graphics
	quad.size = Vector2(1, 1)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	quad.orientation = PlaneMesh.FACE_Y
	chunk_for.resize(field.points.size())
	slot_for.resize(field.points.size())
	for cell in field.bins:
		var ids: PackedInt32Array = field.bins[cell]
		var batch := make_batch(ids.size())
		var chunk := chunks.size()
		chunks.append(batch)
		for slot in ids.size():
			var id := ids[slot]
			chunk_for[id] = chunk
			slot_for[id] = slot
			batch.set_instance_color(slot, paper_color(id))
			batch.set_instance_transform(slot, paper_transform(id, field.points[id]) if field.alive[id] else HIDDEN)
	effects = make_batch(EFFECT_LIMIT)
	effects.visible_instance_count = 0

func make_batch(count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = quad
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	add_child(node)
	return batch

func paper_color(id: int) -> Color:
	return COLORS[(id * 73 + floori(id / 7.0) * 17 + floori(id / 97.0)) % COLORS.size()]

func paper_transform(id: int, point: Vector2, height := 0.016, tilt := 0.0) -> Transform3D:
	var size := 0.058 + float(id % 11) * 0.0061
	var scaled := Basis.IDENTITY.scaled(Vector3(size * (1.45 if id % 3 == 0 else 0.9), 1.0, size))
	var angled := Basis(Vector3.UP, id * 2.137).rotated(Vector3.RIGHT, tilt) * scaled
	return Transform3D(angled, Vector3(point.x, height + (id % 7) * 0.001, point.y))

func hide_piece(id: int) -> void:
	chunks[chunk_for[id]].set_instance_transform(slot_for[id], HIDDEN)

func picked(ids: PackedInt32Array, toward: Vector2) -> void:
	for id in ids:
		hide_piece(id)
		if flies.size() < (18 if low else 48):
			var origin: Vector2 = field.points[id]
			flies.append({"id": id, "origin": origin, "target": toward, "time": 0.0, "duration": 0.25 + (id % 7) * 0.011, "height": 0.39, "settle": false})

func gust() -> void:
	for id in range(field.pile_begin, field.points.size()):
		hide_piece(id)
		if not field.alive[id] or (low and id % 3 != 0):
			continue
		if flies.size() >= EFFECT_LIMIT:
			break
		flies.append({"id": id, "origin": field.points[id], "target": field.lane_destination(id), "time": -float(id % 17) * 0.035,
			"duration": 1.15 + (id % 17) * 0.062, "height": 0.8 + (id % 9) * 0.15, "settle": true})

func settle_pile() -> void:
	flies.clear()
	effects.visible_instance_count = 0
	for id in range(field.pile_begin, field.points.size()):
		if field.alive[id]:
			chunks[chunk_for[id]].set_instance_transform(slot_for[id], paper_transform(id, field.points[id]))

func animate(delta: float) -> void:
	if flies.is_empty() and effects.visible_instance_count == 0:
		return
	var slot := 0
	for index in range(flies.size() - 1, -1, -1):
		var fly := flies[index]
		fly.time += delta
		if fly.time >= fly.duration and not fly.settle:
			flies.remove_at(index)
			continue
		var t := clampf(fly.time / fly.duration, 0.0, 1.0)
		var point: Vector2 = fly.origin.lerp(fly.target, ease(t, 1.45))
		point.x += sin(t * TAU + fly.id) * sin(t * PI) * 0.23
		effects.set_instance_color(slot, paper_color(fly.id))
		var tilt := sin(t * PI) * sin(t * 18.0)
		effects.set_instance_transform(slot, paper_transform(fly.id, point, sin(t * PI) * fly.height, tilt))
		slot += 1
	effects.visible_instance_count = slot

