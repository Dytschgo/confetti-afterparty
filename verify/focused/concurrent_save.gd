extends "res://verify/focused/journey.gd"
## Deliberately interleave two campaign writers *after* the first has
## checked its hashes and *before* its rename. Uses disposable profiles.
class Interleaved extends "res://game/campaign/profile_records.gd":
	var during := Callable()
	var until_write := 1
	var ran := false
	var accepted := false
	var refused_moves := 0
	var move_attempts := 0
	var native_moves: Array[int] = []
	var lock_next_move := false
	var locked_move_refused := false
	var on_refusal := Callable()

	func refuse(count: int) -> void:
		refused_moves = count
		move_attempts = 0
		native_moves.clear()

	# Windows can add real refusals after the injected ones. Each extra
	# attempt needs a recorded failure, with just one success inside the cap.
	func moved_after(injected: int) -> bool:
		return refused_moves==0 and move_attempts==injected+native_moves.size() and move_attempts<=5 \
				and native_moves.count(OK)==1 and native_moves.back()==OK

	func slot_hashes() -> Array[String]:
		return [FileAccess.get_sha256(path(0)),FileAccess.get_sha256(path(1))]

	func report() -> String:
		return "%s attempts=%d injected_left=%d native=%s generation=%d busy=%s superseded=%s" % [
				folder.get_file(),move_attempts,refused_moves,native_moves,generation,busy,superseded]

	func _move_claim(pending: String, claim: String) -> Error:
		move_attempts += 1
		if refused_moves>0:
			refused_moves -= 1
			if on_refusal.is_valid():
				on_refusal.call()
			return FAILED
		# Keep a file open for exactly one real Windows rename, then release it.
		var held: FileAccess
		if lock_next_move:
			lock_next_move = false
			held = FileAccess.open(pending.path_join("in-use"),FileAccess.WRITE)
		var result := super._move_claim(pending,claim)
		native_moves.append(result)
		if held:
			held.close()
			var folder_name := claim if result==OK else pending
			var removed := DirAccess.remove_absolute(folder_name.path_join("in-use"))
			locked_move_refused = result!=OK and removed==OK
		return result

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

class WitnessReader extends Interleaved:
	var after_match := Callable()

	func _matches(path: String, token: String) -> bool:
		var valid := super._matches(path,token)
		if valid and path==_witness(token) and after_match.is_valid():
			var once := after_match
			after_match = Callable()
			ran = true
			accepted = once.call()
		return valid

class LockedSlot extends Interleaved:
	var lock_file := ""
	var held := false
	var slot_moves: Array[int] = []

	func background_writer():
		var copy = super.background_writer()
		if copy:
			copy.lock_file = lock_file
		return copy

	func publish(source: String, target: String) -> bool:
		slot_moves.clear()
		if lock_file.is_empty():
			return super.publish(source,target)
		var handle := FileAccess.open(source if lock_file=="source" else target,FileAccess.READ)
		held = handle!=null
		var saved := super.publish(source,target)
		if handle:
			handle.close()
		return saved

	func _move_slot(source: String, target: String) -> Error:
		var result := super._move_slot(source,target)
		slot_moves.append(result)
		return result

	func report() -> String:
		return super.report()+" slot_moves="+str(slot_moves)

