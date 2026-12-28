extends "res://verify/focused/whole_game.gd"
## Headless, Dummy audio, --collection-06 --save-dir=<fresh absolute path>
## Optional --place=11 exercises the late setup instead of the short one.

func _run() -> void:
	t.case_name = "stage-slots"
	if t.check(Fixture.isolated_path(path) and DirAccess.make_dir_recursive_absolute(path) == OK,"fresh test root"):
		_exercise(int(Fixture.arg("place","3")))
	t.finish(self)

func _save(label: String) -> String:
	var home := path.path_join(label)
	t.check(DirAccess.make_dir_absolute(home) == OK,"new case "+label)
	return home.path_join("save")

func _refuse(_place: int, _folder: String) -> bool:
	return false

func _exercise(place: int) -> void:
	var base := path.path_join(".stage-%d" % place)
	var cold := _save("cold")
	var warm := _save("warm")
	t.check(not StageSlots.prepare(_save("failed"),place,base,_refuse)
			and not DirAccess.dir_exists_absolute(base),"failed setup publishes nothing")
	if not t.check(StageSlots.prepare(cold,place,base,_prepare_stage),"build and fork the real checkpoint"):
		return
	var first := Facts.open(cold)
	if not t.check(first != null,"producer copy opens"):
		return
	var expected := Facts.of(first)
	var generation := first.records.generation
	var slot := (generation+1)%2
	var older := base.path_join(StageSlots.SLOTS[slot])
	var original := FileAccess.get_sha256(older)
	t.check(not StageSlots.prepare(cold,place,base,_refuse),"never overlay an existing save")
	t.check(not StageSlots.prepare(_save("other"),place+1,base,_refuse),"never mix places")
	if not t.check(first.checkpoint() and FileAccess.get_sha256(first.records.path(slot)) != original
			and FileAccess.get_sha256(older) == original,"a live checkpoint leaves the original pair alone"):
		return
	if not t.check(StageSlots.prepare(warm,place,base,_refuse),"reuse without running setup again"):
		return
	var second := Facts.open(warm)
	if not t.check(second != null and second.records.generation == generation
			and Facts.of(second) == expected,"cold and reused stages reopen with identical progress"):
		return
	for i in 2:
		t.check(FileAccess.get_sha256(second.records.path(i)) == FileAccess.get_sha256(base.path_join(StageSlots.SLOTS[i])),
				"slot %d copied byte for byte" % i)
	# The replacement below is itself a valid, newer game save. It must
	# still be rejected when paired with a different checkpoint's receipt.
	t.check(DirAccess.remove_absolute(older) == OK and not StageSlots.prepare(_save("missing"),place,base,_refuse),
			"missing older slot refused")
	var mixed := _save("mixed")
	t.check(DirAccess.copy_absolute(first.records.path(slot),older) == OK
			and not StageSlots.prepare(mixed,place,base,_refuse)
			and not DirAccess.dir_exists_absolute(mixed),"mixed pair refused before publishing a save")
	var file := FileAccess.open(older,FileAccess.WRITE)
	if not t.check(file != null,"open the test copy for damage"):
		return
	file.store_string("torn")
	file.close()
	t.check(not StageSlots.prepare(_save("torn"),place,base,_refuse)
			and FileAccess.get_sha256(second.records.path(slot)) == original,"damage cannot reach another case")
