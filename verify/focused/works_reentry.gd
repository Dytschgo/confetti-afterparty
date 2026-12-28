extends SceneTree
## The floor determines the next foil pickup. After a clear, the saved reserve
## already includes the first blasts, prior pickups and any loss bonuses.
const Fixture = preload("res://verify/focused/fixture.gd")
const Facts = preload("res://verify/fixtures/old_save_facts.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Valley = preload("res://game/factory/valley/valley_scene.gd")
const TOTAL := Valley.Paper.TOTAL
var t := Fixture.new("works-reentry")


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or DirAccess.dir_exists_absolute(path):
		quit(2)
		return
	_run.call_deferred()


func _enter(j: Journey) -> Valley:
	var scene := Valley.new()
	scene.attach_campaign(j)
	scene.configure(0, true, true)
	root.add_child(scene)
	scene.set_physics_process(false)
	return scene


func _take(scene: Valley, amount: int) -> void:
	var got := scene.banks.pull(Vector3(4, 4, 41), Vector3.DOWN, amount, 1.2, 14.0)
	t.check(got == amount, "limited pull of %d took %d" % [amount, got])
	scene._collect(got)


func _run() -> void:
	var folder := t.work_dir("luck")
	var j := Facts.open(folder)
	if not t.check(j != null and j.begin(), "fresh campaign"):
		t.finish(self)
		return
	j.visited |= 1 << 7
	j._select(7)
	t.check(Facts.clean(j, 7, 1.0) and j.can_enter_factory(), "Aurora cleared")
	j.kit.unload()
	j.kit.cash = 10_000_000
	if not t.check(j.kit.buy("vacuum") and j.kit.buy("bag") and j.kit.buy("bag") and j.kit.buy("luck")
			and j.kit.capacity() >= 150, "enough bag space and Luck I"):
		t.finish(self)
		return
	var cash := j.kit.cash
	var points := j.skill_points()
	var scene := _enter(j)
	t.check(TOTAL == 100_000_000 and scene.banks.left() == TOTAL and scene.collected_confetti == 0,
			"fresh Works have 100,000,000 pieces and no ammo")
	_take(scene, 56)
	t.check(scene.banks.swept() == 56 and j.valley_swept == 56 and j.kit.count == 56, "swept and deposited 56")
	t.check(j.kit.cash == cash + 70, "first 56 pay $%d in foil" % (j.kit.cash - cash))
	t.check(scene._save_campaign(), "saved at 56")
	scene.free()
	await process_frame

	j = Facts.open(folder)
	if not t.check(j != null and j.valley_swept == 56 and j.kit.cash == cash + 70 and j.kit.count == 56,
			"reopen 56 paid pieces"):
		t.finish(self)
		return
	scene = _enter(j)
	t.check(scene.banks.swept() == 56 and scene.banks.left() == TOTAL - 56,
			"rebuilt %d of 56, left %d" % [scene.banks.swept(), scene.banks.left()])
	t.check(scene.collected_confetti == 280 and j.fight_paper == 0 and not j.valley_cleared,
			"before clear, 56 swept rebuild 280 ammo without a fight reserve")
	t.check(j.kit.cash == cash + 70 and j.skill_points() == points, "re-entry grants no cash or skill points")
	_take(scene, 6)
	t.check(scene.banks.swept() == 62 and j.valley_swept == 62 and j.kit.count == 62,
			"next six leave %d swept, %d in bag" % [scene.banks.swept(), j.kit.count])
	t.check(j.kit.cash == cash + 70, "next six do not pay ordinal 56 again: $%d" % (j.kit.cash - cash - 70))
	t.check(scene.collected_confetti == 310 and j.fight_paper == 0, "ammo after six more: %d" % scene.collected_confetti)
	_take(scene, 148 - 62)
	t.check(j.kit.cash == cash + 70, "no more foil through piece 148")
	var before := j.kit.cash
	_take(scene, 1)
	t.check(scene.banks.swept() == 149 and scene.collected_confetti == 745
			and j.kit.cash == before + 70 and j.kit.foil_earned == 70, "next foil pays once at 149")
	t.check(scene._save_campaign(), "save the next find")
	scene.free()
	await process_frame

	j = Facts.open(folder)
	t.check(j != null and j.valley_swept == 149 and j.kit.count == 149 and j.kit.cash == cash + 140
			and j.skill_points() == points and not j.valley_cleared and j.fight_paper == 0,
			"reopen with 149 pieces and two finds")
	if j != null:
		await _last_piece(j, folder, true)

	var start: Dictionary = Facts.unpack()["11-works-start"]
	var first := t.work_dir("before-clear")
	Facts.place(start, first)
	await _last_piece(Facts.open(first), first, false)
	var retry := t.work_dir("retry")
	Facts.place(start, retry)
	await _retries(retry)
	t.finish(self)


## Stage the intervening sold loads in bulk, keeping the same partial bag.
func _sell_through(j: Journey, target: int) -> void:
	var pieces := target - j.valley_swept
	j.kit.sell_direct(pieces)
	Journey.Tour.Foil.pickup(j.kit, Journey.WORKS, target, pieces)
	j.valley_swept = target


func _last_piece(j: Journey, folder: String, cleared: bool) -> void:
	if not t.check(j != null and not j.valley_cleared and j.fight_paper == 0, "start before the first blackout"):
		return
	var points := j.skill_points()
	var bag := j.kit.count
	var reserve := 35_000_000 if cleared else 0
	var ammo := reserve if cleared else (TOTAL - 1) * 5
	if cleared:
		# Beta.15 saved later sweeps without increasing the first fight's reserve.
		# Five million swept plus four blasts earned 35M before that return trip.
		_sell_through(j, 5_000_000)
		var paper := j.valley_swept * Valley.AMMO_PER_PIECE + 4 * Valley.BLAST_PAPER
		if not t.check(paper == reserve and j.record_valley_cleared(paper) and j.skill_points() == points + 8,
				"first clear gives 35,000,000 paper and all eight Works points"):
			return
	_sell_through(j, TOTAL - 1)
	if not t.check(j.checkpoint(), "save one below the cap"):
		return
	var cash := j.kit.cash
	j = Facts.open(folder)
	if not t.check(j != null and j.valley_swept == 99_999_999 and j.valley_cleared == cleared and not j.boss_defeated
			and j.fight_paper == reserve and j.kit.count == bag and j.kit.cash == cash
			and j.skill_points() == points + (8 if cleared else 6), "reopen one below the cap with %d reserved" % reserve):
		return
	var awards := []
	j.skill_points_earned.connect(func(_reason, amount, _balance): awards.append(amount))
	var scene := _enter(j)
	t.check(scene.banks.swept() == 99_999_999 and scene.banks.left() == 1 and scene.collected_confetti == ammo,
			"exactly one scrap remains with %d ammo" % scene.collected_confetti)
	var got := scene.banks.gather(Vector3.ZERO, 2)
	scene._collect(got)
	t.check(got == 1 and scene.banks.left() == 0 and scene.banks.gather(Vector3.ZERO, 2) == 0
			and j.valley_swept == TOTAL and j.kit.count == bag + 1,
			"the last scrap can only be gathered once")
	var final_reserve := reserve + 5 if cleared else 0
	t.check(scene.collected_confetti == ammo + 5 and j.fight_paper == final_reserve,
			"ammo at cap %d, fight reserve %d" % [scene.collected_confetti, j.fight_paper])
	t.check(j.kit.cash == cash and j.kit.foil_earned == 0 and j.skill_points() == points + 8,
			"the last piece grants no foil and leaves exactly eight Works points")
	t.check(scene._save_campaign(), "save the last scrap")
	t.check(awards == ([] if cleared else [2]), "Works completion awards at the cap: %s" % [awards])
	scene.free()
	await process_frame
	j = Facts.open(folder)
	if not t.check(j != null and j.valley_swept == TOTAL and j.kit.count == bag + 1 and j.kit.cash == cash
			and j.skill_points() == points + 8 and j.valley_cleared == cleared and j.fight_paper == final_reserve,
			"the cap preserves cash, awards and %d reserved paper" % final_reserve):
		return
	scene = _enter(j)
	t.check(scene.banks.left() == 0 and scene.banks.gather(Vector3.ZERO, 2) == 0
			and scene.collected_confetti == ammo + 5 and j.kit.cash == cash and j.skill_points() == points + 8,
			"cold re-entry at cap restores %d ammo and no more scraps" % (ammo + 5))
	scene.free()
	await process_frame


## A single new piece is less than a shot. Its five paper must survive the
## next loss and cold reload without rounding or counting the blasts again.
func _retries(folder: String) -> void:
	var j := Facts.open(folder)
	if not t.check(j != null and not j.valley_cleared and j.valley_swept == 0 and j.kit.count == 0,
			"start the retry route on an untouched floor"):
		return
	var cash := j.kit.cash
	var points := j.skill_points() + 8
	var scene := _enter(j)
	scene.trigger_test_detonate_all()
	var paper := scene.collected_confetti
	scene.free()
	await process_frame
	if not t.check(paper == 20 * Valley.SHOT and j.record_valley_cleared(paper), "four blasts save 20 shots"):
		return
	j = Facts.open(folder)
	if not t.check(j != null and j.fight_paper == paper and j.skill_points() == points, "reopen with 20 shots"):
		return
	var swept := 0
	for shots: int in [50, 80]:
		j.note_proprietor_loss()
		if not t.check(j.checkpoint(), "save the loss before %d shots" % shots):
			return
		j = Facts.open(folder)
		paper = shots * Valley.SHOT + swept * 5
		if not t.check(j != null and j.fight_paper == paper and j.valley_swept == swept,
				"cold retry has %d shots plus %d pickup paper" % [shots, swept * 5]):
			return
		scene = _enter(j)
		t.check(scene.shots() == shots and scene.collected_confetti == paper and scene.banks.swept() == swept,
				"Works preview keeps %d shots without adding the blasts again" % shots)
		_take(scene, 1)
		swept += 1
		t.check(scene.collected_confetti == paper + 5 and j.fight_paper == paper + 5,
				"one pickup raises the reserve to %d paper" % (paper + 5))
		scene.trigger_test_detonate_all()
		t.check(scene.factories_destroyed == 4 and scene.collected_confetti == paper + 5 and scene.shots() == shots,
				"repeat blasts keep exactly %d paper" % (paper + 5))
		scene.free()
		await process_frame
		j = Facts.open(folder)
		if not t.check(j != null and j.fight_paper == paper + 5 and j.valley_swept == swept and j.kit.count == swept
				and j.kit.cash == cash and j.skill_points() == points, "reopen with one deposit and no duplicate rewards"):
			return
