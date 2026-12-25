extends AudioStreamPlayer
## One room-owned World voice. Start at actual rope and POP transitions.
## A save stores the completed donation only. Never synthesize missed cues.
const CAST = preload("res://assets/audio/mail/castoff.wav")
const PAPER = preload("res://assets/audio/mail/puff.wav")
const CAST_GAIN := 0.52
const PAPER_GAIN := 0.62
var _game
var _gain := 0.0
var _duck := 1.0

func attach(host: Node) -> void:
	_game = host
	name = "MailFoley"
	bus = &"World"
	max_polyphony = 1
	_game.ship.add_child(self)
	_game.ship.cast_off.connect(_begin.bind(CAST,CAST_GAIN))
	_game.ship.paper_burst.connect(_begin.bind(PAPER,PAPER_GAIN))
	set_process(false)
	finished.connect(_done)

func _done() -> void:
	set_process(false)

func _speaking() -> bool:
	return _game.commentator.playing or _game.cleaner.speaker.playing or _game.voices.is_speaking()

func _begin(clip: AudioStream, amount: float) -> void:
	stop()
	if not _game.playing or _game.volume <= 0.0001:
		set_process(false)
		return
	_gain = amount
	_duck = 0.24 if _speaking() else 1.0
	stream = clip
	stream_paused = false
	volume_linear = clampf(_game.volume,0.0,1.0)*_gain*_duck
	play()
	set_process(true)

func _process(delta: float) -> void:
	if not is_instance_valid(_game) or _game.volume<=0.0001:
		stop()
		set_process(false)
		return
	var paused: bool = not _game.playing
	if stream_paused!=paused:
		stream_paused = paused
	if paused:
		return
	var duck := _speaking()
	_duck = move_toward(_duck,0.24 if duck else 1.0,delta/(0.045 if duck else 0.30))
	volume_linear = clampf(_game.volume,0.0,1.0)*_gain*_duck
