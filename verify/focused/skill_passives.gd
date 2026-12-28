extends SceneTree
## Isolated production belt, timers, aim, impact and retry paths. No profile.
const Fixture = preload("res://verify/focused/fixture.gd")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Ring = Kit.Belt.Ring
const Build = Boss.Build
var t := Fixture.new("skill-passives")

func _initialize() -> void:
	_run.call_deferred()

func _ranks(level := 1) -> Dictionary:
	var ranks := {"find":1}
	for id in Ring.ACTIVES:
		ranks[id] = 3
	for id in Ring.PASSIVES:
		ranks[id] = level
	return ranks

func _timers() -> void:
	for level in [1,2,3]:
		var belt := Kit.Belt.new()
		var slots := ["annihilator","prism_ricochet",""]
		t.check(belt.set_build(_ranks(level),slots,["overdrive","time_warp"]),"fit rank %d"%level)
		var wait: float = [90,75,60][level-1]
		for id in Ring.PASSIVES:
			t.check(belt.passive_status(id).ready and belt.effects.fire(id,belt.training)
				and not belt.effects.fire(id,belt.training),"one automatic trigger "+id)
		var data := belt.snapshot()
		var copy := Kit.Belt.new()
		copy.collection = true
		t.check(copy.restore(JSON.parse_string(JSON.stringify(data))) and copy.snapshot()==data,"restore timed effects")
		for bad in [{"waits":{"shock":-1},"active":{}},{"waits":{"magnet":1},"active":{"find":1}},
				{"waits":{},"active":{"overdrive":3}},{"waits":{"bad":3},"active":{}}]:
			var broken := data.duplicate(true)
			broken.passives = bad
			t.check(not copy.restore(broken) and copy.snapshot()==data,"reject bad timer atomically")
		copy.tick(wait-0.01)
		for id in Ring.PASSIVES:
			t.check(not copy.passive_status(id).ready and copy.passive_status(id).active_seconds==0.0,id+" waits")
		copy.tick(0.01)
		t.check(copy.effects.waits.is_empty(),"rank %d expires exactly"%level)
		var fight := Build.new(belt)
		for id in Ring.PASSIVES:
			t.check(fight.trigger(id)==(id in ["overdrive","time_warp"]),id+" respects the two boss slots")
		fight.tick([45,35,25][level-1]-0.01)
		t.check(not fight.ready("overdrive"),"cooldown is independent of floor time")
		fight.tick(0.01)
		t.check(fight.ready("overdrive") and not belt.ready("overdrive"),"rank %d ready in arena only"%level)
		t.check(copy.activate_skill("annihilator"),"first cast")
		copy.tick(0.5)
		t.check(copy.ready("time_warp"),"one cooldown does not trigger")
		copy.activate_skill("prism_ricochet")
		copy.equip(1,"")
		copy.tick(0.5)
		t.check(copy.ready("time_warp"),"stowed skill does not trigger")
		copy.equip(1,"prism_ricochet")
		var before: float = copy.slot("annihilator").seconds
		copy.tick(20.0)
		t.check(not copy.ready("time_warp") and is_equal_approx(copy.slot("annihilator").seconds,before-35.0),
			"frame crossing expiry only doubles the first fifteen seconds")

func _retry(b: Boss, belt: Kit.Belt, passives: Array) -> void:
	t.check(belt.set_build(_ranks(),["phantom_express","",""],passives),"change battle pair")
	b.retry()
	b.skip_intro()
	b._player.position = Vector3(0,0,4)
	b.step(1.0/60.0)
	t.check(b._loadout.cooldowns.is_empty() and b._loadout.passives==passives,"fresh timers on retry")

func _plate(b: Boss) -> float:
	var point: Vector3 = b.attacks().armor.caps[0].global_position
	var poise := b._poise
	b.attacks()._impact(point+Vector3.BACK*3.0,point,3,8,0.85,1)
	return poise-b._poise

