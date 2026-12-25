extends RefCounted
## A checkpoint owns the entire journey. The previous known-good slot stays
## intact until a new record, including its receipt, has reached disk.
const Campaign = preload("res://game/campaign.gd")
const Identity = preload("res://game/campaign/venue_identity.gd")
const VERSION := 1
const COLLECTION := 2
const AURORA := 3
const ROOT := "collection06-v3"
const LIMIT := 32*1024*1024
var folder := ""
var generation := 0
var damaged := false
var _stamps := ["",""]
var sources := {}
var _base := ""
var _number := 0
var superseded := false
var busy := false
var _can_resume := Callable()
var _import_source
var _latest_format := AURORA
var _minimum_format := VERSION
var _opened_format := 0

# The first publication must still be based on the same two slots and run
# that passed validation. Neither the old reader nor its paths are writers.
func watch_import(source) -> void:
	_import_source = source

static func collection_root(base: String) -> String:
	var parent := base.get_base_dir()
	return parent if parent.get_file() == ROOT else parent.path_join(ROOT)

func _upgraded() -> bool:
	if _latest_format != VERSION or _base.is_empty():
		return false
	var root := collection_root(_base)
	return Campaign.latest_number(root.path_join("campaigns")) > 0 \
		or FileAccess.file_exists(root.path_join("journey-0.save")) \
		or FileAccess.file_exists(root.path_join("journey-1.save"))

func watch_split(hotel: String, tour: String) -> void:
	for index in 2:
		for name in [hotel.path_join("shift-%d.save"%index),tour.path_join("tour-%d.save"%index)]:
			sources[name] = _stamp(name)

# A restart publishes a new folder. The two slots in the previous folder
# still match their hashes, but Resume no longer points at them.
func retired() -> bool:
	if not superseded and not _base.is_empty():
		superseded = Campaign.latest_number(_base) != _number or _upgraded()
	return superseded

func current() -> bool:
	if retired():
		return false
	if _import_source and not _import_source.current():
		superseded = true
		return false
	# A peer may have replaced both slots. Even if the first slot is
	# damaged, the other can still be newer than the active session.
	var changed := false
	for index in 2:
		var file := path(index)
		if _stamps[index] == _stamp(file):
			continue
		changed = true
		# A peer recovering a damaged slot may publish different progress
		# under the exact sequence number that we first opened.
		var newer := _read(file)
		if newer.is_empty() or int(newer.seq) < generation or int(newer.seq) % 2 != index:
			continue
		# An intact envelope can still contain an impossible wallet. The
		# optional check runs on temporary models, never the live kit.
		if _can_resume.is_valid() and _can_resume.call(newer):
			superseded = true
			break
	if changed:
		return false
	for name in sources:
		if sources[name] != _stamp(name):
			return false
	return true

func path(slot: int) -> String:
	return folder.path_join("journey-%d.save" % slot)

func _envelope(file_name: String, line_body := false) -> Dictionary:
	var f := FileAccess.open(file_name,FileAccess.READ)
	if not f or f.get_length() < 67 or f.get_length() > LIMIT:
		return {}
	var digest := f.get_line()
	var text := f.get_line() if line_body else f.get_buffer(f.get_length()-f.get_position()).get_string_from_utf8()
	if digest.length() != 64 or digest != text.sha256_text():
		return {}
	var data = JSON.parse_string(text)
	return data if data is Dictionary else {}

func _read(file_name: String) -> Dictionary:
	var data := _envelope(file_name)
	return data if _supported(data) else {}

func _supported(data: Dictionary) -> bool:
	var version: Variant = data.get("format")
	if not (version is int or version is float) or (version != VERSION and version != COLLECTION and version != AURORA):
		return false
	if version < _minimum_format or version > _latest_format or data.has("venues") != (version != VERSION):
		return false
	if data.has("venues"):
		var route := Identity.ROUTE if version == AURORA else Identity.STAGED
		if not data.venues is Dictionary or data.venues.get("route") != route:
			return false
	var seq = data.get("seq")
	return (seq is int or seq is float) and seq >= 1 and seq < 9007199254740991 and int(seq) == seq

func _stamp(file_name: String) -> String:
	return FileAccess.get_sha256(file_name) if FileAccess.file_exists(file_name) else ""

