extends "res://verify/focused/workshop_play.gd"
## A new station stock list replaces the old one after each repeat purchase.
## Drive the real B, focus and Enter paths. Never use a desktop input device.

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("workshop-repeat")
	_repeat.call_deferred()

func _control(g: Game, id: String) -> BaseButton:
	var button := g.overlay.find_child(id,true,false) as BaseButton
	t.check(button != null and button.is_visible_in_tree(),"available "+id)
	return button

func _summary(g: Game) -> String:
	var summary := g.overlay.find_child("ShopSummary",true,false) as Label
	t.check(summary != null and summary.is_visible_in_tree(),"visible shop summary")
	return summary.text if summary else ""

func _check_owned(row: BaseButton, level: int, price: String) -> void:
	var owned := row.find_child("TierOwned",true,false) as Label
	var cost := row.find_child("TierPrice",true,false) as Label
	var caption := row.find_child("TierNext",true,false) as Label
	var spoken := str(row.get("accessibility_name"))
	t.check(owned != null and owned.text == "Owned %d/4" % level and spoken.contains("Owned %d of 4" % level),
		"installed shockwave tier is explicit on the row and screen reader")
	t.check(cost != null and cost.text == price and (caption == null if level == 4 else
		caption != null and caption.text == "NEXT" and spoken.contains("next tier costs " + price)),
		"only the next tier carries a price, even after changing rooms")
	for label: Label in [owned,cost,caption]:
		if label:
			var width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
			t.check(width <= label.size.x,"label fits " + label.text)