func _arena() -> void:
	var belt := Kit.Belt.new()
	belt.set_build({},["","",""],["",""])
	var b := Boss.new()
	b.configure(100000000,true,true)
	b.bring_belt(belt)
	b.set_audio_preferences(0.0,0.0,0.0,true)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	b.skip_intro()
	b.step(1.0/60.0)
	t.check(b._ultra_list.is_empty() and b._loadout.passives.is_empty(),"empty build stays empty")
	_retry(b,belt,["overdrive","magnet"])
	b._stamina = 25.0
	b._update_player(0.1)
	t.check(b._loadout.ready("overdrive") and is_equal_approx(b._stamina,28.6),"threshold and normal recovery")
	b._stamina = 10.0
	b._stamina_wait = 0.1
	b._update_player(0.1)
	t.check(b._loadout.ready("overdrive"),"a recovery lock does not waste the boost")
	b._update_player(0.1)
	t.check(not b._loadout.ready("overdrive") and is_equal_approx(b._stamina,17.2),"double stamina recovery")
	b._magazine = 12
	b._spare = 0
	b._earn_tickets(1)
	t.check(b._loadout.ready("magnet") and b._spare==1,"keep Magnet at high ammo")
	b._magazine = 2
	var reserve := b._reserve
	b._reserve = 0
	b._earn_tickets(1)
	t.check(b._loadout.ready("magnet"),"no paper means no useful bonus")
	b._reserve = reserve
	b._earn_tickets(1)
	b._earn_tickets(1)
	t.check(b._spare==8 and b._reserve==reserve and not b._loadout.ready("magnet"),"low ammo grants four tickets once without minting paper")
	_retry(b,belt,["shock","supernova"])
	var base := _plate(b)
	t.check(b._loadout.ready("shock"),"regular hit holds Shockwave")
	# Reset the same knee. Its second heavy hit would break the plate
	# and pay a separate stagger bonus.
	_retry(b,belt,["shock","supernova"])
	b.attacks().stage = &"recover"
	var boosted := _plate(b)
	t.check(is_equal_approx(boosted,base+Build.SHOCK_POISE) and not b._loadout.ready("shock"),"recovery Rift adds stagger on the same plate")
	var hp := b._boss_hp
	b._riposte_blow(84.0,false)
	t.check(b._loadout.ready("supernova"),"initial impact does not spend Supernova")
	b._riposte_blow(126.0,true)
	t.check(is_equal_approx(hp-b._boss_hp,250.0) and not b._loadout.ready("supernova"),"riposte completion triggers the bonus")
	_retry(b,belt,["disco_ball","time_warp"])
	var a := b.attacks()
	a._cranes.append({"mode":a.FLYING,"pos":Vector3(0,1,-1)})
	a._cranes.append({"mode":a.ORBIT,"pos":Vector3(0,2,-5)})
	t.check(a.cut_cranes(Vector3.UP,Vector3.FORWARD,2.0)==1 and b._loadout.ready("disco_ball"),"one crane is not a swarm")
	a._cranes.append({"mode":a.FLYING,"pos":Vector3(0,1,-3)})
	a._cranes.append({"mode":a.FLYING,"pos":Vector3(2,2,-2)})
	a._cranes.append({"mode":a.FLYING,"pos":Vector3(3,2,-2)})
	var at := a._intercept_crane(Vector3.UP,Vector3.UP,Vector3(0,1,-8))
	t.check(at.is_finite() and a._cranes.size()==1 and a._cranes[0].mode==a.ORBIT and not b._loadout.ready("disco_ball"),
		"a gun intercept reflects into the remaining flying swarm only")
	a._cranes.clear()
	b._ultra_charge = 100.0
	b._on_ground_cleared(&"shockwave",Vector3.ZERO)
	t.check(b._loadout.ready("time_warp"),"no waste at full meter")
	b._ultra_rest = 15.0
	b._ultra_charge = 94.0
	b._on_ground_cleared(&"tidal",Vector3.ZERO)
	t.check(b._ultra_charge==96.0 and b._ultra_rest==15.0 and not b._loadout.ready("time_warp"),"wave bonus obeys the existing Ultra lock")
	_retry(b,belt,["time_warp","disco_ball"])
	b._on_ground_cleared(&"shockwave",Vector3.ZERO)
	t.check(is_equal_approx(b._ultra_charge,Build.WARP_CHARGE*Boss.ULTRA_GAIN),"fresh jump grants charge through the normal meter")
	b.free()

func _run() -> void:
	root.theme = preload("res://ui/ui_theme.gd").build()
	_timers()
	_arena()
	t.finish(self)
