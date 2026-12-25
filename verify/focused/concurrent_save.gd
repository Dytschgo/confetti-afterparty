extends "res://verify/focused/journey.gd"
## Deliberately interleave two campaign writers *after* the first has
## checked its hashes and *before* its rename. No sleeps or live profiles.
class Interleaved extends "res://game/campaign/profile_records.gd":
	var during := Callable()
	var until_write := 1
	var ran := false
	var accepted := false

	func current() -> bool:
		var ready := super.current()
		if ready and during.is_valid():
			until_write -= 1
			if until_write == 0:
				var call_once := during
				during = Callable()
				ran = true
				accepted = call_once.call()
		return ready

	func _process_alive(pid: int) -> bool:
		# Inject a definitely abandoned owner without reading any other process.
		return false if pid == 314159265 else super._process_alive(pid)

func _initialize() -> void:
	t = Fixture.new("concurrent-save")
	call_deferred("_races")

func _races() -> void:
	var base := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args() != PackedStringArray(["--save-dir="+base]) \
			or not base.is_absolute_path() or FileAccess.file_exists(base) or DirAccess.dir_exists_absolute(base):
		quit(2)
		return
	for order in ["save-save","save-restart","restart-save","restart-restart"]:
		_interleave(t.work_dir(order),order)
	_recovery(t.work_dir("same-sequence"))
	_abandoned(t.work_dir("interrupted"))
	if OS.get_name()=="Windows":
		_delayed_release(t.work_dir("delayed-release"))
	t.finish(self)

func _writer(path: String, rec: Interleaved) -> Journey:
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	t.check(h.setup(4819,c.hotel_path),"hotel for concurrent saves")
	c.check_hotel(h)
	var j := Journey.new()
	j.records = rec
	t.check(j.open(c,h) and j.begin(),"first window opens a fresh lobby")
	return j

func _interleave(path: String, order: String) -> void:
	var rec := Interleaved.new()
	var a := _writer(path,rec)
	fill_room(a,7)
	if not t.check(a.checkpoint() and rec.generation==2 and a.kit.pending()==7,"seven held before "+order):
		return
	var b := load_game(path)
	var retry := order.ends_with("-restart")
	var new_run := order.begins_with("restart-")
	# Window A visits the station. B either takes a further scrap or
	# confirms a different New Game from that same seven-piece record.
	if not t.check(a.hotel.begin_unload() and a.hotel.step_unload(5.0,true)==7,"unload once before "+order):
		return
	if not retry:
		fill_room(b,1)
	rec.until_write = 2 if new_run else 1
	rec.during = func() -> bool:
		return not b.restart(299).is_empty() if retry else b.checkpoint()
	var active := path.path_join("campaigns/00000001")
	var saved := a.restart(777)==active if new_run else a.checkpoint()
	t.check(saved and rec.ran and not rec.accepted and b.records.busy,"interleaved peer refused during "+order)
	t.check(not DirAccess.dir_exists_absolute(path.path_join(rec.CLAIM)),"released after "+order)
	var fresh := load_game(path)
	t.check(fresh.profile.number==int(new_run) and fresh.kit.cash==(0 if new_run else 7)
			and fresh.kit.count==0 and fresh.kit.pending()==0 and not fresh.hotel.begin_unload(),
			"only the winner is resumable, no second sale after "+order)
	t.check(not b.checkpoint() and b.records.superseded and not b.records.busy and b.restart(300).is_empty(),
			"retry detects the winning save or restart after "+order)
	t.check(fresh.checkpoint() and load_game(path).kit.cash==fresh.kit.cash,"successful owner can still save after "+order)

func _recovery(path: String) -> void:
	var a := load_game(path)
	t.check(a.begin(),"fresh recovery profile")
	fill_room(a,9)
	t.check(a.checkpoint() and a.checkpoint() and a.records.generation==3,"nine held at generation three")
	fill_room(a,1)
	if not t.check(a.checkpoint() and a.records.generation==4 and a.kit.pending()==10,"first window holds ten"):
		return
	var slot := a.records.path(0)
	var failure := FileAccess.open(slot,FileAccess.WRITE)
	failure.store_string("interrupted")
	failure.close()
	var b := load_game(path)
	if not t.check(b.records.damaged and b.records.generation==3 and b.kit.pending()==9,
			"peer recovers generation three without changing the older model"):
		return
	if not t.check(b.hotel.begin_unload() and b.hotel.step_unload(5.0,true)==9 and b.checkpoint()
			and b.records.generation==4,"the recovered sale republishes generation four"):
		return
	var paid := FileAccess.get_sha256(slot)
	t.check(not a.checkpoint() and a.records.superseded and a.save_message("")==Journey.RETIRED
			and a.kit.pending()==10 and a.kit.cash==0 and a.records.generation==4,
			"changed bytes at equal sequence give a clear warning, no local mutation")
	var restored := load_game(path)
	t.check(restored.kit.cash==9 and restored.kit.count==0 and not restored.hotel.begin_unload()
			and FileAccess.get_sha256(slot)==paid,"only the recovered nine-piece sale is paid")

