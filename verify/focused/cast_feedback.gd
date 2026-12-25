extends SceneTree
## Logical 1280x720 fit against the real fields and the shared belt. No render.
const Fixture = preload("res://verify/focused/fixture.gd")
const HUD = preload("res://ui/hud.gd")
const Receipt = preload("res://ui/cast_receipt.gd")
const Strip = preload("res://ui/ability_strip.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
var t := Fixture.new("cast-feedback")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var screen := Control.new()
	screen.size = Vector2(1280,720)
	screen.theme = ThemeKit.build()
	root.add_child(screen)
	var hud := HUD.new()
	screen.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var belt := Belt.new()
	var strip := Strip.new()
	strip.setup(hud,belt)
	var r := Receipt.new()
	screen.add_child(r)
	t.check(not hud.relic_panel.visible and not r.visible,"no unearned shelf or stale count")
	belt.configure({"shock":1,"overdrive":1,"magnet":4})
	strip._refresh()
	await process_frame
	await process_frame
	t.check(strip.size.is_equal_approx(Vector2(250,73)),"original shelf size")
	t.check(strip.accessibility_name=="Q 30 pulls, C ready, X ready","charging Q permanently named alongside ready C/X")
	for i in 3:
		var well: Rect2 = HUD.WELLS[i]
		var key_pos := well.get_center()*strip.size+Vector2(-17,-16)
		var font := strip.get_theme_font("font","HudKey")
		var bounds := font.get_string_size(strip._key(i),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		t.check(Rect2(well.position*strip.size,well.size*strip.size).encloses(Rect2(key_pos-bounds*0.5,bounds)),
				strip._key(i)+" glyph fits inside original bezel")
	strip.set_stowed(true,false)
	t.check(not "paused" in strip.accessibility_name,"locked and ready slots never pause")
	strip.set_stowed(false,false)
	belt.activate("overdrive")
	belt.activate("magnet")
	for n in 15:
		belt.record_pull(1)
	belt.tick(1.4)
	strip._refresh()
	t.check(strip.accessibility_name=="Q 15 pulls, C 3s active, X 6s active","active display uses active seconds only")
	var stored := belt.snapshot()
	strip.set_stowed(true,false)
	t.check(strip.accessibility_name=="Q 15 pulls, C 3s paused, X 6s paused","pause glyph preserves seconds")
	for i in [1,2]:
		var well: Rect2 = HUD.WELLS[i]
		var at := (well.get_center()*strip.size+Vector2(2,1)).round()
		var box := Rect2(well.position*strip.size,well.size*strip.size)
		var font := strip.get_theme_font("font","HudKey")
		var size := font.get_string_size("7s",HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		var timer := Rect2(at+Vector2(0,9)-size*0.5,size).grow(3)
		var key_size := font.get_string_size(Strip._key(i),HORIZONTAL_ALIGNMENT_LEFT,-1,12)
		var key := Rect2(at+Vector2(-19,-17)-key_size*0.5,key_size).grow(3)
		for bar: Rect2 in Strip.PAUSE_BARS:
			var shape := Rect2(at+bar.position,bar.size)
			t.check(box.encloses(shape) and not shape.intersects(timer) and not shape.intersects(key),"pause bars clear key and active seconds")
	strip.set_stowed(false,true)
	t.check(strip.accessibility_name=="Q 15 pulls, C 3s active, X 6s paused","rollers keep C")
	strip.set_stowed(false,false)
	t.check(belt.snapshot()==stored and not "paused" in strip.accessibility_name,"no saved region or stale pause")
	t.check(is_equal_approx(strip._state[0].fraction,0.5) and strip._state[1].fraction<strip._state[2].fraction,"live progress and draining active fractions")
	for n in 14:
		belt.record_pull(1)
	strip._refresh()
	t.check(strip.accessibility_name.begins_with("Q 1 pull,"),"one pull still required")
	belt.tick(2.6)
	belt.grant_shock()
	strip._refresh()
	t.check(strip.accessibility_name=="Q ready, C 18s cooldown, X 3s active","ready, cooldown and active differ")
	belt.configure({"shock":1,"overdrive":1,"magnet":4},2)
	belt.grant_shock()
	t.check(Strip.readout(belt.slot("shock"))=="×2","full reservoir shows two casts")
	belt.record_pull(1,true)
	t.check(Strip.readout(belt.slot("shock"))=="1s","second banked shot shows time until recovery")
	belt.tick(0.6)
	belt.record_pull(1,true)
	t.check(Strip.readout(belt.slot("shock"))=="14","when empty show actual missing pulls even during recovery")
	belt.tick(20)
	strip._refresh()
	t.check(strip._state[1].ready and strip._state[2].ready,"cooldowns resolve")
	await _receipt(screen,hud,r)
	screen.queue_free()
	await process_frame
	t.finish(self)

func _receipt(screen: Control, hud: HUD, r: Receipt) -> void:
	r.show_cast(0,100)
	t.check(not r.visible and not r.is_processing(),"zero pickup is silent")
	r.show_cast(1,0)
	t.check(r.number.text=="1" and r.caption.text=="PIECE · SHOCKWAVE" and r.pending_delta==0,"single pickup without pending dollars")
	r._process(0.95)
	t.check(r.modulate.a>0.0 and r.modulate.a<1.0,"brief fade")
	r.show_cast(100000000,999999999)
	t.check(r.number.text=="100,000,000" and r.pending_delta==999999999 and r.modulate.a==1.0,
			"rapid replacement shows only the latest exact receipt")
	r.set_process(false)
	await process_frame
	var center := screen.size*0.5
	t.check(r.get_node_or_null("PendingGain")==null and hud.pending_panel!=null,
			"Q uses the single pending total and cannot display a second unbanked cash delta")
	print("Receipt bounds: ",r.number.get_global_rect()," caption ",r.caption.get_global_rect())
	t.check(r.number.get_theme_font_size("font_size")==36 and absf(r.number.get_global_rect().get_center().x-center.x)<=1
			and r.number.get_global_rect().end.y<r.caption.get_global_rect().position.y
			and r.caption.get_global_rect().end.y<=center.y-38,"count and caption stay apart above aim")
	t.check(r.mouse_filter==Control.MOUSE_FILTER_IGNORE and r.number.mouse_filter==Control.MOUSE_FILTER_IGNORE,
			"pass-through input")
	r._process(1.21)
	t.check(not r.visible and not r.is_processing(),"1.2 second expiry")
	r.reduced = true
	r.show_cast(72,72)
	var at := r.number.global_position
	r._process(0.65)
	t.check(r.number.global_position==at,"reduced motion does not drift")
	screen.hide()
	screen.show()
	t.check(not r.visible,"hidden parent cancels, never replays")
	r.show_cast(72,72)
	paused = true
	paused = false
	t.check(not r.visible,"tree pause cancels")
	r.show_cast(72,72)
	r.clear()
	t.check(not r.visible and not r.is_processing(),"modal clear cancels instantly")
