extends SceneTree
## Exercise the optional rooms in memory. No live profiles or input devices.
const Fixture = preload("res://verify/focused/fixture.gd")
const Records = preload("res://game/campaign/activity_record.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Passage = preload("res://game/scale/service_passage.gd")
const Host = preload("res://game/scale/activities/venue_arcade.gd")
const Signs = preload("res://game/scale/activities/venue_signs.gd")
const Controls = preload("res://game/controls.gd")
const Express = preload("res://game/scale/activities/express/arcade.gd")
const Tidal = preload("res://game/scale/activities/tidal/arcade.gd")
var t := Fixture.new("collection-activities")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	_validation()
	_landmark_visibility()
	_presence()
	for room: int in Records.PARTS:
		_passage(room,false)
		_passage(room,true)
	for room in [Records.OCEAN,Records.NEON]:
		_boards(room)
	_scope_controls()
	t.finish(self)


# Feed the actual window input map and relay its canonical events to a cabinet.
class Cabinet extends Node:
	var attempt
	var left := false

	func _input(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventMouseButton:
			if attempt.handle(event):
				left = true

	func tap(code: int, pad := false) -> void:
		for down in [true, false]:
			var event: InputEvent
			if pad:
				event = InputEventJoypadButton.new()
				event.device = 12
				event.button_index = code as JoyButton
				event.pressed = down
			else:
				event = Controls.make(code, down)
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		attempt.advance(0.0)


# Capture the actual picture sent to the renderer, including the case number
# drawn by the scope. Headless Godot never calls Control._draw().
class SuitcaseScreen extends "res://game/scale/activities/express/scope.gd":
	var picture := []

	func cue() -> Array:
		picture.clear()
		_cue(650.0)
		return picture

	func _case_tag(_at: Vector2, said: String, _first: bool) -> void:
		picture.append("#" + said)

	func _deco_press(_mid: Vector2, words: String, _lit: bool, _wide: float) -> void:
		picture.append(words)

	func deco_cue(parts: Array, _color: Color, _above: float, wide := 230.0, _verdict := 0, _mid := -1.0) -> Rect2:
		if deco_parts_w(parts) > wide:
			picture.append("overflow")
		for part: Array in parts:
			match part[0]:
				"draw", "key": deco_parts([part], Vector2.ZERO)
				"text": picture.append(part[1])
		return Rect2()


func _scope_controls() -> void:
	Controls.install(self, "arcade")
	for kind in [Express, Tidal]:
		for site in 3:
			var cabinet := Cabinet.new()
			root.add_child(cabinet)
			var attempt = kind.new()
			cabinet.attempt = attempt
			cabinet.add_child(attempt)
			if kind == Express and site == 1:
				attempt.screen.free()
				attempt.screen = SuitcaseScreen.new()
			attempt.setup(site, false, true, true)
			if kind == Express and site == 1:
				_suitcase(cabinet, attempt.screen)
			else:
				_scope_labels(cabinet, kind == Tidal, site)
			cabinet.free()
			Controls.use({})
	Controls.scope = "rooms"


func _suitcase(cabinet: Cabinet, screen: SuitcaseScreen) -> void:
	var game = cabinet.attempt.game
	Controls.use({"attack":KEY_F11, "skip":KEY_F9, "right":KEY_F8})
	cabinet.tap(KEY_F12)
	t.check([["F9"], "Select"] in screen.deco_parse(screen._action) and "Drag" not in screen.accessibility_name
			and "F9" in screen.cue() and "F8" in screen.cue() and screen.Pictures.cards(1)[0][1] == "Slide them aside",
			"without left-button pickup the tutorial, hint and strip teach keyboard sliding")
	cabinet.tap(KEY_F9)
	cabinet.tap(KEY_F9)
	cabinet.tap(KEY_F8)
	t.check(game.selected_trunk == 2 and game.moves == 1, "the advertised keys select and slide Navy Steamer")
	cabinet.tap(Controls.RMB)
	t.check(game.moves == 0, "a right click undoes the slide")
	cabinet.tap(KEY_R)
	Controls.use({})
	cabinet.tap(KEY_D)
	t.check("Emerald Wardrobe" in screen.accessibility_name and "Press 2" in screen.accessibility_name
			and screen.cue() == ["2"], "the blocker and its matching key share one number")
	cabinet.tap(JOY_BUTTON_DPAD_RIGHT, true)
	t.check(Controls.pad_active and game.moves == 0 and game.selected_trunk == 0
			and "Emerald Wardrobe" in screen.accessibility_name and "Press A" in screen.accessibility_name
			and "Press 2" not in screen.accessibility_name and screen.cue() == ["#2", "A"],
			"blocked 101 identifies the wardrobe and the actual shortcut on a pad: " + screen.accessibility_name)
	cabinet.tap(JOY_BUTTON_A, true)
	t.check(game.selected_trunk == 1 and "Blocked" not in screen.accessibility_name, "A reaches the blocker")
	cabinet.tap(JOY_BUTTON_DPAD_DOWN, true)
	t.check(screen.cue() == ["#3", "View"] and "Navy Steamer" in screen.accessibility_name
			and "Press A" not in screen.accessibility_name, "a different blocker needs View, since A would return to 101")
	cabinet.tap(JOY_BUTTON_BACK, true)
	t.check(game.selected_trunk == 2, "View reaches the second blocker")
	cabinet.tap(JOY_BUTTON_X, true)
	for i in 419:
		cabinet.attempt.advance(1.0 / 60.0)
	t.check("Hint" not in screen.accessibility_name and "#101" in screen.cue(), "no early hint")
	cabinet.attempt.advance(0.05)
	var idle := screen.accessibility_name
	t.check("Hint" in idle and "Navy Steamer" in idle and "right" in idle and "Press 3" not in idle
			and idle.count("View") == 1 and idle.count("L stick") == 1
			and "then D" not in idle and screen.cue() == ["#3", "View", "×2", "L→"]
			and game.moves == 0 and game.selected_trunk == 0, "idle pad hint shows the next slide without selecting it: " + idle)
	cabinet.tap(KEY_F12)
	t.check("Press 3" in screen.accessibility_name and screen.cue() == ["3", "D"],
			"switching devices during the same hint restores keyboard instructions")
	Controls.use({"right":KEY_F8, "find":KEY_3, "retry":KEY_F6, "jump":KEY_F10})
	t.check("Press F " in screen.accessibility_name and "F8" in screen.accessibility_name
			and "F6" in screen.accessibility_name and screen.cue() == ["#3", "F", "F8"],
			"moving onto 3 displaces its selection shortcut and the slide follows its binding")
	cabinet.tap(KEY_F)
	t.check(game.selected_trunk == 2 and screen.cue() == ["#3", "F8"] and "Slide right" in screen.accessibility_name,
			"selecting the suggested trunk leaves only the slide")
	cabinet.tap(KEY_F8)
	t.check(game.moves == 1 and "Hint" not in screen.accessibility_name, "following the hint clears it")
	cabinet.tap(KEY_F6)
	t.check(game.moves == 0 and game.selected_trunk == 0 and "F10" in screen.accessibility_name,
			"retry restores the board and advertises the remapped blocker shortcut")
	for button in [JOY_BUTTON_BACK, JOY_BUTTON_BACK, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_BACK, JOY_BUTTON_DPAD_RIGHT]:
		cabinet.tap(button, true)
	for i in 72:
		cabinet.attempt.advance(0.1)
	t.check(screen.cue() == ["#2", "LB", "×2", "L↓"] and "down" in screen.accessibility_name,
			"from trunk four it is shorter to cycle back twice to the wardrobe")
	for button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_DOWN]:
		cabinet.tap(button, true)
	for i in 72:
		cabinet.attempt.advance(0.1)
	t.check(screen.cue() == ["#101", "A", "L→"] and "Suitcase 101" in screen.accessibility_name,
			"the hint returns to the red case with A once the route is clear")
	cabinet.tap(JOY_BUTTON_A, true)
	t.check(screen.cue() == ["#101", "L→"] and "Press A" not in screen.accessibility_name,
			"selecting 101 keeps the hint and drops the selection shortcut")
	for i in 4:
		cabinet.tap(JOY_BUTTON_DPAD_RIGHT, true)
	t.check(game.won and game.moves == 8 and "RB" in screen.accessibility_name
			and "Enter" not in screen.accessibility_name and "Retry" not in screen.accessibility_name,
			"the solved board announces the usable return button")
	cabinet.tap(KEY_F12)
	t.check("Enter" in screen.accessibility_name and "Menu" not in screen.accessibility_name,
			"a device switch refreshes a stationary win")


func _scope_labels(cabinet: Cabinet, tidal: bool, site: int) -> void:
	var attempt = cabinet.attempt
	var screen = attempt.screen
	Controls.use({"retry":KEY_F6, "use":KEY_F7, "right":KEY_F8, "jump":KEY_F10})
	cabinet.tap(KEY_F6)
	var keys: String = screen.accessibility_name
	t.check("F6" in keys and "F10" in keys and "R to" not in keys and "Space" not in keys,
			"retry and main action follow remapped keys: " + keys)
	cabinet.tap(JOY_BUTTON_X, true)
	var pad: String = screen.accessibility_name
	t.check("X" in pad and "Menu" in pad and "L3" in pad and "R to" not in pad and "Space" not in pad
			and "Click" not in pad and "WASD" not in pad, "controller restart refreshes the same message: " + pad)
	if not tidal and site == 0:
		_junction(cabinet)
	elif tidal and site == 0:
		t.check("Mouse" in keys and "R stick" in pad and "LB" in pad and "RB" in pad and "RT" in pad and "scroll" not in pad
				and [["R stick", "L stick"], "Pan"] in screen.deco_parse(screen._action),
				"camera legend and label put mouse or right stick first and retain left stick panning")
		attempt.game.film = 1
		cabinet.tap(JOY_BUTTON_A, true)
		var failed: String = screen.accessibility_name
		t.check(attempt.game.failed and failed.count("Menu") == 1 and failed.count("X") == 1
				and "Out of film" in failed and "R to" not in failed, "one retry and exit after using the last frame: " + failed)
		cabinet.tap(KEY_F6)
		t.check(not attempt.game.failed and "F6" in screen.accessibility_name, "remapped retry loads a new roll")
		Controls.use({"attack":KEY_F11})
		t.check("F11" in screen.accessibility_name and "click" not in screen.accessibility_name.to_lower(),
				"a remapped shutter no longer asks for a click")
		cabinet.tap(KEY_F11)
		t.check(attempt.game.roll.size() == 1, "the advertised shutter takes one picture")
	elif tidal and site == 1:
		t.check("with F7" in keys and "with F8" in keys and "with RB" in pad and "L stick" in pad
				and "with E" not in pad and "with D" not in pad, "pearl aim and slide use the current controls")
	elif tidal and site == 2:
		attempt.game.gate_open = true
		attempt.game.feedback_left = 0.0
		Controls.use({"attack":KEY_F11, "use":KEY_F7})
		cabinet.tap(KEY_F12)
		var bell: String = screen.accessibility_name
		t.check("Space or F11" in bell and "click" not in bell.to_lower(), "the bell names the claw binding: " + bell)
		cabinet.tap(Controls.LMB)
		t.check(attempt.game.claw == 0.0, "the old left button leaves the claw retracted")
		cabinet.tap(KEY_F11)
		t.check(attempt.game.claw > 0.0, "the advertised claw key extends it")
		cabinet.tap(JOY_BUTTON_X, true)
		attempt.game.carrying = true # The sub starts inside the dock.
		t.check(attempt.advance(1.0 / 60.0) and "RB" in screen.accessibility_name
				and "Enter" not in screen.accessibility_name, "the returned bell announces RB")
		cabinet.tap(KEY_F12)
		t.check("F7" in screen.accessibility_name and "Enter" in screen.accessibility_name
				and "Retry" not in screen.accessibility_name, "a finished dive offers the new return binding")
		cabinet.tap(KEY_F7)
		t.check(cabinet.left, "the announced return key exits the dive")


func _junction(cabinet: Cabinet) -> void:
	var attempt = cabinet.attempt
	var screen = attempt.screen
	var game = attempt.game
	Controls.use({"find":KEY_3})
	cabinet.tap(KEY_F12)
	var labels := []
	for label: Label3D in attempt._view._junction.find_children("*", "Label3D", true, false):
		labels.append(label.text)
	t.check("F / D" in labels and "3 / D" not in labels and "3" in labels,
			"the lever key changes while the signal number stays: %s" % [labels])
	t.check(screen.Show.cue_key("3") == "F" and [["Click", "1", "2", "F"], "Levers"] in screen.deco_parse(screen._action),
			"the tutorial and control strip show the displaced lever shortcut")
	cabinet.tap(KEY_3)
	t.check(game.switches[2] == 0, "Find no longer moves the third lever")
	cabinet.tap(KEY_F)
	t.check(game.switches[2] == 1, "F moves the third lever")
	Controls.use({"find":KEY_3, "attack":KEY_F11})
	game.feedback_left = 0.0
	attempt.advance(0.0)
	var staged: String = screen.accessibility_name
	var strip: Array = screen.deco_parse(screen._action)
	t.check([["1", "2", "F"], "Levers"] in strip and [["Space", "F11"], "Send"] in strip,
			"the strip assigns the keyboard attack to dispatch: %s" % [strip])
	t.check("Space or F11 to dispatch" in staged and "click" not in staged.to_lower() and "3 parcels" in staged,
			"dispatch uses the attack key and keeps the parcel count: " + staged)
	cabinet.tap(KEY_F11)
	game.feedback_left = 0.0
	attempt.advance(0.0)
	var rolling: String = screen.accessibility_name
	t.check(game.train_phase == Express.Trials.TrainPhase.ROLLING and "Space or F11 for steam" in rolling
			and "click" not in rolling.to_lower(), "F11 dispatches and the steam hint follows it: " + rolling)
	cabinet.tap(JOY_BUTTON_DPAD_RIGHT, true)
	t.check(screen.Show.cue_key("3") == "D-pad" and [["D-pad"], "Levers"] in screen.deco_parse(screen._action),
			"switching to a controller restores one D-pad prompt")


func _landmark_visibility() -> void:
	const Room = preload("res://game/scale/rooms.gd")
	for stage in [6,7,8]:
		var room := Room.new()
		root.add_child(room)
		var layers := {}
		room.child_entered_tree.connect(func(node: Node) -> void:
			if not node.scene_file_path.begins_with("res://assets/scale/"):
				return
			for mesh: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
				layers[mesh] = mesh.layers)
		room.build(stage,true,Room.Plan.surface(stage,true),true)
		t.check(layers.size() >= 2 and 0 in layers.values(), "old shell is masked before entering hall %d" % stage)
		for mesh in layers:
			t.check(mesh.layers == layers[mesh], "no layer changes after light pairing for "+str(mesh.name))
		t.check(room.moving != null and (room.moving.layers != 0 if stage == 6 else room.moving.get_child_count() > 0),
				"retain the moving landmark or its replacement on the original pivot")
		room.free()

func _validation() -> void:
	for room in Journey.TOTALS.size():
		var supported: bool = room in Records.DIRECT or Records.PARTS.has(room)
		t.check(Records.valid(room,{}),"untouched room %d still reads" % room)
		var data := {}
		data[Records.field(room)] = 1
		t.check(Records.valid(room,data)==supported,"room %d owns the right key" % room)
		if not supported:
			continue
		var wrong := "activities" if room==Records.ORBIT else "orrery"
		data[wrong] = 1
		t.check(not Records.valid(room,data),"ambiguous game records fail closed")
		data.erase(wrong)
		for value in [0, -1, 0.25, 8, 9, 14, 16, true, "1", {}, INF, NAN]:
			data[Records.field(room)] = value
			t.check(not Records.valid(room,data),"invalid game progress in room %d" % room)
		data[Records.field(room)] = Records.CLAIMED
		t.check(Records.valid(room,data)==Records.PARTS.has(room),"only a physical prize has a claim bit")
	for room in [Records.EMBER,Records.EXPRESS]:
		t.check(not Records.valid(room,{"activities":2}),"cannot skip the first station")
		t.check(Records.valid(room,{"activities":3}),"ordered jobs retain the first two steps")
	t.check(Records.valid(Records.EXPRESS,{"activities":5,"service":[640,470,0,false]}),
			"the old third coach may already be clean")
	t.check(not Records.valid(Records.EXPRESS,{"activities":4,"service":[0,470,0,false]}),
			"a game mask cannot erase inherited jobs")
	t.check(not Records.accepts(Records.NEON,{"activities":5},{"activities":1}),"no rewinding Star Pinball")
	t.check(not Records.accepts(Records.TIDAL,{},{"activities":15}),"cannot take a prize before opening the passage")
	t.check(Records.accepts(Records.TIDAL,{"activities":7},{"activities":15}),"take a prize after three games")
	var j := Journey.new()
	j.collection = true
	j.current = Records.TIDAL
	j.tour.saved_field = {"service":[0,528,640,false],"activities":3}
	var merged := j._room_progress({"live":123})
	t.check(merged.get("activities",0)==3 and merged.service==j.tour.saved_field.service,
			"paper-only travel keeps games and historical loose scraps")
	merged.service[2] = 0
	t.check(j.tour.saved_field.service[2]==640 and not j._sync_service(merged),"cannot smuggle a paper pickup through a game")
	j.current = Records.NEON
	j.tour.saved_field = {"arena_show":true,"activities":6}
	merged = j._room_progress({"live":0})
	t.check(merged.get("activities",0)==6 and merged.get("arena_show",false),"streak and arcade awards coexist")

func _presence() -> void:
	for room: int in Host.SCRIPTS:
		if not t.check(Host.available(room),"game present for room %d" % room):
			continue
		var script := load(Host.SCRIPTS[room]) as Script
		if not t.check(script!=null and script.can_instantiate(),"activity script loads"):
			continue
		for site in 3:
			var game = script.new()
			game.position = Vector3(0,640,0)
			root.add_child(game)
			game.setup(site,false,true,true)
			var camera := root.get_camera_3d()
			var mask := camera.cull_mask if camera else 0
			Host._frame_activity(game)
			t.check(camera and camera.cull_mask != 0 and camera.cull_mask == (mask & ~Host.PaperView.PAPER_LAYER),
					"venue %d game %d keeps its scenery without any paper drift" % [room,site])
			t.check(not game.advance(0.0),"a zero-time input flush cannot win")
			t.check(not game.advance(1.0/60.0),"idle first frame never wins")
			if room==Records.NEON and site==2:
				t.check(is_finite(game.game.flipper_left_omega) and is_finite(game.game.flipper_right_omega),
						"pinball flippers keep finite angular velocity")
			if room==Records.EMBER and site==2:
				t.check(is_finite(game.game.swing) and is_finite(game.game.swing_v),"crane survives keydown flush")
			_check_audio(game,room,site)
			var event := InputEventKey.new()
			event.keycode = KEY_ESCAPE
			event.pressed = true
			t.check(game.handle(event),"Escape returns from venue %d activity %d" % [room,site])
			game.free()

func _check_audio(attempt: Node,room: int,site: int) -> void:
	const Sound = Host.ActivityAudio
	var audio := Sound.new()
	attempt.add_child(audio)
	var sim = attempt.get("game")
	audio.setup(room,site,sim)
	if attempt.has_signal("tool_cue"):
		attempt.connect("tool_cue",audio.foundry_cue)
	audio.advance(sim,0.0,0.75)
	audio.advance(sim,0.1,0.75)
	for source in audio._beds:
		var wav := source.stream as AudioStreamWAV
		t.check(wav and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > 0 and source.bus == &"World",
				"activity audio loops on the world bus")
	match audio.mode:
		Sound.Mode.DEPARTURES:
			sim.throw_lever(1)
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.RATCHET), "departures clicks as soon as a chute is chosen")
		Sound.Mode.FREIGHT:
			sim.trolley.x += 0.3
			audio.advance(sim,0.1,0.75)
			t.check(audio._beds[0].volume_linear>0.01, "moving the freight trolley turns the winch")
			sim.score += 1
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.COUPLING), "a seated crate clicks into its pad")
		Sound.Mode.JUNCTION:
			sim.throw_lever(0)
			audio.advance(sim,0.0,0.75)
			sim.dispatch_train()
			audio.advance(sim,0.1,0.75)
			t.check(audio._cues.has(Sound.RATCHET) and audio._cues.has(Sound.COUPLING)
					and audio._beds[0].volume_linear>0.0, "switch, coupling and rolling train have distinct cues")
		Sound.Mode.GLASS:
			sim.turn()
			attempt.advance(0.0)
			sim.pour()
			attempt.advance(0.0)
			audio.advance(sim,0.1,0.75)
			t.check(audio._cues.has(Sound.TILE) and audio._cues.has(Sound.RATCHET)
					and audio._beds[0].volume_linear>0.01, "turning a tile and pouring glass reach the mixer")
		Sound.Mode.PRESS:
			sim.hammer()
			attempt.advance(0.0)
			t.check(audio._cues.has(Sound.ANVIL if sim.struck_well else Sound.IMPACT),
					"Sun Press distinguishes a seam from a miss on the keydown frame")
		Sound.Mode.CRANE:
			sim.cable -= 0.15
			audio.advance(sim,0.1,0.75)
			t.check(audio._beds[0].volume_linear>0.01, "cable movement alone powers the crane")
		Sound.Mode.ECLIPSE:
			sim.launch()
			audio.advance(sim,0.0,0.75)
			sim.lock_count += 1
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.TILE) and audio._cues.has(Sound.LOCK),
					"the alignment tone is distinct from a missed shutter")
		Sound.Mode.TWINS:
			sim.launch()
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.COMET), "only a launched comet makes the flyby sound")
		Sound.Mode.KART:
			var idle := audio._beds[0].pitch_scale
			sim.race.karts[0].velocity = sim.race.karts[0].forward()*22.0
			sim.race.boosts += 1
			audio.advance(sim,0.2,0.75)
			t.check(audio._beds[0].pitch_scale > idle and audio._beds[1].volume_linear > 0.0
					and audio._beds[1].stream == Sound.KartAudio.ROAD
					and audio._cues.has(Sound.KartAudio.VALVE), "acceleration changes pitch, raises road noise and opens the boost valve")
			t.check(not audio._cues.has(Sound.KartAudio.CHASSIS) and not audio._cues.has(Sound.SURGE)
					and not audio._cues.has(Sound.IMPACT), "boost never triggers collision or arcade sounds")
			sim.race.bumps += 1
			audio.advance(sim,0.1,0.75)
			t.check(audio._cues.has(Sound.KartAudio.CHASSIS) and not audio._cues.has(Sound.IMPACT),
					"kart collision plays the Circuit chassis recording")
			sim.won = true
			audio.advance(sim,0.5,0.75)
			t.check(audio._beds[0].volume_linear < 0.001, "engine settles under the results screen")
		Sound.Mode.RAIL:
			sim.cart_speed = 11.0
			sim.cart_braking = true
			audio.advance(sim,0.1,0.75)
			t.check(audio._cues.has(Sound.BRAKE), "a moving rail collector vents its air brake")
		Sound.Mode.TABLE:
			sim.plunger_press()
			sim.plunger_release()
			sim.flipper_left = sim.LEFT_UP
			audio.advance(sim,0.01,0.75)
			t.check(audio._cues.has(Sound.FLIPPER) and audio._cues.has(Sound.PLUNGER), "pinball distinguishes launch and flippers")
		Sound.Mode.CAMERA:
			sim.press()
			sim.won = true
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.SHUTTER), "the lens clicks even on the winning photograph")
		Sound.Mode.LUGGAGE:
			sim.moves += 1
			audio.advance(sim,0.0,0.75)
			t.check(audio._cues.has(Sound.FLIPPER), "a moving trunk clacks once")
		Sound.Mode.SUB:
			sim.hull = 0
			sim.failed = true
			audio.advance(sim,0.1,0.75)
			t.check(audio._cues.has(Sound.IMPACT), "the final hull breach is audible")
	audio.advance(sim,0.0,0.0)
	for source in audio._beds:
		t.check(source.volume_linear < 0.0001, "mute silences all continuing activity sounds")
	for player: AudioStreamPlayer in audio._cues.values():
		t.check(not player.playing, "mute stops one-shot tails")
	audio.free()

