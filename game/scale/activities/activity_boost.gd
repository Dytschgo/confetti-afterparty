class_name ActivityBoost
extends Node
## Room adapter for the session boosts on journey.boosts. Venue boosters and
## tonics land in BoostManager, so they show on the HUD badge stack and keep
## running after the player leaves the room. The journey counts the timers
## down and writes the boosted stride and pull onto the kit; this node only
## forwards grants and keeps the kit current while its room is live.
## Workshop and checkpoint data still retain only the permanent perks.
const SECONDS := 30.0
const VENUE := &"venue_boost"
const TONIC := &"fruit_tonic"
var _hall
var _kit
var _milestone
var _venue := 0
var _remaining := 0.0
var _tonic := 0

## The one name of the boost a won game gives: on the result and on its timer.
static func label() -> String:
	return BoostRegistry.DEFS[VENUE].label

static func for_room(hall, room: Node3D) -> ActivityBoost:
	var modifier := room.get_node_or_null("ActivityBoost") as ActivityBoost
	if modifier == null:
		modifier = ActivityBoost.new()
		modifier.name = "ActivityBoost"
		modifier._hall = hall
		modifier._kit = hall.journey.kit
		modifier._milestone = hall.journey.milestone
		room.add_child(modifier)
	return modifier

## The session's boosts, or null in a bare fixture without a journey.
func boosts():
	if is_instance_valid(_hall) and _hall.get("journey") != null:
		return _hall.journey.boosts
	return null

func venue(percent: int) -> void:
	_venue = maxi(_venue,percent)
	_remaining = SECONDS
	_kit.belt.grant_shock()
	_kit.stride.reset()
	var b = boosts()
	if b:
		b.grant(VENUE,SECONDS,{"speed_pct":percent,"power_pct":percent})
	_apply()

## A tonic with no timer of its own. A positive percent runs Citrus Surge
## at that stride bonus; zero ends it.
func tonic(percent: int) -> void:
	_tonic = percent
	var b = boosts()
	if b:
		if percent > 0:
			b.grant(TONIC,-1.0,{"speed_pct":percent})
		else:
			b.end(TONIC)
	_apply()

func _process(_delta: float) -> void:
	if not is_instance_valid(_hall) or not _hall.playing:
		return
	var b = boosts()
	if b:
		# Mirror the session timers for any caller that still reads them.
		_remaining = b.remaining(VENUE)
		if _remaining == 0.0:
			_venue = 0
		if not b.has(TONIC):
			_tonic = 0
	_apply()

func _apply() -> void:
	var b = boosts()
	if b:
		b.apply_to_kit(_kit,_milestone)
		return
	# No journey: the original room-local formula.
	_kit._power = roundi(_milestone.power_percent()*(1.0+_venue/100.0))
	_kit._speed = roundi(_milestone.speed_percent()*(1.0+maxi(_venue,_tonic)/100.0))

func _exit_tree() -> void:
	# Session boosts outlive the room. Only a journey-less fixture resets.
	if boosts() == null and _kit != null and _milestone != null:
		_venue = 0
		_tonic = 0
		_apply()
	_venue = 0
	_tonic = 0
	_remaining = 0.0
