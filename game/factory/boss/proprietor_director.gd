extends RefCounted
## One attempt's observations. The director receives the fighters' positions
## and actions that have actually started. It has no player input or kit.
## Only a free Proprietor may spend a decision. The rig owns the whole strike.
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Arena = preload("res://game/factory/boss/boss_arena.gd")
enum Band { OPENING, DUEL, LAST_CHIME }
const DUEL_AT := 0.65
const CHIME_AT := 0.30
const REACTION_CHANCE := [0.0, 0.18, 0.22]
const REACTION_DELAY := Vector2(0.40, 0.70)
const REACTION_COOLDOWN := Vector2(6.0, 10.0)
const PREDICT_CHANCE := 0.25
const MAX_LEAD := 1.1
const MIN_TELL := [0.95, 0.84, 0.78]
const REST := [Vector2(0.80, 1.02), Vector2(0.63, 0.86), Vector2(0.52, 0.76)]
const NEXT_BEAT := 0.20
const PAIR_CHANCE := [0.0, 0.42, 0.53]
const CHIME_REST := 20.0
const WAKE_HOLD := 0.20
const WAKE_REST := 14.0
## The long forehand sweeps past the front boot. The short reverse draw
## and the full turn need more space to keep the point outside his knees.
const OUTSIDE_STEP := {&"cleave": 1.25, &"backhand": 2.8, &"spin": 2.8}
const COOLDOWNS := {
	&"retreat": 8.0, &"spin": 5.0, &"claw": 4.0, &"leap": 6.0,
	&"dash": 8.0, &"cranes": 9.0, &"gust": 8.0, &"tidal": 15.0,
}
const LONG_REST := [&"overhead", &"leap", &"spin", &"dash", &"tidal", &"cranes"]

var rng := RandomNumberGenerator.new()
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
	winged = wings
	var offset := (player - boss).slide(Vector3.UP)
	gap = offset.length()
	ahead = offset / maxf(0.01, gap)
	var facing := forward.dot(ahead)
	visible = facing > 0.36 and gap > 1.25 and gap < 16.0
	_rear = facing < 0.2 and gap < 5.2
	pinned = player.length() >= Arena.WALK_RADIUS - 3.6
	can_retreat = (boss - ahead * 4.6).length() < Arena.BOSS_RADIUS - 0.2
	_tangent = velocity.dot(ahead.cross(Vector3.UP)) if visible else 0.0
	var across := gap < 6.5 and absf(_tangent) > 1.8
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
func observe(action: StringName, swing: bool, shot: bool, retreat: bool, free_in: float) -> void:
	var reason := action if action != _action else &""
	_action = action
	if not visible:
		return
	if swing:
		cuts += 1
		_last_cut = time
		if cuts == 3:
			reason = &"flurry"
	if shot:
		shots += 1
		_last_shot = time
		if shots == 4:
			reason = &"volley"
	if retreat:
		retreats += 1
		_last_roll = time
		if retreats == 2:
			reason = &"rolls"
	if reason == &"" or band == Band.OPENING or is_finite(answer_at) or last_reactive:
		return
	if free_in > REACTION_DELAY.y or time < notice_after or not _can_answer(reason):
		return
	if rng.randf() < REACTION_CHANCE[band]:
		_answer = reason
		answer_at = time + rng.randf_range(maxf(REACTION_DELAY.x, free_in), REACTION_DELAY.y)


func _can_answer(reason: StringName) -> bool:
	if not visible or pinned:
		return false
	match reason:
		&"flurry":
			return can_retreat and gap < 4.2 and available(&"retreat")
		&"rolls":
			return gap > 4.0 and gap < 9.0
		&"volley":
			return gap > 4.0 and gap < 14.0
		_:
			return gap > 3.5 and gap < 13.0


func forget_answer() -> void:
	_answer = &""
	answer_at = INF


func interrupt() -> void:
	forget_answer()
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
	var kind: StringName = &"thrust"
	if reason == &"volley":
		kind = &"sidestep"
	elif reason == &"flurry":
		kind = &"retreat"
	elif gap >= 8.6:
		kind = &"leap"
	if not available(kind) or kind == last_attack or _third_opener(kind):
		return &""
	last_reactive = true
	notice_after = time + rng.randf_range(REACTION_COOLDOWN.x, REACTION_COOLDOWN.y)
	if kind == &"sidestep":
		sidestep_until = time + 0.68
	return kind


