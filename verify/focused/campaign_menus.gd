extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Menu = preload("res://ui/campaign_menus.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Ledger = preload("res://game/ledger.gd")
const Reveal = preload("res://ui/report_reveal.gd")
var t := Fixture.new("campaign-menus")
var menu := Menu.new()
var j := Journey.new()
var events := []

func text_of(id: String) -> String:
	var label := menu.find_child(id,true,false) as Label
	return label.text if label else ""

func labels(node: Node) -> Array[String]:
	var result: Array[String] = []
	for label: Label in node.find_children("*","Label",true,false):
		result.append(label.text)
	return result

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	run.call_deferred()

func fit(label: String, focus: String) -> void:
	await process_frame
	await process_frame
	var bounds := Rect2(Vector2.ZERO, menu.size).grow(1)
	var bad := []
	for c: Control in menu.find_children("*", "Control", true, false):
		var area := c.get_global_rect()
		var above := c.get_parent()
		while above and not above is ScrollContainer:
			above = above.get_parent()
		if above: # A long page may scroll down, never sideways.
			area = Rect2(area.position.x, 1, area.size.x, 1)
		if not bounds.encloses(area):
			bad.append(c.name)
	t.check(bad.is_empty() and menu.size.x >= 1279 and menu.size.y >= 719, "%s fits %s, outliers %s" % [label, menu.size, bad])
	t.check(root.gui_get_focus_owner() == menu.find_child(focus, true, false), "%s focuses %s" % [label, focus])

func click(id: String) -> void:
	var b := menu.get_button(id)
	if t.check(b != null and not b.disabled, "active " + id):
		b.pressed.emit()

func press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		Input.parse_input_event(event)
		await process_frame

func run() -> void:
	var path := t.work_dir("campaign")
	if path.is_empty():
		t.finish(self)
		return
	j.hotel = Ledger.new()
	j.hotel.setup(4819, path)
	root.size = Vector2i(1280,720)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(menu)
	menu.action.connect(func(id, value): events.append([id,value]))
	await _room_picker()
	await _shock_reports(path)
	_frames(path)
	await _report_reveal(path)
	menu.open_pause(j)
	await fit("fresh pause","ResumeButton")
	t.check(not "ON DISPLAY" in " ".join(labels(menu)) and not "COLLECTIBLES" in " ".join(labels(menu)), "no empty display count")
	for name in ["OtherRoomsButton","PhotosButton","TravelButton"]:
		t.check(not menu.get_button(name), "fresh hides " + name)
	var card := menu.find_child("CampaignCard",true,false) as Control
	t.check(card.get_global_rect().position==Vector2.ZERO and is_equal_approx(card.size.y,menu.size.y) and card.size.x<menu.size.x*0.4,
			"pause stands on the left edge at full height and leaves the game in view: "+str(card.get_global_rect()))
	t.check(menu.get_button("SettingsButton").global_position.y > menu.get_button("ResumeButton").global_position.y, "one column of choices")
	await press(KEY_DOWN)
	t.check(root.gui_get_focus_owner() == menu.get_button("SettingsButton"), "keyboard advances to Settings")
	await press(KEY_ENTER)
	var before := j.hotel.settings.duplicate()
	menu.open_settings(j)
	await fit("settings","VolumeSlider")
	var master := menu.find_child("VolumeSlider",true,false) as Control
	var music := menu.find_child("MusicSlider",true,false) as Control
	t.check(is_equal_approx(music.global_position.x, master.global_position.x) and music.global_position.y > master.global_position.y, "one aligned column")
	t.check(events == [["settings",null]], "settings draws without applying changes")
	for key in ["NarratorSlider","CleanerSlider"]:
		var voice := menu.find_child(key,true,false) as HSlider
		var mark := voice.get_node("UnityMark") as Label
		t.check(voice.max_value==2 and mark.text=="100%" and absf(mark.get_global_rect().get_center().x-voice.get_global_rect().get_center().x)<1.0
				and mark.position.y>=voice.size.y-2 and mark.position.y+mark.size.y<=voice.size.y+19,
				"unity gain label stays between slider rows at mid-track "+key+" "+str(mark.get_rect())+" on "+str(voice.size))
	var captions := menu.find_child("SubtitlesToggle",true,false) as CheckButton
	t.check(captions.button_pressed and captions.accessibility_name=="Subtitles","captions default on")
	captions.grab_focus()
	await press(KEY_ENTER)
	t.check(not captions.button_pressed and events.pop_back()==["subtitles",false],"keyboard sends subtitle intent")
	for key in ["VolumeSlider","NarratorSlider","CleanerSlider","SensitivitySlider"]:
		menu.find_child(key, true, false).value = 0.5
	for key in ["LowGraphicsToggle","VSyncToggle"]:
		var node := menu.find_child(key, true, false) as CheckButton
		node.button_pressed = not node.button_pressed
	await press(KEY_ESCAPE)
	t.check(events.slice(1) == [["volume",0.5],["narrator_gain",0.5],["cleaner_gain",0.5],["sensitivity",0.5],
		["low_graphics",true],["vsync",false],["back",null]] and j.hotel.settings == before, "settings intents preserve profile")
	j.hotel.settings.subtitles = false
	menu.open_settings(j)
	await fit("saved subtitles","VolumeSlider")
	t.check(not menu.get_button("SubtitlesToggle").button_pressed and events.back()==["back",null],"saved subtitle preference restored without emitting")
	j.last_away = 3
	j.visited |= 8
	j.started = true
	j.collection = true
	menu.open_pause(j)
	await fit("lobby return", "ResumeButton")
	click("OtherRoomsButton")
	click("Visit3")
	t.check(events.back() == ["return_away",3], "return to visited room")
	j.collection = false
	j.current = 2
	j.tour.removed = 999999
	var clock := j.pace()
	clock.setup(1000000,999997)
	clock.advance(1.5,999997)
	clock.record_shock(2)
	clock.advance(0.5,999999)
	clock.record_sale(120)
	menu.open_door(j,3)
	await fit("locked door","BackButton")
	var graph = menu.find_child("PaceGraph",true,false)
	t.check(graph._partial and graph._average == 1 and graph._seconds == 2 and menu.get_button("TravelButton").disabled, "partial clock only averages measured pickups")
	t.check(graph.measured == 2 and graph.series == PackedVector2Array([Vector2.ZERO, Vector2(0.5,0), Vector2.ONE]), "timed pickup curve excludes legacy count and retains idle first second")
	j.tour.removed += 1
	clock.advance(1, j.tour.removed)
	menu.open_door(j,3)
	t.check(menu.get_button("TravelButton").disabled, "unplaced paintings still block advance")
	j.rooms["2"] = {"gallery_mask":7}
	menu.open_door(j,3)
	await fit("earned door","TravelButton")
	menu.finish_report()
	graph = menu.find_child("PaceGraph",true,false)
	t.check(graph.measured == 3 and graph.series[2].is_equal_approx(Vector2(2.0/3, 2.0/3)) and graph.series[-1] == Vector2.ONE, "cumulative graph point agrees with recorded clock")
	t.check(graph._axis(graph._seconds/2)=="0:01","the middle of the axis is half the time")
	t.check(text_of("ReportTime")=="0:03" and text_of("ReportPaid")=="+$120"
		and text_of("ReportPortraits")=="3 / 3","the figures include only deposited cash and placed portraits")
	var stay := menu.get_button("BackButton")
	t.check(stay.text=="Stay here" and stay.size.x<menu.get_button("TravelButton").size.x,"stay action is secondary")
	await press(KEY_ESCAPE)
	t.check(events.back()==["back",null],"dismiss report without leaving")
	click("TravelButton")
	t.check(events.back() == ["travel",3] and j.current == 2, "request next room without travelling")
	j.current = 7
	j.tour.removed = j.TOTALS[7]
	var aurora := j.pace()
	for i in 130:
		aurora.advance(0.75, (i+1)*100)
		aurora.record_shock(100)
	aurora.advance(0.75,j.tour.removed)
	menu.open_door(j,8)
	await fit("sampled Aurora","TravelButton")
	menu.finish_report()
	graph = menu.find_child("PaceGraph",true,false)
	t.check(text_of("ReportPaid")=="$0" and text_of("ReportPeak")==graph._rate(aurora.peak())
		and not menu.find_child("ReportPortraits",true,false), "a recorded zero and the peak")
	j.current = j.LAST
	j.tour.removed = 100000000
	j.pace().setup(j.tour.removed, j.tour.removed)
	menu.open_door(j,11)
	await fit("last stop legacy","TravelButton")
	t.check(menu.find_child("PaceGraph",true,false)._data.is_empty(), "no fabricated legacy data")
	t.check(text_of("ReportPaid")=="—" and text_of("ReportPeak")=="—","no guessed receipts for an old clear")
	click("TravelButton")
	t.check(events.back() == ["travel",11], "last stop")
	for room in [2,3,4]:
		j.milestone.credit(0, room, 3000000 if room==3 else 1000000)
	menu.open_pause(j)
	await fit("away pause","ResumeButton")
	t.check(not "Checkout" in " ".join(labels(menu)) and not "point" in " ".join(labels(menu)), "five million pickups offer nothing to buy")
	j.collection = true
	menu.open_pause(j)
	click("OtherRoomsButton")
	click("Visit0")
	j.collection = false
	t.check(events.back() == ["return_away",0], "away room action")
	events.clear()
	j.milestone.credit(0, j.LAST, j.TOTALS[j.LAST])
	j.completed = true
	menu.open_pause(j)
	await fit("Last Stop settled", "OtherRoomsButton")
	t.check(events.is_empty() and menu.find_child("PageHeading",true,false).text == "Last Stop", "the ending has its own name")
	await press(KEY_ESCAPE)
	t.check(events == [["resume",null]], "Last Stop resumes normally")
	events.clear()
	menu.close_menu()
	t.check(not menu.visible and not menu.get_child_count() and not root.gui_get_focus_owner(), "close releases controls")
	t.finish(self)

func _room_picker() -> void:
	var sample := Journey.new()
	sample.collection = true
	sample.hotel = j.hotel
	sample.visited = (1 << 11) - 1
	sample.last_away = 1
	sample.rooms = {
		"4":{"live":1, "activities":5, "map":{}},
		"6":{"live":0, "orrery":15, "map":{}},
		"10":{"live":0, "activities":7, "map":{}},
	}
	var cues: Array[StringName] = []
	var listen := func(id): cues.append(id)
	menu.menu_cue.connect(listen)
	sample.started = true
	menu.open_pause(sample)
	await fit("ten other destinations", "ResumeButton")
	click("OtherRoomsButton")
	await fit("full list of visited rooms", "Visit1")
	t.check(menu.page == "rooms" and menu._controls.size() == 11, "ten destinations plus back")
	t.check("99% clean, 2/3 games won" in menu.get_button("Visit4").accessibility_name
			and "100% clean, 3/3 games won" in menu.get_button("Visit6").accessibility_name
			and "Prize ready" in menu.get_button("Visit10").accessibility_name
			and "games" not in menu.get_button("Visit8").accessibility_name,
			"read actual progress, Orrery wins, unclaimed Express prize and older unmapped floors")
	var order := []
	for control in menu._controls:
		order.append(str(control.name))
		if control.name == &"BackButton":
			continue
		var inside := control.get_global_rect().grow(-4.0)
		var fits := control.theme_type_variation == &"QuietRow"
		for child: Label in control.find_children("*", "Label", true, false):
			fits = fits and inside.encloses(child.get_global_rect()) and child.mouse_filter == Control.MOUSE_FILTER_IGNORE
		t.check(fits, "readable labels with a single click target on "+str(control.name))
	t.check(order == ["Visit1","Visit2","Visit3","Visit4","Visit5","Visit8","Visit6","Visit9","Visit10","Visit7","BackButton"],
			"campaign display order survives the Foundry and Aurora reorder")
	await press(KEY_DOWN)
	t.check(root.gui_get_focus_owner() == menu.get_button("Visit2"), "one down arrow selects the ballroom")
	await press(KEY_RIGHT)
	t.check(root.gui_get_focus_owner() == menu.get_button("Visit6"), "right crosses to the same row of the second column")
	await press(KEY_LEFT)
	t.check(root.gui_get_focus_owner() == menu.get_button("Visit2"), "and left comes back")
	await press(KEY_ESCAPE)
	await fit("picker cancel returns to pause", "OtherRoomsButton")
	t.check(events.is_empty() and cues == [&"ui_click", &"ui_focus", &"ui_focus", &"ui_focus", &"ui_back"],
			"opening, focusing and backing out give one cue each without travelling")
	# From a hall only swept places open. The half done ones wait behind the Lobby.
	sample.current = 2
	for room in range(2, 11):
		sample.clocks[room].setup(sample.TOTALS[room], sample.TOTALS[room] - (1 if room in [3, 4] else 0))
	menu.open_places(sample)
	await fit("the choice from a hall", "Visit0")
	t.check(sample.can_travel(3) and menu.get_button("Visit3").disabled,
			"the adjacent unfinished room is reachable by its door but locked in the pause list")
	menu._visit(3)
	t.check(events.is_empty() and menu.page == "rooms", "a locked adjacent room cannot trigger a trip")
	t.check(not menu.get_button("Visit6").disabled and menu.get_button("Visit4").disabled and menu.get_button("Visit4").find_child("Lock", true, false) != null
			and not menu.get_button("Visit2"), "from a hall only the clean rooms are open, and not the one you are in")
	for room in range(2, 11):
		sample.clocks[room].setup(sample.TOTALS[room], 0)
	sample.current = 0
	sample.last_away = 7
	menu.close_menu()
	# From the door: the last place has the focus, and Esc goes back to the room.
	menu.open_places(sample)
	await fit("the door's choice", "Visit7")
	t.check(menu.get_button("Visit7").find_child("LastVisit", true, false) != null
			and menu.find_children("LastVisit", "Label", true, false).size() == 1, "only the last place is marked")
	await press(KEY_ESCAPE)
	t.check(events == [["back",null]], "Esc at the door stays in the Lobby")
	events.clear()
	menu.open_places(sample)
	await process_frame
	await press(KEY_UP)
	await press(KEY_ENTER)
	t.check(events == [["return_away",10]] and sample.current == 0, "one keyboard travel request to the chosen room")
	events.clear()
	# The Works and the fight stand in the same list once they are reached.
	sample.completed = true
	t.check(sample.can_reach(Journey.WORKS) and not sample.can_reach(Journey.FIGHT), "the Works open first")
	sample.valley_cleared = true
	sample.proprietor = {"losses":4}
	sample.last_finale = Journey.FIGHT
	menu.open_places(sample)
	await fit("everything reached", "Visit12")
	t.check("4 tries, last visit" in menu.get_button("Visit12").accessibility_name, "the fight tells its tries")
	await press(KEY_ENTER)
	t.check(events == [["factory",Journey.FIGHT]], "and is chosen like a room")
	events.clear()
	sample.blocked = true
	click("Visit10")
	t.check(events.is_empty(), "recheck travel permission when selecting a room")
	sample.blocked = false
	sample.last_finale = 0
	sample.completed = false
	sample.visited = 7
	sample.last_away = 2
	menu.open_places(sample)
	await fit("two places", "Visit2")
	t.check(menu._controls.size() == 3, "a short list stands in one column")
	sample.visited = 3
	sample.last_away = 1
	t.check(not sample.can_choose() and sample.places() == [1], "with only After Hours open the door works as before")
	menu.menu_cue.disconnect(listen)
	menu.close_menu()

func _shock_reports(path: String) -> void:
	var sample := Journey.new()
	sample.hotel = Ledger.new()
	sample.hotel.setup(1803,path.path_join("reports"))
	sample.kit.levels.vacuum = 1
	sample.rooms["2"] = {"gallery_mask":7}
	for room in 4:
		sample.current = room
		if room < 2:
			sample.hotel.fields[room].left = 0
		else:
			sample.tour.removed = sample.TOTALS[room]
		sample.pace().advance(23.5,sample.TOTALS[room])
		menu.open_door(sample,room+1)
		await fit("Q caption room "+str(room),"TravelButton")
		t.check(not "shockwave" in " ".join(labels(menu)).to_lower() and
				menu.find_children("*","PanelContainer",true,false).filter(func(n):return n.theme_type_variation==&"StatPlate").size()==3,
				"three stat plates and no word of Shockwaves")
	sample.current = 1
	sample.hotel.fields[1].left = 1
	menu.open_door(sample,2)
	t.check(menu.get_button("TravelButton").disabled,"a locked door stays locked")
	sample.hotel.fields[1].left = 0
	sample.pace().mark_stats_partial()
	menu.open_door(sample,2)
	t.check("Bag sales show only activity recorded" in " ".join(labels(menu)),"partial history keeps the note")
	menu.close_menu()

## The key that opens a page shows no frame. Tab, the arrows and the pad do.
func _frames(path: String) -> void:
	const Keys := preload("res://game/controls.gd")
	var sample := Journey.new()
	sample.hotel = Ledger.new()
	sample.hotel.setup(1811,path.path_join("frames"))
	sample.current = 3
	sample.tour.removed = sample.TOTALS[3]
	var was := [Keys.by_mouse, Keys.by_steps, Keys._tree]
	Keys._tree = self
	for step: Array in [[KEY_E,false],[KEY_TAB,true],[KEY_B,true],[-1,false],[KEY_ESCAPE,false],[KEY_DOWN,true]]:
		var event: InputEvent = InputEventMouseButton.new() if step[0] == -1 else InputEventKey.new()
		if step[0] != -1:
			event.keycode = step[0]
		event.pressed = true
		Keys._event(event)
		menu.open_door(sample,4)
		var button := menu.get_button("TravelButton")
		t.check(button.has_focus() and button.has_focus(true) == step[1], "frame after %s: %s" % [step[0], step[1]])
	menu.close_menu()
	Keys.by_mouse = was[0]
	Keys.by_steps = was[1]
	Keys._tree = was[2]

func _report_reveal(path: String) -> void:
	var line := PackedVector2Array([Vector2.ZERO, Vector2(0.5,0.25), Vector2.ONE])
	t.check(is_equal_approx(Reveal.value_at(line,0.25),0.125) and Reveal.value_at(line,1.0)==1.0
		and Reveal.value_at(line,0.0)==0.0, "pen height interpolates the recorded line")
	var part := Reveal.clip(line,0.75)
	t.check(Reveal.clip(line,1.0)==line and part.size()==3 and part[-1].is_equal_approx(Vector2(0.75,0.625)),
		"drawn prefix ends at the pen and the full head is exactly the approved line")
	var clock := Reveal.new()
	clock.step(INF)
	clock.step(-1.0)
	clock.step(NAN)
	t.check(clock.head()==0.0 and not clock.done(), "bad interface steps never jump the reveal")
	clock.step(0.6)
	t.check(is_equal_approx(clock.head(),0.875), "eased pen halfway through the reveal")
	clock.step(5.0)
	t.check(clock.done() and clock.head()==1.0 and clock.elapsed==Reveal.DURATION and Reveal.DURATION==1.2,
		"reveal settles at exactly 1.2 s")
	t.check(Reveal.new(true).done() and Reveal.new(true).head()==1.0, "instant reveal starts finished")
	var bars: Array[Vector2] = [Vector2(0.25,4.0),Vector2(0.5,9.0),Vector2(1.0,2.0)]
	t.check(Reveal.rates_until(bars,0.1)==Vector2.ZERO and Reveal.rates_until(bars,0.25)==Vector2(4,4)
		and Reveal.rates_until(bars,0.6)==Vector2(6.5,9) and Reveal.rates_until(bars,1.0)==Vector2(4.25,9),
		"mean and peak use the same finished intervals, counting a merged tail at full duration")
	var late: Array[Vector2] = [Vector2(0.5,1.5),Vector2(1.0,2.5)]
	t.check(Reveal.rates_until(late,0.504)==Vector2(1.5,1.5) and Reveal.rates_until(late,1.0)==Vector2(2,2.5),
		"a late pickup cannot put the eventual average above the visible peak")
	t.check(Reveal.count_up(507,0.5)==253 and Reveal.count_up(507,1.0)==507 and Reveal.count_up(0,0.5)==0,
		"untimed sales count lands on the receipt")
	for n: int in [0,1,131651,486435,911441,999589,1000000]:
		t.check(Reveal.sales_at(1000000,n,1000000,0.61)==n, "unboosted dollar tracks visible pickup %d" % n)
	t.check(Reveal.sales_at(750000,125000,500000,0.80)==187500
		and Reveal.sales_at(400,100,800,0.90)==50 and Reveal.sales_at(0,400,800,0.3)==0,
		"boosts, partial sales and donated paper scale the recorded payment with pickups")
	t.check(Reveal.sales_at(507,0,0,0.5)==253 and Reveal.sales_at(507,0,0,1.0)==507,
		"a sale carried into a room without pickups still reaches its full value")
	t.check(Reveal.prefers_instant({"reduce_motion":true}) and not Reveal.prefers_instant({"reduce_motion":false})
		and not Reveal.prefers_instant({}), "saved preference requests an instant report; headless platform does not")

	var sample := Journey.new()
	sample.hotel = Ledger.new()
	sample.hotel.setup(2207,path.path_join("reveal"))
	sample.current = 5
	var total: int = sample.TOTALS[5]
	var quarter := int(total * 0.25)
	var half := int(total * 0.5)
	sample.tour.removed = total
	var pace := sample.pace()
	pace.advance(1.0,quarter)
	pace.record_shock(10)
	pace.advance(2.0,half)
	pace.record_sale(4321)
	pace.record_shock(10)
	pace.advance(1.0,total)
	events.clear()
	menu.open_door(sample,6)
	var graph = menu.find_child("PaceGraph",true,false)
	t.check(menu.report_playing() and graph.reveal==0.0 and text_of("ReportTime")=="0" and text_of("ReportPaid")=="+$0"
		and text_of("ReportPeak")=="0.0", "fresh report starts the pen and figures at zero together")
	var settled := {"ReportTime":"0:04","ReportPaid":"+$4,321","ReportPeak":graph._rate(pace.peak())}
	for id: String in settled:
		var figure := menu.find_child(id,true,false) as Label
		t.check(figure.accessibility_name.ends_with(settled[id]), "assistive name carries the settled %s while digits count" % id)
	t.check(str(graph.accessibility_name).begins_with(sample.title(5)+" cleared") and str(graph.accessibility_name).contains("pickups over 0:04"),
		"one summary for the live region names the settled report")
	t.check(graph.pickup_heading()=="0 pickups" and graph.average_rate==0.0 and graph.peak_rate==0.0,
		"zero pickups and rates before the first animation update")
	await fit("report revealing","TravelButton")
	var font := graph.get_theme_font("font","HudNumber") as Font
	var headline := font.get_string_size("250,000,000 pickups",HORIZONTAL_ALIGNMENT_LEFT,-1,15)
	t.check(headline.x+20.0<graph.size.x/2.0 and graph._plot_x(0.0)>6.0
		and graph._plot_x(1.0)<graph.size.x-6.0 and is_equal_approx(graph._plot_x(0.5),graph.size.x/2.0),
		"at 720p the largest count keeps to its half and both ends keep the full pen inside")
	t.check(not menu.get_button("TravelButton").disabled and not menu.get_button("BackButton").disabled,
		"Continue and Stay here are live from the first frame")
	menu._reveal.elapsed = Reveal.DURATION * (1.0 - pow(0.45, 1.0/3.0))
	menu._apply_report()
	t.check(is_equal_approx(graph.reveal,0.55) and text_of("ReportTime")=="0:02"
		and text_of("ReportPaid")=="+$1,296" and text_of("ReportPeak")==graph._rate(float(quarter)),
		"55% of elapsed time and 30% of pickups show 30% of sales, with the peak")
	t.check(absf(graph.pen_count() - (quarter + (half-quarter)*0.2)) <= 1.0, "pen tip counts actual pickups at its time")
	t.check(graph.average_rate==quarter*0.5 and graph.peak_rate==float(quarter),
		"average and peak include the empty interval ending at two seconds and exclude the third")
	var rates_ordered := true
	for step in range(101):
		graph.set_progress(step/100.0)
		if graph.average_rate>graph.peak_rate and not is_equal_approx(graph.average_rate,graph.peak_rate):
			rates_ordered = false
			break
	t.check(rates_ordered, "no average above the peak across 101 reveal positions")
	t.check(graph._axis(243.13*0.5)=="2:01" and graph._axis(243.13*0.504)=="2:02",
		"the pen can pass the fixed midpoint tick by a second")
	menu._apply_report()
	await press(KEY_DOWN)
	t.check(events.is_empty() and not menu.report_playing() and not menu.is_processing()
		and root.gui_get_focus_owner()==menu.get_button("BackButton"),
		"a focus move settles the report, moves focus and never travels")
	for id: String in settled:
		t.check(text_of(id)==settled[id], "settled %s equals the still report" % id)
	t.check(graph.average_rate==pace.average() and graph.peak_rate==pace.peak(),
		"settled rates come from the recorded shift")
	t.check(graph.reveal==1.0 and graph.pen_count()==total
		and graph.pickup_heading()==Menu.Kit.count(total)+" pickups",
		"pickup total remains in the header after the pen goes away")
	menu.open_door(sample,6)
	t.check(not menu.report_playing() and text_of("ReportPaid")=="+$4,321"
		and root.gui_get_focus_owner()==menu.get_button("TravelButton"), "the same reading reopens at once")
	pace.record_sale(1)
	menu.open_door(sample,6)
	await fit("new receipt","TravelButton")
	t.check(menu.report_playing(), "a new receipt animates again")
	await press(KEY_ENTER)
	t.check(events==[["travel",6]] and not menu.report_playing(), "Continue mid-reveal travels on the same press")
	events.clear()
	pace.record_sale(1)
	menu.open_door(sample,6)
	t.check(menu.report_playing(), "next receipt animates")
	await press(KEY_ESCAPE)
	t.check(events==[["back",null]], "Stay here works mid-reveal without waiting")
	events.clear()
	pace.record_sale(1)
	menu.open_door(sample,6)
	var pointer := InputEventMouseButton.new()
	pointer.button_index = MOUSE_BUTTON_LEFT
	pointer.pressed = true
	menu._input(pointer)
	t.check(not menu.report_playing() and events.is_empty() and text_of("ReportPaid")=="+$4,324",
		"a pointer press settles the report and still reaches its own target")
	pace.record_sale(1)
	sample.hotel.settings.reduce_motion = true
	menu.open_door(sample,6)
	t.check(not menu.report_playing() and graph != menu.find_child("PaceGraph",true,false)
		and menu.find_child("PaceGraph",true,false).reveal==1.0 and text_of("ReportTime")=="0:04",
		"reduced motion shows the finished report immediately")
	menu.open_settings(sample)
	await fit("reduce motion setting","VolumeSlider")
	var calm := menu.get_button("ReduceMotionToggle") as CheckButton
	t.check(calm and calm.button_pressed and calm.accessibility_name=="Reduce motion", "saved preference shows in Settings")
	sample.hotel.settings.erase("reduce_motion")
	menu.open_settings(sample)
	t.check(not menu.get_button("ReduceMotionToggle"), "toggle stays hidden until the profile carries it")
	events.clear()
	menu.close_menu()
	t.check(not menu.is_processing(), "closing stops the reveal")
