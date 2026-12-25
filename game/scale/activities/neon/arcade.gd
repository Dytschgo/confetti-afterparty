extends Node3D
## Public entry for the three optional Midnight Circuit (Neon Arena) minigames.
## Owns its local-space Stage (with current Camera3D) and CanvasLayer 11 HUD.
## Host alone positions this node, ticks advance(delta), and routes handle(event).

const Trials = preload("res://game/scale/activities/neon/trials.gd")
const Stage = preload("res://game/scale/activities/neon/stage.gd")
const Scope = preload("res://game/scale/activities/neon/scope.gd")

const Chime = preload("res://game/scale/arena_chime.gd")

signal note(tier: int)
signal phrase(tier: int)

var game: Trials
var screen := Scope.new()
var _view := Stage.new()
var _layer := CanvasLayer.new()
var _down := {}
var _reported_win := false
var _last_score := 0
var _last_pulse := 0
var _drums: Array[AudioStreamPlayer] = []
var _groove: AudioStreamPlayer
var _house_music: Node
var _volume := 0.75


func setup(site: int, replay: bool, low: bool, reduced: bool, room: Node3D = null) -> void:
	_down.clear()
	_reported_win = false
	_last_score = 0
	_last_pulse = 0
	game = Trials.new(site, reduced)
	if room and site == Trials.Site.KART:
		game.use_rooftop()
	if site == Trials.Site.DRUMS:
		_setup_drums()
	add_child(_view)
	_view.setup(game, low, reduced, room)
	_layer.layer = 11
	add_child(_layer)
	_layer.add_child(screen)
	screen.setup(game, replay)


func _setup_drums() -> void:
	for sample in Chime.drums():
		var voice := AudioStreamPlayer.new()
		voice.bus = &"Music"
		voice.stream = sample
		voice.max_polyphony = 2
		add_child(voice)
		_drums.append(voice)

func set_drum_mix(level: float, music: Node) -> void:
	_volume = level
	_house_music = music

func clear_drum_mix() -> void:
	_change_phrase(0)

func _change_phrase(tier: int) -> void:
	phrase.emit(tier)
	var intensity := float(tier)/Trials.DRUM_PATTERNS.size()
	if _house_music and _house_music.has_method("set_intensity"):
		_house_music.call("set_intensity",intensity)
		return
	if tier == 0 or _volume < 0.001:
		if _groove:
			_groove.stop()
		return
	if not _groove:
		_groove = AudioStreamPlayer.new()
		_groove.bus = &"Music"
		_groove.stream = Chime.groove()
		add_child(_groove)
	_groove.volume_linear = _volume*(0.18+intensity*0.34)
	if not _groove.playing:
		_groove.play()

func _drum_hit(pad: int, preview := false) -> void:
	if _volume > 0.001:
		_drums[pad].volume_linear = _volume*(0.42 if preview else 0.67)
		_drums[pad].play()


func _retry() -> void:
	_down.clear()
	game.reset()
	if game.site == Trials.Site.DRUMS:
		_change_phrase(0)
	_last_score = game.score
	_last_pulse = game.event_pulse
	_view.present(0.0)
	screen.refresh()


func handle(event: InputEvent) -> bool:
	if not game or not event is InputEventKey:
		return false
	var key_event := event as InputEventKey
	if key_event.echo:
		return false
	var key: Key = key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
	if not key_event.pressed:
		_down.erase(key)
		if game.site == Trials.Site.PINBALL and key in [KEY_SPACE, KEY_DOWN, KEY_S]:
			game.plunger_release()
		return false
	# Exit request: Escape any time, or E / Enter after win.
	if key == KEY_ESCAPE or (game.won and key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]):
		return true
	if _down.has(key) or game.won:
		return false
	_down[key] = true
	if key == KEY_R:
		_retry()
		return false
	if game.failed:
		if key == KEY_SPACE:
			_retry()
		return false
	match game.site:
		Trials.Site.DRUMS:
			if key in [KEY_A, KEY_1, KEY_LEFT]:
				_drum_hit(0)
				game.hit_drum(0)
			elif key in [KEY_S, KEY_2, KEY_DOWN]:
				_drum_hit(1)
				game.hit_drum(1)
			elif key in [KEY_D, KEY_3, KEY_UP]:
				_drum_hit(2)
				game.hit_drum(2)
			elif key in [KEY_F, KEY_4, KEY_RIGHT]:
				_drum_hit(3)
				game.hit_drum(3)
			elif key == KEY_SPACE:
				game.replay_drum_demo()
		Trials.Site.KART:
			if key == KEY_SPACE:
				game.trigger_kart_boost()
		Trials.Site.PINBALL:
			if key in [KEY_SPACE, KEY_DOWN, KEY_S]:
				game.plunger_press()
			elif key in [KEY_W, KEY_UP]:
				game.nudge_table()
	return false


func _pressed(primary: Key, alternate: Key) -> float:
	return 1.0 if (_down.has(primary) or _down.has(alternate)) else 0.0


func _pressed_any(keys: Array[Key]) -> float:
	for k in keys:
		if _down.has(k):
			return 1.0
	return 0.0


## Advances the active minigame and presentation. Returns true ONCE when won,
## even when the winning transition occurred inside handle(event).
func advance(delta: float) -> bool:
	if not game:
		return false
	var input := Vector2.ZERO
	match game.site:
		Trials.Site.KART:
			input = Vector2(
				_pressed(KEY_D, KEY_RIGHT) - _pressed(KEY_A, KEY_LEFT),
				_pressed(KEY_W, KEY_UP) - _pressed(KEY_S, KEY_DOWN)
			)
		Trials.Site.PINBALL:
			input = Vector2(
				_pressed_any([KEY_A, KEY_LEFT, KEY_Z]),
				_pressed_any([KEY_D, KEY_RIGHT, KEY_SLASH])
			)
	var demo_step := game.drum_step if game.drum_phase == Trials.DrumPhase.DEMO else -1
	game.advance(delta, input)
	if game.site == Trials.Site.DRUMS and game.demo_active_pad >= 0 and game.drum_step != demo_step:
		_drum_hit(game.demo_active_pad,true)
	if game.site == Trials.Site.DRUMS and game.score != _last_score:
		_change_phrase(game.score)
	_view.present(delta)
	var newly_won := game.won and not _reported_win
	if newly_won:
		_reported_win = true
		note.emit(4)
	elif game.score != _last_score:
		note.emit(clampi(game.score, 1, 3))
	elif game.event_pulse != _last_pulse:
		note.emit(1)
	_last_score = game.score
	_last_pulse = game.event_pulse
	screen.refresh()
	return newly_won
