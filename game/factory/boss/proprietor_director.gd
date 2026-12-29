extends RefCounted
## One attempt's observations. The director receives the fighters' positions
## and actions that have actually started. It has no player input or kit.
## Openers and links use separate decisions. A planted strike is immutable.
const Memory = preload("res://game/factory/boss/proprietor_memory.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
enum Band { OPENING, DUEL, LAST_CHIME }
const DUEL_AT := 0.65
const CHIME_AT := 0.30
const REACTION_CHANCE := [0.44, 0.53, 0.61]
const REACTION_DELAY := Vector2(0.20, 0.38)
const REACTION_COOLDOWN := Vector2(2.6, 5.3)
const PREDICT_CHANCE := 0.25
const MAX_LEAD := 1.1
const MIN_TELL := [0.40, 0.37, 0.34]
const REST := [Vector2(0.15, 0.34), Vector2(0.11, 0.28), Vector2(0.08, 0.23)]
const LINK_CHANCE := [0.60, 0.68, 0.76]
const SIGNATURE_REST := 30.0
const CHIME_REST := 20.0
const WAKE_HOLD := 0.20
const WAKE_REST := 14.0
## The long forehand sweeps past the front boot. The short reverse draw
## and the full turn need more space to keep the point outside his knees.
const OUTSIDE_STEP := {&"cleave": 1.25, &"backhand": 2.8, &"spin": 2.8, &"reap": 2.5}
const COOLDOWNS := {
	&"retreat": 8.0, &"spin": 5.0, &"claw": 4.0, &"leap": 6.0,
	&"dash": 8.0, &"cranes": 9.0, &"gust": 8.0, &"tidal": 15.0,
	&"needle": 2.5, &"kick": 5.0, &"lift": 3.5, &"snatch": 8.0, &"traverse": 5.5,
	&"false_hour": 6.5, &"stutter": 5.5, &"reap": 6.0, &"impale": 6.0,
	&"wing_cut": 6.0, &"plummet": 7.0, &"intercept": 6.0,
}
const LONG_REST := [&"overhead", &"leap", &"spin", &"reap", &"dash", &"tidal", &"cranes", &"impale", &"plummet", &"snatch"]

var rng := RandomNumberGenerator.new()
var memory := Memory.new()
var depth := 0
var signature := 0
var exchanges := 0
var _wing_time := INF
var _cancel_at := INF
var _reenter := false
var _last_link: StringName = &""
var _fatigue := 0.0
var _last_answer: StringName = &""
var _recent_hits := {}
var band := Band.OPENING
var time := 0.0
var gap := 0.0
var ahead := Vector3.FORWARD
var winged := false
var pinned := false
var can_retreat := false
var visible := false
var stride := 1.0
var glove := true
var orbit := 0.0
var backing := 0.0
var retreats := 0
var shots := 0
var cuts := 0
var sidestep_until := 0.0
var answer_at := INF
var notice_after := 0.0
var last_reactive := false
var last_attack: StringName = &""
var previous_opener: StringName = &""
var last_opener: StringName = &""
var last_hit := false
var second_beat := false
var cooldowns := {}
var misses := {}
var _ready_for_chime := 0.0
var _answer: StringName = &""
var _action: StringName = &""
var _last_cut := -INF
var _last_shot := -INF
var _last_roll := -INF
var _heading := Vector3.ZERO
var _steady := 0.0
var _rear := false
var _tangent := 0.0
var _last_crossing := -INF
var _crossing_side := 0.0

static func pressure(ratio: float) -> Band:
	if ratio <= CHIME_AT:
		return Band.LAST_CHIME
	return Band.DUEL if ratio <= DUEL_AT else Band.OPENING


## The plaza has no internal sight blockers. A player behind the mask is
## audible at close range, but cannot be read or targeted by a prediction.
func survey(now: float, delta: float, health: float, wings: bool, boss: Vector3,
		forward: Vector3, player: Vector3, velocity: Vector3) -> void:
	time = now
	band = pressure(health)
	if wings and not winged:
		_wing_time = now
	winged = wings
	var offset := (player - boss).slide(Vector3.UP)
	gap = offset.length()
	ahead = offset / maxf(0.01, gap)
	var facing := forward.dot(ahead)
	visible = facing > 0.36 and gap > 1.25 and gap < 16.0
	memory.update(time, delta, visible)
	_fatigue = move_toward(_fatigue, 0.0, 0.15 * delta)
	_rear = facing < 0.2 and gap < 5.2
	pinned = player.length() >= Arena.WALK_RADIUS - 3.6
	can_retreat = (boss - ahead * 4.6).length() < Arena.BOSS_RADIUS - 0.2
	_tangent = velocity.dot(ahead.cross(Vector3.UP)) if visible else 0.0
	var across := gap < 6.5 and absf(_tangent) > 1.8
	if across:
		_last_crossing = time
		_crossing_side = signf(_tangent)
	orbit = clampf(orbit + delta * (1.0 if across else -0.65), 0.0, 2.0)
	var leaving := visible and gap > 4.6 and velocity.dot(ahead) > 1.1
	backing = clampf(backing + delta * (1.0 if leaving else -0.65), 0.0, 2.0)
	if not visible or velocity.length() < 1.9 or _heading.normalized().dot(velocity.normalized()) < 0.90:
		_steady = 0.0
		_heading = velocity if visible else Vector3.ZERO
	else:
		_steady += delta
		_heading = _heading.lerp(velocity, 1.0 - exp(-6.0 * delta))
	if time - _last_cut > 1.8:
		cuts = 0
	if time - _last_shot > 1.2:
		shots = 0
	if time - _last_roll > 4.2:
		retreats = 0
	if not visible or time > answer_at + 0.08:
		forget_answer()


## One draw per visible event, with a short memory for repeated actions.
## A dodge counts only after the roll starts. Even a failed roll of the dice
## consumes that event. A feint cannot be retried on every frame of a drink.
func observe(action: StringName, swing: bool, shot: bool, retreat: bool, free_in: float,
		roll := Vector3.ZERO, premature := false) -> void:
	var reason := action if action != _action else &""
	_action = action
	if not visible:
		return
	if reason:
		memory.see(time, reason)
	if swing:
		memory.see(time, &"swing")
		cuts += 1
		_last_cut = time
		if cuts == 3:
			reason = &"flurry"
	if shot:
		memory.see(time, &"shot")
		shots += 1
		_last_shot = time
		if shots == 4:
			reason = &"volley"
	if retreat or not roll.is_zero_approx():
		var direction := &"out" if retreat else memory.classify(roll, ahead)
		memory.see(time, direction)
		if premature:
			memory.see(time, &"early")
		retreats = retreats + 1 if retreat else 0
		if retreats == 2 or time - _last_roll < 1.18 or absf(memory.repeated_side(time)) > 0.0:
			reason = &"rolls"
		_last_roll = time
	if reason == &"" or is_finite(answer_at) or last_reactive:
		return
	if free_in > REACTION_DELAY.y or time < notice_after or not _can_answer(reason):
		return
	var chance: float = REACTION_CHANCE[band] + (0.08 if winged else 0.0)
	if reason == &"drink":
		chance += 0.12
	if rng.randf() < minf(0.84, chance):
		_answer = reason
		answer_at = time + rng.randf_range(maxf(REACTION_DELAY.x, free_in), REACTION_DELAY.y)


func _can_answer(reason: StringName) -> bool:
	if not visible or pinned:
		return false
	match reason:
		&"flurry":
			return gap < 4.8
		&"rolls":
			return gap < 11.0
		&"volley":
			return gap > 4.0 and gap < 14.0
		_:
			return gap < 14.0


func forget_answer() -> void:
	_answer = &""
	answer_at = INF


func interrupt() -> void:
	forget_answer()
	memory.obscure()
	_cancel_at = INF
	_reenter = false
	depth = 0
	signature = 0
	sidestep_until = 0.0
	_steady = 0.0
	second_beat = false


func available(kind: StringName) -> bool:
	return time >= float(cooldowns.get(kind, 0.0))


## A shot has already landed before the sidestep can begin. No invincibility,
## no root motion override, and the pause is an opportunity to change aim.
func answer() -> StringName:
	if time < answer_at:
		return &""
	var reason := _answer
	forget_answer()
	if not _can_answer(reason) or last_reactive or time < notice_after:
		return &""
	var pool := []
	match reason:
		&"volley":
			_offer(pool, &"sidestep", 2.0)
			if gap < 5.0:
				_offer(pool, &"traverse", 2.0)
		&"flurry":
			_offer(pool, &"traverse", 1.5)
			if gap < 3.2:
				_offer(pool, &"kick", 1.35)
			if can_retreat:
				_offer(pool, &"retreat", 1.45)
		&"rolls":
			if gap < 5.3:
				_offer(pool, _sweep_against(memory.repeated_side(time)), 1.6)
				_offer(pool, &"false_hour", 1.4)
			_offer(pool, &"stutter", 3.4 if retreats > 0 else 0.8)
		_:
			if gap <= 8.6:
				_offer(pool, &"intercept", 7.0 if reason == &"drink" else 3.8)
			if gap <= 3.8:
				_offer(pool, &"needle", 3.0)
				_offer(pool, &"flick", 1.2)
				if gap < 3.0:
					_offer(pool, &"kick", 1.5)
			elif gap < 9.5:
				_offer(pool, &"thrust", 3.2)
				_offer(pool, &"impale", 0.8)
			else:
				_offer(pool, &"impale", 1.65)
				_offer(pool, &"wing_cut" if winged else &"leap", 1.0)
	var kind := _pick(pool)
	if kind == &"":
		return &""
	last_reactive = true
	_last_answer = reason
	notice_after = time + rng.randf_range(REACTION_COOLDOWN.x, REACTION_COOLDOWN.y)
	if kind == &"sidestep":
		sidestep_until = time + 0.41
		_reenter = true
	return kind


## Decide once from sustained travel. A reversal beats the stored guess.
func prediction(kind: StringName) -> Vector3:
	if not visible or band == Band.OPENING or _steady < 0.42 or pinned or last_reactive:
		return Vector3.ZERO
	if kind not in [&"leap", &"thrust", &"dash", &"wing_cut", &"impale", &"stutter"] or rng.randf() >= PREDICT_CHANCE:
		return Vector3.ZERO
	return (_heading * 0.22).limit_length(MAX_LEAD)


func _third_opener(kind: StringName) -> bool:
	return kind == last_opener and kind == previous_opener


func _sweep_against(side: float) -> StringName:
	# The edge must travel against the runner, just as it does on an
	# opening turn. A guessed side is used only after the observed habit.
	return &"spin" if side >= 0.0 else &"reap"


func _offer(pool: Array, kind: StringName, weight: float) -> void:
	if weight <= 0.0 or not available(kind) or _third_opener(kind):
		return
	# Prefer a different approach after whiffing. Keep some fallibility.
	if kind == last_attack or kind == last_opener:
		weight *= 0.14
	if kind == previous_opener:
		weight *= 0.52
	if int(misses.get(kind, 0)) >= 2:
		weight *= 0.24
	# A successful tool is worth another try later, never a guaranteed loop.
	if time < float(_recent_hits.get(kind, -INF)) + 12.0:
		weight *= 1.18
	if kind == _last_link:
		weight *= 0.55
	pool.append([kind, weight])


func _pick(pool: Array) -> StringName:
	var total := 0.0
	for item: Array in pool:
		total += float(item[1])
	if total <= 0.0:
		return &""
	var ticket := rng.randf() * total
	for item: Array in pool:
		ticket -= float(item[1])
		if ticket <= 0.0:
			return item[0]
	return pool.back()[0]

## Openers depend on where Nick is now. Only sustained travel and gestures
## which have cleared the perception delay can bias a particular answer.
func opener() -> StringName:
	var pool := []
	var pursuing := visible and gap > 4.5 and (backing > 0.53 or memory.away >= 1.5)
	# When the mask loses sight of a close orbit, use the last observed
	# side briefly. A reversal behind him can bait the wrong full turn.
	var circling := orbit > 0.30 and time - _last_crossing < 0.92 and not pursuing
	var lateral := memory.repeated_side(time) if visible else 0.0
	var greedy := visible and memory.aggression > 1.6
	var bait := visible and (memory.panic > 0.2 or memory.early > 1.4)
	if gap <= 5.6:
		var side := _crossing_side if circling else lateral
		if _rear:
			_offer(pool, &"spin", 3.0 if side >= 0.0 else 0.7)
			_offer(pool, &"reap", 3.0 if side <= 0.0 else 0.7)
			# Don't stab into empty space if both turns are still on cooldown.
			return _pick(pool)
		_offer(pool, &"cleave", 3.8 if side > 0.0 else 0.48 if side < 0.0 else 1.5)
		_offer(pool, &"overhead", 0.08 if circling or _rear or pursuing or orbit > 0.64 else 1.1)
		if gap < 4.65:
			_offer(pool, &"backhand", 3.8 if side < 0.0 else 0.48 if side > 0.0 else 0.81)
			_offer(pool, &"flick", 1.72 if greedy else 0.85)
			_offer(pool, &"lift", 0.93 if gap < 3.65 else 0.52)
			_offer(pool, &"traverse", 2.6 if greedy or memory.fire >= 1.7 else 0.52)
			if can_retreat:
				_offer(pool, &"retreat", 1.78 if greedy or pinned else 0.48)
		if gap < 3.65 and not circling:
			if glove:
				_offer(pool, &"claw", 1.00)
				_offer(pool, &"snatch", 1.42 if memory.inward >= 1.4 else 0.61)
			_offer(pool, &"needle", 2.25 if greedy else 0.79)
			if gap < 3.12:
				_offer(pool, &"kick", 1.98 if greedy else 0.75)
		if gap > 3.35:
			_offer(pool, &"thrust", 2.9 if pursuing else 0.67)
		if circling or lateral != 0:
			_offer(pool, &"spin", 5.6 if side >= 0.0 else 1.6)
			_offer(pool, &"reap", 6.5 if side < 0.0 else 1.6)
		else:
			_offer(pool, &"spin", 0.32)
			_offer(pool, &"reap", 0.25)
		if not pinned and not _rear:
			_offer(pool, &"false_hour", 2.64 if bait else 0.90 if winged else 0.50)
		if winged and gap > 2.1:
			_offer(pool, &"gust", 0.44)
	elif gap <= 9.0:
		_offer(pool, &"thrust", (2.2 if pursuing else 1.25) * stride)
		if gap <= 6.35 and not pursuing:
			_offer(pool, &"cleave", 0.82)
		if not pinned:
			_offer(pool, &"leap", 0.90)
			_offer(pool, &"impale", (2.1 if pursuing else 0.7) * stride)
			if winged and gap > 7.25:
				_offer(pool, &"dash", 1.18 * stride)
		if gap >= 6.0 and (band != Band.OPENING or pinned or pursuing or memory.fire >= 2.5):
			_offer(pool, &"cranes", 1.6 if memory.fire >= 2.5 or pursuing else 0.52)
	elif gap <= 16.0:
		_offer(pool, &"cranes", 1.15 if memory.fire >= 2.5 or pinned else 0.67)
		if not pinned:
			_offer(pool, &"leap", 1.15)
			_offer(pool, &"impale", 1.4 * stride)
			if winged:
				_offer(pool, &"dash", 1.45 * stride)
	if gap > 3.1 and gap < 9.6 and not pinned and not circling:
		_offer(pool, &"stutter", 2.8 if bait or pursuing else 0.76)
	if winged and not pinned:
		if gap > 3.25 and gap < 15.0:
			_offer(pool, &"tidal", 0.85 if band == Band.LAST_CHIME else 0.53)
			_offer(pool, &"wing_cut", 2.2 if pursuing else 1.06)
		if gap > 2.15 and gap < 12.0:
			_offer(pool, &"plummet", 1.45 if greedy else 0.84)
	return _pick(pool)


## The animation clock scales only the draw. The edge, recovery, physical
## path and full damage stay authored. The plant locks aim before any hold.
func _beat(kind: StringName, held := 0.0, chime := false, follow := false, part := 0) -> Dictionary:
	var blade := Rig.MOVES.has(kind)
	var tell: float = Rig.MOVES[kind].tell if blade else Attacks.TELEGRAPH[kind]
	var scale := 1.0
	if blade:
		scale = rng.randf_range(0.88, 1.09) - (0.05 if winged else 0.0)
		if follow and kind not in LONG_REST:
			scale *= rng.randf_range(0.75, 0.92)
		if last_reactive and not follow and _last_answer in [&"drink", &"charge", &"reload"]:
			scale = 0.54 if kind == &"thrust" else 0.70
		if kind in [&"false_hour", &"stutter", &"plummet"]:
			scale = maxf(scale, 0.90)
		if part == 1:
			scale = 1.15
	# The stop-thrust is a response only. Even the fastest one has the
	# last phase's full cue, after the separate human reaction delay.
	var minimum: float = MIN_TELL[Band.LAST_CHIME if kind == &"intercept" else band]
	var tempo := maxf(minimum / tell, scale)
	var opts := {"tempo":tempo, "hold":held, "chime":chime, "signature":part, "link":false}
	if kind == &"traverse":
		var habit := memory.repeated_side(time)
		opts.side = signf(habit) if habit != 0.0 and rng.randf() < 0.73 else (1.0 if rng.randf() < 0.5 else -1.0)
	if OUTSIDE_STEP.has(kind) and can_retreat and gap < 4.7 and orbit > 0.50:
		opts.withdraw = OUTSIDE_STEP[kind]
	var next_depth := depth + 1 if follow else 1
	var limit := 4 if winged else 3
	if part > 0:
		opts.link = part < 3
	elif blade and not chime and not pinned and not last_reactive and next_depth < limit and Rig.MOVES[kind].chain < Rig.MOVES[kind].end:
		var chance: float = LINK_CHANCE[band] + (0.09 if winged else 0.0)
		if kind in [&"retreat", &"flick", &"wing_cut"]:
			chance += 0.21
		if memory.aggression > 1.8 or memory.panic > 0.4:
			chance += 0.13
		chance -= 0.11 * (next_depth - 1) + _fatigue * 0.13
		opts.link = rng.randf() < clampf(chance, 0.14, 0.95)
	return {"kind":kind, "opts":opts}


func _hold_for(kind: StringName, follow: bool) -> float:
	if kind not in [&"overhead", &"thrust", &"backhand", &"lift", &"snatch", &"stutter", &"plummet", &"reap"]:
		return 0.0
	var repeated := memory.panic > 0.15 or memory.early > 1.35
	var chance := 0.61 if repeated else 0.22
	if winged:
		chance += 0.12
	if kind == &"stutter" or rng.randf() < chance:
		return rng.randf_range(0.16, 0.43 if follow else 0.54)
	return 0.0


## A plan spends only the opener. Two ticks offer the *possibility* of a
## link. The choice of attack, timing and even whether to follow is made
## from a new survey after the live edge has passed Nick.
func plan() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if time < answer_at and is_finite(answer_at):
		return result
	var reply := answer()
	if reply == &"sidestep":
		return result
	last_reactive = reply != &""
	if last_reactive:
		result.append(_beat(reply, 0.26 if _last_answer == &"rolls" else 0.0))
		return result
	if _reenter:
		_reenter = false
		var chase := &"thrust" if gap >= 4.6 else &"flick"
		if visible and not pinned and gap < 9.6 and not _third_opener(chase) and available(chase):
			result.append(_beat(chase))
			return result
	# The Thirteenth Hour starts with a banking cut. Its middle stroke
	# reads the escape and the final plunge has its own plant and ring.
	if winged and time - _wing_time > 4.0 and visible and not pinned and gap < 12.0 \
			and available(&"signature") and available(&"wing_cut") and available(&"plummet") \
			and not _third_opener(&"wing_cut") and rng.randf() < 0.48:
		result.append(_beat(&"wing_cut", 0.23, false, false, 1))
		return result
	if not winged and visible and not pinned and gap >= 7.0 and backing > 1.1 \
			and available(&"wake") and available(&"leap") and not _third_opener(&"leap") \
			and int(misses.get(&"leap", 0)) + int(misses.get(&"thrust", 0)) + int(misses.get(&"impale", 0)) >= 2:
		result.append(_beat(&"leap", WAKE_HOLD))
		result[0].opts.wake = true
		return result
	# After chasing a circling gunner as far as the rail, cut in on
	# foot and come within sweep range before committing the next blow.
	if pinned and gap > 4.65 and absf(_tangent) > 1.8 and not available(&"cranes"):
		return result
	var first := opener()
	if not first:
		return result
	var chime := band == Band.LAST_CHIME and first == &"overhead" and gap < 5.0 \
			and not pinned and time >= _ready_for_chime and rng.randf() < 0.82
	var beat := _beat(first, 0.44 if chime else _hold_for(first, false), chime)
	if not chime and visible and not pinned and first in [&"cleave", &"thrust", &"overhead"] \
			and available(&"evade") and rng.randf() < (0.22 if winged else 0.12):
		beat.opts.cancel = rng.randf_range(0.29, 0.47)
	result.append(beat)
	return result

## Links are requested once, immediately after an active frame. Retreat,
## flanking, the rim, a broken glove or a cooldown may remove candidates.
func can_follow(kind: StringName) -> bool:
	if pinned or (last_hit and signature == 0) or not available(kind):
		return false
	# Passing the shoulder normally earns the entire recovery. During the
	# signature, a blind turn can sweep both sides. A plunge begun while he
	# cannot see Nick stays on its original heading. Only the ring reaches back.
	var blind_turn := signature == 1 and kind in [&"spin", &"reap"]
	var last_drop := signature == 2 and kind == &"plummet"
	if not visible and not (blind_turn or last_drop):
		return false
	if kind in [&"claw", &"snatch"] and not glove:
		return false
	if kind in [&"dash", &"wing_cut", &"plummet"] and not winged:
		return false
	match kind:
		&"leap", &"dash", &"impale": return gap >= 5.0 and gap <= 13.5
		&"wing_cut", &"plummet": return gap <= 13.5
		&"thrust", &"stutter": return gap > 3.25 and gap <= 9.4
		&"overhead", &"traverse", &"retreat": return gap < 4.7
		&"claw", &"snatch", &"needle": return gap < 3.8
		&"kick": return gap < 3.05
		_: return gap < 5.4


func _link(pool: Array, kind: StringName, weight: float) -> void:
	if kind != last_attack and can_follow(kind):
		_offer(pool, kind, weight)


func follow_up() -> Dictionary:
	if pinned or (signature == 0 and (not visible or last_hit)):
		return {}
	if signature == 2:
		return _beat(&"plummet", rng.randf_range(0.14, 0.32), false, true, 3) if can_follow(&"plummet") else {}
	var pool := []
	var away := backing > 0.36 or memory.away >= 1.4
	var rolled := time - memory.last_roll < 1.04
	var sideways := memory.repeated_side(time)
	var early := memory.panic > 0.1 or memory.early > 1.25
	var attacking := memory.aggression >= 1.52 or memory.gesture == &"charge"
	if signature == 1:
		if not visible or sideways != 0.0:
			_link(pool, &"spin", 2.7 if _crossing_side > 0.0 else 1.2)
			_link(pool, &"reap", 2.7 if _crossing_side < 0.0 else 1.2)
		_link(pool, &"lift", 1.6)
		_link(pool, &"backhand", 2.1 if sideways < 0.0 else 0.9)
		_link(pool, &"flick", 1.2)
		_link(pool, &"thrust", 2.7 if away else 0.9)
		_link(pool, &"dash", 1.6)
		if pool.is_empty() and visible:
			_link(pool, &"impale", 1.0)
	else:
		# A hesitation or an actual early stop, even after a familiar draw.
		if rng.randf() < (0.04 if attacking or rolled or last_attack == &"retreat" else 0.13):
			return {}
		_link(pool, &"flick", 1.8 if last_attack in [&"backhand", &"claw", &"traverse"] else 0.67)
		_link(pool, &"backhand", 3.0 if last_attack in [&"cleave", &"flick", &"false_hour"] else 0.70)
		_link(pool, &"cleave", 2.5 if last_attack in [&"backhand", &"traverse"] else 0.63)
		_link(pool, &"lift", 1.4 if memory.inward > 1.0 else 0.80)
		_link(pool, &"overhead", 1.6 if early else 0.49)
		_link(pool, &"needle", 2.4 if attacking else 0.52)
		_link(pool, &"kick", 1.65 if attacking else 0.37)
		_link(pool, &"snatch", 1.38 if memory.inward > 1.0 else 0.21)
		_link(pool, &"traverse", 1.9 if attacking or memory.fire >= 1.6 else 0.33)
		if can_retreat and depth < 2:
			_link(pool, &"retreat", 1.6 if attacking else 0.35)
		if sideways != 0.0 or orbit > 0.46:
			_link(pool, _sweep_against(sideways if sideways != 0.0 else _crossing_side), 3.2)
		_link(pool, &"thrust", 2.7 if away or memory.gesture == &"drink" else 0.98)
		_link(pool, &"stutter", 3.6 if away or early else 0.67)
		_link(pool, &"impale", 2.25 if away else 0.80)
		_link(pool, &"leap", 1.20)
		if winged:
			_link(pool, &"false_hour", 2.64 if early else 0.82)
			_link(pool, &"dash", 1.8)
			_link(pool, &"wing_cut", 1.37)
			_link(pool, &"plummet", 3.35 if last_attack == &"wing_cut" else 0.69)
	var next := _pick(pool)
	if not next:
		return {}
	var chime := next == &"overhead" and band == Band.LAST_CHIME and time >= _ready_for_chime
	var beat := _beat(next, 0.44 if chime else _hold_for(next, true), chime, true, 2 if signature == 1 else 0)
	if signature == 1 and next in [&"spin", &"reap"]:
		# The point has to pass both shoulders before the dive, even if
		# he's forced to make this turn without seeing Nick.
		beat.opts.withdraw = 0.0
	return beat


## One evasive branch during the unplanted part of a tell. He can guess
## wrong. There is no invulnerability and no further cancel on re-entry.
func slip_from_windup(at: float) -> bool:
	if at < _cancel_at:
		return false
	_cancel_at = INF
	if pinned or not visible or not available(&"evade"):
		return false
	if memory.aggression < 1.0 and memory.fire < 1.0 and time - memory.last_roll > 0.95 and rng.randf() > 0.35:
		return false
	cooldowns[&"evade"] = time + 7.0
	sidestep_until = time + (0.34 if winged else 0.43)
	_reenter = true
	_last_link = last_attack
	return true


func started(kind: StringName, follow: bool, chime: bool, wake := false, opts := {}) -> void:
	forget_answer()
	second_beat = follow
	depth = depth + 1 if follow else 1
	signature = int(opts.get("signature", 0))
	_cancel_at = float(opts.get("cancel", INF))
	if signature == 1:
		cooldowns[&"signature"] = time + SIGNATURE_REST
	if follow:
		_last_link = kind
		_fatigue = minf(_fatigue + 0.91, 3.0)
	else:
		exchanges += 1
		previous_opener = last_opener
		last_opener = kind
	last_attack = kind
	last_hit = false
	if COOLDOWNS.has(kind):
		cooldowns[kind] = time + float(COOLDOWNS[kind])
	if chime:
		_ready_for_chime = time + CHIME_REST
	if wake:
		cooldowns[&"wake"] = time + WAKE_REST


func landed(source: StringName) -> void:
	if source == last_attack or (source == &"crane" and last_attack == &"cranes") \
			or (source == &"shockwave" and last_attack in [&"gust", &"overhead", &"leap", &"plummet"]):
		last_hit = true
		_recent_hits[last_attack] = time
		misses.erase(last_attack)


func finished(kind: StringName) -> void:
	_cancel_at = INF
	if not last_hit:
		misses[kind] = mini(2, int(misses.get(kind, 0)) + 1)


func link_pause() -> float:
	if signature > 0:
		return 0.045
	if rng.randf() < (0.20 if winged else 0.12):
		return rng.randf_range(0.22, 0.38)
	return rng.randf_range(0.025, 0.115)


func rest() -> float:
	var bounds: Vector2 = REST[band]
	var pause := rng.randf_range(bounds.x, bounds.y)
	if last_attack in LONG_REST or depth >= 3:
		pause += 0.30
	elif second_beat:
		pause += 0.14
	if last_hit:
		pause += 0.23
	elif _rear:
		pause += 0.35
	elif rng.randf() < 0.09:
		pause += rng.randf_range(0.18, 0.34)
	return pause


func footwork(origin: Vector3, circle: float) -> Vector3:
	var side := ahead.cross(Vector3.UP)
	var across := side * circle
	var want: Vector3
	if time < sidestep_until:
		want = across * (7.9 if winged else 7.1) - ahead * 1.46
	elif pinned and gap > 4.6 and absf(_tangent) > 1.8:
		# Intercept along the inner lane. Running directly after an orbit
		# at the outer rail would keep him perpetually one step behind.
		want = ahead * 7.2 + side * clampf(_tangent * 0.74, -4.0, 4.0)
	elif backing > 0.8 and gap > 4.6 and gap < 13.0 and absf(_tangent) > 1.8:
		# Match part of an outward strafe on foot, before committing.
		want = ahead * 6.7 + side * clampf(_tangent * 0.7, -2.5, 2.5)
	elif gap > 9.0:
		want = ahead * (8.1 if gap > 13.0 else 6.6)
	elif gap > 4.6:
		want = ahead * (6.45 if backing > 0.46 else 3.2) + across * 0.95
	elif (orbit > 0.55 or _rear) and gap < 3.5 and can_retreat:
		# Take a diagonal step out of a tight orbit between attacks.
		if visible and absf(_tangent) > 1.8:
			across = side * signf(_tangent)
		want = across * 2.9 - ahead * 4.5
	else:
		# Cut across a repeated orbit to regain the middle. Give up space
		# after a hit, or if the player's back is against the wall.
		if orbit > 0.8 and absf(_tangent) > 1.8:
			across = side * signf(_tangent)
		var back := pinned or last_hit or gap < 2.65
		want = across * 1.75 - ahead * (1.8 if back else -0.95)
	if origin.length() > Arena.BOSS_RADIUS - 3.5 and gap < 5.5:
		want -= origin.normalized() * (3.4 * smoothstep(Arena.BOSS_RADIUS - 3.5, Arena.BOSS_RADIUS, origin.length()))
	return want * (1.12 if winged else 1.0) * lerpf(0.96, 1.05, float(band) * 0.5) * lerpf(1.0, stride, 0.45)
