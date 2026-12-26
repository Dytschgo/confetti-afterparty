extends Control
## Campaign controller owns progression, settings and travel. This overlay never opens on an automatic room clear.
signal action(id: String, value: Variant)
signal menu_cue(id: StringName)

const Controls = preload("res://game/controls.gd")
const Kit = preload("res://ui/ui_theme.gd")
const Quiet = preload("res://ui/quiet_list.gd")
const CloseButton = preload("res://ui/close_button.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Pace = preload("res://game/campaign/room_pace.gd")
const Reveal = preload("res://ui/report_reveal.gd")
# These stand on the left edge; every other page is a card in the middle.
const DOCKED := {"pause":420, "settings":560}
# More places than this stand in two columns.
const PLACE_ROWS := 6

var page := ""
## The page the choice of places was opened from: the pause menu, or none at the door.
var _places_from := ""
var _journey: Journey
var _body: VBoxContainer
var _controls: Array[Control] = []
# Room report presentation. The pen and figures use interface time only.
var _reveal: Reveal
var _report_graph: DeskGraph
var _report_pace: Pace
var _report_figures: Array[Dictionary] = []
var _last_report_key := []

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Kit.build()
	mouse_filter = MOUSE_FILTER_STOP
	set_process(report_playing())
	if page.is_empty():
		hide()

## The title keeps its own marked button meanwhile.
var _rehearsing := false

## Builds the pause page once and puts it away, before anybody asks for it.
func rehearse(j: Journey) -> void:
	_rehearsing = true
	set_block_signals(true)
	open_pause(j)
	close_menu()
	set_block_signals(false)
	_rehearsing = false

func close_menu() -> void:
	hide()
	page = ""
	_journey = null
	_clear()

func _clear() -> void:
	_controls.clear()
	_reveal = null
	_report_graph = null
	_report_pace = null
	_report_figures.clear()
	set_process(false)
	for child in get_children():
		remove_child(child)
		child.queue_free()

func _card(j: Journey, section: String, width: int, eyebrow: String, heading: String) -> void:
	_clear()
	_journey = j
	page = section
	show()
	if section in DOCKED:
		_body = Quiet.dock(self, DOCKED[section])
	else:
		var shade := ColorRect.new()
		shade.color = Color(Kit.SHADE, 0.22) # JourneyOverlay already dims the room.
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var center := CenterContainer.new()
		add_child(center)
		center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var panel := PanelContainer.new()
		panel.name = "CampaignCard"
		panel.theme_type_variation = "Dialog"
		panel.custom_minimum_size.x = width
		center.add_child(panel)
		_body = VBoxContainer.new()
		_body.add_theme_constant_override("separation", 11)
		panel.add_child(_body)
	var top := _row()
	var words := _column(top)
	words.add_theme_constant_override("separation", 6)
	_label(words, eyebrow, "Eyebrow")
	_label(words, heading, "Heading").name = "PageHeading"
	# For the pointer only: the keyboard has Esc, and the list keeps its order.
	var cross := CloseButton.new()
	cross.name = "CloseMenu"
	cross.on_metal()
	cross.focus_mode = FOCUS_NONE
	cross.size_flags_vertical = SIZE_SHRINK_BEGIN
	cross.pressed.connect(back)
	top.add_child(cross)

func _label(parent: Control, text: String, style := "Body") -> Label:
	var label := Label.new()
	label.theme_type_variation = style
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = text
	parent.add_child(label)
	return label

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	return row

func _button(parent: Control, id: String, text: String, callback: Callable, primary := false, enabled := true) -> Button:
	var button := Button.new()
	button.name = id
	button.theme_type_variation = "DarkPrimaryButton" if primary else "GhostButton"
	button.text = text
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	_register(parent, button, callback, enabled)
	return button

# A choice in a docked list. The first one is focused, so it needs no accent.
func _choice(parent: Control, id: String, text: String, callback: Callable, enabled := true) -> Button:
	var row := Quiet.row(id, text)
	_register(parent, row, callback, enabled)
	return row

func _register(parent: Control, button: Button, callback: Callable, enabled: bool) -> void:
	button.disabled = not enabled
	parent.add_child(button)
	if enabled:
		_controls.append(button)
		button.pressed.connect(func():
			if button.is_inside_tree() and not button.disabled:
				callback.call())

func _send(id: String, value: Variant = null) -> void:
	action.emit(id, value)

func _focus(preferred := "") -> void:
	var first := _controls[0]
	for i in _controls.size():
		var node := _controls[i]
		node.focus_neighbor_top = node.get_path_to(_controls[i - 1])
		node.focus_neighbor_bottom = node.get_path_to(_controls[(i + 1) % _controls.size()])
		node.focus_previous = node.focus_neighbor_top
		node.focus_next = node.focus_neighbor_bottom
		if node.name == preferred:
			first = node
	if not _rehearsing:
		first.grab_focus()

func get_button(id: String) -> Button:
	return find_child(id, true, false) as Button

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		back()

func back() -> void:
	if page == "rooms" and _places_from == "pause":
		menu_cue.emit(&"ui_back")
		open_pause(_journey)
		_focus("OtherRoomsButton")
	elif page != "":
		_send("resume" if page == "pause" else "back")

func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(column)
	return column

func open_pause(j: Journey) -> void:
	var progress := floori(100.0 * j.removed() / j.TOTALS[j.current])
	var place := Journey.Identity.position(j.current) if j.collection else j.current
	var caption := "ROOM %02d   ·   %d%% CLEAN" % [place + 1, progress]
	if j.kit.items:
		caption += "   ·   %d COLLECTIBLE%s TOTAL" % [j.kit.items.size(), "" if j.kit.items.size()==1 else "S"]
	var finished := j.finished_here()
	_card(j, "pause", 0, j.title(j.current).to_upper()+"   /   JOURNEY COMPLETE" if finished else caption,
		"Last Stop" if finished else j.title(j.current))
	if finished:
		_line("Lifetime pickups", Kit.count(j.milestone.lifetime))
		_line("Collectibles", str(j.kit.items.size()))
		_note("Keep exploring, or start a new run from the main menu.", "LastStopNote")
	if j.boss_defeated:
		_note("The Proprietor's Crown is above Lost & Found in the Lobby.", "CrownNote")
	var list := _list()
	_choice(list, "ResumeButton", "Resume", _send.bind("resume"))
	if j.current != 0:
		var lobby := _choice(list, "LobbyButton", "Go to Lobby", _send.bind("lobby"))
		lobby.accessibility_description = "Return to the hotel lobby. Room progress is saved."
	elif j.last_place() > 1 and j.can_reach(j.last_place()):
		_choice(list, "ReturnAwayButton", "Return to " + j.place_title(j.last_place()), _go.bind(j.last_place()))
	if j.can_choose():
		var rooms := _choice(list, "OtherRoomsButton", "All rooms", func():
			menu_cue.emit(&"ui_click")
			open_places(j))
		rooms.accessibility_description = "Choose any place reached so far and see its progress."
	elif j.can_enter_factory():
		_choice(list, "FactoryButton", "Replay Confetti Works" if j.boss_defeated else "Confetti Works", _send.bind("factory"))
	if j.current < 2:
		_choice(list, "PhotosButton", "Room photos", _send.bind("photos"))
	_choice(list, "SettingsButton", "Settings", _send.bind("settings"))
	_choice(list, "ControlsButton", "Controls", _open_controls)
	_choice(list, "TitleButton", "Main menu", _send.bind("title"))
	_choice(list, "QuitButton", "Quit game", _send.bind("quit"))
	if _has_games(j):
		_note(Controls.say("J  shows the way to the games"), "GameGuideHelp")
	_focus("FactoryButton" if finished else "")

func _list() -> VBoxContainer:
	var list := _column(_body)
	list.add_theme_constant_override("separation", 5)
	return list

# A caption with its figure at the right edge.
func _line(caption: String, value: String) -> void:
	var row := _row()
	_label(row, caption, "MutedDark").size_flags_horizontal = SIZE_EXPAND_FILL
	_label(row, value, "CardCost")

func _note(text: String, id: String) -> void:
	var note := _label(_body, text, "MutedDark")
	note.name = id
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

## Where to go from the Lobby: every place reached so far, in the order of the
## tour. The Lobby's door opens it, and so does the pause menu. The last place
## the player was in is marked and has the focus.
func open_places(j: Journey) -> void:
	_places_from = page
	var known := j.places()
	var last := j.last_place()
	var pair := known.size() > PLACE_ROWS
	_card(j, "rooms", 960 if pair else 560, "HOTEL LOBBY   ·   ALL ROOMS", "Where to?")
	var shelf := _row()
	var columns: Array[VBoxContainer] = []
	for i in 2 if pair else 1:
		var column := _column(shelf)
		column.add_theme_constant_override("separation", 5)
		column.size_flags_stretch_ratio = 1.0
		columns.append(column)
	var per := ceili(known.size() / float(columns.size()))
	var doors: Array[Button] = []
	for i in known.size():
		doors.append(_place(columns[i / per], j, known[i], known[i] == last))
	_choice(_list(), "BackButton", "Back" if _places_from == "pause" else "Stay in the Lobby", back).custom_minimum_size.y = 42
	_focus("Visit%d" % last)
	if pair:
		# Left and right go across, up and down follow the tour.
		for i in known.size():
			var over := i + per if i < per else i - per
			var side := doors[mini(over, known.size() - 1)]
			doors[i].focus_neighbor_left = doors[i].get_path_to(side)
			doors[i].focus_neighbor_right = doors[i].focus_neighbor_left
	for control in _controls:
		control.focus_entered.connect(func(): menu_cue.emit(&"ui_focus"))

func _place(list: Control, j: Journey, place: int, last: bool) -> Button:
	var number := "%02d" % ((Journey.Identity.position(place) if place < Journey.WORKS else place) + 1)
	var title := j.place_title(place)
	var state := _place_state(j, place)
	var choice := _choice(list, "Visit%d" % place, "", _visit.bind(place), j.can_reach(place))
	choice.custom_minimum_size.y = 62
	choice.accessibility_name = "Room %s, %s, %s" % [number, title, ", ".join(state)]
	var info := HBoxContainer.new()
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 10)
	choice.add_child(info)
	info.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 0)
	info.offset_left = 22
	info.offset_right = -18
	var plate := _label(info, number, "CardCost")
	plate.custom_minimum_size.x = 34
	plate.add_theme_color_override("font_color", Kit.TEAL_LIGHT)
	var words := _column(info)
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	var name_label := _label(words, title, "CardTitle")
	var detail := _label(words, "   ·   ".join(state), "MutedDark")
	var inks: Array[Label] = [plate, name_label, detail]
	if "Prize ready" in state:
		detail.add_theme_color_override("font_color", Kit.AMBER)
	if last:
		var mark := _label(info, "Last visit", "MutedDark")
		mark.name = "LastVisit"
		mark.add_theme_color_override("font_color", Kit.AMBER)
		choice.accessibility_name += ", last visit"
		inks.append(mark)
	Quiet.ink_with_focus(choice, inks)
	return choice