class InterruptedSlot extends Interleaved:
	var interrupt := false
	var commit_first := false
	var prior := ""
	var handle: FileAccess
	var hold_owner := false
	var owner: FileAccess
	var committed := false
	var competing_recovery := Callable()

	func _close_hold(witness: FileAccess, token: String) -> void:
		if hold_owner and not prior.is_empty():
			owner = witness
		else:
			super._close_hold(witness,token)

	func _hold(token: String) -> FileAccess:
		var witness := super._hold(token)
		if witness and competing_recovery.is_valid() and FileAccess.file_exists(prior):
			# Both writers saw the same dead owner. Let the peer take its
			# marker before this writer can finish acquiring it.
			accepted = competing_recovery.call()
		return witness

	func _move_slot(source: String, target: String) -> Error:
		if not interrupt:
			return super._move_slot(source,target)
		interrupt = false
		# A live handle on the displaced slot stops both rollback and
		# cleanup, leaving the same files a process interruption would.
		var claim := folder.path_join(CLAIM)
		var marker := claim.path_join(_claim_marker(DirAccess.get_directories_at(claim)))
		var files := DirAccess.get_files_at(marker)
		if files.size()==1:
			prior = marker.path_join(files[0])
			handle = FileAccess.open(prior,FileAccess.READ)
		if commit_first:
			committed = super._move_slot(source,target)==OK
		# Report failure even after a completed move to test a late error.
		return FAILED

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
		var path := t.work_dir(order)
		_interleave(path,order)
		if OS.get_name()=="Windows" and order.begins_with("restart-"):
			_occupied_campaign(path.path_join("before"),order=="restart-restart",false)
			_occupied_campaign(path.path_join("during"),order=="restart-restart",true)
	_recovery(t.work_dir("same-sequence"))
	var interrupted := t.work_dir("interrupted")
	_abandoned(interrupted)
	if OS.get_name()=="Windows":
		_witness_race(interrupted.path_join("readers"))
		_witness_race(interrupted.path_join("restart"),true)
		_legacy_proof(interrupted.path_join("legacy"))
		_delayed_release(t.work_dir("delayed-release"))
		_transient_claim(t.work_dir("transient-claim"))
		_transient_claim(t.work_dir("native-claim"),true)
		_claim_control(t.work_dir("permanent-claim"),false)
		_claim_control(t.work_dir("competing-claim"),true)
		_locked_slot(t.work_dir("locked-source"),"source")
		_locked_slot(t.work_dir("locked-target"),"target")
		_interrupted_slot(t.work_dir("before-replace"),false)
		_interrupted_slot(t.work_dir("after-replace"),true)
		for action in ["checkpoint","restart","clean-slate"]:
			_interrupted_slot(t.work_dir("changed-prior-"+action),false,action,true)
			_interrupted_slot(t.work_dir("changed-live-"+action),true,action)
		_interrupted_slot(t.work_dir("rewritten-prior"),false,"checkpoint")
		_interrupted_slot(t.work_dir("damaged-live"),true,"restart",true)
		_interrupted_slot(t.work_dir("changed-live-race"),true,"race")
		_background_slot(t.work_dir("background-replace"))
	t.finish(self)

func _holds(j: Journey, generation: int, count: int, damaged := false) -> bool:
	return j.records.generation==generation and j.records.damaged==damaged and j.kit.cash==0 \
			and j.kit.count==count and j.kit.pending()==count

func _transient_claim(path: String, lock_once := false) -> void:
	var rec := Interleaved.new()
	var a := _writer(path,rec)
	fill_room(a,5)
	var previous := FileAccess.get_sha256(rec.path(1))
	if not t.check(_holds(a,1,5) and not previous.is_empty() and not FileAccess.file_exists(rec.path(0)),
			"five unsaved pieces and only the opening checkpoint"):
		return
	rec.refuse(2)
	rec.lock_next_move = lock_once
	var saved := a.checkpoint()
	if lock_once:
		t.check(rec.locked_move_refused,"Windows refused a held directory and the handle was released")
	var fresh := load_game(path)
	if not t.check(saved and rec.moved_after(2) and not rec.busy and not rec.superseded
			and _holds(a,2,5) and _holds(fresh,2,5) and FileAccess.get_sha256(rec.path(1))==previous,
			"two temporary Windows refusals produce one new checkpoint, "+rec.report()):
		return
	# Keep the original sequence on the same writer, including the transition
	# from a busy save to losing the next attempt to a peer.
	if not lock_once and _permanent_claim(a,rec,5):
		_competing_claim(a,rec,5)

# Also run each case from independent, verified slots with a sixth piece
# held only in memory. A failed first checkpoint cannot seed an empty peer.
func _claim_control(path: String, competing: bool) -> void:
	var rec := Interleaved.new()
	var a := _writer(path,rec)
	fill_room(a,5)
	rec.refuse(0)
	var saved := a.checkpoint()
	var fresh := load_game(path)
	var before := rec.slot_hashes()
	if not t.check(saved and _holds(a,2,5) and _holds(fresh,2,5) and not before.has(""),
			"five saved pieces in generation two with both slots present, "+rec.report()):
		return
	fill_room(a,1)
	if not t.check(_holds(a,2,6),"the active writer holds one unsaved piece"):
		return
	if competing:
		_competing_claim(a,rec,6)
	elif _permanent_claim(a,rec,6):
		rec.refuse(0)
		var retried := a.checkpoint()
		t.check(retried and rec.moved_after(0) and not rec.busy and _holds(load_game(path),3,6)
				and FileAccess.get_sha256(rec.path(0))==before[0],
				"the same writer can retry its unsaved sixth piece after release, "+rec.report())

