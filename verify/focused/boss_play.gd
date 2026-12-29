extends SceneTree
## The Proprietor fight as a turn-based game, for a player that cannot react in
## real time. scripts/play_boss.py starts it and sends the commands. Time stands
## still between commands; within one, the real game runs at 60 Hz with real
## key and mouse events.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Pace = preload("res://verify/focused/boss_pace.gd")
const Fixture = preload("res://verify/focused/fixture.gd")

class Fight extends BossScene:
	var replay_seed: int

	## Every retry creates a new director. Use the pace driver's seed sequence.
	func _start_attempt(first: bool, half := false) -> void:
		super._start_attempt(first, half)
		_director.rng.seed = replay_seed + (_attempts - 1) * 10000
		_attacks._rng.seed = _director.rng.seed + 1000

	## Leave the desktop's own pointer alone.
	func _set_mouse_captured(_on: bool) -> void:
		pass

const KEYS := {"w": KEY_W, "a": KEY_A, "s": KEY_S, "d": KEY_D, "shift": KEY_SHIFT, "ctrl": KEY_CTRL,
	"space": KEY_SPACE, "tab": KEY_TAB, "q": KEY_Q, "r": KEY_R, "f": KEY_F, "e": KEY_E, "x": KEY_X, "c": KEY_C, "v": KEY_V}
const CELL := Vector2i(640, 360)
var b: Fight
var dir := ""
var clock := 0.0
var held := {}
var shots: Array[Image] = []
var stamps: PackedStringArray = []
var log_lines: PackedStringArray = []
var before := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="): dir = a.trim_prefix("--dir=")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	_run.call_deferred()


func _event(id: String, down: bool) -> void:
	if down: held[id] = true
	else: held.erase(id)
	var event: InputEvent
	if id in ["lmb", "rmb"]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT if id == "lmb" else MOUSE_BUTTON_RIGHT
		mouse.position = root.get_visible_rect().size * 0.5
		mouse.pressed = down
		event = mouse
	else:
		var key := InputEventKey.new()
		key.physical_keycode = KEYS[id]
		key.keycode = KEYS[id]
		key.pressed = down
		event = key
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## What a player could read off the screen and the bodies.
func _see() -> Dictionary:
	var a := b.attacks()
	return {"t": snappedf(clock, 0.01), "state": str(b._state), "hp": roundi(b._player_hp), "stamina": roundi(b._stamina),
		"tonics": b._flasks, "boss_hp": roundi(b._boss_hp), "poise": roundi(b._poise), "staggered": b._stagger > 0.0,
		"distance": snappedf(b._riposte_distance(), 0.1), "boss_attack": str(a.attack), "attack_stage": str(a.stage),
		"stage_time": snappedf(a._t, 0.01), "locked": b._locked, "ammo": b._magazine}


func _note() -> void:
	var now := _see()
	for key: String in ["state", "hp", "tonics", "boss_hp", "staggered", "boss_attack", "attack_stage"]:
		if before.has(key) and before[key] != now[key]:
			log_lines.append("%.2f %s: %s -> %s" % [clock, key, before[key], now[key]])
	before = now


func _advance(seconds: float, gap: float) -> void:
	var next := 0.0
	for i in maxi(1, roundi(seconds * 60.0)):
		b.step(1.0 / 60.0)
		clock += 1.0 / 60.0
		_note()
		await process_frame
		if gap > 0.0 and i / 60.0 >= next - 0.001 and shots.size() < 24:
			next += gap
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
			shots.append(shot)
			stamps.append("%.2f" % clock)


func _command(text: String, gap: float) -> void:
	for part in text.split(";", false):
		var w := part.strip_edges().to_lower().split(" ", false)
		if w.is_empty(): continue
		match w[0]:
			"wait": await _advance(float(w[1]), gap)
			"hold": _event(w[1], true)
			"release": _event(w[1], false)
			"tap":
				_event(w[1], true)
				await _advance(0.05, gap)
				_event(w[1], false)
			"look": b._look(Vector2(float(w[1]), float(w[2])))
			"restart":
				for id: String in held.keys(): _event(id, false)
				b.menu_action(&"retry")
			_: log_lines.append("unknown command: " + part)


func _run() -> void:
	if dir.is_empty() or not DirAccess.dir_exists_absolute(dir):
		printerr("Expected --dir=<session directory>")
		quit(2)
		return
	var profile := Fixture.arg("profile")
	if not profile.is_empty() and not Pace.PROFILES.has(profile):
		printerr("Unknown fight profile ", profile)
		quit(2)
		return
	var value := Fixture.arg("seed", str(randi()))
	var seed_value := value.to_int()
	if not value.is_valid_int() or seed_value < 0 or seed_value > 0xffffffff:
		printerr("Expected --seed=0..4294967295")
		quit(2)
		return
	await _play(profile, seed_value)
	quit()


func _play(profile: String, seed_value: int) -> void:
	var session := FileAccess.open(dir.path_join("session.json"), FileAccess.WRITE)
	session.store_string(JSON.stringify({"profile": profile, "seed": seed_value}))
	session.close()
	var render := DisplayServer.get_name() != "headless"
	b = Fight.new()
	b.replay_seed = seed_value
	if profile.is_empty():
		b.configure(1000000000, false, false)
	else:
		var setup: Dictionary = Pace.PROFILES[profile]
		b.configure(setup.shots * BossScene.TICKET_PIECES, false, false)
		b.bring_belt(Pace.make_belt(setup.kit))
		if setup.kit == "full":
			b.help = {"tonic":true, "second_try":true}
	b.set_effects_volume(0.0)
	root.add_child(b)
	current_scene = b
	b.set_process(false)
	await _advance(0.1, 0.0)
	var turn := 0
	while true:
		var path := dir.path_join("in_%d.json" % turn)
		while not FileAccess.file_exists(path):
			OS.delay_msec(15)
		var ask: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		if ask.get("quit", false): break
		shots.clear()
		stamps.clear()
		log_lines.clear()
		await _command(ask["do"], float(ask.get("gap", 0.0)) if render else 0.0)
		var out := _see()
		if shots.size() > 0:
			var columns := mini(3, shots.size())
			var sheet := Image.create(CELL.x * columns, CELL.y * ceili(shots.size() / float(columns)), false, Image.FORMAT_RGB8)
			for i in shots.size():
				sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, CELL), Vector2i(i % columns, i / columns) * CELL)
			out["sheet"] = dir.path_join("sheet_%d.jpg" % turn)
			sheet.save_jpg(out["sheet"], 0.85)
			out["frame_times"] = ", ".join(stamps)
		if render and ask.get("shot", false):
			await process_frame
			await RenderingServer.frame_post_draw
			out["shot"] = dir.path_join("shot_%d.png" % turn)
			root.get_texture().get_image().save_png(out["shot"])
		out["held"] = held.keys()
		out["events"] = Array(log_lines)
		out["attempt_seed"] = b._director.rng.seed
		var part := dir.path_join("out.tmp")
		var file := FileAccess.open(part, FileAccess.WRITE)
		file.store_string(JSON.stringify(out))
		file.close()
		DirAccess.rename_absolute(part, dir.path_join("out_%d.json" % turn))
		turn += 1