func _place_state(j: Journey, place: int) -> PackedStringArray:
	if place == Journey.WORKS:
		return ["Mills blown up" if j.valley_cleared or j.boss_defeated else "The mills still run"]
	if place == Journey.FIGHT:
		if j.boss_defeated:
			return ["Beaten"]
		var losses := int(j.proprietor.get("losses", 0))
		return ["Not beaten yet"] if losses == 0 else ["Not beaten yet", "%d %s so far" % [losses, "try" if losses == 1 else "tries"]]
	var state: Dictionary = j.rooms.get(str(place), {})
	var left := int(state.get("live", j.TOTALS[place] - j.clocks[place].removed))
	var words := PackedStringArray(["%d%% clean" % floori(100.0 * (j.TOTALS[place] - left) / j.TOTALS[place])])
	if _has_games(j, place):
		var bits := Journey.Activities.bits(place, state)
		words.append("Prize ready" if place == Journey.Activities.EXPRESS and bits == Journey.Activities.ALL
			else "%d/3 games won" % Journey.Activities.count_done(bits))
	return words

func _visit(place: int) -> void:
	if page == "rooms" and _journey.can_reach(place):
		menu_cue.emit(&"ui_click")
		_go(place)

func _go(place: int) -> void:
	if place >= Journey.WORKS:
		_send("factory", place)
	else:
		_send("return_away", place)

