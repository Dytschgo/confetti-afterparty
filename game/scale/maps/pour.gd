extends RefCounted
## The Blender models wear one plain paint per part, and each paint is a draw of
## its own: a chalet took fourteen. Here every plain paint of a model goes into
## its corners instead, so the whole model is drawn at once and looks the same.
## Paints with a picture, glass, or a shader of their own stay as they are, and
## so does every paint made in code: something may still want to change those.
const Mould = preload("res://game/scale/maps/mould.gd")
const PAINT := """
shader_type spatial;
render_mode %s;
varying flat vec3 paint;
varying flat vec3 glow;
varying flat vec3 kind;
void vertex() {
	paint = CUSTOM2.rgb;
	kind = CUSTOM0.rgb;
	glow = CUSTOM1.rgb;
}
void fragment() {
	ALBEDO = paint;
	METALLIC = kind.r;
	ROUGHNESS = kind.g;
	SPECULAR = kind.b;
	EMISSION = glow;
}
"""
const FORMAT := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT \
	| Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT \
	| Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT

static var _paints := {}
## One job for each different model: what it is made of, and what comes of it.
var _jobs := {}
var _queue: Array = []

class Job:
	var mesh: ArrayMesh
	var coats: Array[Material] = []
	var wearers: Array[MeshInstance3D] = []
	## The surfaces that stay, and those that melt together, by the sides they show.
	var rest := PackedInt32Array()
	var bins := {}
	var mould: Mesh
	var made := {}

## Every model standing under `host` that has two or more plain paints.
static func over(host: Node) -> void:
	if host.has_meta(PLAIN_BUILD):
		return
	var pour = new()
	for part: MeshInstance3D in host.find_children("*","MeshInstance3D",true,false):
		pour._list(part)
	pour._work()

## On a model whose parts are hidden or painted anew later on: the materials to
## keep apart, or an empty list for all of them.
const LEAVE := &"own_paints"
## The model as it came. The card does not give the melted one back.
const FROM := &"poured_from"
## On a hall that shall keep its models as they came: scripts/melt_models.gd.
const PLAIN_BUILD := &"plain_build"

func _list(part: MeshInstance3D) -> void:
	var mesh := part.mesh as ArrayMesh
	if not mesh or part.material_override or mesh.get_blend_shape_count() or part.skin:
		return
	var apart: Array = part.get_meta(LEAVE,[])
	if part.has_meta(LEAVE) and apart.is_empty():
		return
	var coats: Array[Material] = []
	for i in mesh.get_surface_count():
		coats.append(part.get_active_material(i))
	var key := [mesh]+coats
	if not _jobs.has(key):
		_jobs[key] = _sort(mesh,coats,apart)
	if _jobs[key]:
		_jobs[key].wearers.append(part)

func _work() -> void:
	for key in _jobs:
		var job: Job = _jobs[key]
		if job and not _ready_made(job):
			# Here, not in the tasks: only one thread may wait for the card.
			job.mould = Mould.of(job.mesh,true)
			_queue.append(job)
	if _queue.is_empty():
		return
	var crew := clampi(OS.get_processor_count()/2,1,8)
	WorkerThreadPool.wait_for_group_task_completion(
		WorkerThreadPool.add_group_task(_mix,_queue.size(),crew,true,"Plain paints"))
	for job: Job in _queue:
		_wear(job,_cast(job))

static func _wear(job: Job, whole: ArrayMesh) -> void:
	for part in job.wearers:
		for i in job.coats.size():
			part.set_surface_override_material(i,null)
		part.set_meta(FROM,job.mesh)
		part.mesh = whole
		for i in job.rest.size():
			part.set_surface_override_material(i,job.coats[job.rest[i]])

## Models from Blender are melted when the game is built: scripts/melt_models.gd.
const STORE := "res://assets/props/melted/"

## The file a job is kept in. Empty for what a hall pours itself.
static func store(job: Job) -> String:
	var home := job.mesh.resource_path.get_slice("::",0)
	if home.is_empty():
		return ""
	return STORE+("%s %s %s" % [home,job.mesh.resource_name,job.rest]).md5_text()+".res"

static func _ready_made(job: Job) -> bool:
	var file := store(job)
	if file.is_empty() or not ResourceLoader.exists(file):
		return false
	var whole := load(file) as ArrayMesh
	if not whole or whole.get_surface_count() != job.rest.size()+job.bins.size():
		return false
	var at := job.rest.size()
	for side: int in job.bins:
		whole.surface_set_material(at,_paint(side))
		at += 1
	_wear(job,whole)
	return true

func _mix(index: int) -> void:
	var job: Job = _queue[index]
	for side: int in job.bins:
		job.made[side] = _pour(job.coats,job.mould,job.bins[side])

static func plain(material: Material) -> bool:
	var m := material as StandardMaterial3D
	return (m != null and not m.resource_path.is_empty() and m.next_pass == null
		and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL
		and m.cull_mode != BaseMaterial3D.CULL_FRONT and m.blend_mode == BaseMaterial3D.BLEND_MODE_MIX
		and not (m.albedo_texture or m.roughness_texture or m.metallic_texture or m.emission_texture)
		and not (m.normal_enabled or m.vertex_color_use_as_albedo or m.clearcoat_enabled or m.rim_enabled
			or m.anisotropy_enabled or m.subsurf_scatter_enabled or m.backlight_enabled or m.grow
			or m.ao_enabled or m.heightmap_enabled or m.refraction_enabled or m.detail_enabled
			or m.no_depth_test or m.disable_receive_shadows or m.proximity_fade_enabled)
		and m.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED
		and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED)

