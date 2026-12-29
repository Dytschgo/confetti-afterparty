extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Boss = preload("res://game/factory/boss/boss_scene.gd")
const Rig = Boss.Rig
const Trials = preload("res://verify/fixtures/proprietor_trials.gd")
var t := Fixture.new("boss-fairness")
var frame_rates: Array[int] = [30, 60, 120]

func _initialize() -> void:
	_run.call_deferred()

func _fresh(b: Boss, distance := 3.0) -> void:
	b._start_attempt(false)
	b.skip_intro()
	b._player.position = Vector3(0,0,distance)
	b.set_test_move(Vector2.ZERO)
	b.step(1.0/60.0)

func _timing(b: Boss, fps: int) -> void:
	var dt := 1.0/fps
	_fresh(b,9.0)
	var origin := b._player.position
	b.set_test_move(Vector2.RIGHT)
	t.check(b.press_action(&"dodge"),"%d Hz directional push-off" % fps)
	b.set_test_move(Vector2.ZERO)
	for i in roundi(0.6*fps):
		b.step(dt)
		if i+1==roundi(0.4*fps)-1:
			t.check(b._iframes>0.0,"safe before 0.4 s")
		if i+1==roundi(0.4*fps)+1:
			t.check(b._iframes<=0.0 and b._dodge_total>0.0,"recovery is vulnerable")
	var distance := origin.distance_to(b._player.position)
	t.check(absf(distance-3.5728)<0.02 and b._dodge_total<0.00001,"roll at %d Hz travels %.3f m" % [fps,distance])
	for move: StringName in [&"overhead",&"cleave",&"claw",&"thrust"]:
		_fresh(b)
		b.force_attack(move)
		var strikes := 0
		var early := false
		var peak := 0.0
		var spec: Dictionary = Rig.MOVES[move]
		for frame in ceili(float(spec.end)*fps)+2:
			var hp := b._player_hp
			var old := b._rig.rotation.y
			var locked := b._attacks.facing_locked()
			b.step(dt)
			if b._player_hp<hp:
				strikes += 1
				early = early or b._rig.move_clock()<spec.tell
			if locked and b._attacks.is_busy():
				peak = maxf(peak,absf(angle_difference(old,b._rig.rotation.y)))
		t.check(not early and strikes==1,"%s once in its live interval at %d Hz" % [move,fps])
		t.check(peak<0.002 and b.camera().global_transform.is_finite(),"%s plants heading and retains a finite camera" % move)
	_fresh(b,5.0)
	var armor := b.attacks().armor
	t.check(is_zero_approx(Boss.Hud.stagger_fill(b._hud_view())), "stagger meter starts empty")
	t.check(not armor.caps[2].visible and armor.caps[0].visible,"only knees exposed at rest")
	var point := armor.caps[0].global_position
	var eye := point+Vector3.BACK*3.0
	for n in 4:
		b.attacks()._impact(eye,point,3,8,0.85,0)
		b.step(dt)
		point = armor.caps[0].global_position
		eye = point+Vector3.BACK*3.0
	t.check(not armor.caps[0].visible and armor.health[1]==4 and armor.stride()<1.0 and armor.loose.size()==4,"one knee detaches independently")
	t.check(is_equal_approx(b._poise,60.0),"three weak hits and one plate break add 40 stagger")
	t.check(is_equal_approx(Boss.Hud.stagger_fill(b._hud_view()),0.4), "the meter shows 40 percent progress after the break")
	b._damage_boss(1.0,false,61.0)
	b.step(dt)
	t.check(armor.caps[2].visible and b._stagger>3.0,"kneeling exposes the glove")
	t.check(Boss.Hud.stagger_fill(b._hud_view()) > 0.98, "stagger starts the riposte countdown at full")
	for n in ceili(fps*3.55):
		b.step(dt)
		if n == fps:
			t.check(absf(Boss.Hud.stagger_fill(b._hud_view()) - 0.70) < 0.03, "the meter counts down the actual opening")
	t.check(is_zero_approx(Boss.Hud.stagger_fill(b._hud_view())), "the meter resets as he stands up")
	b._damage_boss(1.0,false,100.0)
	t.check(b._stagger==0.0 and b._poise>60 and not armor.caps[2].visible,"stand-up resistance and closed glove")
	b.apply_test_damage_boss(5000.0)
	for n in fps*5:
		b.step(dt)
	t.check(b._phase==2 and not armor.caps[0].visible,"phase change keeps the broken cap")
	_fresh(b)
	t.check(b._attacks.armor.health==[4,4,3],"retry repairs all caps")