func _open_controls() -> void:
	SettingsPanel.last_page = "Controls"
	_send("settings")

func open_settings(j: Journey) -> void:
	# Only pre-Collection profiles can lack the motion preference.
	_settings(j, j.hotel.settings, j.collection or j.hotel.settings.has("reduce_motion"))

## Confetti Works and the boss sit outside the room journey. They show the same
## cards, driven by the settings the host carries between the areas.
func open_works_pause(caption: String, title: String, hall := "") -> void:
	_card(null, "pause", 0, caption, title)
	var list := _list()
	_choice(list, "ResumeButton", "Resume", _send.bind("resume"))
	_choice(list, "LobbyButton", "Go to Lobby", _send.bind("lobby"))
	if hall:
		_choice(list, "HallButton", "Go to " + hall, _send.bind("hall"))
	_choice(list, "SettingsButton", "Settings", _send.bind("settings"))
	_choice(list, "ControlsButton", "Controls", _open_controls)
	_choice(list, "TitleButton", "Main menu", _send.bind("title"))
	_choice(list, "QuitButton", "Quit game", _send.bind("quit"))
	_focus()

func open_works_settings(settings: Dictionary) -> void:
	_settings(null, settings, true)
	_note("Low graphics applies the next time you enter an area.", "GraphicsNote")

