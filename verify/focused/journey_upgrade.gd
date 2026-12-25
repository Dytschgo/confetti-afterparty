extends SceneTree
## All files below --save-dir are disposable. Optional archived evidence
## must first be copied into <save-dir>/inputs/<stage>/{shift-*,grand-tour-v1/}.
const Journey = preload("res://game/campaign/journey.gd")
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("journey-upgrade")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	if DirAccess.dir_exists_absolute(Fixture.arg("save-dir").path_join("journey-upgrade")):
		quit(2)
		return
	var base := t.work_dir("journey-upgrade")
	if base.is_empty():
		quit(2)
		return
	_boundary(base.path_join("boundary"))
	_idle(base.path_join("idle"))
	_competing(base.path_join("race"))
	_old_writer(base.path_join("old-race"))
	_old_tour_writer(base.path_join("old-tour-race"))
	_reward(base.path_join("reward"))
	_archives(base)
	t.finish(self)

func _open(path: String, good := true) -> Journey:
	var c := Campaign.new()
	c.open(path,true)
	var h := Ledger.new()
	t.check(h.setup(4819,c.hotel_path),"read hotel")
	c.check_hotel(h)
	var j := Journey.new()
	t.check(j.open(c,h)==good,"expected journey read status")
	return j

func _boundary(path: String) -> void:
	var h := Ledger.new()
	t.check(h.setup(4819,path),"split setup")
	h.campaign_started = true
	h.route_known = true
	h.prefer_tour = true
	h.cash = 79
	h.settings.sensitivity = 1.25
	h.settings.low_graphics = true
	h._commit_pickup(PackedInt32Array([5,6,7]))
	t.check(h.pending==3 and h.save_game(),"three held lobby dollars")
	var r := Tour.new()
	r.root = path.path_join("grand-tour-v1")
	r.cash = 23
	var field := Field.new()
	field.setup(r.total(),r.seed_value(),{},true,true)
	var pos := Vector3(0,3,0)
	var hits := field.pull(pos,Vector3.DOWN,1000,1.4)
	t.check(hits==1000 and r.collect(999) and r.unload()==0 and r.collect(1),"legacy thousand split")
	t.check(r.pending_cash()==1 and r.save(field.snapshot()),"one held freight dollar")
	var j := _open(path)
	t.check(j.current==2 and j.kit.count==4 and j.kit.cash==102 and j.kit.pending()==4,"import respects both promised amounts")
	t.check(j.kit.split_tail==999 and j.kit.freight()==1 and not j.kit.donate(2),"retired stock cannot be donated")
	t.check(j.checkpoint(),"publish first merged generation")
	j = _open(path)
	t.check(j.hotel.settings.low_graphics and j.hotel.settings.sensitivity==1.25 and j.kit.count==4,"room settings and mixed bag")
	t.check(j.tour.unload()==4 and j.kit.cash==106,"sell three hotel plus one freight dollar")
	t.check(j.checkpoint(),"sale checkpoint")
	j = _open(path)
	t.check(j.tour.unload()==0 and j.kit.cash==106 and j.kit.split_tail==0 and j.milestone.lifetime==1003,"no double credit")

func _idle(path: String) -> void:
	var r := Tour.new()
	r.root = path.path_join("grand-tour-v1")
	r.stage = 2
	r.medals = 2
	r.cash = 128
	t.check(r.save({}),"staged pristine Ocean after partial Ballroom")
	var j := _open(path)
	t.check(j.current==4 and j.started and j.tour.removed==0 and not j.can_leave() and j.kit.cash==128,"resume idle room")
	t.check(j.milestone.lifetime==3000000 and not j.rooms.has("2") and j.rooms["3"].live==0,"only proven medal imported")
	t.check(j.checkpoint(),"save idle")
	j = _open(path)
	t.check(j.current==4 and j.travel(0) and j.travel(4),"return from Lobby to idle Ocean despite unknown earlier rooms")
	t.check(j.travel(3) and j.can_leave() and j.travel(4),"back through proven perfect Winter")
	t.check(j.travel(3) and j.travel(2),"can visit incomplete earlier room")
	t.check(not j.can_travel(3) and j.travel(0),"strict partial-room gate and ordinary Lobby return")
	j = _open(path)
	t.check(j.can_travel(4) and j.travel(4) and not j.can_travel(5),"Lobby preserves highest earned legacy room, new gate remains locked")

func _competing(path: String) -> void:
	var first := _open(path)
	t.check(first.begin(),"new game")
	t.check(first.hotel._commit_pickup(PackedInt32Array([10,11])).size()==2 and first.checkpoint(),"two held")
	var other := _open(path)
	var settings := _open(path)
	var replay := _open(path)
	t.check(first.hotel.begin_unload() and first.hotel.step_unload(4,true)==2 and first.checkpoint(),"winning sale")
	t.check(other.hotel.begin_unload() and other.hotel.step_unload(4,true)==2 and not other.checkpoint(),"second sale cannot overwrite")
	settings.hotel.settings.sensitivity = 2.0
	t.check(not settings.checkpoint(),"stale settings refusal")
	var current := _open(path)
	t.check(current.kit.cash==2 and current.kit.count==0 and current.hotel.settings.sensitivity!=2.0,"preserve winning state")
	# An unfinished write must not outrank a durably published record.
	var newest := current.records.path(current.records.generation%2)
	var unfinished := newest+".writing-test"
	var file := FileAccess.open(unfinished,FileAccess.WRITE)
	file.store_string("interrupted")
	file.close()
	t.check(_open(path).kit.cash==2,"interrupted temporary file ignored")
	file = FileAccess.open(newest,FileAccess.WRITE)
	file.store_string("truncated")
	file.close()
	current = _open(path)
	t.check(current.records.damaged and current.kit.count==2 and not current.kit.cash,"older generation restores held stock")
	t.check(current.hotel.begin_unload() and current.hotel.step_unload(4,true)==2 and current.checkpoint(),"resale after rollback")
	current = _open(path)
	t.check(current.kit.cash==2 and not current.kit.count and current.tour.unload()==0,"recovery balances")
	t.check(replay.restart(4919).is_empty(),"stale new-game confirmation cannot replace Resume")

