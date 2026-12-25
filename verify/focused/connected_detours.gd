extends "res://verify/focused/connected_restart.gd"
## Field lots and approach poses are staged. Only gameplay E, Escape, Tab
## and Enter may activate a destination, use a drink, sell, donate or travel.
const Press = preload("res://game/campaign/winter_press.gd")
const Port = preload("res://game/scale/port_dispatch.gd")
const CARGO := 512345
var g
var arch_scrap := Vector2.INF
var mat := Vector2.INF
var last := Vector2.INF
var departures := 0

func _initialize() -> void:
	t = Fixture.new("connected-detours")
	path = Fixture.arg("save-dir")
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy" \
			or not path.is_absolute_path() or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		ship.free()
		quit(2)
		return
	_detours.call_deferred()

func _detours() -> void:
	root.size = Vector2i(1280,720)
	Input.use_accumulated_input = false
	if t.check(_winter_fixture(),"earn Hotel service, gallery and Winter checkpoint with three live scraps"):
		if t.check(await _winter(),"juice press route"):
			if t.check(await _ocean(),"optional east and west freight route"):
				t.check(await _again(),"second voyage without a second achievement")
	ship.free()
	if current_scene:
		current_scene.queue_free()
	await create_timer(0.4).timeout
	t.finish(self)

func _winter_fixture() -> bool:
	if not _open() or not j.begin() or not _hotel() or not _floor(2,false):
		return false
	var f := Field.new()
	if j.current != 3 or not f.setup(j.tour.total(),j.tour.seed_value(),{},true,true):
		return false
	# Keep a mat scrap, one at the arch landing and a final scrap beyond both.
	for c in f.CELLS:
		if not f.remaining[c]:
			continue
		var p := f.centers[c]
		var keep := 0
		if p.distance_to(Press.MAT) < 0.7 and not mat.is_finite():
			mat = p
			keep = 1
		elif p.distance_to(Vector2(4,5)) < 0.6 and not last.is_finite():
			last = p
			keep = 1
		elif p.distance_to(Vector2(-7.4,-5.4)) < 0.6 and not arch_scrap.is_finite():
			arch_scrap = p
			keep = 1
		f.remaining[c] = keep
	if not (mat.is_finite() and last.is_finite() and arch_scrap.is_finite()):
		return false
	f.live_count = 3
	while j.removed() < f.total-3:
		if not j.tour.collect(mini(j.kit.capacity(),f.total-3-j.removed())):
			return false
		j.tick(0.1)
		j.tour.unload()
	while j.kit.affordable("motor"):
		j.kit.buy("motor")
	return j.kit.capacity() >= CARGO and j.kit.buy("shock") and j.checkpoint(f.snapshot())

func _resume_venue() -> bool:
	if not await _title() or not await _choose(current_scene.ui,"ResumeButton") or not await _arrive(VENUE_SCENE):
		return false
	return _bind_venue()

func _bind_venue() -> bool:
	g = current_scene
	j = g.journey
	lifetime = j.milestone.lifetime
	if g.ship:
		g.ship.launched.connect(func(): departures += 1)
	return t.check(g.playing and not j.records.damaged and not g.save_failed, "playing in " + j.title(j.current))

func _counter_fit(label: String) -> bool:
	# Evaluate layout after container and focus changes on the 720p canvas.
	await process_frame
	await process_frame
	var port = g.pages.port
	var bounds := Rect2(Vector2.ZERO, Vector2(1280,720)).grow(1)
	var issues := []
	var controls := {}
	for node: Control in port.find_children("*","Control",true,false):
		if not node.is_visible_in_tree() or not (node is Label or node is Button or node is Slider):
			continue
		var rect := node.get_global_rect()
		if not bounds.encloses(rect):
			issues.append(str(node.name) + " outside")
		if node is Label or node is Button:
			var font := node.get_theme_font("font")
			var width := font.get_string_size(node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,node.get_theme_font_size("font_size")).x
			if width > rect.size.x + 1:
				issues.append("%s clipped" % node.name)
			# Manifest and goal share a row with opposite alignments.
			# Test ink width for labels, full hit areas for buttons/sliders.
			if node is Label:
				if node.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
					rect.position.x += rect.size.x-width
				elif node.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
					rect.position.x += (rect.size.x-width)*0.5
				rect.size.x = width
		for other in controls:
			if rect.intersects(controls[other]):
				issues.append("%s overlaps %s" % [node.name,other.name])
		controls[node] = rect
	return t.check(not controls.is_empty() and issues.is_empty() and not g.hud.visible,
		"%s 720p labels and controls, no gameplay HUD %s" % [label,issues])