## Null when there is nothing to melt together.
static func _sort(mesh: ArrayMesh, coats: Array[Material], apart: Array) -> Job:
	var job := Job.new()
	job.mesh = mesh
	job.coats = coats
	var bins := job.bins
	for i in mesh.get_surface_count():
		var m := coats[i]
		if mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES and plain(m) and not m in apart:
			var side: int = (m as StandardMaterial3D).cull_mode
			if not bins.has(side):
				bins[side] = PackedInt32Array()
			bins[side].append(i)
		else:
			job.rest.append(i)
	var gain := 0
	for side: int in bins:
		gain += bins[side].size()-1
	return job if gain else null

## `tight` is for the files: half the bytes for a corner, as in an import.
static func _cast(job: Job, tight := 0) -> ArrayMesh:
	var mesh := job.mesh
	var whole := ArrayMesh.new()
	whole.resource_name = mesh.resource_name
	# Others look for the first surface of a floor or a sea: those come first.
	for i in job.rest:
		whole.add_surface_from_arrays(mesh.surface_get_primitive_type(i),job.mould.surface_get_arrays(i),[],
			job.mould.lods(i),tight)
		whole.surface_set_material(whole.get_surface_count()-1,job.coats[i])
	for side: int in job.bins:
		whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,job.made[side][0],[],job.made[side][1],FORMAT | tight)
		whole.surface_set_material(whole.get_surface_count()-1,_paint(side))
	return whole

static func _pour(coats: Array[Material], mould: Mesh, parts: PackedInt32Array) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	var kinds := PackedInt32Array()
	var glows := PackedInt64Array()
	var dyes := PackedInt64Array()
	var starts := PackedInt32Array()
	var orders: Array[PackedInt32Array] = []
	var steps: Array[Dictionary] = []
	var edges := {}
	for i in parts:
		var arrays := mould.surface_get_arrays(i)
		var m := coats[i] as StandardMaterial3D
		var corners: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var start := points.size()
		points.append_array(corners)
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		var own := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX]:
			own = arrays[Mesh.ARRAY_INDEX]
		else:
			own = PackedInt32Array(range(corners.size()))
		starts.append(start)
		orders.append(own)
		var lods: Dictionary = mould.lods(i)
		steps.append(lods)
		for edge: float in lods:
			edges[edge] = true
		order.append_array(_moved(own,start))
		var kind := PackedByteArray([roundi(m.metallic*255.0),roundi(m.roughness*255.0),roundi(m.metallic_specular*255.0),255])
		var tint := PackedInt32Array()
		tint.resize(corners.size())
		tint.fill(kind.decode_s32(0))
		kinds.append_array(tint)
		glows.append_array(_half(m.emission.srgb_to_linear()*m.emission_energy_multiplier if m.emission_enabled else Color.BLACK,corners.size()))
		dyes.append_array(_half(m.albedo_color.srgb_to_linear(),corners.size()))
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = points
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_INDEX] = order
	made[Mesh.ARRAY_CUSTOM0] = kinds.to_byte_array()
	made[Mesh.ARRAY_CUSTOM1] = glows.to_byte_array()
	made[Mesh.ARRAY_CUSTOM2] = dyes.to_byte_array()
	# The coarser versions for the distance: at each step a part shows the
	# coarsest one it had by then.
	var coarse := {}
	var far := edges.keys()
	far.sort()
	var last := order.size()
	for edge: float in far:
		# Every part brings steps of its own. Keep one only where it saves enough.
		var many := 0
		for p in parts.size():
			var least := orders[p].size()
			for own: float in steps[p]:
				if own <= edge:
					least = mini(least,steps[p][own].size())
			many += least
		if many > last*0.7:
			continue
		last = many
		var level := PackedInt32Array()
		for p in parts.size():
			var best := -1.0
			for own: float in steps[p]:
				if own <= edge and own > best:
					best = own
			level.append_array(_moved(steps[p][best] if best >= 0.0 else orders[p],starts[p]))
		coarse[edge] = level
	return [made,coarse]

static func _moved(order: PackedInt32Array, by: int) -> PackedInt32Array:
	if by == 0:
		return order
	var out := order.duplicate()
	for i in out.size():
		out[i] += by
	return out

static func _half(c: Color, many: int) -> PackedInt64Array:
	var four := PackedByteArray()
	four.resize(8)
	four.encode_half(0,c.r)
	four.encode_half(2,c.g)
	four.encode_half(4,c.b)
	four.encode_half(6,1.0)
	var out := PackedInt64Array()
	out.resize(many)
	out.fill(four.decode_s64(0))
	return out

static func _paint(side: int) -> ShaderMaterial:
	if not _paints.has(side):
		var paint := ShaderMaterial.new()
		paint.resource_name = "Plain paints"
		paint.shader = Shader.new()
		paint.shader.code = PAINT % ("cull_back" if side == BaseMaterial3D.CULL_BACK else "cull_disabled")
		_paints[side] = paint
	return _paints[side]
