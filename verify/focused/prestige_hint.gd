extends "res://verify/focused/tour_contracts.gd"
## Compare promises against real advance() outcomes, including missed promotions.
const Hint = preload("res://game/scale/prestige_hint.gd")
const Metal = preload("res://ui/ui_theme.gd")
var metal: Theme
var inner: float

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	folder = base.path_join("prestige-hint")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or base.is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	t = Fixture.new("prestige-hint")
	_hints.call_deferred()

func _hints() -> void:
	metal = Metal.build()
	inner = 902.0-Metal.dialog().get_minimum_size().x
	_all_exits()
	for low in [false,true]:
		set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":low})
		_first_choice(low)
		await process_frame
	remove_meta("tour_settings")
	for stage in [6,7]:
		_gate_example(stage)
		await process_frame
	await Fixture.drain_audio(self, 0.3)
	t.finish(self)

func _sample(stage: int, rank: int) -> Tour:
	var sample := Tour.new()
	sample.stage = stage
	sample.rank = rank
	sample.skills = [mini(rank,2),clampi(rank-2,0,2),maxi(0,rank-4)]
	sample.removed = sample.total()
	return sample

# Exhaust both choices on a perfect room. Skill branch does not affect rank.
func _best(stage: int, rank: int) -> int:
	if stage == Tour.LAST or rank == 5:
		return rank
	var best := rank
	for choice in [-1,rank/2]:
		var copy := _sample(stage,rank)
		if copy.advance(choice):
			best = maxi(best,_best(copy.stage,copy.rank))
	return best

func _fits(content: String, style: String) -> bool:
	# The project scales canvas_items from 1280x720, including 1920x1080.
	var font := metal.get_font("font",style)
	var size := metal.get_font_size("font_size",style)
	var available := inner
	if style == "GhostButton":
		available -= metal.get_stylebox("normal",style).get_minimum_size().x
	for line in content.split("\n"):
		if font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x > available:
			return false
	return true

func _all_exits() -> void:
	var widths_ok := true
	var limits_ok := true
	for stage in Tour.LAST+1:
		for rank in 6:
			var sample := _sample(stage,rank)
			for removed in [0,sample.quota(),sample.total()-1,sample.total()]:
				sample.removed = removed
				var objective := Hint.objective(sample,Game.num)
				widths_ok = widths_ok and _fits(objective,"Eyebrow") and _fits(objective,"CardTitle")
			if stage == Tour.LAST:
				continue
			sample.cash = 9999999
			sample.motor = 4
			widths_ok = widths_ok and _fits(Hint.entry(sample,Game.num),"GhostButton")
			var advice := Hint.travel(sample,Game.num)
			widths_ok = widths_ok and _fits(advice,"Body")
			var maximum := Hint.ceiling_after_travel(sample)
			limits_ok = limits_ok and maximum==_best(stage+1,rank)
	t.check(widths_ok,"each line fits the metallic dialog at 720p and scaled 1080p")
	t.check(limits_ok,"skip ceilings match every possible rank and remaining route")
	var run := _sample(4,0)
	t.check(Hint.ceiling_after_travel(run)==3 and "3/5" in Hint.travel(run,Game.num),"five skips cap this tour at three promotions")
	run = _sample(5,4)
	var next := Hint.travel(run,Game.num)
	t.check("70,000,000" in next and "Tidal Observatory" in next and "Ember" not in next,"leaving Aurora skips nonqualifying Ember when rank four")
	run = _sample(6,4)
	run.removed = run.quota()
	var msg := Hint.objective(run,Game.num)
	t.check("No prestige here" in msg and "Tidal Observatory" in msg and "70,000,000" in msg,"40M Ember redirects to the full 70M Tidal room")
	run.removed = run.total()
	t.check(msg==Hint.objective(run,Game.num),"no empty prestige promise on a perfect Ember")
	run = _sample(7,4)
	run.removed = run.quota()
	t.check("Leave at 4/5 or clear every scrap for prestige 5/5" in Hint.travel(run,Game.num),"quota-only Tidal must still be cleared for the last rank")
	t.check("21,000,000 scraps left" in Hint.objective(run,Game.num),"Tidal shows 21M left at quota")
	run.removed = run.total()
	t.check("choose a skill" in Hint.travel(run,Game.num),"perfect Tidal warns to choose a skill before skipping")
	t.check("Prestige ready" in Hint.objective(run,Game.num),"perfect Tidal can award rank five")
	run = _sample(8,4)
	t.check("No prestige" in Hint.objective(run,Game.num),"Express never promises prestige")

