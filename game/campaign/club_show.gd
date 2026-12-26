extends Node3D
## The After Hours wakes up while it is cleaned. Five parts of the floor each
## give back a strip of the stage, a speaker or the lamps above it, and their own
## light on the walls, all on the beat of the room's record. The last one gives
## the room its show. Glass tiles in the floor remember the dance of Room 101.
##
## Like the Lobby, everything is read from the paper that is left. Main pays the
## tip in the save that takes the last scrap off the tiles.
const MODELS := preload("res://assets/props/rebuild/hotel_club_lights.glb")
const LAMPS := preload("res://game/campaign/club_lights.gdshader")
const BEAM := preload("res://game/campaign/club_beam.gdshader")
const KICK := preload("res://assets/audio/arena/drum_kick.wav")
const SNARE := preload("res://assets/audio/arena/drum_snare.wav")
const TOM := preload("res://assets/audio/arena/drum_tom.wav")
const CYMBAL := preload("res://assets/audio/arena/drum_cymbal.wav")
const ENCORE := preload("res://assets/audio/arena/encore.wav")
const NOTE := preload("res://assets/audio/sweep/glass_ready.ogg")
const DONE := preload("res://assets/audio/sweep/glass_clear.ogg")

const AQUA := Color("68efe7")
const ROSE := Color("ff639e")
const GOLD := Color("ffc766")
const TIP := 80
const TILES := &"tiles"
const ARMED := &"armed"
## Back left, front left, front right, back right, runway. Left is seen from the door.
const PARTS := [&"left_stage", &"left_door", &"right_door", &"right_stage", &"runway"]
const PLACES := ["left by the stage", "left by the door", "right by the door", "right by the stage", "the runway"]
const NEWS := ["The left speaker is back", "The left stage lights are back", "The right stage lights are back",
	"The right speaker is back", "The mirror ball is back"]
const LEAVE := 4
const SEGMENTS := [[0], [1], [4], [5], [2, 3]]
const TILE := 0.90
const TILES_AT := Vector2(-4.4, 1.4)
## A box step across the eight panes, in the order the shoes go.
const STEPS := [4, 0, 1, 5, 6, 2, 3, 7]
const SCALE := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26, 28, 31]
const PAIRS := 14
## dance.ogg, measured: 122 beats a minute from its first sample. One pulse a
## beat is 2.03 a second, under the three that are safe for every eye.
const BEAT := 0.4918
const SHOW_SECONDS := 8.0
const BLAST_SECONDS := 2.8
## After the runway the Stage Remote turns the fan on the dance floor, three
## times: a heap where the player points, a row to run along, and at last every
## scrap in the room under the mirror ball.
const GUSTS := 3
const GUST_SECONDS := 1.9
const SHOW := &"show"
const Field = preload("res://game/paper_field.gd")
enum Gust { HEAP, ROW, BALL }
const PATCH := 3.0
const ROW_HALF := 1.7
const ROW_LONG := 11.0
const UNDER_BALL := Vector2(0, -1.0)
## Worth a gust: this much paper under the lamps, and this much in the room.
const ENOUGH := 12
const ROOM_ENOUGH := 40
const SWEPT_HEAP := 6
const HEADS := [-4.5, -1.6, 1.6, 4.5]
const BEAM_LONG := 5.4
## Share of its light the club keeps while it sleeps.
const RESTING := 0.42

var done: Array[bool] = [false, false, false, false, false]
var tiles_done := false
var show_left := 0.0
var _venue: Node3D
var _field
var _ledger
## What one piece brings today, in cents.
var piece_cents := Callable()
var _world: Environment
var _low := false
var _still := false
var _ids: Array[PackedInt32Array] = []
var _tile_ids: Array[PackedInt32Array] = []
var _bare: Array[bool] = []
var _pair_of: Array[PackedInt32Array] = []
var _pair_clear: Array[bool] = []
var _parts := {}
var _paint := ShaderMaterial.new()
var _strips: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = []
var _glass: Array[MeshInstance3D] = []
var _shoes: Array[MeshInstance3D] = []
var _heads: Array[Node3D] = []
var _lenses: Array[MeshInstance3D] = []
var _beams: Array[MeshInstance3D] = []
var _washes: Array[SpotLight3D] = []
var _fills: Array[float] = []
var _neon: Array = []
var _lane_inks: Array[StandardMaterial3D] = []
var _glow: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _ball := 0.0
var _power := 0.0
var _dim := 0.0
var _clock := 0.0
var _beat_at := 0.0
var _sync_beat := true
var _armed := false
var _notes := 0
var _note_wait := 0.0
var _due_notes := 0
var gust := 0
var gusting := false
var _show_done := false
var _heap := PackedInt32Array()
var _catch := PackedInt32Array()
var _aim := Vector2.INF
var _look := Vector2.UP
var _count_wait := 0.0
var _thick := Vector2.INF
var _waiting := false
var _waking: Array[int] = []
var _wake_wait := 0.0
var _ring: MeshInstance3D
var _lane_mark: MeshInstance3D


