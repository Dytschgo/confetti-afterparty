extends Node
## What the three portraits do to the Sunrise Ballroom. The goose at the door
## opens the curtains, the cat in the chair lights the chandeliers, the bulldog
## with the broom wakes the organ, in whatever order they are hung. The third
## one is also the finish of the case. portrait_hunt.gd owns the record.
const Morning := preload("res://game/scale/sunrise_morning.gd")
const Score := preload("res://game/scale/sunrise_score.gd")
const Recorded := preload("res://game/recorded.gd")
const Slide := preload("res://game/scale/paper_slide.gd")
const Field := preload("res://game/scale/field.gd")
enum { GOOSE, CAT, BULLDOG }
const ALL := 7
## Give the player time to turn from the wall to the ballroom.
const PATIENCE := 4.5
const LEAD := 2.6
const ORGAN := Vector2(-3.7, -10.8)
const GALLERY_WALL := 13.0
const CURTAIN_SECONDS := 3.4
const LAMP_SECONDS := 0.8
const LAMP_STEP := 0.85
const PIPE_SECONDS := 2.2
const FINALE_AFTER := 3.6
const FINALE_SECONDS := 4.0

var g
var morning: Morning
var score := Score.new()
var slide := Slide.new()
var rustle := AudioStreamPlayer3D.new()
var voice := AudioStreamPlayer.new()
var still := false
## Effects the room already shows, and the ones still waiting for a look.
var shown := 0
var waiting: Array[int] = []
var _last := -1
var finale := -1.0
var _patience := 0.0
var _lead := 0.0
var _curtain := -1.0
var _lamps := -1.0
var _pipes := -1.0
var _rung := 0
var _rustle_wait := 0.0
## The tall pile is worth a strong skill until it has once been struck down.
var _pile := false
const PILE_TALL := 0.95
const PILE_SKILL := "solar_guillotine"


func setup(host, mask: int) -> void:
	g = host
	name = "SunriseShow"
	still = bool(g.journey.hotel.settings.get("reduce_motion", false)) if g.journey else false
	var dressing: Node = g.room.get_node_or_null("Dressing")
	morning = dressing.morning if dressing else null
	add_child(score)
	score.setup(g.music, g.organ)
	voice.bus = &"World"
	add_child(voice)
	rustle.bus = &"World"
	rustle.stream = Recorded.clip("boss/paper_cascade")
	rustle.unit_size = 4.0
	add_child(rustle)
	slide.setup(g.field)
	_pile = g.field.fringe_recipe == Field.HEAP_FRINGE and _pile_height() > PILE_TALL
	if morning:
		var floors: Array = g.encore.paving.duplicate()
		floors.append(g.view.ground_material)
		floors.append(g.view._flight_mesh.surface_get_material(0))
		morning.bind(floors)
	settle(mask)


func cleaned() -> float:
	return clampf(1.0 - float(g.field.live_count) / maxf(1.0, g.field.total), 0.0, 1.0)


## Show a saved room as it was left. Nothing plays again.
func settle(mask: int) -> void:
	shown = mask & ALL
	waiting.clear()
	_last = -1
	finale = -1.0
	_curtain = -1.0
	_lamps = -1.0
	_pipes = -1.0
	score.velvet = 0.0 if shown & 1 else 1.0
	score.glass = 1.0 if shown & 2 else 0.0
	score.pipes = 1.0 if shown & 4 else 0.0
	if g.organ:
		g.organ.wake(score.pipes)
	if not morning:
		return
	morning.hush = 0.0
	morning.curtains = 1.0 if shown & 1 else 0.0
	morning.lustres = Vector3.ONE if shown & 2 else Vector3.ZERO
	morning.target = Morning.share(cleaned(), _count(shown))
	morning.hour = morning.target
	# The sun comes up while the player looks, on the first visit only.
	morning.arrived = 1.0 if still or shown or cleaned() > 0.01 else 0.0
	morning.paint()