func _settings(j: Journey, settings: Dictionary, motion: bool) -> void:
	_card(j, "settings", 0, "PAUSED", "Settings")
	var panel := SettingsPanel.new(motion)
	_body.add_child(panel)
	panel.update_settings(settings)
	panel.action.connect(_send)
	var done := _choice(_list(), "BackButton", "Back", back)
	panel.link_back(done)
	panel.first().grab_focus()

func _stat(parent: Control, value: String, caption: String, id := "") -> Label:
	var plate := PanelContainer.new()
	plate.theme_type_variation = "StatPlate"
	plate.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(plate)
	var column := VBoxContainer.new()
	plate.add_child(column)
	var figure := _label(column, value, "Stat")
	figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if id:
		figure.name = id
	_label(column, caption, "StatCaption").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return figure

# Actual cumulative pickup counts at the ends of the recorder bins.
# Unknown legacy time stays outside the trace.
class DeskGraph extends Pace.Graph:
	const INSET := 7.0
	var series := PackedVector2Array()
	var measured := 0
	var dots := PackedVector2Array()
	var sampled := false
	## Fraction of the active-time axis drawn. 1 is the approved still frame.
	var reveal := 1.0
	var average_rate := 0.0
	var peak_rate := 0.0

	func set_progress(x: float) -> void:
		reveal = x
		if x >= 1.0:
			average_rate = _average
			peak_rate = _peak
		else:
			var rates := Reveal.rates_until(_data, x)
			average_rate = rates.x
			peak_rate = rates.y
		queue_redraw()

	func setup(pace) -> void:
		super.setup(pace)
		set_progress(1.0)
		series.clear()
		dots.clear()
		sampled = false
		var record: Dictionary = pace.snapshot()
		measured = record.removed - record.baseline
		if record.usec <= 0 or record.counts.is_empty():
			return
		var width := Pace._width_for(record.usec)
		var sum := 0
		series.append(Vector2.ZERO)
		for i in record.counts.size():
			sum += int(record.counts[i])
			var elapsed := mini((i + 1) * width, record.usec)
			series.append(Vector2(float(elapsed) / record.usec, float(sum) / maxi(measured, 1)))

		# Only x is recorded for each Q. Interpolate y on the plotted
		# cumulative line, never invent casts, historical runs or totals.
		var index := 1
		for stamp in pace.shock_times():
			var x := float(stamp) / float(record.usec)
			while index < series.size()-1 and series[index].x < x:
				index += 1
			var start := series[index-1]
			var end := series[index]
			var weight := clampf(inverse_lerp(start.x,end.x,x),0,1) if end.x > start.x else 1.0
			dots.append(Vector2(x,lerpf(start.y,end.y,weight)))
		sampled = pace.shock_uses > dots.size()

	## Keep the count in a fixed row above the plot. At the top of a steep
	## curve a label following the dot can collide with the legend and line.
	func pickup_heading() -> String:
		return "Pickups over time   ·   %s" % Kit.count(pen_count())

	func _plot_x(fraction: float) -> float:
		return lerpf(INSET, size.x - INSET, fraction)

	func pen_count() -> int:
		if reveal >= 1.0:
			return measured
		return mini(measured, floori(Reveal.value_at(series, reveal) * measured + 0.0001))

	func _axis(seconds: float) -> String:
		if seconds < 1.0:
			return "<1s" if seconds > 0 else "0"
		return "%d:%02d" % [floori(seconds/60),int(seconds)%60]

	func _draw() -> void:
		if series.is_empty():
			super._draw()
			return
		var font := get_theme_font("font", "HudNumber")
		draw_string(font, Vector2(0,16), pickup_heading(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Kit.IVORY)
		draw_string(font, Vector2(0,16), "Avg  %s pieces/s" % _rate(average_rate),
			HORIZONTAL_ALIGNMENT_RIGHT, size.x, 15, Kit.TEAL_LIGHT)
		if not dots.is_empty():
			var text := "Shockwaves · sampled" if sampled else "Shockwaves"
			var w := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
			draw_circle(Vector2((size.x-w)/2-10,11),4,Kit.CORAL)
			draw_string(font,Vector2((size.x-w)/2,16),text,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Kit.IVORY)
		var bottom := size.y - 27
		var height := bottom - 34
		for i in 5:
			var y := bottom - height * i / 4
			draw_line(Vector2(INSET,y), Vector2(size.x-INSET,y), Color(Kit.STEEL,0.26))
		var line := PackedVector2Array()
		for point in Reveal.clip(series, reveal):
			var pos := Vector2(_plot_x(point.x), bottom - point.y * height)
			if not line.is_empty() and pos.x > line[-1].x and pos.y < bottom:
				var polygon := PackedVector2Array([line[-1],pos,Vector2(pos.x,bottom)])
				if line[-1].y < bottom:
					polygon.append(Vector2(line[-1].x,bottom))
				draw_colored_polygon(polygon, Color(Kit.TEAL_LIGHT,0.14))
			line.append(pos)
		# On the opening frame only the pen exists. A polyline needs a segment.
		if line.size() >= 2:
			draw_polyline(line, Kit.TEAL_LIGHT, 2.5, true)
		for point in dots:
			if point.x > reveal:
				break
			var pos := Vector2(_plot_x(point.x), bottom - point.y * height)
			draw_circle(pos,5,Kit.GRAPHITE_DEEP,true,-1,true)
			draw_circle(pos,3.5,Kit.CORAL,true,-1,true)
		if reveal < 1.0 and not line.is_empty():
			draw_circle(line[-1],6,Kit.GRAPHITE_DEEP,true,-1,true)
			draw_circle(line[-1],4,Kit.IVORY,true,-1,true)
		var middle := Vector2(size.x/2,bottom)
		draw_line(middle,middle+Vector2(0,6),Kit.STEEL,1.5)
		draw_string(font, Vector2(INSET, bottom + 20), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Kit.STEEL_LIGHT)
		draw_string(font, Vector2(0, bottom + 20), _axis(_seconds/2), HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Kit.STEEL_LIGHT)
		draw_string(font, Vector2(0, bottom + 20), _axis(_seconds), HORIZONTAL_ALIGNMENT_RIGHT, size.x-INSET, 14, Kit.IVORY)

func _has_games(j: Journey, room := -1) -> bool:
	# Older saves keep their original halls, without mapped walk-up points.
	if room < 0:
		room = j.current
	return j.collection and j.rooms.get(str(room),{}).has("map") \
			and (room in Journey.Activities.DIRECT or Journey.Activities.PARTS.has(room))

func open_door(j: Journey, target: int) -> void:
	var allowed := j.can_travel(target)
	var total: int = j.TOTALS[j.current]
	var n := j.removed()
	var pace := j.pace()
	var destination := j.title(target)
	var progress := "CLEARED" if j.can_leave() else "%s / %s PIECES" % [Kit.count(n),Kit.count(total)]
	var source := "%s   ·   %s" % [j.title(j.current).to_upper(),progress]
	_card(j, "door", 840, source, ("On to " if allowed else "Door to ") + destination)
	var graph := DeskGraph.new()
	graph.name = "PaceGraph"
	graph.custom_minimum_size.y = 190
	graph.setup(pace)
	_body.add_child(graph)
	var row := _row()
	var timed := pace.seconds > 0
	var figures := {}
	figures.time = _stat(row, graph._axis(pace.seconds) if timed else "—", "TIMED PLAY" if pace.baseline else "ACTIVE TIME", "ReportTime")
	var paid := "—" if pace.stats_partial and not pace.cash_paid else ("+" if pace.cash_paid else "")+Kit.money(pace.cash_paid)
	figures.paid = _stat(row, paid, "BAG SALES", "ReportPaid")
	var shock := Controls.token(j.kit.belt.key_label("shock"))
	figures.shocks = _stat(row, "—" if pace.stats_partial and not pace.shock_uses else Kit.count(pace.shock_uses), (shock+" SHOCKWAVES").strip_edges(), "ReportShocks")
	if j.current == 2:
		var mask := int(j.rooms.get("2",{}).get("gallery_mask",0))
		var hung := (mask&1)+((mask>>1)&1)+((mask>>2)&1)
		figures.still = _stat(row, "%d / 3" % hung, "PORTRAITS HUNG", "ReportPortraits")
	else:
		figures.peak = _stat(row, graph._rate(pace.peak()) if timed else "—", "PEAK PIECES/S", "ReportPeak")
	if pace.baseline > 0:
		_label(_body, "%s earlier pieces have no recorded time." % Kit.count(pace.baseline), "MutedDark")
	if pace.stats_partial:
		_label(_body, "Bag sales and Shockwaves show only activity recorded since tracking began.", "MutedDark")
	elif allowed and target==j.next_room() and j.current<=2 and j.can_leave() and pace.baseline==0 \
			and pace.shock_uses==0 and j.kit.level("shock")==0:
		var key_hint := " with "+shock if not shock.is_empty() else ""
		_label(_body, "Shockwave clears a patch of paper%s. Find it in the shop under Skills."%key_hint, "MutedDark").name = "ShockTip"
	if not allowed:
		var reason := "Clear every scrap to open this door."
		if j.blocked:
			reason = "Progress is unavailable. Return to the main menu."
		elif j.collection and target == Journey.Identity.END and j.completed:
			reason = "Journey complete. Return to the Lobby or keep exploring."
		elif j.collection and target == Journey.Identity.END and j.can_leave():
			reason = "Clear Midnight Express before finishing the journey."
		elif j.collection and target == Journey.Identity.predecessor(j.current):
			reason = "This room is still locked. Return to the Lobby to choose an open room."
		elif j.collection and j.current == Journey.Activities.ORBIT and j.can_leave():
			reason = "Clear Ember Foundry to open the way to Tidal Observatory."
		elif j.current == 2 and n == total:
			reason = "Place all three paintings to open this door."
		_label(_body, reason)
	var footer := _row()
	var stay := _button(footer, "BackButton", "Stay here", back)
	stay.size_flags_horizontal = SIZE_SHRINK_BEGIN
	stay.custom_minimum_size.x = 202
	# Offer an optional detour without stealing focus from Continue.
	if _has_games(j) and j.can_leave() and target==j.next_room():
		var bits := Journey.Activities.bits(j.current,j.rooms.get(str(j.current),{}))
		var wins := Journey.Activities.count_done(bits)
		var prize := j.current==Journey.Activities.EXPRESS and bits==Journey.Activities.ALL
		if wins<3 or prize:
			var label := "Find the prize" if prize else "Find games   ·   %d/3 won" % wins
			var guide := _button(footer,"FindGameButton",label,_send.bind("find_game"))
			guide.accessibility_description = "Stay here and follow the arrow. Press %s to change or stop the guide." % Controls.label(KEY_J)
	_button(footer, "TravelButton", "Finish journey" if target == Journey.Identity.END else "Continue",
		_send.bind("travel", target), true, allowed)
	_start_report(j, graph, pace, figures, source, ("On to " if allowed else "Door to ") + destination)
	_focus("TravelButton")

# The report opens with every control live: Continue and Stay here never wait.
# Only the curve and four figures are revealed, together, over Reveal.DURATION.
func _start_report(j: Journey, graph: DeskGraph, pace: Pace, figures: Dictionary, source: String, heading: String) -> void:
	_report_graph = graph
	_report_pace = pace
	_report_figures.clear()
	var summary := PackedStringArray(["%s %s" % [j.title(j.current), source.get_slice("   ·   ", 1).to_lower()], heading])
	if graph.measured > 0 and not graph.series.is_empty():
		summary.append("%s pickups over %s" % [Kit.count(graph.measured), figures.time.text])
	for key: String in ["time","paid","shocks","peak","still"]:
		if not figures.has(key):
			continue
		var label: Label = figures[key]
		var caption := (label.get_parent().get_child(1) as Label).text
		var final := label.text
		summary.append("%s %s" % [caption.capitalize(), final])
		# Screen readers get the settled figure even while the glyphs count.
		label.accessibility_name = "%s %s" % [caption.capitalize(), final]
		if final != "—" and key != "still":
			_report_figures.append({"label": label, "final": final, "kind": key})
	# One polite announcement of the finished report, never per frame.
	graph.accessibility_name = ". ".join(summary)
	graph.set(&"accessibility_live", 1)
	# The same reading again (Stay here, then the door again) appears at once.
	var reading := [j.current, pace.removed, pace.seconds, pace.cash_paid, pace.shock_uses]
	var instant := reading == _last_report_key or graph.series.is_empty() \
			or Reveal.prefers_instant(j.hotel.settings)
	_last_report_key = reading
	_reveal = Reveal.new(instant)
	_apply_report()
	set_process(not _reveal.done())

func report_playing() -> bool:
	return visible and page == "door" and _reveal != null and not _reveal.done()

## Settle the report on its exact final figures now.
func finish_report() -> void:
	if _reveal == null:
		return
	_reveal.finish()
	_apply_report()
	set_process(false)

func _apply_report() -> void:
	if _reveal == null or _report_graph == null:
		return
	var x := _reveal.head()
	_report_graph.set_progress(x)
	for figure in _report_figures:
		var label: Label = figure.label
		label.text = figure.final if x >= 1.0 else _figure_at(figure.kind, x)

## Elapsed time and Q follow the pen. Both rates use completed intervals.
## Untimed bag sales follow the plotted pickup count. Each ends at the stored total.
func _figure_at(kind: String, x: float) -> String:
	var graph := _report_graph
	var pace := _report_pace
	match kind:
		"time":
			return graph._axis(pace.seconds * x)
		"paid":
			var shown := Reveal.sales_at(pace.cash_paid, graph.pen_count(), graph.measured, x)
			return ("+" if pace.cash_paid else "") + Kit.money(shown)
		"shocks":
			return Kit.count(Reveal.shocks_until(graph.dots, pace.shock_uses, x))
		"peak":
			return graph._rate(graph.peak_rate)
	return ""

func _process(delta: float) -> void:
	if not report_playing():
		set_process(false)
		return
	_reveal.step(delta)
	_apply_report()
	if _reveal.done():
		set_process(false)

# Any key, pad button, click or touch settles the reveal and is never
# consumed: Continue, Stay here, Esc and focus moves act on the same press.
# The door itself is E; accepting the report stays a separate deliberate input.
func _input(event: InputEvent) -> void:
	if report_playing() and event.is_pressed() and not event.is_echo() and (event is InputEventKey
			or event is InputEventJoypadButton or event is InputEventMouseButton or event is InputEventScreenTouch):
		finish_report()