func setup(venue: Node3D, ledger, environment: Environment, low: bool, still: bool) -> void:
	name = "ClubShow"
	_venue = venue
	_ledger = ledger
	_field = ledger.fields[1]
	_world = environment
	_paint.shader = LAMPS
	var models := MODELS.instantiate()
	for mesh: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mesh.name)] = mesh.mesh
	models.free()
	_sort_paper()
	_lay_tiles()
	_dress_stage()
	_hang_lamps()
	_dress_wall()
	_mark_aim()
	for pool in _venue.pools:
		_fills.append(pool.light_energy)
	for mesh: MeshInstance3D in _venue.find_children("*", "MeshInstance3D", true, false):
		var tube := mesh.material_override as StandardMaterial3D
		if tube and tube.emission_enabled and not _venue.lane_lights.is_ancestor_of(mesh):
			_neon.append([tube, tube.emission_energy_multiplier])
	for ink: Color in [AQUA.darkened(0.72), AQUA, GOLD, Color("fff3d8")]:
		_lane_inks.append(_venue.material(ink, true))
	set_quality(low, still)
	restore()


func set_quality(low: bool, still: bool) -> void:
	_low = low
	_still = still
	for beam in _beams:
		beam.visible = not low


## Reads the room from its paper, at once and without a payoff.
func restore() -> void:
	for i in PARTS.size():
		done[i] = _count(_ids[i]) <= LEAVE
		_glow[i] = float(done[i])
	for i in 8:
		_bare[i] = _count(_tile_ids[i]) == 0
	tiles_done = _bare.count(false) == 0
	show_left = 0.0
	_show_done = _field.left == 0
	gust = 0
	gusting = false
	_heap.clear()
	_waking.clear()
	sort_lane()
	_armed = _ready_to_blow()
	_ball = _ball_goal()
	_power = _power_goal()
	_apply(0.5)


## After every pickup. Returns what this pickup has just finished, tips last.
func swept() -> Array[StringName]:
	var fresh: Array[StringName] = []
	for i in PARTS.size():
		if not done[i] and not i in _waking and _count(_ids[i]) <= LEAVE:
			done[i] = true
			fresh.append(PARTS[i])
	for pair in PAIRS:
		if not _pair_clear[pair] and _count(_pair_of[pair]) == 0:
			_pair_clear[pair] = true
			if _ledger.fan or _ledger.remote:
				_due_notes += 1
	if not _armed and _ready_to_blow():
		_armed = true
		fresh.append(ARMED)
	if not tiles_done:
		for i in 8:
			if not _bare[i] and _count(_tile_ids[i]) == 0:
				_bare[i] = true
				_due_notes += 1
		if _bare.count(false) == 0:
			tiles_done = true
			fresh.append(TILES)
	# The room's show belongs to its very last scrap.
	if _field.left == 0 and not _show_done:
		_show_done = true
		for i in _waking:
			done[i] = true
		_waking.clear()
		show_left = SHOW_SECONDS
		fresh.append(SHOW)
	return fresh


func tip(id: StringName) -> int:
	return TIP if id == TILES else 0


func celebrate(id: StringName, sound: Node) -> String:
	if id == TILES:
		sound._play_world(&"dance_tiles", DONE, 0.85)
		return "Room 101's dance is back  ·  +$%d tip" % TIP
	if id == ARMED:
		sound._play_world(&"fan_ready", TOM, 0.8)
		return ""
	if id == SHOW:
		sound._play_world(&"club_show", ENCORE, 0.39)
		return ""
	var part := PARTS.find(id)
	_light_sound(sound)
	return "" if _field.left == 0 else "%s  ·  %d / 5" % [NEWS[part], done.count(true)]


func _light_sound(sound: Node) -> void:
	sound._play_world(&"club_light", [KICK, SNARE, TOM, CYMBAL, CYMBAL][clampi(done.count(true) - 1, 0, 4)], 0.7)