func _permanent_claim(a: Journey, rec: Interleaved, held: int) -> bool:
	var before := rec.slot_hashes()
	rec.refuse(8)
	var saved := a.checkpoint()
	var fresh := load_game(rec.folder)
	return t.check(not saved and rec.move_attempts==5 and rec.refused_moves==3 and rec.native_moves.is_empty()
			and rec.busy and not rec.superseded and _holds(a,2,held) and _holds(fresh,2,5)
			and not before.has("") and rec.slot_hashes()==before,
			"permanent refusal is bounded and preserves both live slots, "+rec.report())

func _competing_claim(a: Journey, rec: Interleaved, held: int) -> void:
	var b := load_game(rec.folder)
	fill_room(b,2)
	if not t.check(_holds(a,2,held) and _holds(b,2,7),"two writers have different cargo at the same generation"):
		return
	var before := rec.slot_hashes()
	var winning: Array[String] = []
	rec.refuse(1)
	rec.on_refusal = func() -> void:
		rec.accepted = b.checkpoint()
		winning.assign(rec.slot_hashes())
	var stale := a.checkpoint()
	rec.on_refusal = Callable()
	var fresh := load_game(rec.folder)
	t.check(rec.accepted and rec.moved_after(1) and not stale and rec.superseded and not rec.busy
			and _holds(a,2,held) and _holds(b,3,7) and _holds(fresh,3,7) and rec.slot_hashes()==winning
			and winning[0]==before[0] and winning[1]!=before[1],
			"a peer finishing between attempts wins and the stale window cannot publish, "+rec.report())

func _locked_slot(path: String, lock_file: String) -> void:
	var rec := LockedSlot.new()
	var a := _writer(path,rec)
	fill_room(a,5)
	if not t.check(a.checkpoint() and _holds(a,2,5) and not rec.slot_hashes().has(""),
			"both live slots exist before locking the "+lock_file):
		return
	var before := rec.slot_hashes()
	fill_room(a,1)
	rec.refuse(0)
	rec.lock_file = lock_file
	var saved := a.checkpoint()
	rec.lock_file = ""
	var fresh := load_game(path)
	t.check(rec.held and rec.moved_after(0) and not saved and not rec.busy and not rec.slot_moves.has(OK)
			and rec.slot_moves.is_empty()==(lock_file=="target") and _holds(a,2,6) and _holds(fresh,2,5)
			and rec.slot_hashes()==before and not DirAccess.dir_exists_absolute(path.path_join(rec.CLAIM)) and rec.current(),
			"locked "+lock_file+" refuses replacement without changing either slot, "+rec.report())
	rec.refuse(0)
	var retry := a.checkpoint()
	fresh = load_game(path)
	t.check(retry and rec.moved_after(0) and _holds(a,3,6) and _holds(fresh,3,6)
			and FileAccess.get_sha256(rec.path(0))==before[0],
			"same session saves the sixth piece once after unlocking the "+lock_file+", "+rec.report())