func _at(p: Vector2, target: Vector3) -> void:
	g.eye.position = Vector3(p.x,1.64 + g.field.footing(p),p.y)
	g.eye.look_at(target)
	g._update_hud()

func _prompt(text: String) -> bool:
	var actual: String = g.hud._prompt_text
	return t.check(text in actual and g.link.prompt() == actual and not actual.begins_with("E   ") and not "G  " in actual and g.hud.prompt_panel.is_visible_in_tree(),
		"visible prompt '%s' matches action '%s'" % [actual,text])

func _through(forward: bool, room: int) -> bool:
	var door = g.doors.forward if forward else g.doors.back
	_at(door.approach(),door.position+Vector3.UP*1.6)
	if not _prompt("E  "+j.title(room)):
		return false
	await _tap(KEY_E)
	if not t.check(g.pages.mode == "door" and g.pages.target == room,"E presents report for "+j.title(room)):
		return false
	if not await _choose(g.pages.menus,"TravelButton"):
		return false
	for i in 30:
		await process_frame
		if current_scene and current_scene != g and current_scene.scene_file_path == VENUE_SCENE:
			return _bind_venue() and j.current == room
	return false

func _winter() -> bool:
	if not await _resume_venue() or j.current != 3:
		return false
	_at(mat + Vector2(0,1.4), Vector3(mat.x,0,mat.y))
	if not t.check(not g.press.opened and g.press.ready_mask == 3 and not g.doors.forward.unlocked
		and g._sweep(false) == 1, "last pad scrap blocks booth until a primary pull"):
		return false
	# Model the lift with the game's link rather than timing the renderer.
	for i in 90:
		g.link.tick(1.0/60)
	var jar: Vector2 = Press.JARS[0]
	_at(Press.MAT, Vector3(jar.x,1.2,jar.y))
	if not t.check(g.press.opened and g.press.blocks(Press.BOX.get_center()),"real lift and solid counter") or not _prompt("E  Leaf"):
		return false
	await _tap(KEY_E)
	if not t.check(g.press.active_jar == 0 and g.press.pulls_left == 12 and g.press.radius_bonus() == 0.6
		and g.press.spent_mask == 1 and not g.link.prompt().contains("Leaf"),"E starts one Leaf boost and removes its prompt"):
		return false
	await _tap(KEY_E)
	if not t.check(g.press.pulls_left == 12 and g.press.spent_mask == 1,"repeat E cannot claim the other drink"):
		return false
	var south: Vector2 = g.garden_pass.STOPS[1]
	_at(south+Vector2.UP,Vector3(south.x,1.6,south.y))
	await _tap(KEY_E)
	if not t.check(g.garden_pass.discovered and j.kit.belt.ready("shock")
			and g.notice.contains("Q charged") and g.notice_time>0,"first arch crossing announces the stored Q"):
		return false
	_at(arch_scrap+Vector2(0,1.5), Vector3(arch_scrap.x,0,arch_scrap.y))
	await _tap(KEY_Q)
	if not t.check(g.field.live_count==1 and not j.kit.belt.charge and g.press.pulls_left==12,
			"Q spends its charge, not a Leaf dose"):
		return false
	t.check(not (g.notice.contains("Q charged") and g.notice_time>0),
		"spent arch charge clears the ready announcement")
	# Pause writes the live field and the matching ability ledger. A direct
	# test-only scene change would instead reopen the last arch checkpoint.
	await _tap(KEY_ESCAPE)
	if not t.check(g.pages.mode=="pause" and not g.save_failed,"pause saves the spent charge"):
		return false
	if not await _resume_venue() or not t.check(g.garden_pass.discovered and not j.kit.belt.charge
		and g.press.opened and g.press.pulls_left == 12
		and g.press.active_jar == 0 and g.press.spent_mask == 1,"active drink and raised press survive cold Resume"):
		return false
	_at(last + Vector2(0,1.6),Vector3(last.x,0,last.y))
	if not t.check(g._sweep(false) == 1 and g.press.pulls_left == 11 and g.doors.forward.unlocked,
		"last productive primary spends exactly one dose and opens Ocean"):
		return false
	if not await _through(true,4) or not await _through(false,3):
		return false
	if not t.check(g.press.opened and g.press.spent_mask == 1 and g.press.pulls_left == 11
		and g.press.active_jar == 0 and not g.field.live_count,"return trip preserves Winter clear and dose count"):
		return false
	return await _through(true,4)