func hang(id: int) -> void:
	if not shown & (1 << id) and not waiting.has(id):
		waiting.append(id)
		_patience = PATIENCE


static func _count(mask: int) -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1)


## The effect that plays now or comes next, for the goal line. -1 for none.
func answering() -> int:
	if _last >= 0 and _lead > 0.0:
		return _last
	return -1 if waiting.is_empty() else waiting[0]


## The gallery wall has a pier every six metres, as wide as the organ looks
## from there. Where the line of sight crosses the wall tells if one is in it.
func organ_hidden() -> bool:
	var at: Vector3 = g.eye.global_position
	if at.x < GALLERY_WALL:
		return false
	var z := at.z + (ORGAN.y - at.z) * (at.x - GALLERY_WALL) / (at.x - ORGAN.x)
	return absf(absf(z) - 3.0) < 1.1


## The nearest place on the runner with a clear view of the organ.
func organ_spot() -> Vector2:
	var z: float = g.eye.global_position.z
	var best := 8.3
	for other: float in [3.4, -1.0]:
		if absf(other - z) < absf(best - z):
			best = other
	return Vector2(16.25, best)


func _watching() -> bool:
	if g.eye.global_position.x < GALLERY_WALL:
		return true
	if waiting[0] == BULLDOG and organ_hidden():
		return false
	return -g.eye.global_basis.z.x < -0.25


func busy() -> bool:
	return not waiting.is_empty() or _curtain >= 0.0 or _lamps >= 0.0 or _pipes >= 0.0 or finale >= 0.0


func tick(delta: float) -> void:
	_lead -= delta
	if not waiting.is_empty():
		_patience -= delta
		# One after the other, so each portrait can be seen to do its own thing.
		if _lead <= 0.0 and (_watching() or _patience <= 0.0):
			_begin(waiting.pop_front())
			_lead = LEAD
			_patience = PATIENCE
	if _curtain >= 0.0:
		_curtain += delta / CURTAIN_SECONDS
		_set_curtains(minf(1.0, _curtain))
		if _curtain >= 1.0:
			_curtain = -1.0
	if _lamps >= 0.0:
		_lamps += delta
		_set_lamps(_lamps)
		if _lamps >= LAMP_STEP * 2.0 + LAMP_SECONDS:
			_lamps = -1.0
	if _pipes >= 0.0:
		_pipes += delta / PIPE_SECONDS
		_set_pipes(minf(1.0, _pipes))
		if _pipes >= 1.0:
			_pipes = -1.0
	if finale >= 0.0:
		_finish(delta)
	if morning:
		morning.target = Morning.share(cleaned(), _count(shown))
		morning.advance(delta)
	_slide(delta)
	score.level = g.volume
	score.speaking = g._audio.speaking() or g.voices.is_speaking()
	score.tick(delta)


func _begin(id: int) -> void:
	_last = id
	shown |= 1 << id
	match id:
		GOOSE:
			_play("sunrise/rail", 0.47)
			_curtain = 0.0
			if still:
				_curtain = 1.0
		CAT:
			_lamps = 0.0
			_rung = 0
		BULLDOG:
			_pipes = 0.0
			if g.organ:
				g.organ.breathe()
	if shown == ALL:
		finale = 0.0


func _set_curtains(t: float) -> void:
	score.velvet = 1.0 - smoothstep(0.0, 1.0, t)
	if morning:
		morning.curtains = t


func _set_lamps(t: float) -> void:
	while _rung < 3 and t >= _rung * LAMP_STEP:
		score.chime(_rung)
		_rung += 1
	score.glass = clampf(t / (LAMP_STEP * 2.0 + LAMP_SECONDS), 0.0, 1.0)
	if morning:
		# South to north, away from the station and towards the windows.
		var on := Vector3.ZERO
		for i in 3:
			on[2 - i] = smoothstep(0.0, 1.0, clampf((t - i * LAMP_STEP) / LAMP_SECONDS, 0.0, 1.0))
		morning.lustres = on