func _check_note(g: Game, id: String, installed: String, note: String) -> void:
	var row := _control(g,"Upgrade_"+id)
	var panel := g.overlay.find_child("UpgradeNotes",true,false)
	if not row or not t.check(panel != null,"notes available"):
		return
	row.grab_focus()
	var shown := false
	for label: Label in panel.find_children("*","Label",true,false):
		if label.text == note:
			shown = true
			var width := label.get_theme_font("font").get_string_size(note,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
			t.check(width <= label.size.x,"focused note fits "+note)
	var tier := row.find_child("TierOwned",true,false) as Label
	var spoken := str(row.get("accessibility_name"))
	var ownership := "Base, no tiers fitted" if installed=="Base" else "Owned 1 of 4"
	t.check(shown and row.has_focus() and tier != null and tier.text == installed and spoken.contains(ownership),
		"installed tier and next purchase differ for "+id)

func _pending_upgrade(path: String, stage: int) -> void:
	# At tier three the next shockwave costs $24,000. Stage one wallet
	# exactly one sale away and the other still $1 short after selling.
	var starter := Tour.new()
	starter.root = path.path_join("pending-%d" % stage)
	starter.stage = stage
	starter.upgrades.shock = 3
	starter.upgrades.tips = 3
	starter.cash = 23987 if stage == 2 else 23986
	if not t.check(starter.save({}),"stage pending sale in "+Tour.NAMES[stage]):
		return
	var g := _open_shift(starter.root)
	var count := g.field.pull(Vector3(5.95,4,1.85),Vector3.DOWN,10000,1.5,6.0)
	if not t.check(count == 10000 and g.tour.collect(count) and g.tour.pending_cash() == 13,"tip-adjusted pending sale"):
		g.free()
		return
	_tap(KEY_B)
	var row := _control(g,"Upgrade_shock")
	var hint := g.overlay.find_child("ShopHint",true,false) as Label
	var expected := "Unload first" if stage == 2 else "Need $14"
	var total := "$24,000" if stage == 2 else "$23,999"
	t.check(hint != null and hint.text.contains("unload +$13") and hint.text.ends_with(total),"separate sale from spendable cash")
	if row:
		_check_owned(row,3,"$24,000")
		var status := row.find_child("TierStatus",true,false) as Label
		t.check(row.disabled and status != null and status.text == expected and str(row.get("accessibility_name")).contains(expected),"accurate affordability before sale")
		row.pressed.emit()
		t.check(g.tour.upgrade_level("shock")==3 and g.tour.cash==starter.cash and g.tour.bin==count,"pending credit cannot buy the tier")
	_tap(KEY_B)
	_tap(KEY_E)
	_tap(KEY_B)
	row = _control(g,"Upgrade_shock")
	hint = g.overlay.find_child("ShopHint",true,false) as Label
	t.check(g.tour.cash==starter.cash+13 and g.tour.bin==0 and hint!=null and not hint.text.contains("unload"),"actual payment removes the projection")
	if row:
		var paid_status := row.find_child("TierStatus",true,false) as Label
		t.check(row.disabled==(stage==3) and paid_status!=null and paid_status.text==("Ready" if stage==2 else "Need $1"),"post-sale tier matches wallet")
	g.free()

func _repeat() -> void:
	var folder := Fixture.arg("save-dir")
	var path := folder.path_join("workshop-repeat")
	if folder.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.0,"sensitivity":1.0,"low_graphics":false})
	var starter := Tour.new()
	starter.root = path
	# Four seals, plus a motor. Leave another row affordable at the seal cap.
	starter.cash = 30500
	if not t.check(starter.save({}),"stage wallet"):
		quit(1)
		return
	var g := _open_shift(path)
	_tap(KEY_B)
	var toggle := _control(g,"KeepShopOpen")
	if not toggle:
		g.free()
		t.finish(self)
		return
	t.check(g.shopping and not g.playing and not g.shop_repeat and not toggle.button_pressed,"single purchase by default")
	var seq := g.tour.generation
	toggle.grab_focus()
	_tap(KEY_ENTER)
	t.check(g.shop_repeat and toggle.button_pressed and g.tour.generation==seq,"enable repeat from keyboard without a transaction")
	t.check(not _summary(g).contains("Fitted"),"selecting repeat is not a purchase")
	var wallet := starter.cash
	var prices := [150,900,5400,24000]
	var semitones := [0,4,7,12]
	for tier in 4:
		var row := _control(g,"Upgrade_shock")
		if not row:
			break
		if tier==0:
			var speed := _control(g,"Upgrade_speed")
			if speed:
				speed.grab_focus()
				_tap(KEY_RIGHT)
		t.check(row.has_focus() and not row.disabled,"keyboard targets seal %d"%(tier+1))
		_tap(KEY_ENTER)
		seq += 1
		wallet -= int(prices[tier])
		var pitch := pow(2.0,float(semitones[tier])/12.0)
		t.check(is_equal_approx(g.sound._ui.pitch_scale,pitch) and g.sound._ui.stream==g.sound.FOLEY[&"shop_upgrade"],"seal %d plays the next upgrade chime"%(tier+1))
		t.check(g.tour.upgrade_level("shock")==tier+1 and g.tour.cash==wallet and g.tour.generation==seq,"one tier, one debit, one checkpoint")
		t.check(g.shopping and g.shop_repeat and g.overlay.visible and not g.playing,"shopping stays active")
		var selected := _control(g,"Upgrade_shock")
		if not selected:
			break
		_check_owned(selected,tier+1,["$900","$5,400","$24,000","MAX"][tier])
		t.check(selected.has_focus() and selected.disabled==(tier==3),"same row focused even at max")
		var receipt := _summary(g)
		t.check(receipt.begins_with("Fitted") and receipt.contains("Shockwave %d/4"%(tier+1))
			and receipt.contains("%d× power"%(12+4*tier)) and receipt.contains("%d pulls"%(30-2*tier))
			and receipt.contains("%.2f m radius"%(3.95+0.35*tier))
			and receipt.ends_with(["Next $900","Next $5,400","Next $24,000","MAX"][tier]),
			"receipt shows the installed shockwave separately from the next tier")
		var fresh := _control(g,"KeepShopOpen")
		t.check(fresh!=null and fresh.button_pressed,"repeat choice stays checked")
		if is_instance_valid(row) and row!=selected:
			# Late callback on a detached row must not buy the next tier.
			row.pressed.emit()
			t.check(g.tour.cash==wallet and g.tour.generation==seq and g.tour.upgrade_level("shock")==tier+1,"detached row cannot spend twice")
		var restored := Tour.new()
		t.check(restored.restore(path) and restored.cash==wallet and restored.upgrade_level("shock")==tier+1,"repeat purchase already durable while paused")
	_tap(KEY_ENTER)
	t.check(g.shopping and g.tour.cash==50 and g.tour.generation==seq and g.tour.motor==0,"maxed row cannot redirect a repeated Enter")
	g._buy_upgrade("wide")
	t.check(is_equal_approx(g.sound._ui.pitch_scale,1.0) and g.sound._ui.stream==g.sound.FOLEY[&"shop_denied"],"denial resets pitch after the octave")
	t.check(g.shopping and g.tour.cash==50 and g.tour.generation==seq and g.tour.upgrade_level("wide")==0,"short wallet cannot spend or advance generation")
	t.check(_summary(g).contains("Shockwave 4/4"),"denied purchase cannot replace the last successful receipt")
	_tap(KEY_B)
	t.check(g.playing and not g.shopping and not g.overlay.visible,"B returns directly to cleaning")
	g._buy_upgrade("motor")
	t.check(g.tour.cash==50 and g.tour.motor==0 and g.tour.generation==seq,"closed shop cannot spend")
	_tap(KEY_B)
	t.check(g.shop_repeat and not _summary(g).contains("Fitted"),"fresh open forgets receipt but remembers repeat")
	g.free()
	g = _open_shift(path)
	t.check(g.tour.cash==50 and g.tour.motor==0 and g.tour.upgrade_level("shock")==4 and g.view.shock_tier==4,"reload keeps the actual kit and wallet")
	_tap(KEY_B)
	var checkbox := _control(g,"KeepShopOpen")
	if checkbox and not checkbox.button_pressed:
		checkbox.grab_focus()
		_tap(KEY_ENTER)
	t.check(g.shop_repeat,"retry scenario starts with keep-open active")
	var motor := _control(g,"Upgrade_motor")
	if motor:
		seq = g.tour.generation
		# Empty root refuses the checkpoint before any filesystem operation.
		g.tour.root = ""
		motor.grab_focus()
		_tap(KEY_ENTER)
		t.check(g.tour.motor==1 and g.tour.cash==0,"exact funds still work after reopening")
		t.check(g.save_failed and g.dirty and g.playing and not g.shopping and g.hud.visible,"failed save exposes the retry HUD instead of rebuilding")
		var disk := Tour.new()
		t.check(disk.restore(path) and disk.generation==seq and disk.cash==50 and disk.motor==0,"original checkpoint survives a refused write")
		g.tour.root = path
		_tap(KEY_ESCAPE)
		t.check(not g.dirty and not g.save_failed and disk.restore(path) and disk.generation==seq+1 and disk.motor==1 and disk.cash==0,"pause retries the pending transaction once")
	g.free()
	# Spend exactly the first motor price on a separate fresh shift.
	var fresh_motor := Tour.new()
	fresh_motor.root = path.path_join("motor")
	fresh_motor.cash = 50
	t.check(fresh_motor.inherit_hotel({"width":1}),"inherit hotel Big Sweep I")
	if t.check(fresh_motor.save({}),"stage exact motor wallet"):
		g = _open_shift(fresh_motor.root)
		g.shop_repeat = true
		_tap(KEY_B)
		await process_frame
		_check_note(g,"wide","Owned 1/4","Big Sweep  ·  NEXT 2/4")
		_check_note(g,"motor","Base","Motor  ·  NEXT 1/4")
		g._buy_upgrade("motor")
		var fitted := _control(g,"Upgrade_motor")
		var summary := _summary(g)
		t.check(fitted != null and fitted.disabled and fitted.has_focus() and g.tour.cash == 0,
			"keep focus after last affordable motor")
		t.check(summary.contains("Motor 1/4") and summary.contains("965 per pulse") and summary.ends_with("Next $100"),
			"motor receipt confirms current power despite an unaffordable next tier")
		g.free()
	_pending_upgrade(path,2)
	_pending_upgrade(path,3)
	await _footer_states(path.path_join("notes"))
	await create_timer(0.45).timeout
	t.finish(self)

