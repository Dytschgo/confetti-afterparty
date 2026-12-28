extends RefCounted
## Share only the output of field generation. The runner gives each run a
## fresh directory. Bind both the file name and its contents to that run.
const STAMP := 32
const HEADER := 12 # float64 rise, uint32 held count
const READY := "columns"
var _folder: String
var _point_bytes := PackedVector2Array([Vector2.ZERO]).to_byte_array().size()

func _init(folder: String) -> void:
	_folder = folder

static func _digest(prefix: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(prefix)
	context.update(data)
	return context.finish()

func _key(field) -> String:
	# Subclasses may weigh cells differently. Keep serial reference runs independent.
	if not field.parallel or field.get_script().resource_path != "res://game/scale/field.gd":
		return ""
	var inputs := [field.layout, field.seed_value, field.total, field.encore, field.furnished,
		field.towers, field.fringe, field.fringe_recipe, field.cols, field.rows, field.cell_count,
		field.min_x, field.min_z, field.PITCH, field.waves, field.released]
	var area = field.floor_area
	if area:
		inputs.append_array([area.hall, area.floor_bounds, area.outline, area.islands,
			area.keep_out, area.targets, area.solids, area.furniture])
	if field.paths:
		inputs.append_array([field.Plan.GUEST_KEYS[area.hall], field.paths._station])
	for source in [field.recipe, field._shaper, field._leveller]:
		inputs.append(source.get_script().resource_path if source else "")
	return _digest(_folder.to_utf8_buffer(),var_to_bytes(inputs)).hex_encode()

func publish(field) -> void:
	var key := _key(field)
	var path := _folder.path_join(key)
	# Only the winner of mkdir writes. Readers never open the draft, even
	# if this worker dies. A missing or damaged entry just costs a rebuild.
	if key.is_empty() or DirAccess.make_dir_absolute(path) != OK:
		return
	var draft := path.path_join("writing")
	var file := FileAccess.open(draft,FileAccess.WRITE)
	if not file:
		return
	var data := PackedByteArray()
	data.resize(HEADER)
	data.encode_double(0,field.rise)
	data.encode_u32(8,field.held_count)
	data.append_array(field.first.to_byte_array())
	data.append_array(field.remaining.to_byte_array())
	data.append_array(field._weight.to_byte_array())
	data.append_array(field.centers.to_byte_array())
	for part in field._held:
		data.append_array(part.to_byte_array())
	var ok := file.store_buffer(_digest(key.to_ascii_buffer(),data)) and file.store_buffer(data)
	file.close()
	if ok:
		DirAccess.rename_absolute(draft,path.path_join(READY))

func restore(field) -> bool:
	var key := _key(field)
	var path := _folder.path_join(key)
	var root := DirAccess.open(_folder)
	if key.is_empty() or not root or not root.dir_exists(key) or root.is_link(key):
		return false
	var entry := DirAccess.open(path)
	if not entry or not entry.file_exists(READY) or entry.is_link(READY):
		return false
	# Every length comes from the validated recipe. Read only fixed-width
	# numbers, with a fresh set of arrays for each mutable field.
	var stride: int = field.cell_count*4
	var points: int = field.cell_count*_point_bytes
	var size: int = HEADER + 4 + points + stride*(3+field.waves-field.released)
	var file := FileAccess.open(path.path_join(READY),FileAccess.READ)
	if not file or file.get_length() != STAMP+size:
		return false
	var stamp := file.get_buffer(STAMP)
	var data := file.get_buffer(size)
	if data.size() != size or stamp != _digest(key.to_ascii_buffer(),data):
		return false
	var rise := data.decode_double(0)
	var held := data.decode_u32(8)
	var offset := HEADER+4+stride
	var first := data.slice(HEADER,offset).to_int32_array()
	if not is_finite(rise) or rise <= 0.0 or held > field.total or first[0] != 0 or first[-1] != field.total:
		return false
	field.rise = rise
	field.held_count = held
	field.first = first
	field.remaining = data.slice(offset,offset+stride).to_int32_array()
	offset += stride
	field._weight = data.slice(offset,offset+stride).to_float32_array()
	offset += stride
	field.centers = data.slice(offset,offset+points).to_vector2_array()
	offset += points
	field._held.clear()
	for wave in field.waves:
		var part := PackedInt32Array()
		if wave >= field.released:
			part = data.slice(offset,offset+stride).to_int32_array()
			offset += stride
		field._held.append(part)
	return true
