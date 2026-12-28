extends "res://verify/focused/journey_upgrade.gd"
## Absolute disposable --save-dir only. Optionally pre-copy both split slots from
## evidence/c06-resume-chain/real-01/entry-8/<preset>/tour/shift to inputs/8/
## below this folder. Never point the game at the archive or a player profile.
const Route = preload("res://verify/focused/connected_route.gd")
const FILES := ["shift-0.save","shift-1.save","grand-tour-v1/tour-0.save","grand-tour-v1/tour-1.save"]
var path: String

func _initialize() -> void:
	t = Fixture.new("connected-legacy-path")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or not path.is_absolute_path() or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]):
		quit(2)
		return
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(path)!=OK \
			or not DirAccess.get_files_at(path).is_empty() \
			or DirAccess.get_directories_at(path) not in [PackedStringArray(),PackedStringArray(["inputs"])]:
		quit(2)
		return
	_check_path.call_deferred()

func _check_path() -> void:
	Input.use_accumulated_input = false
	Engine.time_scale = 3.0
	root.size = Vector2i(1280,720)
	t.check(_skipped(path.path_join("only-tour")),"Tour-only Express after unmedalled Tidal")
	if DirAccess.dir_exists_absolute(path.path_join("inputs/8")):
		t.check(await _archived_club(),"mixed C06 late return through actual hotel controls")
	else:
		print("Optional archived C06 route skipped (no inputs/8)")
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.35)
	t.finish(self)

func _skipped(base: String) -> bool:
	# A Tour-only file just after reaching Express. C06 did not retain an
	# earlier non-medal room's partial field, so it must reopen as untouched.
	var old := Tour.new()
	old.root = base.path_join("grand-tour-v1")
	old.stage = 8
	old.rank = 5
	old.skills = [2,2,1]
	old.medals = 127
	old.motor = 4
	old.upgrades.bag = 4
	old.upgrades.tips = 4
	old.cash = 107
	if not old.save({}):
		return false
	var original := old.root.path_join("tour-1.save")
	var digest := FileAccess.get_sha256(original)
	var j := _open(base)
	const PRIOR := 244000000
	if not t.check(j.current==10 and j.milestone.lifetime==PRIOR and not j.rooms.has("9")
			and j.kit.level("motor")==11 and j.kit.power()>=old.power() and j.kit.capacity()>=old.capacity()
			and j.kit.cash==107 and j.kit.serviced and not j.kit.claim_service(true),"credit proven finishes, keep machine without service refund"):
		return false
	if not j.travel(9) or j.can_leave() or j.removed()!=0:
		return false
	var f := Field.new()
	if not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	# Stage two capacity-checked lots, leaving just one real supported scrap.
	var last := f.column_at(0,3)
	if f.remaining[last]<=0:
		return false
	f.remaining.fill(0)
	f.remaining[last] = 1
	f.live_count = 1
	if not j.tour.collect(49000000) or j.tour.unload()!=245000000 or j.can_leave():
		return false
	if not j.tour.collect(20999999) or not j.checkpoint(f.snapshot()):
		return false
	j = _open(base)
	if not t.check(j.milestone.lifetime==PRIOR+69999999 and not j.can_travel(10)
			and j.travel(0) and j.last_away==10 and j.travel(10) and j.travel(9),
			"one scrap left does not open the forward door, Lobby preserves the imported entitlement"):
		return false
	j = _open(base)
	var p: Vector2 = f.centers[last]
	var restored := Field.new()
	if not restored.setup(j.tour.total(),j.tour.seed_value(),j.tour.saved_field,true,true):
		return false
	var eye := Vector3(p.x,1.64,p.y)
	if not t.check(restored.live_count==1 and restored.remaining[last]==1 and j.kit.count==20999999
			and restored.pull(eye,Vector3.DOWN,j.kit.power(),j.kit.radius())==1 and j.tour.collect(1)
			and restored.pull(eye,Vector3.DOWN,j.kit.power(),j.kit.radius())==0 and not j.tour.collect(1),
			"one restored column, one productive pull, no duplicate"):
		return false
	if j.tour.unload()!=105000000 or not j.travel(10,restored.snapshot()):
		return false
	j = _open(base)
	return t.check(j.tour.medals==255 and j.kit.cash==350000107 and not j.tour.unload()
			and j.milestone.lifetime==314000000 and j.travel(9) and j.removed()==70000000
			and j.travel(10) and j.milestone.lifetime==314000000 and FileAccess.get_sha256(original)==digest,
			"backtracking preserves Tidal completion, paid cash and split bytes")