func _interrupted_slot(path: String, committed: bool, action := "", torn := false) -> void:
	var rec := InterruptedSlot.new()
	var a := _writer(path,rec)
	fill_room(a,5)
	if not t.check(a.checkpoint() and _holds(a,2,5) and not rec.slot_hashes().has(""),
			"two known slots before an interrupted replacement"):
		return
	var before := rec.slot_hashes()
	fill_room(a,1)
	rec.interrupt = true
	rec.commit_first = committed
	rec.hold_owner = not action.is_empty()
	var saved := a.checkpoint()
	rec.hold_owner = false
	var generation := 3 if committed else 2
	var count := 6 if committed else 5
	if not t.check(rec.handle!=null and FileAccess.get_sha256(rec.prior)==before[1]
			and FileAccess.get_sha256(rec.path(0))==before[0] and FileAccess.file_exists(rec.path(1))==committed
			and rec.committed==committed and saved==committed and _holds(a,generation,6) and rec.current(),
			"only a completed replacement advances the writer, with the displaced bytes still protected"):
		return
	var peer := load_game(path)
	t.check(_holds(peer,generation,count) and peer.records.current() and not peer.checkpoint()
			and FileAccess.get_sha256(rec.prior)==before[1],"a locked recovery keeps the last complete generation readable")
	rec.handle.close()
	if not action.is_empty():
		_conflicted_slot(a,peer,rec,action,torn)
		return
	fill_room(peer,2)
	var winner: Array[String] = []
	rec.competing_recovery = func() -> bool:
		var accepted := peer.checkpoint()
		winner.assign(rec.slot_hashes())
		return accepted
	var stale := a.checkpoint()
	rec.competing_recovery = Callable()
	t.check(rec.accepted and _holds(peer,generation+1,count+2)
			and not DirAccess.dir_exists_absolute(path.path_join(rec.CLAIM)) and DirAccess.get_files_at(path).size()==2,
			"the next writer resolves the interrupted replacement under its claim")
	var fresh := load_game(path)
	t.check(not stale and rec.superseded and _holds(a,generation,6) and _holds(fresh,generation+1,count+2)
			and rec.slot_hashes()==winner,"the interrupted writer cannot overwrite the recovered peer")

func _conflicted_slot(a: Journey, peer: Journey, rec: InterruptedSlot, action: String, torn: bool) -> void:
	var file := rec.path(1) if rec.committed else rec.prior
	var changed := "torn slot"
	if not torn:
		# Preserve the generation and a valid envelope, but change its bytes.
		var text := FileAccess.get_file_as_string(file).split("\n",true,1)[1]+" "
		changed = text.sha256_text()+"\n"+text
	var edit := FileAccess.open(file,FileAccess.WRITE)
	edit.store_string(changed)
	edit.close()
	var parked := FileAccess.get_sha256(rec.prior)
	var fresh := load_game(rec.folder)
	var fallback := rec.committed and torn
	var generation := 3 if rec.committed and not torn else 2
	var count := 6 if generation==3 else 5
	var live := rec.path(generation%2)
	var winner := FileAccess.get_sha256(live)
	if not t.check(_holds(fresh,generation,count,fallback) and fresh.records.current(),
			"new session accepts the last complete generation without repairing the conflict"):
		return
	if not t.check(rec.owner!=null and rec.owner.is_open() and fresh.records.publishing()
			and not fresh.checkpoint() and fresh.records.busy and fresh.restart(820).is_empty()
			and FileAccess.file_exists(rec.prior),"a live owner blocks save and restart even with conflicting bytes"):
		return
	rec.owner.close()
	if not t.check(not peer.checkpoint() and not a.checkpoint() and FileAccess.file_exists(rec.prior)
			and FileAccess.get_file_as_string(file)==changed,"stale writers leave conflicting bytes and claim untouched"):
		return
	var lock := FileAccess.open(rec.prior,FileAccess.READ)
	if not t.check(lock!=null and not fresh.checkpoint() and FileAccess.get_sha256(rec.prior)==parked
			and FileAccess.get_sha256(live)==winner,"a temporarily locked conflict stays recoverable in place"):
		return
	lock.close()
	if fallback and not t.check(not fresh.checkpoint() and FileAccess.get_file_as_string(file)==changed
			and FileAccess.get_sha256(rec.prior)==parked,"fallback cannot checkpoint over a conflicting live slot"):
		return
	var race := Interleaved.new()
	var other := _writer(rec.folder,race,false,true)
	if not t.check(_holds(other,generation,count,fallback) and race.current(),"both readers agree before recovery"):
		return
	var ok := false
	var checkpoint := action in ["checkpoint","race"]
	if checkpoint:
		fill_room(fresh,2)
		if action=="race":
			# Let the other reader finish after the reaper's slot check
			# but before it can move the abandoned marker.
			race.during = func() -> bool: return fresh.checkpoint()
			ok = not other.checkpoint() and race.ran and race.accepted and race.superseded
			race.during = Callable()
		else:
			ok = fresh.checkpoint()
	else:
		var result := fresh.restart(821) if action=="restart" else fresh.clean_slate(822)
		ok = result==rec.folder.path_join("campaigns/00000001")
	if not t.check(ok,rec.folder.get_file()+" permits "+action+" from a current session"):
		return
	var archives := []
	for name in DirAccess.get_directories_at(rec.folder):
		if name.begins_with(".journey-conflict-"):
			archives.append(rec.folder.path_join(name).path_join(rec.prior.get_file()))
	t.check(archives.size()==1 and FileAccess.get_sha256(archives[0])==parked and FileAccess.get_sha256(live)==winner
			and (not rec.committed or FileAccess.get_file_as_string(file)==changed)
			and not DirAccess.dir_exists_absolute(rec.folder.path_join(rec.CLAIM)),
			"the displaced bytes are retained separately and the original live winner is unchanged")
	t.check(not other.checkpoint() and other.records.superseded and other.restart(823).is_empty(),
			"another session opened before recovery cannot overwrite its winner")
	var resumed := load_game(rec.folder)
	if checkpoint:
		t.check(_holds(resumed,generation+1,count+2),"the newly confirmed checkpoint resumes exactly once")
	else:
		t.check(resumed.profile.number==1 and _holds(resumed,1,0),"the confirmed fresh game resumes in a separate campaign")