## Decide once from sustained travel. A reversal beats the stored guess.
func prediction(kind: StringName) -> Vector3:
	if not visible or band == Band.OPENING or _steady < 0.42 or pinned or last_reactive:
		return Vector3.ZERO
	if kind not in [&"leap", &"thrust", &"dash"] or rng.randf() >= PREDICT_CHANCE:
		return Vector3.ZERO
	return (_heading * 0.22).limit_length(MAX_LEAD)


func _third_opener(kind: StringName) -> bool:
	return kind == last_opener and kind == previous_opener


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

## The shared opening teaches the blade and the leap. A broken knee makes
## the planted or ranged alternatives more attractive. At the rim, leave
## a way back in instead of charging Nick into the wall.
func opener() -> StringName:
	var pool := []
	var early := band == Band.OPENING
	var pursuing := backing > 0.8 and visible and gap > 4.5
	var circling := orbit > 0.55 and absf(_tangent) > 1.8 and not pursuing
	if gap <= 5.6:
		# Start the blade on the side he keeps running towards. If Nick
		# stops or swaps shoulders, the choice is already made.
		var cut_across := circling and visible
		_offer(pool, &"cleave", (3.8 if _tangent > 0.0 else 0.48) if cut_across else 1.35)
		_offer(pool, &"overhead", 0.18 if circling or _rear or pursuing else 1.15 if pinned else 0.95)
		if gap > 3.35:
			_offer(pool, &"thrust", 2.8 if pursuing else 1.1 if retreats >= 2 else 0.58)
		if gap < 4.65:
			_offer(pool, &"backhand", (3.8 if _tangent < 0.0 else 0.48) if cut_across else 0.65)
		if circling or _rear:
			_offer(pool, &"spin", 4.0)
		if not early:
			if gap < 3.65 and glove:
				_offer(pool, &"claw", 0.84)
			if gap < 4.5 and can_retreat:
				_offer(pool, &"retreat", 1.65 if cuts >= 2 or pinned else 0.72)
			if not circling and not _rear:
				_offer(pool, &"spin", 0.36)
			if winged and gap > 2.1:
				_offer(pool, &"gust", 0.6)
	elif gap <= 9.0:
		_offer(pool, &"thrust", (1.9 if retreats >= 2 else 1.15) * stride)
		if gap <= 6.35 and not pursuing:
			_offer(pool, &"cleave", 0.82)
		if not pinned:
			_offer(pool, &"leap", 0.66)
			if winged and gap > 7.25:
				_offer(pool, &"dash", 0.75 * stride)
		if gap >= 6.0 and (not early or pinned or backing > 0.8 or shots >= 3):
			_offer(pool, &"cranes", 2.7 if shots >= 3 or backing > 0.8 else 0.55)
	elif gap <= 16.0:
		_offer(pool, &"cranes", 1.15 if shots >= 3 or pinned else 0.75)
		if not pinned:
			_offer(pool, &"leap", 1.0)
			if winged:
				_offer(pool, &"dash", 1.15 * stride)
	if winged and gap > 3.25 and gap < 15.0 and not pinned:
		_offer(pool, &"tidal", 1.1 if band == Band.LAST_CHIME else 0.65)
	return _pick(pool)


func _beat(kind: StringName, held := 0.0, chime := false) -> Dictionary:
	var tell: float = Rig.MOVES[kind].tell if Rig.MOVES.has(kind) else Attacks.TELEGRAPH[kind]
	var tempo := maxf(MIN_TELL[band] / tell, 1.08 if band == Band.OPENING else 1.0)
	return {"kind":kind, "opts":{"tempo":tempo, "hold":held, "chime":chime}}


