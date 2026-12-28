extends RefCounted
## Stand in for the hall and a finished attempt, never for the award logic.
## VenueArcade still handles replays, race placement, first-win envelopes,
## Sunfire and the service record that Journey.sync must accept.
const Journey = preload("res://game/campaign/journey.gd")
const Games = Journey.Activities
const Arcade = preload("res://game/scale/activities/venue_arcade.gd")
const Service = preload("res://game/scale/service_passage.gd")

class Finish extends RefCounted:
	var crashed := false
	var screen
	var placing := 0
	var game:
		get: return self
	func advance(_delta: float) -> bool:
		return true
	func place() -> int:
		return placing

var journey: Journey
var tour: Journey.Tour
var room := Node3D.new()
var arcade := Arcade.new()
var service: Service
var forge := {"mask":0}
var iris := {"mat":ShaderMaterial.new()}
var upgrades:
	get: return self
var arena_show
var sailing
var service_beacon
var annex_retired := false
var dirty := false

func _init(j: Journey) -> void:
	journey = j
	tour = j.tour
	room.add_child(arcade)
	arcade._hall = self
	arcade._room = j.current
	arcade._attempt = Finish.new()
	if Games.PARTS.has(j.current):
		service = Service.new()
		room.add_child(service)
		service.setup(tour.stage,tour.saved_field,true)
		annex_retired = j.current != Games.EXPRESS

func star_finish(_enabled: bool) -> void:
	pass # Cosmetic on the vacuum.

func _checkpoint() -> void:
	var snap := tour.saved_field.duplicate()
	arcade.save_to(snap)
	if service:
		service.save_to(snap)
	dirty = not journey.sync(snap)

func play(site: int, gold := false) -> bool:
	if arcade._needs_seals() or arcade._locked(site):
		return false
	# The saved postcard predicts the envelope independently of the live
	# arcade mask. Lighthouse can still award SP on a gold replay.
	var recorded := bool(Games.bits(journey.current,tour.saved_field) & (1 << site))
	var envelope := 0 if recorded else Journey.Tour.Foil.prize(journey.current)
	var before := tour.cash
	arcade._start_attempt(site,true)
	arcade._attempt.placing = 0 if gold else 1
	dirty = true
	arcade.advance(0.0)
	if arcade._replay!=recorded or tour.cash-before!=envelope:
		printerr("game/%d/%d expected replay=%s cash=%d, got replay=%s cash=%d" % [
			journey.current,site,recorded,envelope,arcade._replay,tour.cash-before])
		return false
	return not dirty and arcade._won \
		and bool(Games.bits(journey.current,tour.saved_field) & (1 << site))

func take_part() -> bool:
	if annex_retired:
		if not service.claim_direct():
			return false
	else:
		# The Cam still has to be taken in the observation car.
		service.prepare(true)
		var at: Vector2 = service.space.discovery()
		if not service.can_claim(Service.OFFSET+Vector3(at.x,1.64,at.y)):
			return false
		service.collect()
	_checkpoint()
	return not dirty and service.claimed and journey.kit.items.has(Games.PARTS[journey.current])