# --- The fan in the player's hand -------------------------------------------------

## The next gust waits for the player to point: the runway is swept, and so is
## whatever the last gust blew together.
func aiming() -> bool:
	return _ledger.ending and not gusting and gust < GUSTS and _heap_left() <= SWEPT_HEAP and _field.left >= ROOM_ENOUGH


## True once each time the fan starts or stops waiting for the player.
func sign_changed() -> bool:
	var before := _waiting
	_waiting = aiming()
	return before != _waiting


func can_blow() -> bool:
	return aiming() and _catch.size() >= ENOUGH


func prompt() -> String:
	if _catch.size() < ENOUGH:
		return "Too little paper there"
	return "E  %s  ·  %d pieces" % [["Blow it into a heap", "Blow it into a row", "Blow it all together"][gust], _catch.size()]


## Where the player looks on the floor, as far as the lamps reach.
func point_at(eye: Vector3, ahead: Vector3, delta: float) -> void:
	var on := aiming()
	_ring.visible = on and gust != Gust.ROW
	_lane_mark.visible = on and gust == Gust.ROW
	if not on:
		_aim = Vector2.INF
		_catch.clear()
		return
	var way := Vector2(ahead.x, ahead.z)
	if way.length() > 0.01:
		_look = way.normalized()
	var from := Vector2(eye.x, eye.z)
	var reach := 9.0 if ahead.y > -0.05 else minf(9.0, eye.y / -ahead.y * way.length())
	match gust:
		Gust.HEAP:
			_aim = from + _look * maxf(1.5, reach)
			for step in 14:
				if _field.access.open_floor(_aim):
					break
				_aim = _aim.lerp(Vector2(0, 1.0), 0.12)
			_ring.scale = Vector3(PATCH, 0.4, PATCH)
		Gust.ROW:
			_aim = from + _look * 0.9
			_lane_mark.position = Vector3(_aim.x + _look.x * ROW_LONG / 2, 0.03, _aim.y + _look.y * ROW_LONG / 2)
			_lane_mark.rotation.y = atan2(-_look.x, -_look.y)
		Gust.BALL:
			_aim = UNDER_BALL
			_ring.scale = Vector3(2.0, 0.4, 2.0)
	_ring.position = Vector3(_aim.x, 0.03, _aim.y)
	_count_wait -= delta
	if _count_wait <= 0.0:
		_count_wait = 0.12
		_catch = _caught()
		_thick = thickest() if _catch.size() < ENOUGH else Vector2.INF


func _caught() -> PackedInt32Array:
	var ids := PackedInt32Array()
	var side := _look.orthogonal()
	for id in _field.points.size():
		if not _field.alive[id]:
			continue
		if gust != Gust.BALL:
			var off: Vector2 = _field.points[id] - _aim
			if gust == Gust.HEAP and off.length_squared() > PATCH * PATCH:
				continue
			if gust == Gust.ROW and (absf(off.dot(side)) > ROW_HALF or off.dot(_look) < 0.0 or off.dot(_look) > ROW_LONG):
				continue
		ids.append(id)
	return ids


## Moves the paper. Returns what the view needs to show the flight.
func blow_here() -> Dictionary:
	_catch = _caught()
	var ids := _catch.duplicate()
	var from := PackedVector3Array()
	for id in ids:
		from.append(Vector3(_field.points[id].x, _field.heights[id], _field.points[id].y))
	if gust == Gust.ROW:
		_field.rake(ids, _aim, _look)
	else:
		var wide := clampf(sqrt(ids.size()) * 0.082, 0.62, 1.75)
		_field.gather(ids, _aim, Vector2(wide, wide * 0.86), clampf(ids.size() * 0.0026, 0.16, 1.1))
	_heap = ids
	gusting = true
	_ring.hide()
	_lane_mark.hide()
	return {"ids": ids, "from": from}


## The square of floor with the most loose paper, for a player whose lamps
## find too little.
func thickest() -> Vector2:
	var sums := {}
	var counts := {}
	var best := Vector2i.ZERO
	for id in _field.points.size():
		if _field.alive[id]:
			var cell := Vector2i((_field.points[id] / 3.0).floor())
			counts[cell] = counts.get(cell, 0) + 1
			sums[cell] = sums.get(cell, Vector2.ZERO) + _field.points[id]
			if counts[cell] > counts.get(best, 0):
				best = cell
	return sums[best] / counts[best] if counts.has(best) else Vector2.INF