func _delayed_release(path: String) -> void:
	var rec := Interleaved.new()
	var j := _writer(path,rec)
	var token := "%d-0123456789abcdef01234567"%OS.get_process_id()
	var claim := path.path_join(rec.CLAIM)
	var marker := claim.path_join(token)
	var proof := rec._witness(token)
	var blocked := marker.path_join("in-use")
	t.check(DirAccess.make_dir_recursive_absolute(blocked)==OK,"simulate a temporarily busy marker")
	var handle := rec._hold(token)
	if not t.check(handle!=null and rec.publishing() and not j.checkpoint() and rec.busy,
			"current Windows process owns this claim only while the handle is live"):
		return
	rec._release(claim,token)
	rec._close_hold(handle,token)
	t.check(DirAccess.dir_exists_absolute(marker) and rec._matches(proof,token),"failed release keeps the closed proof")
	t.check(not j.checkpoint() and DirAccess.dir_exists_absolute(blocked) and rec._matches(proof+".reap",token),
			"foreign entry still protected after failed cleanup")
	t.check(DirAccess.remove_absolute(blocked)==OK and not rec.publishing() and j.checkpoint()
			and rec.generation==2 and not DirAccess.dir_exists_absolute(claim)
			and not FileAccess.file_exists(proof) and not FileAccess.file_exists(proof+".reap"),
			"next retry recovers the closed marker without a process restart")

func _abandoned(path: String) -> void:
	var rec := Interleaved.new()
	var j := _writer(path,rec)
	var claim := path.path_join(rec.CLAIM)
	var live := claim.path_join("%d-0123456789abcdef01234567"%OS.get_process_id())
	var orphan := claim.path_join("314159265-0123456789abcdef01234567")
	t.check(DirAccess.make_dir_recursive_absolute(live)==OK and not j.checkpoint()
			and rec.busy and not rec.superseded and DirAccess.dir_exists_absolute(live),
			"a live publisher cannot be evicted")
	t.check(rec.publishing() and DirAccess.rename_absolute(live,orphan)==OK,"prepare interrupted peer")
	if OS.get_name()=="Windows":
		var name := orphan.get_file()
		var proof := rec._witness(name)
		t.check(rec.publishing() and not j.checkpoint() and rec.busy and DirAccess.dir_exists_absolute(orphan),
				"no permission to evict a writer without its witness")
		var fake := FileAccess.open(proof,FileAccess.WRITE)
		fake.store_string("not the right token")
		fake.close()
		t.check(rec.publishing() and not j.checkpoint() and rec.busy
				and FileAccess.get_file_as_string(proof)=="not the right token","unmatched proof protected")
		if DirAccess.remove_absolute(proof)!=OK:
			return
		var witness := rec._hold(name)
		if not t.check(witness!=null and rec.publishing() and not j.checkpoint() and rec.busy,"open handle protects even a PID reported absent"):
			return
		witness.close()
		t.check(not rec.publishing() and not FileAccess.file_exists(proof)
				and FileAccess.file_exists(proof+".reap"),"interrupted reaper leaves a matching witness")
	t.check(not rec.publishing() and DirAccess.dir_exists_absolute(orphan) and j.checkpoint() and not rec.busy
			and rec.generation==2 and not DirAccess.dir_exists_absolute(claim),
			"recover a process interruption, no title change")
	t.check(DirAccess.make_dir_absolute(claim)==OK and j.checkpoint() and rec.generation==3,
			"an interrupted release cannot trap the next session")
	var sentinel := FileAccess.open(claim,FileAccess.WRITE)
	sentinel.store_string("foreign file")
	sentinel.close()
	t.check(not j.checkpoint() and not rec.busy and FileAccess.get_file_as_string(claim)=="foreign file",
			"a file with the claim name prevents publication without losing its contents")
	if FileAccess.get_file_as_string(claim)!="foreign file" or DirAccess.remove_absolute(claim)!=OK:
		return
	var unknown := claim.path_join("foreign")
	t.check(DirAccess.make_dir_recursive_absolute(unknown)==OK and not j.checkpoint() and not rec.busy
			and DirAccess.dir_exists_absolute(unknown) and rec.generation==3,
			"unrecognized contents stay untouched")
