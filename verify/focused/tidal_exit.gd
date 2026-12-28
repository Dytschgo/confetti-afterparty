extends "res://verify/focused/bay_checks.gd"

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	t = Fixture.new("tidal-exit")
	var base := Fixture.arg("save-dir")
	var path := base.path_join("tidal-exit")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	_exit_cases.call_deferred(path)

func _exit_cases(path: String) -> void:
	await _approach(path.path_join("low"),true,Vector2(1280,720))
	await _approach(path.path_join("normal"),false,Vector2(1920,1080))
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

# Dummy has no rendered glyph bounds. Project outlined text into the requested
# physical viewport using the same vertical field of view and 16:9 HUD scale.
func _bounds(eye: Camera3D, label: Label3D, pixels: Vector2) -> Rect2:
	var font := label.font if label.font != null else ThemeDB.fallback_font
	var extent := font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,-1,label.font_size)*0.5
	extent.y += 0.5*label.line_spacing*label.text.count("\n")
	extent += Vector2.ONE*label.outline_size
	var focal := pixels.y*0.5/tan(deg_to_rad(eye.fov)*0.5)
	var box := Rect2()
	for i in 4:
		var corner := Vector3(extent.x if i & 1 else -extent.x,extent.y if i & 2 else -extent.y,0)
		var p := eye.to_local(label.to_global(corner*label.pixel_size))
		if -p.z <= eye.near:
			return Rect2()
		var screen := pixels*0.5 + Vector2(p.x,-p.y)*focal/(-p.z)
		box = Rect2(screen,Vector2.ZERO) if i==0 else box.expand(screen)
	return box

func _sightline(g: Game, pixels: Vector2, pose: String) -> void:
	var scale_factor := pixels.y/720.0
	var heading := _bounds(g.eye,g.gate.title,pixels)
	var action := _bounds(g.eye,g.gate.status,pixels)
	var frame := Rect2(Vector2.ZERO,pixels)
	t.check(heading.has_area() and action.has_area() and frame.encloses(heading) and frame.encloses(action),pose+" both labels inside frame")
	# The font's line box includes blank space above the capitals and below
	# the baseline. Check baseline separation independently of those margins.
	t.check(action.get_center().y-heading.get_center().y > 18*scale_factor,pose+" separate destination and action lines")
	# Matched 720p Motor IV frames with and without the tool give a
	# hose edge at x=722 above y=515 and a nozzle edge at x=675 below.
	# Allow for motion around both silhouettes in the standing view.
	for area in [Rect2(710,385,570,335), Rect2(665,510,615,210)]:
		var tool := Rect2(area.position*scale_factor,area.size*scale_factor)
		t.check(not tool.intersects(heading) and not tool.intersects(action),pose+" lettering clears tool "+str(area.position))
	for panel: Control in [g.hud.progress_panel,g.hud.gate_panel,g.hud.notice_panel]:
		if panel==g.hud.notice_panel and not panel.is_visible_in_tree() and pose!="seal":
			continue
		var rect := panel.get_global_rect()
		var chip := Rect2(rect.position*scale_factor,rect.size*scale_factor).grow(6*scale_factor)
		t.check(panel.is_visible_in_tree() and rect.has_area() and not chip.intersects(heading) and not chip.intersects(action),
			pose+" lettering clears "+str(panel.name))
	if pose=="seal":
		t.check(heading.position.y >= 173*scale_factor and action.end.y <= 300*scale_factor,
			"left plaque below Night Key notice and above reticle at north seal")
	if pose.begins_with("level"):
		t.check(heading.end.x < 640*scale_factor and action.end.x < 640*scale_factor
			and action.end.y < 590*scale_factor,"level approach keeps lettering left of reticle and above bottom HUD")
	print("TIDAL ",pixels," ",pose," title=",heading," action=",action)

func _press_continue(g: Game, method: StringName) -> bool:
	for button: Button in g.overlay.find_children("*","Button",true,false):
		if button.disabled or not button.is_visible_in_tree():
			continue
		for connection in button.pressed.get_connections():
			var fn: Callable = connection.callable
			if fn.get_object()==g and fn.get_method()==method and fn.get_bound_arguments()==[-1]:
				button.pressed.emit()
				return true
	return false

func _approach(path: String, low: bool, pixels: Vector2) -> void:
	if not _late_save(path):
		return
	set_meta("tour_settings",{"volume":0.0,"low_graphics":low})
	var g := _open(path)
	g.set_physics_process(false)
	# Project from a fixed logical canvas at both physical resolutions.
	g.hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g.hud.size = Vector2(1280,720)
	t.check(g.low==low and g.forge.mask==3 and g.gate.unlocked,"exit available after quota")
	g._unload()
	for attempt in 8:
		if g.forge.mask==7 or not _aim_site(g,2):
			break
		_fire(g)
	g.eye.rotation = Vector3(-0.4,0,0)
	g.automated = false
	for tick in 66:
		g._physics_process(1.0/60.0)
	await process_frame
	await process_frame
	t.check(g.forge.mask==7 and g.hud.gate_label.text.ends_with(" left") and g.field.live_count>0,"north seal with remaining-count chip")
	t.check(g.gate.title.text=="TIDAL\nOBSERVATORY" and g.gate.status.text.contains("ENTER")
		and g.gate.title.is_visible_in_tree() and g.gate.status.is_visible_in_tree(),"visible unlocked destination")
	g.eye.position = Vector3(0.05,1.64,-6.45)
	_sightline(g,pixels,"seal")
	g.eye.rotation = Vector3.ZERO
	for z in [-6.5,-8.4]:
		g.eye.position = Vector3(0,1.64,z)
		_sightline(g,pixels,"level z="+str(z))
	g.eye.position = Vector3(-0.8,1.64,-7.73)
	_sightline(g,pixels,"left leaf")
	for x in [-1.3,0.0,1.3]:
		g.eye.position = Vector3(x,1.64,-6.0)
		g.eye.look_at(g.gate.global_position+Vector3.UP*1.5)
		_sightline(g,pixels,"approach x="+str(x))
	g.eye.position = Vector3(0,1.64,8)
	g._unload()
	var wallet := g.tour.cash
	var motor := g.tour.motor
	g.eye.position = Vector3(0,1.64,-7.70)
	t.check(not g._at_gate() and not g._try_gate(),"cannot use gate outside range")
	g.eye.position.z = -7.78
	t.check(g._at_gate() and g._gate_hint("")=="E   Enter Tidal Observatory","original interaction radius and prompt")
	g.eye.position.z = -8.5
	g.eye.rotation = Vector3(-0.40,0,0)
	_sightline(g,pixels,"door")
	var event := InputEventKey.new()
	event.keycode = KEY_E
	event.pressed = true
	g._input(event)
	t.check(not g.playing and _press_continue(g,&"_confirm") and _press_continue(g,&"_advance"),"E and both gate confirmations")
	var saved := Tour.new()
	t.check(g.playing and g.tour.stage==7 and g.tour.bin==0 and g.field.live_count==g.tour.total()
		and saved.restore(path) and saved.stage==7 and saved.motor==motor and saved.cash==wallet,"saved Tidal entry keeps motor and cash")
	g.free()