## The paper is down. Corners the wind has emptied get their lights back.
func landed() -> void:
	gusting = false
	gust += 1
	for i in PARTS.size():
		if done[i]:
			continue
		# Pieces that lie elsewhere now belong to the heap, not to this corner.
		# The tiles keep theirs: they pay, and a save must not pay them twice.
		var here := PackedInt32Array()
		for id in _ids[i]:
			if _part_at(_field.points[id]) == i:
				here.append(id)
		_ids[i] = here
		if _count(here) <= LEAVE:
			_waking.append(i)
	_wake_wait = 0.3


func _heap_left() -> int:
	return _count(_heap)


func _wake_corners(delta: float, sound: Node) -> void:
	if _waking.is_empty():
		return
	_wake_wait -= delta
	if _wake_wait <= 0.0:
		_wake_wait = BEAT
		done[_waking.pop_front()] = true
		_light_sound(sound)


func _part_at(p: Vector2) -> int:
	if _field.in_lane(p):
		return 4
	return (0 if p.y < 0.0 else 1) if p.x < 0.0 else (3 if p.y < 0.0 else 2)


func _mark_aim() -> void:
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = GOLD
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.972
	hoop.outer_radius = 1.0
	hoop.rings = 72
	hoop.ring_segments = 4
	hoop.material = gold
	_ring = MeshInstance3D.new()
	_ring.mesh = hoop
	_lane_mark = MeshInstance3D.new()
	# Two rails and a far end, drawn on the floor.
	var rails := SurfaceTool.new()
	rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bar: Rect2 in [Rect2(-ROW_HALF, -ROW_LONG / 2, 0.05, ROW_LONG), Rect2(ROW_HALF - 0.05, -ROW_LONG / 2, 0.05, ROW_LONG),
			Rect2(-ROW_HALF, -ROW_LONG / 2, ROW_HALF * 2, 0.05)]:
		var a := bar.position
		var b := bar.end
		for corner in [Vector2(a.x, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y), Vector2(a.x, a.y), Vector2(b.x, b.y), Vector2(a.x, b.y)]:
			rails.set_normal(Vector3.UP)
			rails.add_vertex(Vector3(corner.x, 0, corner.y))
	_lane_mark.mesh = rails.commit()
	_lane_mark.material_override = gold
	for mark in [_ring, _lane_mark]:
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.hide()
		add_child(mark)


## One thing to do and what it gives.
func goal(blowing: bool, facing := false) -> String:
	if _field.left == 0 and not gusting:
		return ""
	if gusting:
		return "Wait for the wind: the paper is coming down"
	if blowing:
		return ("Watch the runway: 240 pieces land there" if facing
			else "Turn to the runway: 240 pieces land there")
	if not _ledger.ending:
		if _ledger.fan:
			var cents: int = piece_cents.call() if piece_cents.is_valid() else 100
			return "Sweep the lit runway: $%s a piece  ·  %d" % [
				str(cents/100) if cents%100 == 0 else "%d.%02d" % [cents/100,cents%100],_ledger.lane_left()]
		if _ready_to_blow():
			return "Switch on the fan: 240 pieces in one line"
		if not _ledger.relic:
			return "Sweep by the station: +10% speed, +15 bag"
		if not tiles_done:
			return "Uncover the glass dance tiles: $%d tip" % TIP
		if not _ledger.remote:
			return "Find the fan's remote: a big sweep"
		return "Clear the runway: start the fan  ·  %d" % _field.lane_obstructions()
	if aiming():
		return ["Aim the fan: blow a patch into one heap", "Aim the fan: blow a long row to run along",
				"Last gust: everything under the mirror ball"][gust]
	if _heap_left() > SWEPT_HEAP and gust > 0:
		return ["Sweep the heap: the fan blows again  ·  %d", "Sweep the row: the last gust  ·  %d",
				"Sweep it all: the closing show  ·  %d"][gust - 1] % _heap_left()
	if not tiles_done:
		return "Uncover the glass dance tiles: $%d tip" % TIP
	for i in PARTS.size():
		if not done[i]:
			return "Clean %s: its lights" % PLACES[i]
	return ""


## The middle of the tiles that still carry paper.
func _covered_tile() -> Vector2:
	var sum := Vector2.ZERO
	var n := _bare.count(false)
	for i in _bare.size():
		if not _bare[i]:
			sum += tile_at(i)
	return sum / n if n else TILES_AT