func _background_slot(path: String) -> void:
	var rec := LockedSlot.new()
	var a := _writer(path,rec,true)
	if not t.check(a.collection and a.checkpoint() and _holds(a,2,0) and not rec.slot_hashes().has(""),
			"two live Collection slots before a background save"):
		return
	var before := rec.slot_hashes()
	fill_room(a,1)
	if not t.check(a.commit_main_pickup() and _holds(a,2,1),"one unsaved Collection pickup"):
		return
	rec.lock_file = "source"
	var launched := a.checkpoint({},true) and a.autosaving()
	var worker := a._writer as LockedSlot
	var saved := a.finish_autosave()
	rec.lock_file = ""
	t.check(launched and worker and worker.held and not saved and _holds(a,2,1) and rec.current()
			and rec.slot_hashes()==before,"joining a refused worker keeps both slots and the live pickup")
	launched = a.checkpoint({},true) and a.autosaving()
	saved = a.finish_autosave()
	var disk := rec._read(rec.path(1))
	t.check(launched and saved and _holds(a,3,1) and rec.current() and a.hotel.revision==3
			and disk.get("seq")==3 and disk.format==rec.AURORA and disk.kit.count==1
			and FileAccess.get_sha256(rec.path(0))==before[0],"the next worker publishes exactly one Collection pickup")

func _writer(path: String, rec: Interleaved, collection := false, resume := false) -> Journey:
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	t.check(h.setup(4819,c.hotel_path),"hotel for concurrent saves")
	c.check_hotel(h)
	var j := Journey.new()
	j.collection = collection
	j.records = rec
	if resume:
		t.check(j.open(c,h) and j.started,"another window resumes the current game")
	else:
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

