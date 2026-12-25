extends Node
## An attempt owns its mix. Read the simulation after each step so that a
## rebound, missed gate, coast or retry sounds the same on every input device.
const Record = preload("res://game/campaign/activity_record.gd")
enum Mode { NONE, BOAT, KART, GLIDER, RAIL, SUB, CAMERA, PEARL, TABLE, LUGGAGE,
	DEPARTURES, FREIGHT, JUNCTION, ECLIPSE, TWINS, GLASS, PRESS, CRANE }
const SITES := {
	Record.OCEAN: [Mode.DEPARTURES, Mode.FREIGHT, Mode.BOAT],
	Record.NEON: [Mode.NONE, Mode.KART, Mode.TABLE],
	Record.ORBIT: [Mode.GLIDER, Mode.ECLIPSE, Mode.TWINS],
	Record.EMBER: [Mode.GLASS, Mode.PRESS, Mode.CRANE],
	Record.EXPRESS: [Mode.JUNCTION, Mode.LUGGAGE, Mode.RAIL],
	Record.TIDAL: [Mode.CAMERA, Mode.PEARL, Mode.SUB]
}
const AIR := preload("res://assets/audio/arcade/air.wav")
const WAKE := preload("res://assets/audio/arcade/wake.wav")
const HOIST := preload("res://assets/audio/arcade/hoist.wav")
const RAIL := preload("res://assets/audio/arcade/rail.wav")
const BEDS := {
	Mode.KART: [preload("res://assets/audio/arcade/kart.wav"), AIR],
	Mode.BOAT: [preload("res://assets/audio/arcade/launch.wav"), WAKE],
	Mode.GLIDER: [preload("res://assets/audio/arcade/turbine.wav"), AIR],
	Mode.RAIL: [RAIL, AIR],
	Mode.JUNCTION: [RAIL],
	Mode.GLASS: [preload("res://assets/audio/arcade/molten.wav")],
	Mode.CRANE: [HOIST],
	Mode.FREIGHT: [HOIST],
	Mode.SUB: [preload("res://assets/audio/arcade/propeller.wav"), WAKE],
	Mode.PEARL: [WAKE]
}
const SURGE := preload("res://assets/audio/arcade/surge.wav")
const BRAKE := preload("res://assets/audio/arcade/brake.wav")
const IMPACT := preload("res://assets/audio/arcade/impact.wav")
const FLIPPER := preload("res://assets/audio/arcade/flipper.wav")
const PLUNGER := preload("res://assets/audio/arcade/plunger.wav")
const SHUTTER := preload("res://assets/audio/arcade/shutter.wav")
const RATCHET := preload("res://assets/audio/arcade/ratchet.wav")
const TILE := preload("res://assets/audio/arcade/tile_turn.wav")
const COUPLING := preload("res://assets/audio/arcade/coupling.wav")
const ANVIL := preload("res://assets/audio/arcade/anvil.wav")
const LOCK := preload("res://assets/audio/arcade/orbit_lock.wav")
const COMET := preload("res://assets/audio/arcade/comet.wav")

var mode := Mode.NONE
var score := 0
var _volume := 0.0
var _beds: Array[AudioStreamPlayer] = []
var _cues: Dictionary[AudioStream, AudioStreamPlayer] = {}
var _held := {}
var _damage := 0
var _film := 0
var _hull := 0
var _moves := 0
var _lever := -1
var _switches := PackedInt32Array()
var _cable := 0.0
var _trolley := Vector2.ZERO
var _rings := Vector2.ZERO
var _locks := 0

func setup(room: int, site: int, game) -> void:
	if not SITES.has(room):
		return
	mode = SITES[room][site]
	if mode == Mode.CAMERA:
		_film = game.film
	elif mode == Mode.SUB:
		_hull = game.hull
	elif mode == Mode.JUNCTION:
		_switches = game.switches.duplicate()
	elif mode == Mode.FREIGHT:
		_trolley = game.trolley
	elif mode == Mode.CRANE:
		_cable = game.cable
	elif mode == Mode.ECLIPSE:
		_rings = game.ring_angles
	for sound: AudioStream in BEDS.get(mode, []):
		var source := _player(sound)
		_beds.append(source)
		source.play()

func _player(sound: AudioStream) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	source.bus = &"World"
	source.stream = sound
	source.volume_linear = 0.0
	add_child(source)
	return source

func _cue(sound: AudioStream, gain: float, pitch := 1.0) -> void:
	if _volume <= 0.001:
		return
	if not _cues.has(sound):
		var player := _player(sound)
		player.max_polyphony = 3
		_cues[sound] = player
	var source := _cues[sound]
	source.volume_linear = gain * _volume
	source.pitch_scale = pitch
	source.play()