func open(directory: String, accept: Callable, base := "", number := 0, can_resume := Callable(), latest_format := AURORA, minimum_format := VERSION) -> bool:
	# Unpublished staging and standalone fixture slots have no active profile.
	superseded = false
	busy = false
	sources.clear()
	_import_source = null
	_latest_format = latest_format
	_minimum_format = minimum_format
	_opened_format = 0
	_can_resume = can_resume
	_base = base
	_number = number
	folder = directory
	generation = 0
	damaged = false
	if _upgraded():
		superseded = true
		return false
	var records := []
	var found := false
	# An explicit New Game can still publish a separate run after refusal.
	# Capture both stamps even if the first slot stops validation.
	for slot in 2:
		_stamps[slot] = _stamp(path(slot))
	for slot in 2:
		var name := path(slot)
		if not FileAccess.file_exists(name):
			continue
		found = true
		var state := _envelope(name)
		if not _supported(state) or int(state.seq)%2 != slot:
			damaged = true
			# Only the classic reader repairs torn classic slots. An unreadable
			# generation has no reliable age. Never import or replace it.
			if latest_format != VERSION or (not state.is_empty() and state.get("format") != VERSION):
				return false
			continue
		records.append(state)
	records.sort_custom(func(a,b): return a.seq > b.seq)
	for record in records:
		if accept.call(record):
			generation = int(record.seq)
			_opened_format = int(record.format)
			return true
		damaged = true
		if latest_format != VERSION:
			return false
	return not found

## Saves and confirmed restarts publish against the same active folder.
## Build and validate the new record before taking this short claim. A
## non-empty directory rename admits one writer, including on Windows.
## A crash can leave a claim, but never a live slot with half a body.
const CLAIM := ".journey-publish"

func _release(directory: String, token: String) -> void:
	# Delete only our unique empty marker. Never recursively clear a folder.
	if DirAccess.remove_absolute(directory.path_join(token)) == OK:
		DirAccess.remove_absolute(directory)

# The Windows engine can report false for a running sibling process.
# Keep a unique file open *beside* the directory from before its atomic
# rename until release. A live Windows handle prevents a peer renaming it.
# If the process stops, the handle is closed by the OS. A second crash
# during recovery can resume from the renamed proof.
func _witness(token: String) -> String:
	return folder.path_join(".writer-"+token)

func _hold(token: String) -> FileAccess:
	var path := _witness(token)
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".reap"):
		return null
	var handle := FileAccess.open(path,FileAccess.WRITE)
	if handle:
		handle.store_string(token)
		handle.flush()
		if handle.get_error()==OK:
			return handle
		handle.close()
		DirAccess.remove_absolute(path)
	return null

func _matches(path: String, token: String) -> bool:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f:
		return false
	var ok := f.get_length()==token.length() and f.get_buffer(token.length()).get_string_from_ascii()==token
	f.close()
	return ok

func _process_alive(pid: int) -> bool:
	return pid == OS.get_process_id() or OS.is_process_running(pid)

func _owner_alive(token: String) -> bool:
	# A closed handle is authoritative on Windows, even after PID reuse
	# or if release was interrupted in this same still-running process.
	if OS.get_name()!="Windows":
		return _process_alive(token.get_slice("-",0).to_int())
	var path := _witness(token)
	var retired_file := path+".reap"
	if FileAccess.file_exists(retired_file):
		return FileAccess.file_exists(path) or not _matches(retired_file,token)
	if not _matches(path,token) or DirAccess.dir_exists_absolute(retired_file):
		return true
	return DirAccess.rename_absolute(path,retired_file)!=OK or not _matches(retired_file,token)

func _close_hold(handle: FileAccess, token: String) -> void:
	if handle:
		handle.close()
		# A transient failure to remove the marker must not turn the
		# claim into an unverifiable one. Leave proof for the next save.
		if not DirAccess.dir_exists_absolute(folder.path_join(CLAIM).path_join(token)):
			DirAccess.remove_absolute(_witness(token))

func _recover_abandoned(directory: String) -> void:
	if not DirAccess.get_files_at(directory).is_empty():
		return
	# Another writer can disappear or be replaced between reads. A unique
	# token prevents us from removing a new owner's marker.
	var entries := DirAccess.get_directories_at(directory)
	if entries.is_empty():
		# An interrupted release can leave an empty shell. Removing a
		# directory with a live marker fails harmlessly.
		if DirAccess.dir_exists_absolute(directory) and DirAccess.get_files_at(directory).is_empty():
			DirAccess.remove_absolute(directory)
		return
	var token := _claim_marker(entries)
	if token.is_empty():
		return
	if _owner_alive(token):
		busy = true
	else:
		_release(directory,token)
		if OS.get_name()=="Windows" and not DirAccess.dir_exists_absolute(directory.path_join(token)):
			var retired_file := _witness(token)+".reap"
			if _matches(retired_file,token):
				DirAccess.remove_absolute(retired_file)

