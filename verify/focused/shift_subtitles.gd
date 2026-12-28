extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Captions = preload("res://ui/shift_subtitles.gd")
const HUD = preload("res://ui/hud.gd")
var t := Fixture.new("shift-subtitles")

class CaptionHost extends CanvasLayer:
	var hud: HUD

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var screen := Control.new()
	screen.size = Vector2(1280,720)
	screen.theme = Captions.Metal.build()
	root.add_child(screen)
	var view := Captions.new()
	var cleaner := Captions.Cleaner.new()
	var narrator := Captions.Narration.new()
	var intro := AudioStreamPlayer.new()
	var gallery := Captions.Gallery.new()
	var hud := HUD.new()
	for item in [hud,view,cleaner,narrator,intro,gallery]:
		screen.add_child(item)
	hud.update({"room":"Hotel Lobby","total":520,"unload_progress":0.27,"prompt":"E  Unload at the cleanup station"})
	t.check(not view.visible and view.mouse_filter==Control.MOUSE_FILTER_IGNORE,"no idle plate or pointer capture")
	var box := view.plate.get_theme_stylebox("panel") as Captions.Metal.A.Glass
	t.check(box!=null and is_equal_approx(box.top.a,0.76) and is_equal_approx(box.bottom.a,0.76) and view.speaker.get_theme_color("font_color")==Captions.Metal.AMBER
			and view.line.get_theme_color("font_color")==Captions.Metal.IVORY,"amber names and ivory lines on translucent glass")
	cleaner.set_active(true)
	var notes := FileAccess.get_file_as_string("res://assets/audio/night_shift/PROVENANCE.md")
	for bank in [cleaner.EVENTS,cleaner.BARKS]:
		for id in bank:
			cleaner.play_line(id,bank[id],bank==cleaner.BARKS)
			cleaner.pending_id = &"ending"
			view.update_voices(true,cleaner,narrator)
			t.check(view.visible and view.speaker.text=="Cleaner" and view.line.text==Captions.CLEANER[id]
					and ("`%s.mp3` | %s |"%[id,view.line.text]) in notes,"active cleaner recording "+str(id))
	cleaner.set_active(false)
	view.update_voices(true,cleaner,narrator)
	t.check(not view.visible and view.line.text.is_empty(),"paused cleaner cannot leave text")
	cleaner.set_active(true)
	notes = FileAccess.get_file_as_string("res://assets/audio/narrator/PROVENANCE.md")
	narrator.set_active(true)
	for id in narrator.ORDER:
		narrator.speaker.stream = narrator.streams[id]
		narrator.speaker.play()
		view.update_voices(true,cleaner,narrator)
		t.check(view.visible and view.speaker.text=="Narrator" and view.line.text==narrator.LINES[id].text and view.line.text in notes,
				"hotel narrator takes one caption lane "+str(id))
		t.check(view.painting()==-1 and not view.picture.visible,"no painting beside a hotel narrator line "+str(id))
		if id==&"buy_vacuum":
			for size in [Vector2(1280,720),Vector2(1920,1080)]:
				screen.size = size
				for i in 4:
					await process_frame
				var plate := view.plate.get_global_rect()
				var text := view.line.get_global_rect()
				var by := view.speaker.get_global_rect()
				t.check(view.size==size and absf(plate.end.x-size.x*0.5+Captions.TOOL_GAP)<=0.5 and plate.position.x>=Captions.EDGE-0.5
						and plate.encloses(text) and plate.encloses(by) and not text.intersects(by)
						and view.line.get_line_count()>=2 and view.line.get_line_count()==view.line.get_visible_line_count()
						and plate.position.y>size.y*0.56 and plate.end.y+6<=hud.prompt_panel.get_global_rect().position.y
						and plate.end.y+6<=hud.unload_panel.get_global_rect().position.y,
						"complete long line clears unloading, prompt and sightline at %s, plate %s"%[size,plate])
	narrator.speaker.stop()
	cleaner.speaker.stop()
	view.update_voices(true,cleaner,narrator)
	t.check(not view.visible and view.line.text.is_empty() and view.speaker.text.is_empty()
			and view._stream==null,"ended hotel speech leaves no cached speaker, sentence or recording")
	for i in 9:
		intro.stream = load("res://assets/audio/narrator/tour_%d.mp3"%i)
		intro.play()
		view.update_voices(true,cleaner,intro,gallery)
		t.check(view.visible and view.speaker.text=="Narrator" and view.line.text==Captions.INTROS[i] and view.line.text in notes,
				"venue intro "+str(i))
	view.update_voices(false,cleaner,intro,gallery)
	t.check(not view.visible and view.speaker.text.is_empty(),"menu or disabled subtitles clear immediately")
	intro.stream_paused = true
	view.update_voices(true,cleaner,intro)
	t.check(not view.visible,"paused clip stays hidden")
	intro.stream_paused = false
	view.update_voices(true,cleaner,intro)
	t.check(view.visible and view.line.text==Captions.INTROS[8],"resumed clip returns")
	intro.stop()
	view.update_voices(true,cleaner,intro)
	t.check(not view.visible and view.line.text.is_empty(),"stopped intro expires without waiting for a new line")
	gallery.place(0)
	gallery.update(0.0)
	view.update_voices(true,cleaner,intro,gallery)
	t.check(view.visible and view.line.text==gallery.text_for(0) and view.speaker.text=="Cleaner","spoken placement")
	t.check(view.painting()==0 and _shows(view,0),"spoken placement shows its own painting")
	view.update_voices(false,cleaner,intro,gallery)
	t.check(not view.visible and view.line.text.is_empty() and gallery.is_speaking(),"disable clears without stopping speech")
	view.update_voices(true,cleaner,intro,gallery)
	view.dismiss_gallery(gallery)
	view.update_voices(true,cleaner,intro,gallery)
	t.check(view.visible and gallery.is_speaking() and view.line.text==gallery.text_for(0),"new Hang prompt preserves the active sentence")
	gallery.speaker.stop()
	view.update_voices(true,cleaner,intro,gallery)
	t.check(not view.visible and view.line.text.is_empty(),"gallery clip ends before metadata clears")
	t.check(view.painting()==-1 and not view.picture.visible,"ended gallery line takes its painting with it")
	gallery.set_level(0.0)
	for i in [1,2]:
		gallery.place(i)
		gallery.update(0.5)
		view.update_voices(true,cleaner,intro,gallery)
		t.check(view.visible and view.line.text==gallery.text_for(i) and not gallery.speaker.playing
				and view.speaker.text==("Narrator" if i==1 else "Cleaner"),"muted gallery uses its caption's own speaker")
		t.check(view.painting()==i and _shows(view,i),"silent fallback shows its own painting %d"%i)
		gallery.update(gallery.MISSING_HOLD-0.1)
		view.update_voices(true,cleaner,intro,gallery)
		t.check(view.visible,"muted line held to the last tenth")
		if i==2:
			view.dismiss_gallery(gallery)
			view.update_voices(true,cleaner,intro,gallery)
			t.check(not view.visible and gallery.caption_left>0.0,"next Hang retires silent fallback")
		gallery.update(0.1)
		view.update_voices(true,cleaner,intro,gallery)
		t.check(not view.visible,"muted fallback expires")
	await _rapid(view,cleaner,intro,screen)
	# Exercise the real cross-layer relationship, not just sibling Controls.
	view.free()
	var host := CaptionHost.new()
	host.hud = hud
	root.add_child(host)
	var controls := Control.new()
	controls.theme = screen.theme
	host.add_child(controls)
	view = Captions.new()
	controls.add_child(view)
	await _bounds(view,hud,screen,controls)
	host.free()
	screen.free()
	await Fixture.drain_audio(self, 0.35)
	t.finish(self)