func _old_writer(path: String) -> void:
	var h := Ledger.new()
	h.setup(4819,path)
	h.campaign_started = true
	h._commit_pickup(PackedInt32Array([4]))
	t.check(h.save_game(),"legacy checkpoint")
	var j := _open(path)
	t.check(h.begin_unload() and h.step_unload(4,true)==1 and h.save_game(),"legacy writer sold before migration")
	j.hotel.settings.sensitivity = 0.75
	t.check(not j.checkpoint(),"stale first unified write refuses changed split records")
	var current := _open(path)
	t.check(current.kit.cash==1 and current.kit.count==0,"newer sale survives migration")

func _old_tour_writer(path: String) -> void:
	var r := Tour.new()
	r.root = path.path_join("grand-tour-v1")
	t.check(r.save({}),"idle handoff")
	var j := _open(path)
	var field := Field.new()
	field.setup(r.total(),r.seed_value(),{},true,true)
	var picked := field.pull(Vector3(0,3,0),Vector3.DOWN,1099,1.4)
	t.check(picked==1099 and r.collect(picked) and r.unload()==1 and r.save(field.snapshot()),"legacy bulk sale races migration")
	j.hotel.settings.low_graphics = true
	t.check(not j.checkpoint(),"stale first unified writer refuses later Tour")
	var fresh := _open(path)
	t.check(fresh.kit.cash==1 and fresh.tour.removed==1099 and fresh.milestone.lifetime==1099,"newer split Tour survives")

func _reward(path: String) -> void:
	var h := Ledger.new()
	h.setup(4819,path)
	h.campaign_started = true
	h.levels.vacuum = 1
	var all := PackedInt32Array()
	for id in 519:
		all.append(id)
	h.fields[0].remove(all,519)
	h.cash = 411
	t.check(h.save_game(),"split one short")
	var j := _open(path)
	t.check(j.checkpoint(),"publish one short")
	var twin := _open(path)
	for writer in [j,twin]:
		t.check(writer.hotel._commit_pickup(PackedInt32Array([519])).size()==1 and writer.hotel.reward_clear()==150,"last scrap reward pending")
	t.check(j.checkpoint() and not twin.checkpoint(),"one reward writer")
	var slot := j.records.path(j.records.generation%2)
	var file := FileAccess.open(slot,FileAccess.WRITE)
	file.store_string("interrupted reward")
	file.close()
	j = _open(path)
	t.check(j.records.damaged and j.kit.cash==411 and j.removed()==519 and not j.can_leave(),"both reward and last ID roll back")
	j.hotel._commit_pickup(PackedInt32Array([519]))
	t.check(j.hotel.reward_clear()==150 and j.checkpoint(),"recover the reward")
	j = _open(path)
	t.check(j.kit.cash==561 and j.kit.count==1 and j.hotel.reward_clear()==0 and j.can_leave(),"one last scrap and one reward")

func _archives(base: String) -> void:
	var inputs := base.get_base_dir().path_join("inputs")
	if not DirAccess.dir_exists_absolute(inputs):
		return
	for stage in 9:
		var source := inputs.path_join(str(stage))
		if not DirAccess.dir_exists_absolute(source):
			continue
		var path := base.path_join("old-"+str(stage))
		DirAccess.make_dir_recursive_absolute(path.path_join("grand-tour-v1"))
		var digests := {}
		for name in ["shift-0.save","shift-1.save","grand-tour-v1/tour-0.save","grand-tour-v1/tour-1.save"]:
			if FileAccess.file_exists(source.path_join(name)):
				var output := path.path_join(name)
				t.check(DirAccess.copy_absolute(source.path_join(name),output)==OK,"duplicate fixture")
				digests[output] = FileAccess.get_sha256(output)
		var before := Tour.new()
		var h := Ledger.new()
		t.check(before.restore(path.path_join("grand-tour-v1")) and before.stage==stage and h.setup(4819,path),"read archived stage %d" % stage)
		var expected: int = 1900-h.fields[0].left-h.fields[1].left+before.removed
		for i in stage:
			if before.medals & (1<<i):
				expected += Tour.TOTALS[i]
		var j := _open(path)
		t.check(j.current==2+stage and j.kit.count==h.bag+before.bin and j.kit.cash==h.cash+before.cash,"real entry %d" % stage)
		t.check(j.milestone.lifetime==expected and j.tour.claim_ticket.state==before.claim_ticket.state,"receipt and story %d" % stage)
		t.check(j.checkpoint(),"migrate stage %d" % stage)
		j = _open(path)
		t.check(j.records.generation==1 and not j.imported and j.current==2+stage and j.milestone.lifetime==expected,"real reopen %d" % stage)
		t.check(j.hotel.settings==h.settings and j.tour.claim_ticket.state==before.claim_ticket.state and j.tour.medals==before.medals,"settings and awards %d" % stage)
		for output in digests:
			t.check(FileAccess.get_sha256(output)==digests[output],"legacy unchanged")