func _claim_marker(entries: PackedStringArray) -> String:
	if entries.size()!=1:
		return ""
	var token := entries[0]
	var parts := token.split("-")
	if parts.size()!=2 or not parts[0].is_valid_int() or parts[0].to_int()<1 or parts[0].to_int()>4294967295 \
			or parts[0]!=str(parts[0].to_int()) or parts[1].length()!=24 or not parts[1].is_valid_hex_number(false):
		return ""
	return token

# Avoid starting an old session while a new checkpoint is being published.
# May retire an abandoned Windows witness. Only publication removes its marker.
func publishing() -> bool:
	if folder.is_empty():
		return false
	var claim := folder.path_join(CLAIM)
	if not DirAccess.dir_exists_absolute(claim):
		return false
	var token := _claim_marker(DirAccess.get_directories_at(claim))
	return not token.is_empty() and _owner_alive(token)

func publish(source: String, target: String) -> bool:
	busy = false
	var claim := folder.path_join(CLAIM)
	if FileAccess.file_exists(claim):
		return false
	if DirAccess.dir_exists_absolute(claim):
		_recover_abandoned(claim)
		if busy or DirAccess.dir_exists_absolute(claim):
			return false
	var token := "%d-%s" % [OS.get_process_id(),Crypto.new().generate_random_bytes(12).hex_encode()]
	var pending := claim+"-"+token
	if DirAccess.make_dir_recursive_absolute(pending.path_join(token)) != OK:
		return false
	var witness: FileAccess
	if OS.get_name()=="Windows":
		witness = _hold(token)
		if not witness:
			_release(pending,token)
			return false
	if DirAccess.rename_absolute(pending,claim) != OK:
		_release(pending,token)
		_close_hold(witness,token)
		# Its owner may already have finished by the time we look again.
		busy = true
		return false
	var ok := current() and DirAccess.rename_absolute(source,target)==OK
	_release(claim,token)
	_close_hold(witness,token)
	return ok

# Work from a private copy of the exact slots we opened. The writer uses
# the same publication lock and validation as a manual save. It must never
# call back into a live Journey, including when it finds a newer slot.
func background_writer():
	if not generation or damaged or superseded or _import_source or not sources.is_empty():
		return null
	var writer = get_script().new()
	writer.folder = folder
	writer._base = _base
	writer._number = _number
	writer._minimum_format = _minimum_format
	writer._latest_format = _latest_format
	writer._opened_format = _opened_format
	writer._stamps = _stamps.duplicate()
	writer.generation = generation
	return writer

func accept_writer(writer, saved: bool) -> void:
	busy = writer.busy
	if saved:
		generation = writer.generation
		_opened_format = writer._opened_format
		_stamps = writer._stamps
	else:
		# A changed slot was refused without calling the model validator
		# on the worker. Classify the failure on the main thread now.
		current()

func save(state: Dictionary) -> bool:
	busy = false
	if folder.is_empty() or state.is_empty() or (damaged and generation == 0) or retired():
		return false
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return false
	var next := generation+1
	var slot := next%2
	var file_name := path(slot)
	var temp := file_name+".writing-"+Crypto.new().generate_random_bytes(6).hex_encode()
	state.format = VERSION
	if state.has("venues"):
		if not state.venues is Dictionary:
			return false
		state.format = AURORA if state.venues.get("route") == Identity.ROUTE else COLLECTION
	state.seq = next
	if not _supported(state) or (_opened_format and state.format != _opened_format):
		return false
	var text := JSON.stringify(state,"",false,true)
	if text.length() > LIMIT-65:
		return false
	var f := FileAccess.open(temp,FileAccess.WRITE)
	if not f:
		return false
	f.store_line(text.sha256_text())
	f.store_string(text)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if ok:
		ok = _read(temp).get("seq",0) == next
	# Stamp our bytes before unlocking. A peer can publish another slot
	# immediately after the rename.
	var stamp := _stamp(temp) if ok else ""
	if stamp.is_empty() or not publish(temp,file_name):
		DirAccess.remove_absolute(temp)
		return false
	generation = next
	_opened_format = state.format
	sources.clear()
	_import_source = null
	_stamps[slot] = stamp
	damaged = false
	return true