func _occupied_campaign(path: String, clean: bool, late: bool) -> void:
	var rec := Interleaved.new()
	var j := _writer(path,rec)
	fill_room(j,4)
	if not t.check(j.checkpoint() and _holds(j,2,4) and DirAccess.make_dir_recursive_absolute(j.profile.base)==OK,
			"two valid slots before placing a foreign campaign file"):
		return
	var slots := rec.slot_hashes()
	var target := j.profile.base.path_join("00000001")
	var sentinel := PackedByteArray([0,255,3,13,10,42])
	var occupy := func() -> bool:
		if (late and not rec.publishing()) or FileAccess.file_exists(target) or DirAccess.dir_exists_absolute(target):
			return false
		var f := FileAccess.open(target,FileAccess.WRITE)
		if not f:
			return false
		f.store_buffer(sentinel)
		f.close()
		return FileAccess.get_file_as_bytes(target)==sentinel
	if late:
		# The second slot check runs after staging and inside the claim.
		rec.until_write = 2
		rec.during = occupy
	elif not t.check(occupy.call(),"regular file occupies the next campaign number before staging"):
		return
	var action := "clean slate" if clean else "restart"
	var result := j.clean_slate(611) if clean else j.restart(611)
	if late and not t.check(rec.ran and rec.accepted,"file inserted under the active "+action+" claim"):
		return
	var kept := FileAccess.file_exists(target) and FileAccess.get_file_as_bytes(target)==sentinel
	if not t.check(result.is_empty() and kept and rec.slot_hashes()==slots and rec.current()
			and not DirAccess.dir_exists_absolute(path.path_join(rec.CLAIM)) and _holds(load_game(path),2,4)
			and (late or DirAccess.get_directories_at(j.profile.base).is_empty()),
			"%s preserves a file placed %s, returned=%s kept=%s"%[action,path.get_file(),result,kept]):
		return
	var released := path.path_join("sentinel.bin")
	if not t.check(not FileAccess.file_exists(released) and DirAccess.rename_absolute(target,released)==OK
			and FileAccess.get_file_as_bytes(released)==sentinel,"retain the verified fixture file before retrying"):
		return
	var retry := j.clean_slate(612) if clean else j.restart(612)
	var resumed := load_game(path)
	t.check(retry==target and resumed.profile.number==1 and _holds(resumed,1,0) and rec.slot_hashes()==slots
			and FileAccess.get_file_as_bytes(released)==sentinel,
			"the same "+action+" succeeds once its destination is free")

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

func _retired_proofs(rec: Interleaved, token: String) -> int:
	var count := 0
	for name in DirAccess.get_files_at(rec.folder):
		var file := rec.folder.path_join(name)
		if file.begins_with(rec._witness(token)+".reap") and rec._matches(file,token):
			count += 1
	return count

func _witness_race(path: String, restart := false) -> void:
	var rec := WitnessReader.new()
	var j := _writer(path,rec)
	fill_room(j,4)
	if not t.check(j.checkpoint() and _holds(j,2,4),"two readable slots before the witness race"):
		return
	var before := rec.slot_hashes()
	var first := load_game(path)
	var token := rec._new_token()
	var claim := path.path_join(rec.CLAIM)
	var witness := rec._hold(token)
	if not t.check(witness!=null and DirAccess.make_dir_recursive_absolute(claim.path_join(token))==OK
			and rec.publishing() and first.records.publishing(),"both readers see a live publisher"):
		return
	witness.close()
	# Both readers have validated the same closed handle. Finish the first
	# probe before the second reader can attempt its own native rename.
	rec.after_match = func() -> bool:
		return not first.records.publishing() and not FileAccess.file_exists(rec._witness(token)) \
				and _retired_proofs(rec,token)==1
	var busy := rec.publishing()
	if not t.check(rec.ran and rec.accepted,"the first reader retired a matching witness during the second probe"):
		return
	var proofs := _retired_proofs(rec,token)
	var fresh := load_game(path)
	var blocked := fresh.records.publishing()
	t.check(not busy and not blocked and proofs==1 and rec.slot_hashes()==before,
			"both readers leave one durable proof, busy=%s fresh_busy=%s proofs=%d"%[busy,blocked,proofs])
	if not t.check(_holds(fresh,2,4) and fresh.records.current(),"a new reader validates the original slots"):
		return
	var saved := fresh.restart(712)==path.path_join("campaigns/00000001") if restart else fresh.checkpoint()
	var reopened := load_game(path)
	t.check(saved and reopened.profile.number==int(restart) and _holds(reopened,1 if restart else 3,0 if restart else 4)
			and (not restart or rec.slot_hashes()==before) and not DirAccess.dir_exists_absolute(claim)
			and _retired_proofs(rec,token)==0,
			"after both readers stop, a new session can "+("restart" if restart else "checkpoint"))