func _set_pipes(t: float) -> void:
	score.pipes = t
	if g.organ:
		g.organ.wake(t)


## All three together: one great chord, one wave of gold over the floor from the
## gallery to the west windows, and the chandeliers swell once and settle.
func _finish(delta: float) -> void:
	var before := finale
	finale += delta
	if before < FINALE_AFTER and finale >= FINALE_AFTER:
		score.finale()
		_play("arena/encore", 0.34)
		g.encore.pickup(Vector3(11.0, 0.3, 0.0), g.view.ground_material, 0, true)
		g._message("Case closed: all three are home")
	var t := finale - FINALE_AFTER
	if morning and not still and _lamps < 0.0:
		# House lights down while the pipes wake, then up with the chord.
		var down := smoothstep(0.0, 1.6, finale) * (1.0 - smoothstep(0.0, 0.5, t))
		var swell := 1.15 * smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(0.8, FINALE_SECONDS, t))
		morning.lustres = Vector3.ONE * (1.0 - 0.86 * down + swell)
		morning.hush = down
	if t >= FINALE_SECONDS:
		finale = -1.0
		if morning:
			morning.hush = 0.0
			if _lamps < 0.0:
				morning.lustres = Vector3.ONE


func _play(path: String, volume: float, pitch := 1.0, fade := 0.0) -> void:
	var clip := Recorded.clip(path)
	if not clip or g.volume <= 0.0001:
		return
	voice.stream = clip
	voice.pitch_scale = pitch
	voice.volume_db = linear_to_db(volume * g.volume)
	voice.play()
	if fade > 0.0:
		var tween := create_tween()
		tween.tween_property(voice, "volume_db", -50.0, 0.8).set_delay(fade - 0.8)
		tween.tween_callback(voice.stop)


# A steep cut slumps while the machine works on it.
func _slide(delta: float) -> void:
	_rustle_wait = maxf(0.0, _rustle_wait - delta)
	var keep: Array[Vector2] = []
	var hunt = get_parent()
	for i in 3:
		if hunt._exposed & (1 << i):
			keep.append(hunt.sites[i])
	slide.eye = Vector2(g.eye.global_position.x, g.eye.global_position.z)
	var cells := slide.advance(delta, keep)
	if cells.is_empty():
		return
	g.view.arrive(cells)
	if g.updraft:
		g.updraft.refresh()
	g.dirty = true
	if slide.moved > 260 and _rustle_wait <= 0.0 and g.volume > 0.0001:
		_rustle_wait = 0.9
		var at: Vector2 = g.field.centers[cells[0]]
		rustle.position = Vector3(at.x, 0.4, at.y)
		rustle.volume_db = linear_to_db(clampf(slide.moved / 2600.0, 0.10, 0.34) * g.volume)
		rustle.pitch_scale = 0.94 + 0.03 * (cells[0] % 5)
		rustle.play()


func _pile_height() -> float:
	var top := 0.0
	for x in range(-2, 3):
		for z in range(-2, 3):
			top = maxf(top, g.field.height(Field.HEAP + Vector2(x, z) * 0.2))
	return top


## The first strong skill is bought here. While it is ready and the tall pile
## still stands, that is the job. Gone for good once the pile is down.
func pile_goal() -> String:
	if not _pile or not g.journey or not g.field.live_count:
		return ""
	if _pile_height() < PILE_TALL:
		_pile = false
		return ""
	var kit = g.journey.kit
	if kit.level(PILE_SKILL) < 1 or kit.count * 2 > kit.capacity() or not kit.belt.ready(PILE_SKILL):
		return ""
	var key: String = kit.belt.key_label(PILE_SKILL)
	return "" if key.is_empty() else "%s at the tall pile: cut a lane into it" % key


func hush() -> void:
	voice.stop()
	rustle.stop()
	score.hush()