func _archived_club() -> bool:
	var hashes := {}
	if DirAccess.make_dir_recursive_absolute(path.path_join("grand-tour-v1"))!=OK:
		return false
	for name in FILES:
		var src := path.path_join("inputs/8").path_join(name)
		var dest := path.path_join(name)
		if not FileAccess.file_exists(src) or DirAccess.copy_absolute(src,dest)!=OK:
			return false
		hashes[dest] = FileAccess.get_sha256(src)
	var j := _open(path)
	var express_columns: String = j.tour.saved_field.columns
	if not t.check(j.current==10 and j.hotel.fields[1].left==570 and j.tour.removed==66528
			and j.milestone.lifetime==314067858 and j.kit.count==66528 and j.kit.cash==252377
			and j.kit.level("motor")==11 and j.kit.level("tips")==4 and j.kit.level("find")==0,
			"unmodified Express checkpoint includes unfinished club, 66,528 held and Motor XI"):
		return false
	if not j.travel(0) or not j.travel(1):
		return false
	if change_scene_to_file("res://main.tscn")!=OK:
		return false
	await scene_changed
	var h := Route.Pilot.new()
	root.add_child(h)
	h.rehearsal = true
	h.game = current_scene
	await h.frames(4)
	if not await h.select_campaign(true):
		return false
	j = current_scene.journey
	var club = j.hotel.fields[1]
	if not t.check(j.current==1 and not j.can_leave() and j.hotel.fan and j.hotel.ending
			and not j.hotel.cleared[1] and club.left==570 and not j.kit.claim_service(true),
			"old lane ending is not a clear or a second service"):
		return false
	if not await Route.Hotel._clean(h,0,club.pile_begin,func(): return not club.left):
		return false
	if not t.check(j.kit.count==67098 and j.kit.pending()==335490 and j.kit.cash==252727
			and j.can_leave() and not j.hotel.reward_clear(),"all 570 swept without Find, held with freight and one $350 bonus"):
		return false
	if not await h.unload() or not j.checkpoint():
		return false
	h.queue_free()
	var reopened := _open(path)
	if not t.check(reopened.kit.cash==588217 and reopened.kit.carry==0 and reopened.kit.count==0
			and reopened.hotel.reward_clear()==0 and not reopened.tour.unload() and reopened.travel(0) and reopened.travel(10)
			and reopened.tour.removed==66528 and reopened.milestone.lifetime==314068428,
			"mixed sale pays both origins once, keeps whole credit and prior Express access"):
		return false
	var returned := _open(path)
	if not t.check(returned.current==10 and returned.tour.saved_field.columns==express_columns
			and returned.kit.cash==588217 and not returned.tour.unload() and returned.milestone.lifetime==314068428,
			"exact Express survivors after cold return without repeat payment"):
		return false
	for dest in hashes:
		if not t.check(FileAccess.get_sha256(dest)==hashes[dest],"original split unchanged "+dest.get_file()):
			return false
	# Read the original split formats directly, as the old build would on rollback.
	var hotel := Ledger.new()
	var tour := Tour.new()
	return t.check(hotel.setup(4819,path) and hotel.fields[1].left==570 and hotel.cash==2097
			and tour.restore(path.path_join("grand-tour-v1")) and tour.bin==66528
			and tour.cash==250280 and tour.saved_field.columns==express_columns,"unchanged legacy pair reopens independently")