func _shows(view, index: int) -> bool:
	var crop = view._canvas.texture
	var side: float = crop.atlas.get_height() if crop is AtlasTexture else 0.0
	return view.picture.visible and crop is AtlasTexture and crop.atlas.resource_path==Captions.PAINTINGS \
			and crop.region==Rect2(index*side,0,side,side) and side>0.0 and crop.filter_clip \
			and ["goose","cat","bulldog"][index] in view._canvas.accessibility_name.to_lower()

# All three hung back to back, as in the earned run: the goose is on its
# pedestal while the cat's line is still playing, then queued without overlap.
func _rapid(view, cleaner, intro, screen) -> void:
	var g := Captions.Gallery.new()
	screen.add_child(g)
	g.set_active(true)
	for i in [2,1,0]:
		g.place(i)
	g.update(0.0)
	view.update_voices(true,cleaner,intro,g)
	t.check(g.is_speaking() and view.line.text==g.text_for(2) and view.painting()==2 and _shows(view,2),"first hung speaks beside the bulldog")
	for heard: int in [1,0]:
		g.speaker.stop()
		g.update(0.0)
		view.update_voices(true,cleaner,intro,g)
		t.check(not view.visible and view.painting()==-1,"turn gap shows neither painting before %d"%heard)
		g.update(g.TURN_GAP+0.01)
		view.dismiss_gallery(g)
		view.update_voices(true,cleaner,intro,g)
		t.check(g.is_speaking() and view.visible and view.line.text==g.text_for(heard) and view.painting()==heard and _shows(view,heard)
				and g.queue.size()==heard,"queued line %d keeps its own painting while later portraits wait"%heard)
		if heard==1:
			t.check(view.speaker.text=="Narrator" and g.placed_mask()==7,"cat line plays after all three are hung, beside the cat")
	g.speaker.stop()
	g.update(0.0)
	view.update_voices(true,cleaner,intro,g)
	t.check(not view.visible and view.painting()==-1 and view._canvas.texture==null \
			and view._canvas.accessibility_name.is_empty(),"last line clears the painting and its description")
	g.free()