func _edge(id: StringName, down: bool) -> bool:
	var was_down: bool = _held.get(id, false)
	_held[id] = down
	return down and not was_down

## True once each time a counter of the game goes up.
func _count(id: StringName, value: int) -> bool:
	var before: int = _held.get(id, value)
	_held[id] = value
	return value > before

func _bed(index: int, delta: float, gain: float, pitch: float) -> void:
	var source := _beds[index]
	var blend := 1.0 - exp(-delta * 13.0)
	source.pitch_scale = lerpf(source.pitch_scale, pitch, blend)
	source.volume_linear = lerpf(source.volume_linear, gain * _volume, blend) if _volume > 0.001 else 0.0

func foundry_cue(event: String) -> void:
	match event:
		"rotate":
			_cue(TILE, 0.46)
		"pour":
			_cue(RATCHET, 0.36, 0.72)
		"block", "refuse":
			_cue(BRAKE, 0.25, 0.72)
		"strike":
			_cue(ANVIL, 0.76)
		"miss":
			_cue(IMPACT, 0.43, 0.88)
		"grab", "set", "seat":
			_cue(COUPLING, 0.61, 1.17 if event=="grab" else 0.84)

func advance(game, delta: float, volume: float) -> void:
	if mode == Mode.NONE:
		return
	_volume = clampf(volume, 0.0, 1.0)
	var scored: bool = game.score > score
	score = game.score
	if _volume <= 0.001:
		# A settings change can arrive on a zero-time input flush, before
		# a velocity-driven loop has a new sample to interpolate.
		for source in _beds:
			source.volume_linear = 0.0
		for player: AudioStreamPlayer in _cues.values():
			player.stop()
	# The last photograph, slide or hit can also end the round.
	if mode == Mode.CAMERA:
		if game.film < _film:
			_cue(SHUTTER, 0.52)
		_film = game.film
	elif mode == Mode.SUB:
		if game.hull < _hull:
			_cue(IMPACT, 0.52, 0.67)
		_hull = game.hull
	elif mode == Mode.LUGGAGE:
		if game.moves != _moves:
			_cue(FLIPPER, 0.32, 0.78 if game.moves > _moves else 1.05)
		_moves = game.moves
	elif mode == Mode.DEPARTURES:
		if game.lever >= 0 and game.lever != _lever:
			_cue(RATCHET, 0.5, 0.89 + game.lever * 0.13)
		_lever = game.lever
	elif mode == Mode.FREIGHT and scored:
		_cue(COUPLING, 0.59, 0.8)
	elif mode == Mode.JUNCTION and _switches != game.switches:
		_switches = game.switches.duplicate()
		_cue(RATCHET, 0.41, 0.81)
	elif mode == Mode.ECLIPSE:
		if game.lock_count > _locks:
			_cue(LOCK, 0.27, 1.0 if game.last_lock==0 else 1.5)
		elif _rings != game.ring_angles and not scored:
			_cue(TILE, 0.22, 1.16)
		_locks = game.lock_count
		_rings = game.ring_angles
	if game.won or game.get("failed") == true:
		for i in _beds.size():
			_bed(i, delta, 0.0, 0.75)
		_held.clear()
		return
	var pace := 0.0
	var boosting := false
	var damage := 0
	match mode:
		Mode.DEPARTURES:
			if _edge(&"send", game.belt==game.Belt.SEND):
				_cue(FLIPPER, 0.28, 0.67)
			damage = game.misses
		Mode.FREIGHT:
			if delta>0.0:
				pace = clampf(_trolley.distance_to(game.trolley)/(4.0*delta), 0.0, 1.0)
				_trolley = game.trolley
				if game.crane!=game.Crane.CARRY:
					pace = maxf(0.56, pace)
				_bed(0, delta, pace * 0.12, 0.76 + pace * 0.8)
			damage = game.misses
		Mode.JUNCTION:
			var rolling: bool = game.train_phase==game.TrainPhase.ROLLING
			var moving: bool = rolling or game.train_phase==game.TrainPhase.REVERSING
			if _edge(&"dispatch", rolling):
				_cue(COUPLING, 0.31, 1.18)
			_bed(0, delta, 0.126 if moving else 0.0, 1.44 if rolling else 0.96)
			damage = game.misses
		Mode.TWINS:
			if _edge(&"launch", game.flight>=0.0):
				_cue(COMET, 0.23, 1.0 if score==0 else 1.18)
			damage = game.misses
		Mode.GLASS:
			var flowing: bool = game.flow>=0.0 and game.cooling<=0.0
			_bed(0, delta, 0.135 if flowing else 0.0, 0.74 + game.cast*0.4)
		Mode.CRANE:
			if delta>0.0:
				var lift := absf(game.cable-_cable)/(1.5*delta)
				_cable = game.cable
				pace = clampf(maxf(lift, absf(game.trolley_v)/2.6), 0.0, 1.0)
				_bed(0, delta, pace * 0.124, 0.68 + pace * (0.49 if game.carrying else 0.87))
		Mode.KART:
			var race = game.race
			var me = race.karts[0]
			pace = clampf(absf(me.pace()) / race.TOP, 0.0, 1.5)
			_bed(0, delta, 0.060 + 0.100 * minf(1.0, pace), 0.62 + pace * 1.05 + me.surge * 0.22)
			_bed(1, delta, minf(1.2, pace) * (0.08 + 0.05 * absf(me.steer) + 0.14 * me.surge), 0.66 + pace * 0.5)
			# Three low beats and a high one for the start.
			var beat: int = maxi(0, 4 - ceili(-race.clock)) if race.clock > -3.0 else 0
			if _count(&"beat", beat):
				_cue(PLUNGER if beat < 4 else LOCK, 0.42, 1.0 if beat < 4 else 1.4)
			if _count(&"jump", race.launches):
				_cue(PLUNGER, 0.42, 1.25)
			if _count(&"land", race.landings):
				_cue(COUPLING, 0.50, 0.72)
			if _count(&"can", race.picked):
				_cue(LOCK, 0.30, 1.7)
			if _count(&"bump", race.bumps):
				_cue(IMPACT, 0.30 + 0.35 * race.bump_force, 1.25 - 0.3 * race.bump_force)
			if _count(&"scrape", race.scrapes):
				_cue(IMPACT, 0.22 + 0.3 * race.scrape_force, 0.85)
			if _edge(&"slide", me.drift != 0):
				_cue(BRAKE, 0.16, 1.5)
			if _count(&"kick", race.boosts):
				_cue(SURGE, 0.46, 0.95)
				_cue(IMPACT, 0.20, 0.55)
		Mode.BOAT:
			if _edge(&"ring", game.ring_flash > 0.3):
				_cue(LOCK, 0.3, 1.25)
			if _edge(&"splash", game.splash_left > 0.25):
				_cue(IMPACT, 0.3, 0.66)
			pace = clampf(game.speed / 21.6, 0.0, 1.0)
			_bed(0, delta, 0.068 + 0.11 * pace, 0.72 + pace * 0.74)
			_bed(1, delta, pace * (0.165 + absf(game.heading) * 0.06), 0.67 + pace * 0.39)
			boosting = game.boost_left > 0.0
			damage = game.misses
		Mode.GLIDER:
			pace = clampf(game.speed / 62.0, 0.0, 1.0)
			_bed(0, delta, 0.063 + 0.12 * pace, 0.74 + pace * 0.88)
			_bed(1, delta, 0.15 * pace, 0.6 + pace * 0.72)
			boosting = game.boost_left > 0.0
			damage = game.misses
		Mode.RAIL:
			pace = clampf(absf(game.cart_speed) / 18.4, 0.0, 1.0)
			_bed(0, delta, 0.19 * pace, 0.32 + pace * 0.91)
			_bed(1, delta, 0.12 * pace, 0.63 + pace * 0.51)
			if _edge(&"brake", game.cart_braking and pace > 0.1):
				_cue(BRAKE, 0.41)
			if _edge(&"snow", game.drift_hit_glow > 0.0 or game.wall_hit_glow > 0.0):
				_cue(IMPACT, 0.39, 0.82)
		Mode.SUB:
			pace = clampf(game.vel.length() / game.TOP_SPEED, 0.0, 1.0)
			_bed(0, delta, 0.048 + pace * 0.17, 0.62 + pace * 0.83)
			_bed(1, delta, 0.09 * pace, 0.44 + pace * 0.25)
		Mode.PEARL:
			_bed(0, delta, game.pressure * 0.15 if not game.in_shell else 0.0, 0.68 + game.pressure * 0.29)
		Mode.TABLE:
			var left := _edge(&"left", game.flipper_left < game.LEFT_REST - 0.02)
			var right := _edge(&"right", game.flipper_right > game.RIGHT_REST + 0.02)
			if left or right:
				_cue(FLIPPER, 0.37, 0.94 if left else 1.06)
			if _edge(&"launch", game.ball_in_shooter and game.ball_vel.y < -10.0):
				_cue(PLUNGER, 0.58)
			var bump := false
			for force: float in game.bumper_bounce:
				bump = bump or force > 0.82
			if _edge(&"bumper", bump):
				_cue(FLIPPER, 0.28, 1.42)
	if _edge(&"boost", boosting):
		_cue(SURGE, 0.20, 1.25 if mode == Mode.GLIDER else 1.08)
	if damage > _damage:
		_cue(IMPACT, 0.48)
	_damage = damage