func _chute(side: int) -> bool:
	var stop: Vector2 = Port.STOPS[side]
	_at(stop + Vector2(-signf(stop.x)*1.6,0),g.port_dispatch.target(side))
	if not _prompt("E  Port Mail" if side else "E  Sell at chute"):
		return false
	await _tap(KEY_E)
	if side and not await _counter_fit("Port Mail"):
		return false
	return t.check(g.pages.mode == "freight" and not g.playing if side else g.playing and g.pages.mode.is_empty(),
		"E opens east counter only" if side else "E sells directly at west")

func _donate(partial: bool) -> bool:
	if not await _chute(1) or not await _choose(g.pages.port,"DonateCargo"):
		return false
	if not await _counter_fit("Donation"):
		return false
	var panel = g.pages.port
	var slider: HSlider = panel.find_child("DonationAmount",true,false)
	if not t.check(root.gui_get_focus_owner() == panel.find_child("CancelDonation",true,false)
		and slider.max_value == Ship.GOAL-j.donated, "confirmation defaults to Cancel and caps the donation"):
		return false
	if partial:
		await _tap(KEY_ESCAPE)
		if not t.check(j.donated == 0 and j.kit.count == CARGO and g.pages.mode == "freight","Escape cancels gift only"):
			return false
		if not await _choose(panel,"DonateCargo"):
			return false
		await _tap(KEY_TAB)
		await _tap(KEY_TAB)
		await _tap(KEY_LEFT)
		if not t.check(root.gui_get_focus_owner() == slider and slider.value == 499999,"keyboard stages one short of launch"):
			return false
	return await _choose(panel,"ConfirmDonation")

func _listen_to_ship() -> bool:
	# Animation time is stepped for deterministic event checks. Dummy audio
	# can prove stream choice and pause, not audible synchronization.
	var fx := g.ship.get_node("MailFoley") as AudioStreamPlayer
	if not t.check(fx and fx.bus==&"World" and fx.max_polyphony==1 and not fx.playing,
			"one idle berth voice before casting off"):
		return false
	var ferry: Ship = g.ship
	var volume: float = g.volume
	for clip in [g.MailFoley.CAST, g.MailFoley.PAPER]:
		t.check(clip.format==AudioStreamWAV.FORMAT_16_BITS and clip.mix_rate==24000
			and not clip.stereo and clip.loop_mode==AudioStreamWAV.LOOP_DISABLED, "unlooped PCM cue")
	ferry.tick(Ship.CAST_OFF+0.05-ferry._departure)
	t.check(fx.stream==g.MailFoley.CAST and fx.playing and fx.volume_linear>0.0 and not ferry._rope.visible,
			"whistle starts with released rope")
	var handle := fx.get_stream_playback()
	await _tap(KEY_B)
	var frozen := ferry._departure
	for i in 3:
		await process_frame
	t.check(g.pages.mode=="shop" and fx.stream_paused and ferry._departure==frozen,
			"Supply pause holds both whistle and departing hull")
	await _tap(KEY_ESCAPE)
	await process_frame
	t.check(not fx.stream_paused and fx.get_stream_playback()==handle,"same whistle resumes without restarting")
	ferry.tick(Ship.POP+0.1-ferry._departure)
	t.check(fx.stream==g.MailFoley.PAPER and fx.playing and ferry._burst.visible
			and fx.get_stream_playback()!=handle,"single World voice switches to paper at burst")
	g.volume = 0.0
	await process_frame
	await process_frame
	g.volume = volume
	await process_frame
	return t.check(not fx.playing and not fx.is_processing(),"mute discards the tail with no replay")