func _first_choice(low: bool) -> void:
	var g := _stage("first-choice-"+str(low),0,[0,0,0],2,true,"perfect")
	_cross(g)
	t.check(g.low == low,"selected quality active")
	g.tour.unload()
	g.tour.cash = 365
	g.tour.motor = 2
	_key(g,KEY_E)
	t.check(_contains(g,"ONE PERMANENT SKILL") and _contains(g,"$0, an empty bag and Motor 0/4"),
		"only taking a skill starts a new motor and wallet")
	var travel: Button
	for b in g.overlay.find_children("*","Button",true,false):
		if b.text.begins_with("Enter Winter Garden"):
			travel = b
	if t.check(travel != null and travel.text == "Enter Winter Garden   ·   No new skill   ·   Keep $365 and Motor 2/4",
			"separate ordinary travel from promotion"):
		travel.pressed.emit()
		t.check(g.confirming and _contains(g,"Keep $365 and Motor 2/4") and g.tour.rank == 0,
			"travel confirmation keeps the same wallet and motor")
		_key(g,KEY_ESCAPE)
		g._confirm(0)
		t.check(_contains(g,"Lose $365 cash + Motor 2/4") and not _contains(g,"$0 unsold"),
			"promotion only names real losses")
	g.free()
	var sample := _sample(0,0)
	for state in [[0,0,"Start with $0 and Motor 0/4"],[365,0,"Keep $365"],[0,2,"Keep Motor 2/4"],[365,2,"Keep $365 and Motor 2/4"]]:
		sample.cash = state[0]
		sample.motor = state[1]
		t.check(Hint.carry(sample,Game.num)==state[2] and Hint.travel(sample,Game.num).begins_with(state[2]),
			"empty balances never promise a retained upgrade or wallet")
		var cost := Hint.reset_cost(sample,Game.num)
		t.check("Lose $0" not in cost and "Motor 0/4" not in cost.trim_prefix("Start with $0 and Motor 0/4"),
			"do not claim a lost upgrade at tier zero")
		var exit_copy := Hint.entry(sample,Game.num)
		t.check(_fits(exit_copy,"GhostButton") and _fits(cost,"Body"),"first choice text fits")
	sample = _sample(7,5)
	sample.cash = 209765
	t.check(Hint.entry(sample,Game.num)=="Enter Midnight Express   ·   Keep $209,765",
		"no false promotion choice or motor promise on the final transition")

func _contains(g: Game, text: String) -> bool:
	for label in g.overlay.find_children("*","Label",true,false):
		if text in label.text:
			return true
	return false

func _gate_example(stage: int) -> void:
	var g := _stage("room-%d"%stage,stage,[2,2,0],2,true,"perfect")
	g.eye.position = Vector3(0,1.64,8)
	_key(g,KEY_E)
	g.eye.position = g.gate.position + Vector3(0,1.64,2)
	_key(g,KEY_E)
	var expected := "Tidal Observatory" if stage == 6 else "1 scrap left"
	t.check(not g.playing and _contains(g,expected),"gate text shows "+expected)
	g._confirm(-1)
	t.check(g.confirming and _contains(g,"70,000,000" if stage == 6 else "clear every scrap for prestige 5/5"),
		"confirmation identifies the next opportunity or last chance")
	t.check(g.tour.stage==stage and g.tour.rank==4 and g.tour.removed==g.tour.total()-1,"preview does not advance or collect")
	g.free()