## At most two blows. The second gets its own full tell and is declined if
## Nick has left the lane or taken damage by the time the first one ends.
func plan() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if time < answer_at and is_finite(answer_at):
		return result
	var reply := answer()
	if reply == &"sidestep":
		return result
	var first := reply if reply else opener()
	if not first:
		return result
	last_reactive = reply != &""
	var chime := band == Band.LAST_CHIME and first in [&"cleave", &"overhead"] and gap < 5.0 \
			and not pinned and time >= _ready_for_chime and rng.randf() < 0.75
	if chime and first == &"overhead":
		result.append(_beat(first, 0.44, true))
		return result
	# A prolonged retreat can put every short weapon out of reach. After
	# two missed lunges, let him plant the blade and send one ring instead.
	# This is a longer single tell. No ring is added to a reactive leap.
	if first == &"leap" and not last_reactive and not winged and visible and not pinned \
			and gap >= 7.0 and backing > 1.1 and available(&"wake") \
			and int(misses.get(&"leap", 0)) + int(misses.get(&"thrust", 0)) >= 2:
		result.append(_beat(first, WAKE_HOLD))
		result[0].opts.wake = true
		return result
	var hold := 0.0
	if not last_reactive and not chime and band != Band.OPENING and first in [&"overhead", &"thrust"]:
		hold = 0.26 if rng.randf() < 0.35 else 0.0
	result.append(_beat(first, hold))
	# Set an outside foot before a wide cut if Nick keeps running inside
	# the hilt. This step is part of the tell, with no extra weapon reach.
	if OUTSIDE_STEP.has(first) and can_retreat and gap < 4.7 and orbit > 0.50:
		result[0].opts.withdraw = OUTSIDE_STEP[first]
	if chime:
		result.append(_beat(&"overhead", 0.44, true))
	elif not last_reactive and not pinned and rng.randf() < PAIR_CHANCE[band]:
		match first:
			&"cleave", &"thrust":
				result.append(_beat(&"backhand", 0.18 if band == Band.LAST_CHIME else 0.0))
			&"claw", &"backhand":
				result.append(_beat(&"cleave"))
			&"retreat":
				if winged and available(&"dash") and rng.randf() < 0.60:
					result.append(_beat(&"dash"))
				elif available(&"leap") and rng.randf() < 0.45:
					result.append(_beat(&"leap"))
				else:
					result.append(_beat(&"thrust", 0.16))
	return result


func can_follow(kind: StringName) -> bool:
	if pinned or last_hit or not visible or not available(kind):
		return false
	if kind in [&"leap", &"dash"]:
		return gap >= 5.0 and gap <= 11.0
	if kind == &"thrust":
		return gap > 3.6 and gap <= 8.6
	return gap < (4.7 if kind == &"overhead" else 5.4)


func started(kind: StringName, follow: bool, chime: bool, wake := false) -> void:
	forget_answer()
	second_beat = follow
	if not follow:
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
			or (source == &"shockwave" and last_attack in [&"gust", &"overhead", &"leap"]):
		last_hit = true
		misses.erase(last_attack)


func finished(kind: StringName) -> void:
	if not last_hit:
		misses[kind] = mini(2, int(misses.get(kind, 0)) + 1)


func rest() -> float:
	var bounds: Vector2 = REST[band]
	var pause := rng.randf_range(bounds.x, bounds.y)
	if last_attack in LONG_REST or second_beat:
		pause += 0.30
	if last_hit:
		pause += 0.24
	return pause


func footwork(origin: Vector3, circle: float) -> Vector3:
	var side := ahead.cross(Vector3.UP)
	var across := side * circle
	var want: Vector3
	if time < sidestep_until:
		want = across * 4.2
	elif backing > 0.8 and gap > 4.6 and gap < 13.0 and absf(_tangent) > 1.8:
		# Match part of an outward strafe on foot, before committing.
		want = ahead * 5.0 + side * clampf(_tangent * 0.7, -2.5, 2.5)
	elif gap > 9.0:
		want = ahead * (7.35 if gap > 13.0 else 5.2)
	elif gap > 4.6:
		want = ahead * (5.0 if backing > 0.8 else 2.5) + across * 0.95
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
		want = across * 1.75 - ahead * (1.8 if back else 0.0)
	if origin.length() > Arena.BOSS_RADIUS - 3.5 and gap < 5.5:
		want -= origin.normalized() * (3.4 * smoothstep(Arena.BOSS_RADIUS - 3.5, Arena.BOSS_RADIUS, origin.length()))
	return want * lerpf(0.93, 1.08, float(band) * 0.5) * lerpf(1.0, stride, 0.45)