func waypoint() -> Vector2:
	if aiming():
		return _thick
	if _heap_left() > SWEPT_HEAP and gust > 0 and not gusting:
		# The middle of what is left of it.
		var sum := Vector2.ZERO
		for id in _heap:
			if _field.alive[id]:
				sum += _field.points[id]
		return sum / _heap_left()
	if _ledger.ending or _ledger.fan:
		return Vector2.INF
	if _armed:
		return Vector2(6.8, -8.3)
	if not _ledger.relic:
		return Field.RELIC
	if not tiles_done:
		return _covered_tile()
	if not _ledger.remote:
		return Field.REMOTE
	# Some of the paper in the room is in the way of the fan: lead to the next piece.
	if _clock >= _lane_look:
		_lane_look = _clock + 0.25
		_lane_spot = _field.nearest_in_lane(Vector2(_ledger.position.x, _ledger.position.z))
	return _lane_spot

var _lane_look := 0.0
var _lane_spot := Vector2.INF

func blow() -> void:
	_sync_beat = true


func tick(delta: float, music: Node, sound: Node, fan_time: float) -> void:
	_clock += delta
	_keep_time(delta, music)
	show_left = maxf(0.0, show_left - delta)
	_note_wait -= delta
	if _due_notes > 0 and _note_wait <= 0.0:
		_due_notes -= 1
		_note_wait = 0.11
		sound._play_world(&"club_note", NOTE, 0.35, pow(2.0, (SCALE[_notes % SCALE.size()] - 12) / 12.0))
		_notes += 1
	for i in PARTS.size():
		_glow[i] = move_toward(_glow[i], float(done[i]), delta / 0.9)
	_wake_corners(delta, sound)
	_dim = move_toward(_dim, 1.0 if fan_time > 0.0 else (0.55 if aiming() else 0.0), delta / 0.45)
	_ball = move_toward(_ball, _ball_goal(), delta / 1.2)
	_power = move_toward(_power, _power_goal(), delta / 1.6)
	var pulse := 0.5 if _still else exp(-3.2 * _beat_at / BEAT)
	_apply(pulse)
	_run_lane(fan_time)
	_swing_lamps(fan_time)


# --- The room ---------------------------------------------------------------------

func _count(ids: PackedInt32Array) -> int:
	var left := 0
	for id in ids:
		left += _field.alive[id]
	return left


func _ready_to_blow() -> bool:
	return _ledger.remote and not _ledger.fan and _field.left > 0 and _field.lane_obstructions() == 0


func _sort_paper() -> void:
	for i in PARTS.size():
		_ids.append(PackedInt32Array())
	for i in 8:
		_tile_ids.append(PackedInt32Array())
		_bare.append(false)
	for id in _field.points.size():
		var p: Vector2 = _field.points[id]
		if id >= _field.pile_begin or _field.in_lane(p):
			_ids[4].append(id)
			continue
		_ids[(0 if p.y < 0.0 else 1) if p.x < 0.0 else (3 if p.y < 0.0 else 2)].append(id)
		for i in 8:
			var d := (p - tile_at(i)).abs()
			if maxf(d.x, d.y) < TILE * 0.5:
				_tile_ids[i].append(id)


## The runway's lamps stand in pairs. Each pair watches its own stretch, first
## for the way to the fan and then again for the paper the fan laid down.
func sort_lane() -> void:
	_pair_of.clear()
	_pair_clear.clear()
	for i in PAIRS:
		_pair_of.append(PackedInt32Array())
	for id: int in _ids[4]:
		if id < _field.pile_begin or _ledger.fan:
			_pair_of[clampi(roundi((_field.points[id].y + 7.6) / 0.72), 0, PAIRS - 1)].append(id)
	for i in PAIRS:
		_pair_clear.append(_count(_pair_of[i]) == 0)
	_notes = 0


func _ball_goal() -> float:
	if show_left > 0.0:
		return 1.0
	return 0.55 if done[4] else (0.30 if done.count(true) >= 3 else 0.0)


func _power_goal() -> float:
	return RESTING + (1.12 - RESTING) * done.count(true) / 5.0 + (0.16 if show_left > 0.0 else 0.0)


## Follows the record, not the frame: small steps towards its place in the bar.
func _keep_time(delta: float, music: Node) -> void:
	_beat_at = fposmod(_beat_at + delta, BEAT)
	if music == null or not music.get("_slots"):
		return
	var slot: int = music._slots.find(1)
	if slot < 0 or not music._players[slot].playing:
		return
	var heard := fposmod(music._players[slot].get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency(), BEAT)
	# Take the record's phase on entry and when the fan starts. Resetting
	# to zero mid-beat gave the lights an extra pulse.
	if _sync_beat:
		_beat_at = heard
		_sync_beat = false
		return
	_beat_at = fposmod(_beat_at + clampf(wrapf(heard - _beat_at, -BEAT / 2, BEAT / 2), -0.25 * delta, 0.25 * delta), BEAT)