func _passage(room: int, inherited: bool) -> void:
	var j := Journey.new()
	j.collection = true
	j.current = room
	j.kit = Kit.new(true)
	j.kit.count = 11
	j.kit.cash = 123
	var prior := {"service":[0,532,640,false]} if inherited else {}
	j.tour.saved_field = prior
	t.check(j._sync_service(prior),"start with an accepted side room")
	var lifetime := j.milestone.lifetime
	var wallet := j.kit.snapshot()
	var host := Node3D.new()
	root.add_child(host)
	var eye := Camera3D.new()
	host.add_child(eye)
	eye.position = Vector3(-1.4,1.64,7.55)
	var start := eye.transform
	var s := Passage.new()
	host.add_child(s)
	s.setup(room-2,prior,true)
	s.enter(eye,true)
	var games := Host.new()
	host.add_child(games)
	games.setup({"service":s,"eye":eye},room,prior)
	t.check(s.inside and s.instruments and s.paper.is_empty(),"no sweepable service paper on a game job")
	t.check(s.pull(1,640)==0,"suction cannot skip an activity")
	eye.position = s.point(2)
	var expected := (1 if inherited else 0) if room==Records.EXPRESS else 2
	t.check(games.passage_goal().begins_with("Play "+Host.NAMES[room][expected]+": "+s.reward),
			"objective names the closest open game or the next case stop")
	if room==Records.ORBIT:
		var plates := s.space.find_children("*","Label3D",true,false)
		for i in 3:
			var nameplate := "%02d   %s" % [i+1,Host.NAMES[room][i].to_upper()]
			t.check(plates.any(func(plate): return plate.text==nameplate),
					"playable annex matches the objective at "+nameplate)
	t.check(s._destination(s.local_point(eye.position))==s.sites[expected],
			"the arrow targets the same game as the objective")
	for site in 3:
		var spot := s.point(site)
		t.check(s.walkable(s.local_point(spot)) and s.game_at(spot)==site,"activity is in a walkable bay")
		if not (inherited and site==0):
			t.check(s.win_game(site),"new completion is recorded")
		t.check(not s.win_game(site),"replay gives no duplicate reward")
		var data := {}
		s.save_to(data)
		t.check(j._sync_service(data),"completed activity checkpoint validates")
		t.check(j.milestone.lifetime==lifetime and j.kit.snapshot()==wallet,"no paper, cash, ability or timer changes")
		j.tour.saved_field = data
	t.check(s.completed()==3 and not s.claimed,"three wins open the prize without auto-claim")
	t.check(s.walkable(s.space.discovery()),"walkable path to the physical prize")
	t.check(games.passage_goal()=="Take the %s: %s" % [s.prize,s.reward],"three games lead to the actual prize")
	s.collect()
	t.check(games.passage_goal().contains("Return to hall"),"the return path is explicit after the reward")
	var claim := {}
	s.save_to(claim)
	t.check(j._sync_service(claim),"claimed record validates")
	j._archive(room,claim)
	j._archive(room,claim)
	t.check(j.kit.items.has(Records.PARTS[room]) and j.kit.items.size()==1,"claim has exactly one item")
	t.check(claim.get("service",[])==prior.get("service",[]) and j.milestone.lifetime==lifetime,
			"claim preserves historical pickup count")
	s.leave(eye)
	t.check(eye.transform==start and not s.inside,"return keeps the exact hall pose")
	var restored := Passage.new()
	host.add_child(restored)
	restored.setup(room-2,claim,true)
	restored.enter(eye,true)
	t.check(restored.completed()==3 and restored.claimed and not restored.space.get_node("Discovery").visible,
			"cold return hides the claimed part")
	t.check(not restored.win_game(2),"replay after claim cannot change progress")
	host.free()

func _boards(room: int) -> void:
	var signs := Signs.new()
	root.add_child(signs)
	signs.setup(room,Host.NAMES[room],7)
	var eye := Camera3D.new()
	signs.add_child(eye)
	for i in 3:
		eye.position = Vector3(Signs.BAYS[i],1.64,-8.5)
		eye.rotation = Vector3.ZERO
		t.check(signs.facing(eye)==i,"a completed sign remains a replay entrance")
		eye.rotation.y = PI
		t.check(signs.facing(eye)==-1,"no entering a game behind the player")
	signs.free()
