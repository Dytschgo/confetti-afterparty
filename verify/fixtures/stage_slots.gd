extends RefCounted
## One runner invocation, one immutable pair per place. Never open the pair as
## a live campaign: every case, including its producer, gets separate files.
const Records = preload("res://game/campaign/profile_records.gd")
const SLOTS := ["journey-0.save","journey-1.save"]
const RECEIPT := "slots.sha256"

static func prepare(save: String, place: int, base: String, build: Callable) -> bool:
	var home := save.get_base_dir()
	var run := home.get_base_dir()
	if DisplayServer.get_name() != "headless" or not save.is_absolute_path() or save.contains("://") \
			or save.simplify_path() != save or save.get_file() != "save" or run.get_file() == "again" \
			or base != run.path_join(".stage-%d" % place) or FileAccess.file_exists(base) \
			or DirAccess.dir_exists_absolute(save) or FileAccess.file_exists(save):
		return false
	var reuse := DirAccess.dir_exists_absolute(base)
	var parent := DirAccess.open(run)
	if not parent or parent.is_link(home.get_file()) or (reuse and parent.is_link(base.get_file())):
		return false
	if not reuse:
		var draft := home.path_join(".preparing")
		if DirAccess.make_dir_absolute(draft) != OK or not build.call(place,draft):
			return false
		# The runner admits one producer. Publish both generations and their
		# receipt together, only after all the original checks have passed.
		var slots := draft.path_join(Records.ROOT)
		var stamp := _stamp(slots,base)
		if stamp.is_empty() or not _seal(slots,stamp) or DirAccess.rename_absolute(slots,base) != OK:
			return false
	var source := DirAccess.open(base)
	if not source or source.get_files().size() != 3 or not source.get_directories().is_empty() or source.is_link(RECEIPT):
		return false
	var receipt := FileAccess.open(base.path_join(RECEIPT),FileAccess.READ)
	var copy := home.path_join(".copying")
	if not receipt or receipt.get_length() != 64 or DirAccess.make_dir_absolute(copy) != OK:
		return false
	var destination := copy.path_join(Records.ROOT)
	if DirAccess.make_dir_absolute(destination) != OK:
		return false
	for name: String in SLOTS:
		if source.is_link(name):
			return false
		var file := FileAccess.open(base.path_join(name),FileAccess.READ)
		if not file or file.get_length() < 67 or file.get_length() > Records.LIMIT:
			return false
		file.close()
		if DirAccess.copy_absolute(base.path_join(name),destination.path_join(name)) != OK:
			return false
	# Check the bytes that will actually be played, including the older slot.
	var verified := _stamp(destination,base)
	if verified.is_empty() or verified.to_ascii_buffer() != receipt.get_buffer(64) or DirAccess.rename_absolute(copy,save) != OK:
		return false
	print("STAGE %d %s" % [place,"reused" if reuse else "prepared"])
	return true

static func _stamp(folder: String, base: String) -> String:
	var pair := base
	for name: String in SLOTS:
		var digest := FileAccess.get_sha256(folder.path_join(name))
		if digest.length() != 64:
			return ""
		pair += digest
	return pair.sha256_text()

static func _seal(folder: String, stamp: String) -> bool:
	var file := FileAccess.open(folder.path_join(RECEIPT),FileAccess.WRITE)
	if not file:
		return false
	file.store_string(stamp)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok
