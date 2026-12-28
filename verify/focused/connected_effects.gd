extends SceneTree
## One synthetic wallet, a primed hotel Q and staged hotel clears. The real kit,
## menus, held input, pickups, clock, effects and cold Resume run in main scenes.
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("connected-effects")
var cues: Array[StringName] = []
var finished_route := false


func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) or not path.is_absolute_path() \
			or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	if _hotel() and await _arrive("res://game/scale/grand_tour.tscn"):
		await _hall()
	t.check(finished_route,"completed both sides of the connected route")
	_mouse(false)
	if current_scene:
		current_scene.process_mode = Node.PROCESS_MODE_DISABLED
		for player: AudioStreamPlayer in current_scene.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		current_scene.queue_free()
	await process_frame
	await Fixture.drain_audio(self, 0.5)
	t.finish(self)


func _arrive(path: String) -> bool:
	for i in 24:
		await process_frame
		if current_scene and current_scene.scene_file_path==path:
			return true
	return t.check(false,"scene never reached "+path)


func _edge(code: Key, down := true, echo := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	ev.echo = echo
	current_scene._input(ev)


func _tap(code: Key) -> void:
	_edge(code)
	_edge(code,false)


func _mouse(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _choose(parent: Node, id: String) -> bool:
	var button := parent.find_child(id,true,false) as Button if parent else null
	if not t.check(button and button.is_visible_in_tree() and not button.disabled,"Front Desk "+id):
		return false
	button.grab_focus()
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		root.push_input(event,true)
	return true


func _scan(camera: Camera3D, tag: String) -> void:
	var g = current_scene
	var pose := camera.global_transform
	var count: int = g.journey.kit.count
	var belt: Dictionary = g.journey.kit.belt.snapshot()
	_tap(KEY_F)
	t.check(g.scan.visible and g.scan.multimesh.visible_instance_count>0 and camera.global_transform.is_equal_approx(pose),tag+" marks real paper without rotating the camera")
	for i in 79:
		g._physics_process(0.1)
	t.check(g.scan.visible and g.scan.multimesh.visible_instance_count>0,tag+" still active after 7.9 s")
	g._physics_process(0.11)
	t.check(not g.scan.visible and g.scan.multimesh.visible_instance_count==0 and g.journey.kit.count==count
			and camera.global_basis.is_equal_approx(pose.basis) and g.journey.kit.belt.snapshot()==belt,
			tag+" expires after 8 s without pickups, charges or steering")


func _bursts(g) -> void:
	var k = g.journey.kit
	var bag: int = k.count
	var limit: int = k.power()
	var before := cues.count(&"shop_upgrade")
	var c_before := cues.count(&"overdrive")
	var x_before := cues.count(&"magnet")
	var is_hotel: bool = g.journey.current<2
	var radius: float = g.ledger.radius() if is_hotel else g._brush_radius(false)
	_tap(KEY_C)
	_tap(KEY_X)
	g._physics_process(0.1)
	var active: Dictionary = k.belt.snapshot()
	for key in [KEY_C,KEY_X]:
		_edge(key,true,true)
		_tap(key)
	t.check(k.count==bag and k.belt.snapshot()==active and k.belt.pull_limit(limit)>limit
			and is_equal_approx(k.belt.radius_bonus(),0.6),"C and X work once with no refresh or free paper")
	var expanded: float = g.ledger.radius() if is_hotel else g._brush_radius(false)
	t.check(is_equal_approx(expanded-radius,0.6),"X grows the live brush by exactly 60 cm")
	t.check(cues.count(&"shop_upgrade")==before and cues.count(&"overdrive")==c_before+1
			and cues.count(&"magnet")==x_before+1,"one distinct sound per accepted activation")
	var slots_audio: Dictionary = g.sound.machine_bank.voices
	t.check(slots_audio.has(&"overdrive") and slots_audio.has(&"magnet")
			and slots_audio[&"overdrive"].playing and slots_audio[&"magnet"].playing,
			"simultaneous boosts keep both attacks")
	g.pages.bar._process(0.06)
	var slots: Array = g.pages.bar._state
	t.check(g.pages.bar.is_visible_in_tree() and slots.size()==3 and slots[1].active and slots[2].active
			and slots[1].fraction<1 and slots[2].fraction>0,"live strip shows both partially used bursts")
	_tap(KEY_ESCAPE)
	var pause: Dictionary = k.belt.snapshot()
	g._physics_process(0.25)
	_tap(KEY_C)
	_tap(KEY_X)
	_tap(KEY_Q)
	t.check(g.pages.mode=="pause" and k.belt.snapshot()==pause and k.count==bag,"pause locks inputs and timer")
	_tap(KEY_ESCAPE)


func _cross(h) -> bool:
	var l = h.ledger
	var field = l.fields[l.room]
	if l.room==1:
		l.remote = true
		l.relic = true
		l.fan_on()
		l.ending = true
	var cleared := PackedByteArray()
	cleared.resize(field.points.size())
	field.restore(cleared)
	l.reward_clear()
	h.update_signs()
	var door = h.venue.doors.forward
	var at: Vector2 = door.approach()
	l.position = Vector3(at.x,0,at.y)
	l.yaw = door.rotation.y
	l.pitch = 0
	h.update_pose()
	_tap(KEY_E)
	return t.check(h.pages.mode=="door","staged full mask offers travel") and _choose(h.pages.menus,"TravelButton")


func _aim_back_row(h) -> int:
	var l = h.ledger
	var field = l.fields[0]
	for id in field.points.size():
		var point: Vector2 = field.points[id]
		if not field.alive[id] or point.y >= -7.0 or h.venue.furniture_at(point + Vector2.DOWN * 1.6, h.PLAYER_RADIUS):
			continue
		l.position = Vector3(point.x, 0, point.y + 1.6)
		l.yaw = 0
		l.pitch = -atan2(1.64, 1.6)
		h.update_pose()
		if h.floor_aim().distance_to(point) < 0.12:
			return id
	return -1


# Stage a single unobstructed scrap near the back wall. Exercise the actual
# floor ray while LMB is held, then repeat Q on an already cleared room.
func _last_scrap(h) -> void:
	var l = h.ledger
	var field = l.fields[0]
	var k = h.journey.kit
	var cast = h.hotel_cast
	var id := _aim_back_row(h)
	if not t.check(id>=0,"found real scrap near back wall"):
		return
	var mask := PackedByteArray()
	mask.resize(field.points.size())
	mask[id] = 1
	field.restore(mask)
	# The staged floor already counts as swept, like a save opened here.
	h.lobby.restore()
	h.rebuild_paper()
	var stance: Vector3 = l.position
	l.position = Vector3(-3,0,4.5)
	h.update_pose()
	h._physics_process(0.65)
	k.belt.grant_shock()
	var aim: Vector2 = h.floor_aim()
	_tap(KEY_Q)
	t.check(aim.is_finite() and k.belt.ready("shock") and field.left==1 and not cast.iris.visible
			and not cast.synth.ability.playing,"aiming at distant bare floor produces no strike")
	l.position = stance
	h.update_pose()
	var volume: float = l.settings.volume
	h._menu_action("volume",0.0)
	var cabinet = h.wall
	h._menu_action("low_graphics",true)
	t.check(is_instance_valid(cabinet) and h.wall==cabinet and cabinet._low,
			"Low reaches the live Lobby cabinet")
	var cash: int = k.cash
	var count: int = k.count
	_mouse(true)
	_tap(KEY_Q)
	h._physics_process(0.016)
	_mouse(false)
	_tap(KEY_Q)
	t.check(k.cash==cash+150 and k.count==count+1 and field.left==0 and h.notice.begins_with("Room clear"),
			"last Q with held LMB gives one reward and preserves room clear on repeat")
	t.check(cast.iris.visible and cast.iris.mat.get_shader_parameter("reduced") and not cast.synth.ability.playing
			and cast.iris.global_position.y-absf(cast.iris.global_basis.y.y)*0.5>=0.0349,
			"muted Low cast stays above tiles at the wall")
	for i in 48:
		h._process(1.0/60.0)
		h._physics_process(1.0/60.0)
	t.check(not cast.iris.visible and not h.tool_animation.suction_active,"ring and suction settle on release")
	h._menu_action("volume",volume)
	h._menu_action("low_graphics",false)
	t.check(is_instance_valid(cabinet) and h.wall==cabinet and not cabinet._low,
			"Normal restores the same Lobby cabinet")


func _hotel() -> bool:
	var h = current_scene
	if not _choose(h.ui,"StartButton"):
		return false
	var k = h.journey.kit
	k.cash = 6000
	h.sound.cue_dispatched.connect(func(id): cues.append(id))
	for key in [KEY_F,KEY_C,KEY_X,KEY_Q]:
		_tap(key)
	t.check(not h.near_station() and not h.scan.visible and not k.belt.charge and not k.count
			and not k.belt.slot("magnet").active and not k.belt.slot("overdrive").active,"hotel remote, all abilities locked")
	_tap(KEY_B)
	var shop = h.pages.shop
	if not _choose(shop,"Buy_vacuum") or not _choose(shop,"AbilitiesTab") or not _choose(shop,"Buy_find"):
		return false
	_tap(KEY_B)
	h._process(0.06)
	t.check(k.cash==5847 and k.level("find")==1 and not h.pages.bar.is_visible_in_tree(),"Find costs $45 without opening any ability slot")
	_scan(h.camera,"Hotel Find")
	_tap(KEY_B)
	if not _choose(shop,"AbilitiesTab"):
		return false
	for id in ["shock","overdrive","magnet"]:
		if not _choose(shop,"Buy_"+id):
			return false
	t.check(k.cash==5337 and h.pages.mode=="shop","same open shop buys three abilities for $510")
	_tap(KEY_B)
	# Prime one shot here only. In the Ballroom all Q power comes from held suction.
	if not t.check(k.belt.grant_shock(),"prime the hotel shot"):
		return false
	h.ledger.pitch = 0.15
	h.update_pose()
	_tap(KEY_Q)
	var cast = h.hotel_cast
	t.check(k.belt.ready("shock") and not k.count and not cast.iris.visible
			and not cast.synth.ability.playing and h.sound._dip.gain == 1.0 and h.sound._kick == 0.0,
			"hotel sky miss retains charge and produces no blast")
	_mouse(true)
	h._physics_process(1.0 / 60.0)
	t.check(h.sound._held and k.count == 0 and h.sound._pressure == 0.0, "stock motor idles on dry hold")
	h.ledger.position = Vector3(-3,0,4.5)
	h.ledger.yaw = 0
	h.ledger.pitch = -0.82
	h.update_pose()
	var before := cues.count(&"shop_upgrade")
	var aim: Vector2 = h.floor_aim()
	_tap(KEY_Q)
	var picked: int = k.count
	t.check(h.sound._machine == 0 and is_equal_approx(h.sound._pressure, sqrt(float(picked) / 72.0))
			and h.sound._kick == 1.0, "stock intake uses the confirmed Q load and tier I limit")
	h.sound._process(0.056)
	t.check(is_equal_approx(h.sound._dip.gain, 0.32), "stock pressure makes room for Shockwave at 56 ms")
	_mouse(false)
	t.check(picked>0 and picked<=72 and not k.belt.charge and h.tool_animation.sweep_time>0
			and cues.count(&"shop_upgrade")==before and cast.synth.ability.playing
			and cast.synth.ability.stream==cast.synth.SHOCKS[1],"productive hotel Q swings tool and spends one charge with tier I audio")
	var best := INF
	var anchor := Vector3.INF
	for flight in h.paper.flies:
		var point: Vector3 = flight.intake_origin
		var distance := Vector2(point.x,point.z).distance_squared_to(aim)
		if distance < best:
			best = distance
			anchor = point
	t.check(anchor.is_finite() and cast.iris.global_position.is_equal_approx(anchor.lerp(h.camera.global_position,0.18))
			and cast.iris.visible and cast.iris.mat.get_shader_parameter("tier")==1,"iris centers on closest committed flight")
	var peak: float = cast.synth.ability.volume_db
	h._menu_action("volume",h.ledger.settings.volume*0.5)
	t.check(absf(peak-cast.synth.ability.volume_db-6.0206)<0.01,"half master gain drops active blast by 6 dB")
	h._menu_action("volume",h.ledger.settings.volume*2.0)
	h._process(0.056)
	_edge(KEY_Q,true,true)
	_tap(KEY_Q)
	t.check(k.count==picked and not k.belt.charge and is_equal_approx(cast.iris.age,0.056)
			and h.tool_animation.suction_active,"held key and repeated press leave first strike intact")
	_tap(KEY_ESCAPE)
	t.check(not cast.iris.visible and not cast.synth.ability.playing,"pause stops strike and sound")
	_tap(KEY_ESCAPE)
	t.check(not cast.iris.visible and not cast.synth.ability.playing,"resume does not replay Q")
	# Isolate one ordinary intake on a surviving scrap far from the Q cut.
	if not t.check(_aim_back_row(h) >= 0, "ordinary aim is clear of the earlier Q cut"):
		return false
	h._physics_process(0.65)
	_mouse(true)
	h._physics_process(1.0 / 60.0)
	var ordinary: int = k.count - picked
	t.check(ordinary > 0 and ordinary <= 6 and h.sound._held and h.sound._kick == 0.0
			and is_equal_approx(h.sound._pressure, sqrt(float(ordinary) / 6.0)),
			"stock ordinary pickup follows actual intake over six without a Q transient")
	_mouse(false)
	h._physics_process(1.0 / 60.0)
	_last_scrap(h)
	_bursts(h)
	return _cross(h) and _cross(h)


func _hall() -> void:
	var g = current_scene
	var k = g.journey.kit
	if not t.check(g.playing and not g._near_station() and k.level("find")==1 and k.belt.slot("magnet").active
			and k.belt.slot("overdrive").active,"same Find and active C/X survive travel to Ballroom"):
		return
	t.check(g.sound._machine == 0 and g.sound._drive == g.sound.DRIVE[0] and g.sound._speed == 1.0,
			"same stock pressure profile on Ballroom entry")
	# Buy C II mid-use. The running C I timer must not be extended or refreshed.
	var saved: Dictionary = k.belt.snapshot()
	_tap(KEY_B)
	var shop = g.pages.shop
	if not _choose(shop,"Buy_service") or not _choose(shop,"AbilitiesTab") or not _choose(shop,"Buy_overdrive"):
		return
	t.check(k.level("overdrive")==2 and k.belt.snapshot()==saved and saved.fired.overdrive==1,"mid-burst upgrade keeps activated tier")
	if not t.check(shop.fact("shock").detail.begins_with("7,800 › 10,400 pieces"),"Shockwave row previews tier II on Motor III"):
		return
	if not _choose(shop,"Buy_shock"):
		return
	t.check(k.level("shock")==2 and shop.fact("shock").detail.begins_with("10,400"),"tier II cap becomes the live shot after purchase")
	_tap(KEY_B)
	for i in 46:
		g._physics_process(0.1)
	g.pages.bar._process(0.06)
	var slots: Array = g.pages.bar._state
	t.check(slots.size()==3 and not slots[1].active and not slots[2].active and slots[1].seconds>0
			and slots[2].fraction>0 and is_zero_approx(k.belt.radius_bonus()),"active effects end and strip counts up in recovery")
	var left: float = k.belt.slot("overdrive").seconds
	var cash: int = k.cash
	_tap(KEY_ESCAPE)
	if not _choose(g.pages.menus,"TitleButton") or not await _arrive("res://main.tscn"):
		return
	if not _choose(current_scene.ui,"ResumeButton") or not await _arrive("res://game/scale/grand_tour.tscn"):
		return
	g = current_scene
	g.sound.cue_dispatched.connect(func(id): cues.append(id))
	k = g.journey.kit
	var after: float = k.belt.slot("overdrive").seconds
	t.check(after>0 and after<=left and left-after<1 and k.level("overdrive")==2 and k.cash==cash,"cold resume keeps cooldown and purchases")
	_tap(KEY_X)
	_tap(KEY_C)
	t.check(not k.belt.slot("magnet").active and not k.belt.slot("overdrive").active,"cooldown still denies use after cold resume")
	for i in 200:
		g._physics_process(0.1)
	_scan(g.eye,"Ballroom Find")
	_bursts(g)
	# On dense paper a held tap with tier II C must use the actual enhanced limit.
	g.eye.position = Vector3(4,1.64+g.field.footing(Vector2(4,-2)),-2)
	g.eye.rotation = Vector3(-1.1,0,0)
	var first: int = k.count
	_mouse(true)
	g._physics_process(1.0/60)
	_mouse(false)
	t.check(k.count-first==1138 and k.belt.charge==1,"tier II C applies +75% of 650 to a real pull and charges once")
	for i in 60:
		g._physics_process(0.1)
	_wave(g)


func _wave(g) -> void:
	var k = g.journey.kit
	var start: int = k.count
	var live_start: int = g.field.live_count
	var earned: int = k.belt.charge
	var target := Vector2(2,1)
	g.eye.position = Vector3(2,1.64+g.field.footing(target),1)
	g.eye.rotation = Vector3(-1.1,0,0)
	_mouse(true)
	for i in 480:
		if k.belt.ready("shock"):
			break
		if i%48==0:
			g.eye.rotation.y += PI*0.25
		var previous: int = k.count
		g._physics_process(1.0/60)
		if k.count>previous:
			earned += 1
	_mouse(false)
	var held: int = k.count-start
	if not t.check(earned==28 and held==live_start-g.field.live_count and k.belt.ready("shock") and k.belt.charge==28,"held primary earned exactly one tier II charge"):
		return
	for i in 120:
		g._physics_process(1.0/60)
	t.check(k.count==start+held and not g.tool.suction_active and not g.chain,"release stops pickups and clears flow")
	g.eye.rotation.x = 0.2
	_tap(KEY_Q)
	t.check(k.belt.ready("shock") and not g.iris.visible,"miss spends no Q or impulse")
	var at := Vector2(-3,-3)
	g.eye.position = Vector3(at.x,1.64+g.field.footing(at),at.y)
	g.eye.rotation = Vector3(-1.1,0,0)
	var count: int = k.count
	var live: int = g.field.live_count
	_edge(KEY_Q)
	_edge(KEY_Q,true,true)
	_edge(KEY_Q,false)
	_tap(KEY_Q)
	t.check(g.cast.requested==10400 and g.cast.taken==10400 and k.count-count==10400 and live-g.field.live_count==10400,
			"dense Q matches the 10,400 preview once, with exact field and wallet movement")
	t.check(k.belt.charge==0 and g.pulse_time>0 and g.iris.visible and g.iris.mat.get_shader_parameter("tier")==2
			and g.void_synth.ability.stream==g.void_synth.SHOCKS[2] and g.void_synth.ability.playing,
			"tier II impulse and matching sound stream dispatched")
	for i in 60:
		g._physics_process(1.0/60)
	g.pages.bar._process(0.06)
	t.check(not g.iris.visible and not g.tool.suction_active and g.pages.bar._state[0].pulls_needed==28,"iris and nozzle settle, strip requests fresh pulls")
	finished_route = true