func _apply(pulse: float) -> void:
	var lift := 1.0 - 0.45 * _dim
	var wake := Vector4(_glow[0], _glow[1], _glow[2], _glow[3])
	for finish: ShaderMaterial in _venue.surfaces:
		finish.set_shader_parameter(&"power", _power * lift)
		finish.set_shader_parameter(&"wake", wake)
		finish.set_shader_parameter(&"beat", pulse)
		finish.set_shader_parameter(&"ball", _ball * lift)
		finish.set_shader_parameter(&"ball_turn", _venue.disco.rotation.y)
	for i in _venue.pools.size():
		_venue.pools[i].light_energy = _fills[i] * lift * lerpf(0.80, 1.06, inverse_lerp(RESTING, 1.12, _power))
	for tube: Array in _neon:
		tube[0].emission_energy_multiplier = tube[1] * lerpf(0.5, 1.7, inverse_lerp(RESTING, 1.12, _power)) * lift
	_world.ambient_light_energy = 0.58 * lerpf(1.0, 0.62, _dim)
	var party := 1.0 if show_left > 0.0 else 0.0
	for i in PARTS.size():
		for segment: int in SEGMENTS[i]:
			var chase := 0.0
			if party > 0.0 and not _still:
				chase = 0.35 * float(int(_clock / BEAT) % 6 == segment)
			_strips[segment].set_instance_shader_parameter(&"lit", _glow[i] * (0.62 + 0.38 * pulse + chase))
	# Left speaker: the two left parts. Right speaker: the two right ones.
	for i in 4:
		_rings[i].set_instance_shader_parameter(&"lit", _glow[[0, 1, 3, 2][i]] * (0.45 + 0.55 * pulse))
	var beamed := maxf(_glow[4], maxf(_dim, party))
	for i in _heads.size():
		_lenses[i].set_instance_shader_parameter(&"lit", beamed * (0.75 + 0.25 * pulse))
		_beams[i].set_instance_shader_parameter(&"lit", beamed * (0.8 + 0.2 * pulse) * (1.4 if party > 0.0 or _dim > 0.0 else 0.8))
	for wash in _washes:
		wash.light_energy = 2.4 * maxf(party * 0.9, _dim) + 0.8 * _glow[4]
	var step := int(_clock / BEAT) % 8
	for i in 8:
		var lit := 0.0
		if _bare[i]:
			lit = 0.62
			if tiles_done:
				lit = 0.55 if _still else (1.0 if STEPS[step] == i else 0.34)
		elif not _still:
			lit = 0.02 + 0.07 * pulse
		_glass[i].set_instance_shader_parameter(&"lit", lit)
		_shoes[i].set_instance_shader_parameter(&"lit", lit)


func _run_lane(fan_time: float) -> void:
	var lamps: Array[Node] = _venue.lane_lights.get_children()
	var runner := -1
	if not _still:
		# The chase runs from the dance floor to the fan, and back out with the wind.
		if fan_time > 0.0 and not gusting:
			runner = int((BLAST_SECONDS - fan_time) / 0.14) % (PAIRS + 4)
		elif _armed and not _ledger.fan:
			runner = PAIRS - 1 - int(_clock / (BEAT / 4.0)) % (PAIRS + 6)
	for i in lamps.size():
		var pair := i % PAIRS
		var ink := 0
		if (fan_time > 0.0 and not gusting) or (_armed and not _ledger.fan):
			ink = 3 if absi(pair - runner) < 2 else 1
		elif _ledger.fan and not _pair_clear[pair]:
			ink = 2
		elif _pair_clear[pair]:
			ink = 1
		var lamp := lamps[i] as MeshInstance3D
		if lamp.material_override != _lane_inks[ink]:
			lamp.material_override = _lane_inks[ink]