func _ocean() -> bool:
	cursor = 0
	if not _lot(g.field,20000) or not g.link.checkpoint() or not await _resume_venue():
		return false
	var before := j.kit.cash
	var due := j.kit.pending()
	if not await _chute(1) or not await _choose(g.pages.port,"SellCargo"):
		return false
	if not t.check(due > 0 and j.kit.cash == before+due and not j.kit.count and not j.donated
		and j.tour.claim_ticket.state == 2,"east sale pays once and sends the stamped claim without donating"):
		return false
	# Stage only bulk cleanup. Rebuild from the checkpoint before interacting
	# so the View, live counts, balance and gate all come from the same data.
	while g.field.live_count > CARGO:
		if not _lot(g.field,mini(g.field.live_count-CARGO,j.kit.capacity())):
			return false
		j.tour.unload()
	if not _lot(g.field,CARGO) or not g.link.checkpoint() or not await _resume_venue():
		return false
	if not t.check(j.can_leave() and j.kit.count == CARGO and not j.donated and not j.ship_award,
		"100% and travel unlocked with no donation"):
		return false
	if not await _through(true,5) or not await _through(false,4):
		return false
	before = j.kit.cash
	if not await _donate(true):
		return false
	if not t.check(g.playing and not departures and j.kit.cash == before and j.kit.count == CARGO-499999
		and j.donated == 499999 and not j.ship_award,"partial gift removes only selected cargo and pays zero"):
		return false
	if not await _resume_venue() or not t.check(j.donated == 499999 and g.ship.donated == j.donated
		and not j.ship_award and j.kit.cash == before and j.kit.count == CARGO-499999,"partial load survives reload"):
		return false
	if not await _donate(false):
		return false
	if not t.check(departures == 1 and g.ship._departure >= 0 and j.ship_award and Ship.ACHIEVEMENT in g.notice
		and j.donated == Ship.GOAL and j.kit.count == CARGO-Ship.GOAL and j.kit.cash == before,"last piece launches and earns one achievement, no cash"):
		return false
	if not await _listen_to_ship():
		return false
	if not await _resume_venue() or not await _chute(1):
		return false
	if g.ship.get_node("MailFoley").stream != null:
		return false
	if not t.check(g.pages.port.find_child("DonateCargo",true,false).disabled and g.ship._departure < 0
		and j.ship_award and j.donated == Ship.GOAL and departures == 1 and Ship.ACHIEVEMENT in g.pages.port.find_child("Award",true,false).text,
		"departure and achievement stay claimed on revisit without replay"):
		return false
	await _tap(KEY_ESCAPE)
	due = j.kit.pending()
	if not await _chute(0):
		return false
	await _tap(KEY_E)
	return t.check(g.link.prompt()=="Bag empty" and due > 0 and j.kit.cash == before+due and not j.kit.count and departures == 1
		and j.donated == Ship.GOAL and j.ship_award, "west sale pays remaining freight exactly once")

func _again() -> bool:
	# Start a real new run, then use the same staged floor lots
	# as the first journey. Leave Ocean unfinished so its objective is visible.
	await _tap(KEY_ESCAPE)
	if not await _new_run():
		return false
	j = current_scene.journey
	lifetime = j.milestone.lifetime
	if not t.check(j.current==0 and j.milestone.run==1 and j.ship_award and not j.donated,
			"restart retains lifetime achievement but opens an empty hold"):
		return false
	if not _hotel() or not _floor(2,false) or not _floor(3,false):
		return false
	var ocean := Field.new()
	cursor = 0
	if not ocean.setup(j.tour.total(),j.tour.seed_value(),{},true,true) or not _lot(ocean,CARGO) \
			or not j.checkpoint(ocean.snapshot()) or not await _resume_venue():
		return false
	var before := j.kit.cash
	if not await _donate(true):
		return false
	var partial := "Load the Mail Ship: it sails at 500k   ·   499.9k"
	if not t.check(departures==1 and j.ship_award and j.donated==499999 and j.kit.cash==before
			and g.notice=="Loaded 499,999 of 500,000   ·   No sale" and g.link.goal()==partial,
			"later donation shows partial load without replaying the lifetime award"):
		return false
	if not await _resume_venue() or not t.check(g.hud.objective_label.text==partial and j.kit.cash==before
			and j.ship_award and j.donated==499999 and j.kit.count==CARGO-499999 and departures==1,
			"partial HUD and unpaid cargo restored on second run"):
		return false
	if not await _donate(false):
		return false
	if not t.check(departures==2 and g.ship._departure>=0 and j.ship_award and j.donated==Ship.GOAL
			and g.notice=="Shipment complete   ·   Ship departing" and g.link.goal()!=partial
			and j.kit.cash==before and j.kit.count==CARGO-Ship.GOAL and j.tour.claim_ticket.stamped(),
			"new ship departs with its own announcement, no money or mail claim"):
		return false
	if not await _resume_venue() or not await _chute(1):
		return false
	return t.check(g.pages.port.find_child("DonateCargo",true,false).disabled and g.ship._departure<0
			and not j.contribute(g.ship,1) and departures==2 and j.ship_award and j.kit.cash==before
			and j.kit.count==CARGO-Ship.GOAL and j.tour.claim_ticket.stamped(),
			"repeated claim refused after second voyage and cold reload")
