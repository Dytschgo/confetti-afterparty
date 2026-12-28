extends SceneTree
## A different verb can mean the same job. A matching verb alone cannot
## excuse a second destination, even in the detail below a message title.
const Fixture = preload("res://verify/focused/fixture.gd")
const OneTask = preload("res://game/campaign/one_task.gd")
const Express = preload("res://game/scale/deliveries/express_show.gd")
const Carriage = preload("res://game/scale/express_passage.gd")
const Tide = preload("res://game/scale/deliveries/tidal_show.gd")
const Front = preload("res://game/scale/deliveries/tidal_recipe.gd")
const Toasts = preload("res://ui/toast.gd")
const Hud = preload("res://ui/hud.gd")
const Walk = preload("res://verify/focused/one_instruction.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := Fixture.new("one-instruction-rules")
	var trail := "Vacuum the gold trail: 0%  ·  all pays double"
	var door := "Go to the lit door: Midnight Express"
	t.check(OneTask.differs("Velvet Limited: 3 games, +50% suction   1/3", "Go to the boarding sign"),
		"a progress goal also rules out a second destination")
	t.check(OneTask.differs(trail, "Ebb  ·  Follow the gold trail clockwise"), "the direction cannot replace the vacuum job")
	t.check(OneTask.differs(trail, "Ebb  ·  Go to the station"), "a second job in a message is a conflict")
	t.check(OneTask.differs(trail, "Sweep the bottles"), "a different sweep target is a conflict")
	t.check(OneTask.differs("Go to the station", "Go to the door"), "same verb, different destinations")
	t.check(OneTask.differs(door, "Go to the lit door: Aurora Grand Finale"), "different named exits")
	t.check(not OneTask.differs(door, "Walk to Midnight Express"), "the same named exit")
	t.check(not OneTask.differs(trail, "Sweep the gold trail"), "the same sweep in other words")
	t.check(not OneTask.differs("Go to the station", "Walk to the station"), "the same destination")
	t.check(OneTask.repeats(trail, "Vacuum the gold trail"), "a second copy of the goal is still a repeat")
	t.check(not OneTask.repeats(trail, "Gold trail  ·  +$800k"), "a payout is news")
	var ebb := Toasts.read(Tide.LINES[Front.EBB])
	t.check(ebb.title == "Ebb" and "clockwise" in OneTask.words(ebb.detail) and OneTask.orders(ebb.detail).is_empty(),
		"the direction is a fact below Ebb, without a second order")
	t.check(Express.PRIZE == "Take the %s: +50%% suction" % Carriage.REWARD_NAME,
		"the Express goal names the carriage's actual prize and bonus")
	var hud := Hud.new()
	root.add_child(hud)
	hud.update({"prompt":"Click / E  Play Clocktower Junction   ·   3 games for Suction +50%", "notice":"Go to the station"})
	t.check(Walk._prompt(hud) == "E  Play  ·  Suction +50%  ·  Win all three games" and Walk._prompt(hud, true).is_empty(),
		"the play key and its separate reward tip are both read")
	t.check(OneTask.differs(door, Walk._toast(hud.notice_panel)), "the visible message sends the player elsewhere")
	hud.update({"prompt":"E  Open   ·   Go to the station"})
	t.check(Walk._prompt(hud) == "E  Open  ·  Go to the station" and OneTask.differs(door, Walk._prompt(hud, true)),
		"a local key does not hide a conflicting destination beside it")
	hud.update({"prompt":"Opens after Clocktower Junction", "notice":"In the spotlight"})
	t.check(Walk._prompt(hud) == "Opens after Clocktower Junction", "a lock explanation replaces the play offer")
	t.check(Walk._toast(hud.notice_panel).is_empty(), "a suppressed notice leaves no active order")
	hud.free()
	t.finish(self)