func _swing_lamps(fan_time: float) -> void:
	for i in _heads.size():
		var home := Vector3(HEADS[i] * 0.95, 0.0, -2.2)
		var target := home
		if _aim.is_finite() and (gusting or aiming()):
			# In the player's hand: all four point where the wind will go.
			var far := _aim + (_look * (1.5 + 2.6 * i) if gust == Gust.ROW else Vector2(HEADS[i] * 0.12, 0))
			target = Vector3(far.x, 0.0, far.y)
		elif fan_time > 0.0:
			# The four lamps carry the wind down the runway.
			target = Vector3(HEADS[i] * 0.12, 0.0, lerpf(-7.2, 2.6, smoothstep(0.3, 2.3, BLAST_SECONDS - fan_time)))
		elif not _still:
			var pace := 1.9 if show_left > 0.0 else 0.55
			target += Vector3(sin(_clock * pace + i * 1.6) * (2.6 if show_left > 0.0 else 1.1), 0, cos(_clock * pace * 0.7 + i) * 1.9)
		var head := _heads[i]
		var aim := head.global_transform.looking_at(target, Vector3.BACK).basis
		head.global_basis = head.global_basis.orthonormalized().slerp(aim, 1.0 if _still else 0.12)
	_washes[0].global_basis = _heads[1].global_basis
	_washes[1].global_basis = _heads[2].global_basis


# --- Dressing -----------------------------------------------------------------------

static func tile_at(i: int) -> Vector2:
	return TILES_AT + Vector2((i % 4 - 1.5) * TILE, (floori(i / 4.0) - 0.5) * TILE)