func _reactions(b: Boss) -> void:
	_fresh(b, 6.0)
	var d := b._director
	d.rng.seed = 2163
	b._ai_cooldown = 0.0
	var seen := 0
	var delays_ok := true
	var blocked := true
	for trial in ["opening", "hidden", "duel", "finale"]:
		b._boss_hp = Boss.BOSS_MAX_HP * (1.0 if trial == "opening" else 0.20 if trial == "finale" else 0.6)
		b._rig.rotation.y = PI if trial == "hidden" else 0.0
		seen = 0
		for cycle in 1000:
			d.forget_answer()
			b._drink = 0.0
			b._observe(0.016)
			b._drink = 0.6
			b._observe(0.016)
			var reply := d.answer_at
			b._observe(0.016)
			blocked = blocked and reply == d.answer_at
			if is_finite(reply):
				seen += 1
				delays_ok = delays_ok and reply - b._time >= Boss.Director.REACTION_DELAY.x - 0.001 and reply - b._time <= Boss.Director.REACTION_DELAY.y + 0.001
		if trial == "hidden":
			t.check(seen == 0, "no reactions during " + trial)
		else:
			t.check(absf(seen / 1000.0 - (float(Boss.Director.REACTION_CHANCE[d.band]) + 0.12)) < 0.055 and delays_ok and blocked,
					"%s • one delayed chance per visible drink, %d of 1000" % [trial, seen])
	for attempt in 100:
		if is_finite(d.answer_at):
			break
		b._drink = 0.0
		b._observe(0.016)
		b._drink = 0.6
		b._observe(0.016)
	if not t.check(is_finite(d.answer_at), "reserve a response while idle"):
		return
	b._time = d.answer_at - 0.01
	b._observe(0.01)
	b._next_attack()
	t.check(not b._attacks.is_busy(), "the wind-up cannot start before the reaction delay")
	b._time = d.answer_at
	b._observe(0.01)
	b._next_attack()
	var wait := d.notice_after - b._time
	t.check(d.last_reactive and b._attacks.attack in [&"thrust", &"impale"] and b._combo_queue.is_empty()
			and wait >= Boss.Director.REACTION_COOLDOWN.x and wait <= Boss.Director.REACTION_COOLDOWN.y, "a single telegraphed counter starts the shared cooldown")
	b._attacks.cancel_attack()
	b._drink = 0.0
	# Isolate the cooldown from the separate ban on consecutive counters.
	d.last_reactive = false
	for cycle in 100:
		b._reloading = false
		b._observe(0.016)
		b._reloading = true
		b._observe(0.016)
	t.check(d.answer_at == INF, "reload cannot bypass the drink cooldown")
	b._time = d.notice_after + 0.01
	d.last_reactive = true
	for cycle in 100:
		b._reloading = false
		b._observe(0.016)
		b._reloading = true
		b._observe(0.016)
	t.check(d.answer_at == INF, "time alone cannot allow back-to-back reactive answers")
	_fresh(b)


func _run() -> void:
	Trials.endurance(t, self)
	var b := Boss.new()
	b.configure(0,true,true)
	b.set_audio_preferences(0.0,0.0,0.0,true)
	b.ai_enabled = false
	root.add_child(b)
	b.set_process(false)
	for fps in frame_rates:
		_timing(b,fps)
		Trials.edges(t, b, fps)
	_reactions(b)
	var out := Fixture.arg("out")
	if out and DisplayServer.get_name()!="headless":
		_fresh(b,6.5)
		b._audio.stop_all()
		b._audio.remark("boss_arrival",0.0,true)
		b._update_camera(0.0)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("fight.png"))
	var f8 := InputEventKey.new()
	f8.pressed = true
	f8.keycode = KEY_F8
	b._unhandled_input(f8)
	b.force_attack(&"cleave")
	b.step(0.016)
	await process_frame
	await process_frame
	t.check(b._collision_view and b._collision_view.visible,"debug collision and window overlay")
	if out and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("fight-debug.png"))
	b._unhandled_input(f8)
	var audio := b._audio
	audio.stop_all()
	audio.remark("boss_arrival",0.0,true)
	audio.step(12.9)
	audio.remark("desk_plate")
	t.check(not audio._heard.has("desk_plate") and audio._lines.is_empty(),"skip optional remarks during cooldown")
	audio.step(0.2)
	audio.remark("desk_plate")
	t.check(audio._beat==&"desk_plate" and audio._caption_left>0.0,"optional remark after thirteen quiet seconds")
	audio.step(14.0)
	audio.remark("desk_plate")
	t.check(audio._caption_left==0.0,"avoid repeating optional lines on retry")
	for key: String in Boss.BossAudio.BANTER.data:
		audio.stop_all()
		audio.remark(key,0.0,true)
		var data: Dictionary = Boss.BossAudio.BANTER.data[key]
		t.check(audio._speaking==data.speaker and b._hud._caption==data.text,"speaker and subtitle "+key)
	audio.remark("desk_plate")
	t.check(audio._lines.is_empty(),"no stacking optional speech")
	b.free()
	t.finish(self)