func _legacy_proof(path: String) -> void:
	var rec := InterruptedSlot.new()
	var j := _writer(path,rec)
	fill_room(j,4)
	if not t.check(j.checkpoint() and _holds(j,2,4),"two slots for legacy proof recovery"):
		return
	var before := rec.slot_hashes()
	fill_room(j,1)
	rec.interrupt = true
	if not t.check(not j.checkpoint() and rec.handle!=null and FileAccess.get_sha256(rec.prior)==before[1],
			"a native rollback refusal left the previous slot parked"):
		return
	rec.handle.close()
	var token := rec.prior.get_base_dir().get_file()
	var proof := rec._witness(token)
	var legacy := proof+".reap"
	var extra := legacy+"-"+"c".repeat(24)
	var f := FileAccess.open(extra,FileAccess.WRITE)
	if not t.check(f!=null,"place a foreign file beside the original proof"):
		return
	f.store_string("foreign")
	f.close()
	if not t.check(rec.publishing() and not j.checkpoint() and rec.busy and rec._matches(proof,token)
			and FileAccess.get_file_as_string(extra)=="foreign","a conflicting proof blocks retirement without data loss"):
		return
	if not t.check(DirAccess.remove_absolute(extra)==OK and DirAccess.rename_absolute(proof,legacy)==OK
			and rec._read_path(1)==rec.prior and rec.current(),"a parked slot remains readable from an old .reap file"):
		return
	f = FileAccess.open(extra,FileAccess.WRITE)
	if not t.check(f!=null,"place a second proof with matching bytes"):
		return
	f.store_string(token)
	f.close()
	if not t.check(rec.publishing() and not j.checkpoint() and rec.busy and rec._matches(legacy,token)
			and rec._matches(extra,token) and FileAccess.get_sha256(rec.prior)==before[1],
			"even matching duplicate proofs cannot authorize recovery"):
		return
	if not t.check(DirAccess.remove_absolute(extra)==OK and not rec.publishing() and rec.current(),
			"only the original legacy proof remains"):
		return
	var fresh := load_game(path)
	t.check(_holds(fresh,2,4) and fresh.restart(713)==path.path_join("campaigns/00000001")
			and rec.slot_hashes()==before and not FileAccess.file_exists(legacy)
			and not DirAccess.dir_exists_absolute(path.path_join(rec.CLAIM)),
			"restart restores both previous slots and retires the legacy proof")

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
	t.check(not j.checkpoint() and DirAccess.dir_exists_absolute(blocked) and _retired_proofs(rec,token)==1,
			"foreign entry still protected after failed cleanup")
	if not t.check(DirAccess.remove_absolute(blocked)==OK,"release the blocked marker for the next recovery"):
		return
	for digest in ["g".repeat(64),"+"+"f".repeat(63)]:
		var malformed := marker.path_join("prior-0-"+digest+"-"+"f".repeat(64))
		var unknown := FileAccess.open(malformed,FileAccess.WRITE)
		if not t.check(unknown!=null,"place a malformed prior inside the abandoned marker"):
			return
		unknown.store_string("foreign")
		unknown.close()
		if not t.check(not j.checkpoint() and FileAccess.get_file_as_string(malformed)=="foreign"
				and _retired_proofs(rec,token)==1,"a malformed prior digest cannot authorize recovery, "+digest):
			return
		if not t.check(DirAccess.remove_absolute(malformed)==OK,"remove the fixture's own malformed prior"):
			return
	t.check(not rec.publishing() and j.checkpoint()
			and rec.generation==2 and not DirAccess.dir_exists_absolute(claim)
			and not FileAccess.file_exists(proof) and _retired_proofs(rec,token)==0,
			"next retry recovers the closed marker without a process restart")
	var signed_token := "%d-+"%OS.get_process_id()+"f".repeat(23)
	var signed_marker := claim.path_join(signed_token)
	var invalid := rec._hold(signed_token)
	if not t.check(invalid!=null and DirAccess.make_dir_recursive_absolute(signed_marker)==OK,
			"place a signed token beside its matching witness"):
		return
	invalid.close()
	t.check(not j.checkpoint() and DirAccess.dir_exists_absolute(signed_marker)
			and rec._matches(rec._witness(signed_token),signed_token),"a witness cannot legitimize a signed marker token")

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
		t.check(DirAccess.rename_absolute(proof,proof+".reap")==OK and not rec.publishing()
				and not FileAccess.file_exists(proof) and rec._matches(proof+".reap",name),
				"an older interrupted reaper left a matching .reap witness")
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