func _part(kind: String, at: Vector3, ink := Color.WHITE, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = kind
	node.mesh = _parts[kind]
	node.material_override = _paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	node.set_instance_shader_parameter(&"ink", ink)
	parent.add_child(node, true)
	return node


## The long west wall, one bay between two sconces at a time: framed records
## and the neon over the dance tiles.
func _dress_wall() -> void:
	const FACE := -12.23
	const POSTER := Vector3(12.23, 2.72, 2.0)
	var brass := _finish(Color("b98237"), 0.85, 0.34)
	var board := _finish(Color("10181f"), 0.0, 0.62)
	var frames := []
	var backs := []
	var discs := {}
	for bay: float in [-2.0, 6.0]:
		for i in 3:
			var at := Vector3(FACE, 2.62, bay + (i - 1) * 1.08)
			frames.append(Transform3D(Basis.from_scale(Vector3(0.05, 1.20, 0.94)), at))
			backs.append(Transform3D(Basis.from_scale(Vector3(0.05, 1.11, 0.85)), at + Vector3(0.012, 0, 0)))
			var vinyl: Color = [Color("e2a93f"), Color("c9d2d6"), Color("e0557f")][(i + int(bay > 0.0)) % 3]
			var face := at + Vector3(0.045, 0.10, 0)
			var up := Basis(Vector3.BACK, -PI / 2)
			for ring: Array in [[vinyl, 0.36, 0.0], [vinyl.darkened(0.45), 0.262, 0.004], [vinyl, 0.250, 0.006], [vinyl.darkened(0.45), 0.186, 0.008],
					[vinyl, 0.174, 0.010], [Color("171b22"), 0.118, 0.012], [Color("f3e2bd"), 0.092, 0.014], [Color("171b22"), 0.016, 0.016]]:
				if not discs.has(ring[0]):
					discs[ring[0]] = []
				discs[ring[0]].append(Transform3D(up * Basis.from_scale(Vector3(ring[1], 0.012, ring[1])), face + Vector3(ring[2], 0, 0)))
			frames.append(Transform3D(Basis.from_scale(Vector3(0.03, 0.10, 0.34)), at + Vector3(0.035, -0.43, 0)))
	var sign := Vector3(FACE, 2.72, 2.0)
	frames.append(Transform3D(Basis.from_scale(Vector3(0.05, 1.36, 3.06)), sign))
	backs.append(Transform3D(Basis.from_scale(Vector3(0.05, 1.27, 2.97)), sign + Vector3(0.012, 0, 0)))
	# Over the booths, the reason for all of this.
	frames.append(Transform3D(Basis.from_scale(Vector3(0.05, 1.36, 3.06)), POSTER))
	var box := BoxMesh.new()
	_hang(box, _finish(Color("e9d9b6"), 0.0, 0.8), [Transform3D(Basis.from_scale(Vector3(0.05, 1.24, 2.94)), POSTER - Vector3(0.012, 0, 0))])
	for line: Array in [["LAST NIGHT", 0.0026, 0.42, Color("7a2f4f")], ["CONFETTI BALL", 0.0062, 0.08, Color("b3264f")],
			["2,000 GUESTS   ·   ONE CLEANER", 0.0026, -0.38, Color("23454c")]]:
		var ink: Label3D = _venue.sign_text(line[0], POSTER + Vector3(-0.05, line[2], 0), line[3], line[1], -PI / 2)
		ink.outline_size = 0
	_hang(box, brass, frames)
	_hang(box, board, backs)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 1.0
	disc.radial_segments = 48
	disc.rings = 0
	for vinyl: Color in discs:
		_hang(disc, _finish(vinyl, 0.55, 0.30), discs[vinyl])
	for line: Array in [["DANCE", 0.0098, 0.16, ROSE], ["UNTIL IT IS CLEAN", 0.0030, -0.42, AQUA]]:
		var neon: Label3D = _venue.sign_text(line[0], sign + Vector3(0.05, line[2], 0), line[3].lightened(0.35), line[1], PI / 2)
		neon.outline_modulate = line[3].darkened(0.35)
		neon.outline_size = 10


static func _finish(tint: Color, metal: float, rough: float) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.albedo_color = tint
	finish.metallic = metal
	finish.roughness = rough
	# Dark walls light nothing. A little of its own keeps the colour readable.
	finish.emission_enabled = true
	finish.emission = tint
	finish.emission_energy_multiplier = 0.16
	return finish


func _hang(mesh: Mesh, finish: Material, poses: Array) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = poses.size()
	for i in poses.size():
		many.set_instance_transform(i, poses[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _lay_tiles() -> void:
	for i in 8:
		var p := tile_at(i)
		var ink := AQUA if (i % 4 + floori(i / 4.0)) % 2 == 0 else ROSE
		_part("TileFrame", Vector3(p.x, 0.0, p.y))
		var pane := _part("TileGlass", Vector3(p.x, 0.0, p.y), ink)
		pane.set_instance_shader_parameter(&"pane", 1.0)
		_glass.append(pane)
	for i in 8:
		_shoes.append(null)
	for step in 8:
		var i: int = STEPS[step]
		var p := tile_at(i)
		var next := tile_at(STEPS[(step + 1) % 8]) - p
		var ink := AQUA if (i % 4 + floori(i / 4.0)) % 2 == 0 else ROSE
		var shoe := _part("ShoeLeft" if step % 2 == 0 else "ShoeRight", Vector3(p.x, 0.0, p.y), ink)
		# The drawing points its toe to -Z. Turn it part of the way to the next step.
		shoe.rotation.y = clampf(wrapf(atan2(-next.x, -next.y), -PI, PI), -0.9, 0.9)
		shoe.scale = Vector3(1.55, 1.0, 1.55)
		shoe.set_instance_shader_parameter(&"pane", 2.0)
		_shoes[i] = shoe


func _dress_stage() -> void:
	for segment in 6:
		_strips.append(_part("StageStrip", Vector3((segment - 2.5) * 1.93, 0, -9.91), AQUA if segment < 2 else (GOLD if segment < 4 else ROSE)))
	for side in [-1.0, 1.0]:
		var cabinet := Node3D.new()
		add_child(cabinet)
		cabinet.position = Vector3(side * 6.38, 0, -9.80)
		cabinet.rotation.y = -side * 0.12
		for y in [0.43, 1.065]:
			_rings.append(_part("WooferRing", Vector3(0, y, 0), AQUA if side < 0 else ROSE, cabinet))


func _hang_lamps() -> void:
	var haze := ShaderMaterial.new()
	haze.shader = BEAM
	var cone := CylinderMesh.new()
	cone.top_radius = 0.13
	cone.bottom_radius = 0.74
	cone.height = BEAM_LONG
	cone.radial_segments = 28
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = haze
	for i in HEADS.size():
		var ink: Color = [AQUA, GOLD, GOLD, ROSE][i]
		_part("LampYoke", Vector3(HEADS[i], 5.275, -6.7))
		var head := Node3D.new()
		add_child(head)
		head.position = Vector3(HEADS[i], 4.935, -6.7)
		_heads.append(head)
		var can := _part("LampHead", Vector3.ZERO, ink, head)
		can.rotation.y = PI
		_lenses.append(can)
		var beam := MeshInstance3D.new()
		beam.mesh = cone
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.set_instance_shader_parameter(&"ink", ink)
		beam.rotation.x = PI / 2
		beam.position.z = -BEAM_LONG / 2 - 0.19
		head.add_child(beam)
		_beams.append(beam)
		if i in [1, 2]:
			var wash: SpotLight3D = _venue.wash_light(self, head.position, ink, 0.0, 9.5, 17.0)
			_washes.append(wash)
