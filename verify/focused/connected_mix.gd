extends "res://verify/focused/connected_restart.gd"
## Staged Arena and Foundry visits with a disposable wallet. Real Front Desk
## and settings controls, synthetic score events on the production players.
var events: Array[StringName] = []

func _initialize() -> void:
	t = Fixture.new("connected-mix")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_mix_run.call_deferred()

func _mix_run() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_open() and j.begin(),"isolated campaign"):
		j.kit.cash = 20000
		j.hotel.settings.volume = 0.75
		if await _venue(3):
			t.check(await _purchases(),"Arena supplies and receipts")
			t.check(await _arena(),"live Arena settings")
			if await _venue(6):
				t.check(await _foundry(),"live Foundry settings")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await create_timer(0.45).timeout
	t.finish(self)

func _venue(index: int) -> bool:
	j.previous = index+1
	j.visited |= 1 << (index+2)
	j._select(index+2)
	set_meta("journey_session",j)
	if not t.check(j.checkpoint() and change_scene_to_file(VENUE_SCENE)==OK,"stage visit"):
		return false
	await scene_changed
	await physics_frame
	await physics_frame
	return t.check(current_scene.playing and current_scene.tour.stage==index,"loaded "+j.title(index+2))

func _purchases() -> bool:
	var g = current_scene
	g.sound.cue_dispatched.connect(func(id: StringName): events.append(id))
	await _tap(KEY_B)
	var shop = g.pages.shop
	if not t.check(g.pages.mode=="shop" and not j.kit.level("vacuum"),"fresh hand kit at the Front Desk"):
		return false
	for step in 6:
		var id := "vacuum" if step==0 else "wide"
		var row := shop.find_child("Buy_"+id,true,false) as Button
		if not t.check(row!=null and row.is_visible_in_tree() and not row.disabled,"available "+id):
			return false
		row.grab_focus()
		var before := j.kit.cash
		var price := j.kit.price(id)
		events.clear()
		await _tap(KEY_ENTER)
		var expected: StringName = &"shop_vac_buy" if step==0 else (&"shop_denied" if step==5 else &"shop_upgrade")
		var pitch := pow(2.0,float([0,0,4,7,12,0][step])/12.0)
		var player: AudioStreamPlayer = g.sound._ui
		t.check(g.pages.mode=="shop" and events==[expected] and player.bus==&"UI" and player.stream==g.sound.FOLEY[expected]
			and is_equal_approx(player.pitch_scale,pitch),"one matching UI sound at step %d, got %s"%[step,events])
		t.check(j.kit.cash==before-maxi(price,0) and shop._receipt.visible==(step<5)
			and j.kit.level("wide")==clampi(step,0,4),"receipt agrees with actual debit or refusal")
	# Motor receipts need a dedicated voice so tab and focus sounds cannot cut them off.
	var motor_row := shop.find_child("Buy_motor", true, false) as Button
	if not t.check(motor_row != null and not motor_row.disabled, "paid motor at the venue shop"):
		return false
	motor_row.grab_focus()
	events.clear()
	var due := j.kit.cash - j.kit.price("motor")
	await _tap(KEY_ENTER)
	var motor = g.sound.machine_bank.voices.get(&"motor")
	t.check(events == [&"shop_upgrade"] and j.kit.cash == due and j.kit.level("motor") == 1
			and motor != null and motor.playing and motor.stream == g.sound.machine_bank.MOTOR[0]
			and motor.bus == &"UI" and g.pages.mode == "shop", "one motor note after the actual Arena purchase")
	await _tap(KEY_DOWN)
	t.check(motor != null and motor.playing, "directional shop input preserves the motor note")
	await _tap(KEY_B)
	return g.playing and not g.save_failed

func _volume(v: float) -> bool:
	var g = current_scene
	await _tap(KEY_ESCAPE)
	if not await _choose(g.pages.menus,"SettingsButton"):
		return false
	var slider := g.pages.menus.find_child("VolumeSlider",true,false) as HSlider
	if not t.check(slider!=null and slider.is_visible_in_tree(),"live master slider"):
		return false
	slider.value = v
	var ok := t.check(is_equal_approx(g.volume,v) and is_equal_approx(g.encore.level,v)
		and is_equal_approx(g.arena_chime._level,v) and is_equal_approx(g.score_fx.level,v)
		and is_equal_approx(g.sound._level,v) and is_equal_approx(g.music._level,v),"master reaches shared and venue players")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_ESCAPE)
	await physics_frame
	await physics_frame
	return ok and g.playing

func _arena() -> bool:
	var g = current_scene
	var score = g.score_fx
	await physics_frame
	await physics_frame
	g._update_hud()
	t.check(g.hud.objective_label.text=="Chain 24 pulls: light show   ·   0/24","floor-facing objective explains the chain")
	for hit in 23:
		g.arena_show.collect()
		g._update_hud()
		t.check(g.hud.objective_label.text=="Chain 24 pulls: light show   ·   %d/24" % (hit+1),
				"live sweep %d matches overhead count" % (hit+1))
	g.arena_show.reset_streak()
	g._update_hud()
	t.check(g.hud.objective_label.text=="Chain 24 pulls: light show   ·   0/24","broken chain starts over")
	for hit in 24:
		g.arena_show.collect()
	g._update_hud()
	t.check(g.arena_show.discovered and not "sweeps" in g.hud.objective_label.text,
			"Encore retires the counter after its last hit")
	score.collect(6,false,false)
	t.check(score.players[0].playing and not g.arena_chime._used,"flow note before mute, Encore still available")
	if not await _volume(0.0):
		return false
	score.collect(12,true,false)
	t.check(score.previous==2 and not score.players[0].playing and not score.players[1].playing,"silent tier changes still advance")
	t.check(not g.arena_chime.celebrate() and g.arena_chime._used and not g.arena_chime.playing,"muted Encore consumed silently")
	if not await _volume(0.4):
		return false
	score.collect(12,false,false)
	t.check(not score.players[0].playing and not g.arena_chime.celebrate(),"unmute never replays earned flow or Encore")
	score.collect(18,false,false)
	t.check(score.players[0].playing and is_equal_approx(score.players[0].volume_linear,0.4*score.duck*score.GAIN[0]),"next earned note at new gain")
	score.collect(18,false,true)
	return score.finished and await _volume(0.6) and score.finished

func _foundry() -> bool:
	var g = current_scene
	var stage = g.encore
	stage.hit(1)
	t.check(stage.hardware.playing and stage.ambience.playing,"metal accent and furnace bed")
	if not await _volume(0.0):
		return false
	stage.hit(1)
	t.check(not stage.hardware.playing and not stage.ambience.playing,"both stay muted on resume")
	if not await _volume(0.35):
		return false
	t.check(stage.ambience.playing and not stage.hardware.playing and is_equal_approx(stage.ambience.volume_linear,0.35*stage.gain),"bed returns without retriggering the hardware")
	var trim := float(stage.TRIMS[6])
	t.check(trim < 1.0, "the loud furnace recording is turned down")
	stage.tick(1.0, true)
	t.check(is_equal_approx(stage.ambience.volume_linear, 0.35 * 0.20 * trim), "Foundry speech keeps the quieter furnace mix")
	stage.tick(1.0, false)
	t.check(is_equal_approx(stage.ambience.volume_linear, 0.35 * 0.78 * trim), "Foundry recovers its trim exactly once after speech")
	stage.hit(1)
	return stage.hardware.playing and is_equal_approx(stage.hardware.volume_linear,0.35*0.54) and not g.save_failed
