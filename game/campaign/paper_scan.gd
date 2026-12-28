extends MultiMeshInstance3D
## The room owns activation, pause and teardown. No input, camera or gameplay writes.
const Papers = preload("res://game/paper_field.gd")
const PaperView = preload("res://game/paper_view.gd")
const Bank = preload("res://game/buried/campaign_bank.gd")
const Packed = preload("res://game/buried/packed_pile.gd")
const Field = preload("res://game/scale/field.gd")
const DURATION := preload("res://game/campaign/skill_ring.gd").FIND_SECONDS
const PATCH := 1.6
const HALF_PATCH := 0.5 * (PATCH / Field.PITCH) ** 2
const SPARSE := 192
const CAPACITY := 2048

# One surface, two depths. The four corners show through room furniture but
# stay behind the opaque equipment. The complete diamond needs a clear view
# of the scrap. This is a sight cue, independent of the player's reach.
const HOTEL_DEPTH := 1.63
const TOUR_DEPTH := 0.62
const INK := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float age;
uniform float opacity;
uniform float sparse;
uniform bool reduced;
uniform float equipment_depth;
varying vec2 local;
varying float corners;
varying float wave;
varying flat float kind;
void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float distance_z = -center.z;
	kind = INSTANCE_CUSTOM.x;
	corners = VERTEX.z;
	wave = reduced ? 0.5 : 0.5+0.5*cos(4.2*age-0.55*length(MODEL_MATRIX[3].xz));
	float size = mix(6.6,13.0,sparse) * mix(1.05,0.86,smoothstep(5.0,19.0,distance_z));
	size *= 1.0 + sparse*0.07*(wave-0.5);
	size *= kind > 0.5 ? 1.32 : 1.0;
	local = VERTEX.xy;
	// The lower tip sits just above the paper. Offset both layers in
	// screen space before changing depth so their edges project together.
	center.xy += (local+vec2(0.0,0.79))*size*distance_z/(360.0*abs(PROJECTION_MATRIX[1][1]));
	float plane = mix(max(equipment_depth,distance_z-0.035),equipment_depth,corners);
	if (distance_z > 0.0) {
		center *= plane/max(0.00001,distance_z);
	}
	POSITION = PROJECTION_MATRIX * vec4(center,1.0);
}
void fragment() {
	vec2 p = abs(local);
	float aa = max(0.001, fwidth(local.x)*0.62);
	float line = abs(p.x+p.y-0.71)*0.7071;
	float ink = mix(0.10,0.072,sparse);
	float edge = mix(0.20,0.135,sparse);
	float coverage = 1.0-smoothstep(edge-aa,edge+aa,line);
	float breaks = smoothstep(0.18-aa,0.18+aa,abs(p.x-p.y));
	vec3 mint = mix(vec3(0.065,0.88,0.88),vec3(0.64,1.0,0.97),smoothstep(0.12,0.64,local.y));
	if (kind > 0.5) {
		mint = kind > 1.5 ? vec3(1.5,0.84,0.16) : vec3(1.25,0.34,0.82);
		// A dot for a tall pile, a cross for gold, also readable in greyscale.
		float center = kind > 1.5 ? max(min(p.x,p.y)-0.075,max(p.x,p.y)-0.33) : length(p)-0.17;
		float fill = 1.0-smoothstep(-aa,aa,center);
		line = mix(line,0.0,fill);
		coverage = max(coverage,fill);
	}
	ALBEDO = mix(mint,vec3(0.008,0.055,0.085),smoothstep(ink-aa,ink+aa,line));
	ALPHA = coverage*opacity*mix(0.72+0.10*wave,1.0,sparse)*mix(1.0,0.82*breaks,corners);
}
"""

var _ink := ShaderMaterial.new()
var _age := 0.0
var _field: Field
var _patches: Dictionary[Vector2i, PackedInt32Array] = {}
var _open_z := 0.0
var _papers: Papers
var _view: PaperView
var _bank: Bank
var _packed: Packed
var _live := 0
var _flying := false
var _settling := false
var _count := 0
var _phase := 0
var _luck := 0
var _kind := 0

func _init() -> void:
	hide()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 2.0
	# Paired billboards in one draw. Local Z identifies the dashed corners.
	# Render the corners first, so unobstructed marks get a solid stroke.
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	for z: float in [1.0,0.0]:
		vertices.append_array(PackedVector3Array([
			Vector3(-1,-1,z), Vector3(1,-1,z), Vector3(1,1,z), Vector3(-1,1,z)]))
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3,4,5,6,4,6,7])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	_ink.shader = Shader.new()
	_ink.shader.code = INK
	quad.surface_set_material(0,_ink)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0

func clear() -> void:
	hide()
	multimesh.visible_instance_count = 0
	_count = 0
	_age = 0.0
	_field = null
	_patches.clear()
	_papers = null
	_view = null
	_bank = null
	_packed = null
	_flying = false
	_settling = false

func scan_hotel(papers: Papers, terrain: RefCounted = null, low := false, view: PaperView = null,
		phase := 0) -> int:
	clear()
	_phase = phase
	_papers = papers
	_bank = terrain as Bank
	_packed = terrain as Packed
	_view = view
	return _start(low)

func scan_field(field: Field, low := false, phase := 0, luck := 0) -> int:
	clear()
	_phase = phase
	_luck = luck
	_field = field
	_index_field()
	return _start(low)

func _start(low: bool) -> int:
	_ink.set_shader_parameter("equipment_depth",TOUR_DEPTH if _field else HOTEL_DEPTH)
	_ink.set_shader_parameter("reduced",low)
	_ink.set_shader_parameter("age",0.0)
	_ink.set_shader_parameter("opacity",1.0)
	_refresh()
	return _count

func advance(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if _age >= DURATION:
		clear()
		return
	_ink.set_shader_parameter("age",_age)
	_ink.set_shader_parameter("opacity",1.0-smoothstep(DURATION-0.55,DURATION,_age))
	if _field:
		if _open_z != _field.open_min_z:
			_index_field()
			_refresh()
		elif _live != _field.live_count:
			_refresh()
	elif _live != _hotel_count() or _settling or _flying != _fan_active():
		_refresh()

func _refresh() -> void:
	_count = 0
	if _field:
		_live = _field.live_count
		_mark_field()
	else:
		_live = _hotel_count()
		_mark_hotel()
	if _count == 0:
		clear()
		return
	multimesh.visible_instance_count = _count
	_ink.set_shader_parameter("sparse",1.0-smoothstep(18.0,110.0,float(_count)))
	show()

func _mark(at: Vector3) -> void:
	multimesh.set_instance_transform(_count,Transform3D(Basis.IDENTITY,at))
	multimesh.set_instance_custom_data(_count,Color(_kind,0,0,0))
	_count += 1

# Index only exposed columns, once per scan or shutter change. Ranges
# shrink from both ends as the brush cuts in. The handles are original
# column IDs, while grouping and drawing both use the placed positions.
func _index_field() -> void:
	_patches.clear()
	_open_z = _field.open_min_z
	var remaining := _field.remaining
	var centers := _field.centers
	for c in remaining.size():
		if remaining[c] == 0 or centers[c].y < _open_z:
			continue
		var key := Vector2i((centers[c]/PATCH).floor())
		if not _patches.has(key):
			_patches[key] = PackedInt32Array()
		_patches[key].append(c)
	# A long pier can cross more patches than the former hotel rectangle.
	# Grow before filling. At most two edge markers are drawn per patch.
	var capacity := maxi(SPARSE,_patches.size()*2)
	if multimesh.instance_count<capacity:
		multimesh.instance_count = capacity
		multimesh.visible_instance_count = 0

static func _foil_visible(field: Field, c: int, luck: int) -> bool:
	if field.finishes and field.finishes.tags[c] == Field.Finish.GOLD:
		return true
	if not field.gold_foil or luck <= 0:
		return false
	# Match the top fold's dye in ridge.gdshader. Foil payouts still belong
	# to the ordinary pickup ledger and do not change when looking or scanning.
	var h := (field.first[c]+field.remaining[c]-1) ^ (field.seed_value & 0x7fffffff)
	h = ((h ^ (h >> 16))*0x7feb352d) & 0xffffffff
	h = ((h ^ (h >> 15))*0x846ca68b) & 0xffffffff
	h ^= h >> 16
	return h%100 < luck

# Prefer a real crest and, on Master, a visible gold fold. Sample a bounded
# number of columns in full patches on refresh, then mark every last scrap.
func _featured(ids: PackedInt32Array, first: int, last: int) -> int:
	var peak := ids[first]
	for i in range(first,last+1,maxi(1,(last-first)/8)):
		var c := ids[i]
		if _field.remaining[c] <= 0:
			continue
		if _phase >= 2 and _foil_visible(_field,c,_luck):
			return c
		if _field.remaining[c] > _field.remaining[peak]:
			peak = c
	return peak

func _highlight(at: Vector3, dense: bool, gold := false) -> void:
	_kind = 2 if _phase >= 2 and gold else (1 if _phase >= 1 and dense else 0)
	_mark(at)
	_kind = 0

func _mark_field() -> void:
	var remaining := _field.remaining
	var edges := PackedInt32Array()
	var singles := PackedInt32Array()
	for key in _patches:
		var ids := _patches[key]
		var first := 0
		var last := ids.size()-1
		while first <= last and not remaining[ids[first]]:
			first += 1
		while last > first and not remaining[ids[last]]:
			last -= 1
		# A spent column cannot return during a scan. Trim the dead margins
		# once so subsequent pickups skip even a completely swept patch.
		if first > 0 or last < ids.size()-1:
			_patches[key] = ids.slice(first,last+1)
		if first > last:
			continue
		var lead := _featured(ids,first,last) if _phase else ids[first]
		edges.append(lead)
		# In a full carpet the opposite corner nearly coincides with the
		# next patch's lead diamond. Show both ends as gaps open in a patch.
		if last > first and last-first < HALF_PATCH:
			edges.append(ids[first] if lead == ids[last] else ids[last])
		for i in range(first,last+1):
			if singles.size() > SPARSE:
				break
			if remaining[ids[i]]:
				singles.append(ids[i])
	for c in (singles if singles.size() <= SPARSE else edges):
		var point := _field.centers[c]
		_highlight(Vector3(point.x,_field.height(point),point.y),remaining[c]*_field.rise >= 0.25,
				_phase >= 2 and _foil_visible(_field,c,_luck))

func _hotel_count() -> int:
	return _papers.left + (_packed.live_count if _packed else 0)

func _fan_active() -> bool:
	if is_instance_valid(_view):
		for flight in _view.flies:
			if flight.get("settle",false):
				return true
	return false

func _mark_hotel() -> void:
	_flying = _fan_active()
	_settling = is_instance_valid(_view) and not _view._settling.is_empty()
	var heights := _view._heights if is_instance_valid(_view) else {}
	var peaks: Dictionary[Vector2i, Vector3] = {}
	# Every campaign scrap fits. Stress fixtures and the optional packed
	# overlay use one real crest per occupied patch instead of truncation.
	var group := _papers.left > Papers.DANCE
	var limit := _papers.pile_begin if _flying else _papers.alive.size()
	var weight := {}
	if _phase and not group:
		for id in limit:
			if _papers.alive[id] and not (_bank and _bank.owns(id)):
				var key := Vector2i((_papers.points[id]/PATCH).floor())
				weight[key] = weight.get(key,0)+1
	for id in limit:
		if not _papers.alive[id] or (_bank and _bank.owns(id)):
			continue
		var p := _papers.points[id]
		if _packed and _packed.height_at(p) > Packed.WALK_HEIGHT:
			continue
		var y: float = heights.get(id,_papers.heights[id])
		var pos := Vector3(p.x,PaperView.FLOOR_HEIGHT + y + (id%7)*0.001,p.y)
		if group:
			_peak(peaks,pos)
		else:
			_highlight(pos,y >= 0.10 or weight.get(Vector2i((p/PATCH).floor()),0) >= 8)
	if _bank:
		# A bank tile spans four cells and owns the IDs formerly on the floor.
		for z in Bank.TILES_WIDE:
			for x in Bank.TILES_WIDE:
				var cell := Vector2i(x,z)*Bank.TILE_CELLS
				var top := _bank.height(cell)
				if top > 0:
					var half := Bank.CELL_SIZE*Bank.TILE_CELLS*0.5
					_highlight(_bank.cell_corner(cell)+Vector3(half,top,half),top >= 0.10)
	if _packed:
		var half := Packed.CELL_SIZE*0.5
		var depths := _packed.live_depths()
		for c in depths.size():
			if depths[c]:
				var pos := _packed.cell_corner(c)+Vector3(half,_packed.height(c),half)
				if _packed.live_count <= SPARSE:
					_highlight(pos,depths[c] >= 8)
				else:
					_peak(peaks,pos)
	for key in peaks:
		_highlight(peaks[key],peaks[key].y >= 0.10)

func _peak(peaks: Dictionary[Vector2i, Vector3], pos: Vector3) -> void:
	var key := Vector2i((Vector2(pos.x,pos.z)/PATCH).floor())
	if not peaks.has(key) or peaks[key].y < pos.y:
		peaks[key] = pos