func _footer_note(g: Game, title: String, body: String) -> void:
	var panel := g.overlay.find_child("UpgradeNotes",true,false)
	if not t.check(panel != null,"metal note card"):
		return
	var well := panel.get_child(0) as Control
	t.check(well and well.get_child_count()==1 and (well.get_child(0) as Control).mouse_filter==Control.MOUSE_FILTER_IGNORE,"one decorative nonblocking badge")
	var lines := []
	for label: Label in panel.find_children("*","Label",true,false):
		lines.append(label.text)
		var width := label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
		t.check(width <= label.size.x,"untrimmed footer "+label.text)
	t.check(lines==[title,body],"footer "+title+" / "+str(lines))

func _footer_states(path: String) -> void:
	var g := _open_shift(path.path_join("empty"))
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"Shop notes","Sell paper to buy upgrades.")
	var motor := _control(g,"Upgrade_motor")
	t.check(motor.disabled and motor.has_theme_stylebox_override("disabled") and not motor.has_theme_stylebox_override("focus"),"Tour-only disabled background")
	var keep := _control(g,"KeepShopOpen")
	keep.grab_focus()
	_footer_note(g,"Keep shop open","Stay here after each purchase.")
	_tap(KEY_B)
	var sample := g.field.pull(Vector3(5.95,6,1.85),Vector3.DOWN,1000,1.5,7.0)
	if t.check(sample==1000 and g.tour.collect(sample),"pending ordinary credit"):
		_tap(KEY_B)
		await process_frame
		_footer_note(g,"Pending   ·   +$1","Close, then E to unload.")
	g.free()

	# Stage a capped kit in Tidal, then a stamped one a single sale short.
	var tour := Tour.new()
	tour.root = path.path_join("tidal")
	tour.stage = 7
	tour.medals = 63
	tour.motor = 4
	for id in tour.upgrades.keys():
		tour.upgrades[id] = 4
	tour.cash = 11999
	if not t.check(tour.save({}),"stage capped workshop"):
		return
	g = _open_shift(tour.root)
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"All upgrades fitted","Every tier is installed.")
	g.free()
	tour.temper = Tour.Temper.STAMPED
	if not t.check(tour.save({}),"stage pending Sunfire"):
		return
	g = _open_shift(tour.root)
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"Sunfire   ·   $12,000","Sell paper to afford the finish.")
	_tap(KEY_B)
	var n := g.field.pull(Vector3(5.95,6,1.85),Vector3.DOWN,1000,1.5,7.0)
	if not t.check(n==1000 and g.tour.collect(n) and g.tour.pending_cash()==1,"one sale short"):
		g.free()
		return
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"Sunfire   ·   $12,000","Close, then E to unload.")
	t.check(_control(g,"Upgrade_shock").disabled,"pending credit does not spend")
	_tap(KEY_B)
	_tap(KEY_E)
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"Sunfire ready   ·   $12,000","Optional gold rings. Same power.")
	var back := _control(g,"BackButton")
	var row := _control(g,"Upgrade_shock")
	t.check(back.has_focus() and not row.disabled and back.get_node(back.focus_previous)==row,"safe default with Shift-Tab link to cosmetic")
	_tap(KEY_ENTER)
	t.check(g.playing and g.tour.cash==12000 and not g.tour.tempered(),"Back cannot purchase")
	_tap(KEY_B)
	row = _control(g,"Upgrade_shock")
	await process_frame
	row.grab_focus()
	_footer_note(g,"Shockwave  ·  SUNFIRE","24 pulls   ·   5.00 m   ·   Style only")
	_tap(KEY_ENTER)
	t.check(g.playing and g.tour.cash==0 and g.tour.tempered(),"explicit choice pays once")
	g.free()
	g = _open_shift(tour.root)
	_tap(KEY_B)
	await process_frame
	_footer_note(g,"All upgrades fitted","Sunfire fitted. Gold Q rings.")
	t.check(_control(g,"BackButton").has_focus() and _control(g,"Upgrade_shock").disabled and g.tour.cash==0,"safe reopen after fitting")
	g.free()
