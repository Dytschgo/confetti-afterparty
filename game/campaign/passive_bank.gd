extends RefCounted
## Each passive can fire alongside a pickup, an active cast and other passives.
## Keep one short World voice per ID, independent of the gun and paper pools.
const CLIPS := {
	"overdrive": preload("res://assets/audio/passives/overdrive.wav"),
	"shock": preload("res://assets/audio/passives/shock.wav"),
	"supernova": preload("res://assets/audio/passives/supernova.wav"),
	"disco_ball": preload("res://assets/audio/passives/disco_ball.wav"),
	"magnet": preload("res://assets/audio/passives/magnet.wav"),
	"time_warp": preload("res://assets/audio/passives/time_warp.wav"),
}
const SPEECH_GAIN := 0.16
var voices: Dictionary[String, AudioStreamPlayer] = {}
var _live: Array[AudioStreamPlayer] = []
var _gain := 0.0

func play(host: Node, id: String, level: float, speech: float) -> bool:
	if level <= 0.0001 or not CLIPS.has(id) or not host.is_inside_tree() or host.get_tree().paused:
		return false
	var player: AudioStreamPlayer = voices.get(id)
	if not player:
		player = AudioStreamPlayer.new()
		player.name = "Passive_" + id
		player.bus = &"World" if AudioServer.get_bus_index(&"World") >= 0 else &"Master"
		player.stream = CLIPS[id]
		player.finished.connect(_finished.bind(player))
		host.add_child(player)
		voices[id] = player
	if player not in _live:
		_live.append(player)
	# Set gain before playback to preserve the attack in the first mixer block.
	mix(level, speech)
	player.play()
	return true

func mix(level: float, speech: float) -> void:
	if _live.is_empty():
		return
	if level <= 0.0001:
		stop()
		return
	_gain = level * lerpf(1.0, SPEECH_GAIN, speech)
	_balance()

func _finished(player: AudioStreamPlayer) -> void:
	_live.erase(player)
	_balance()

func _balance() -> void:
	if _live.is_empty():
		return
	# Share headroom on simultaneous activations. Never queue a cue for later.
	var gain := _gain / sqrt(float(_live.size()))
	for player in _live:
		player.volume_linear = gain

func stop() -> void:
	for player in _live:
		player.stop()
	_live.clear()
