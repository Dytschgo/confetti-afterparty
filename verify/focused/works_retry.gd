extends "res://verify/focused/works_reserve.gd"
## Retry a refused loss, then rebuild the Works from disk for one new shot.

func _initialize() -> void:
	t.case_name = "works-retry"
	super._initialize()


func _cases(_saves: Dictionary) -> void:
	if not await _first_blackout() or not await _refused(Journey.FIGHT, 50):
		return
	_open("valley")
	var j: Journey = current_scene._campaign_journey
	var v: Valley = current_scene._active
	t.check(j.proprietor.get("losses", 0) == 1 and j.skill_points() == points and v.shots() == 50,
			"cold Works return keeps the loss bonus and one clear award")
	_sweep(100_000)
	# With fresh pickups the valley checkpoints before it signals the host.
	# A refusal resumes exploration. Retry through the pause menu.
	var before := j.records.generation
	if not _hold(j):
		return
	var chosen := _choose(Journey.FIGHT)
	_release(j)
	if not t.check(chosen and j.records.busy and j.records.generation == before and current_scene._active == v
			and v.phase == "explore" and not v._paused and v.can_process() and v.shots() == 51,
			"the refused shortcut leaves the new shot playable in the Works"):
		return
	v._physics_process(DT)
	var notice := v.hud.panel.notice_panel
	t.check(notice.is_visible_in_tree() and Journey.PUBLISHING in notice.accessibility_name,
			"the Works show the retry notice “%s”" % notice.accessibility_name)
	var old := Facts.open(path)
	t.check(old and old.records.generation == before and old.fight_paper == 50 * SHOT
			and old.valley_swept == 0 and old.kit.count == 0 and old.skill_points() == points,
			"the refused pickup leaves the 50-shot save intact")
	if await _visit(Journey.FIGHT):
		t.check(j.records.generation == before + 1, "one save for the shortcut")
		_reserve(51, 100_000, "Recovered shortcut with one new shot")