func _bounds(view, hud, screen, controls) -> void:
	var sentences := {}
	sentences[Captions.Cleaner.STORY[&"encore_protest"]] = "Cleaner"
	sentences[Captions.Narration.STORY[&"encore_bonus"]] = "Narrator"
	for words in Captions.CLEANER.values():
		sentences[words] = "Cleaner"
	for words in Captions.INTROS:
		sentences[words] = "Narrator"
	for entry in Captions.Narration.LINES.values():
		sentences[entry.text] = "Narrator"
	var pictures := {}
	for id in Captions.Gallery.ORDER:
		var entry: Dictionary = Captions.Gallery.LINES[id]
		sentences[entry.text] = str(entry.speaker).capitalize()
		pictures[entry.text] = Captions.Gallery.ORDER.find(id)
	# 1080p and UHD normally scale the 1280x720 canvas. Exercise raw sizes
	# as well as the expanded logical width of a 3440x1440 viewport.
	for size: Vector2 in [Vector2(1280,720),Vector2(1720,720),Vector2(1920,1080),Vector2(3440,1440),Vector2(3840,2160)]:
		screen.size = size
		controls.size = size
		hud.update({"total":520,"prompt":"E  Hang the portrait"})
		var widest := 0.0
		var top := size.y
		for words in sentences:
			view._show_line(sentences[words],words,null,pictures.get(words,-1))
			for frame in 4:
				await process_frame
			var plate: Rect2 = view.plate.get_global_rect()
			var text: Rect2 = view.line.get_global_rect()
			var by: Rect2 = view.speaker.get_global_rect()
			var n: int = view.line.get_line_count()
			var art: Rect2 = view.picture.get_global_rect()
			var framed: bool = not pictures.has(words) or (view.picture.visible and plate.encloses(art) and not art.intersects(by)
					and art.end.x<=by.position.x and art.size.x>=Captions.PICTURE and absf(art.get_center().y-by.get_center().y)<=1.0)
			widest = maxf(widest,plate.size.x)
			top = minf(top,plate.position.y)
			t.check(view.size==size and absf(plate.end.x-size.x/2+Captions.TOOL_GAP)<=0.5 and plate.position.x>=Captions.EDGE-0.5
					and plate.encloses(text) and plate.encloses(by) and not text.intersects(by)
					and plate.size.x<=630 and n in [1,2] and n==view.line.get_visible_line_count()
					and plate.position.y>=size.y-150 and plate.end.y==size.y-86
					and plate.end.y+6<=hud.prompt_panel.get_global_rect().position.y
					and (n!=1 or plate.position.y>=size.y-121)
					and (not Captions.Gallery.LINES.values().any(func(d): return d.text==words) or n==1)
						and framed and view.picture.visible==pictures.has(words),
					"%s %s rows=%s %s"%[size,plate,n,words])
		print("MEASURE canvas ",size," min top ",top," max width ",widest)
		hud.update({"total":520,"unload_progress":0.5,"prompt":"E  Unload"})
		for frame in 4:
			await process_frame
		t.check(view.plate.get_global_rect().end.y+6<=hud.unload_panel.get_global_rect().position.y,"active unload clearance")
		hud.update({"total":520})
		for frame in 4:
			await process_frame
		t.check(view.plate.get_global_rect().end.y==size.y-86,"caption settles down after unloading")
		view.set_report(true)
		view._show_line("Narrator","The room gleams at last. The creature stands triumphant among the bin bags.")
		for frame in 4:
			await process_frame
		var report: Rect2 = view.plate.get_global_rect()
		t.check(report.end.y == size.y-7 and report.encloses(view.line.get_global_rect())
				and view.line.get_line_count() == 1 and view.line.get_visible_line_count() == 1
				and report.position.x >= 0 and report.end.x <= size.x,
				"room report leaves a readable single line below the travel buttons at %s" % size)
		view.set_report(false)
		t.check(not view.visible and view.z_index == 0, "returning to the room retires the report lane")
		view.set_activity(true)
		view._show_line("Narrator","Observe. The cleaner has won a game. He celebrates by returning, at once, to work.")
		for frame in 4:
			await process_frame
		var activity: Rect2 = view.plate.get_global_rect()
		t.check(activity.position.y>=72 and activity.end.x<=size.x*0.34 and activity.end.y<size.y*0.3 and activity.encloses(view.line.get_global_rect())
				and view.line.get_visible_line_count()==view.line.get_line_count()
				and absf(activity.position.x-22)<=0.5,
				"carry-over speech clears the activity objective and controls at %s" % size)
		view.set_activity(false)
		view._show_line("Cleaner","Back on the floor.")
		for frame in 4:
			await process_frame
		t.check(view.plate.get_global_rect().end.y==size.y-86,"return from a game restores normal captions")
