extends RefCounted
## Advance the actual doors with cumulative pickup counts instead of allocating
## the 514M pieces. Only the two small hotel fields need individual paper IDs.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Cabinet = preload("res://verify/fixtures/economy_sp_arcade.gd")
const OrbitalScope = preload("res://game/scale/activities/orbital_scope.gd")
const Venue = Journey.Identity
const Games = Journey.Activities
const Training = Journey.Training
const UNITS := {"start":Training.START,"quarter":Training.CLEAR,"clear":Training.CLEAR,
	"finale_bonus":Training.FINALE_BONUS,"game":Training.WIN,"set":Training.SET_BONUS}

class Practice extends Journey:
	var notified := 0

	func _init() -> void:
		super()
		skill_points_earned.connect(_notice)

	func _notice(_reason: String, amount: int, _balance: int) -> void:
		notified += amount

	# No files, asynchronous saves, movement or clock time. Every proposed
	# pickup and game record still passes through sync before the next door.
	func checkpoint(_snap: Dictionary = {}, _background := false, _urgent := false) -> bool:
		return true

	# Copy the evidence for a second build, never its balance or ranks.
	func progress_from(source: Journey) -> void:
		collection = true
		started = true
		if not kit.collection:
			kit = Kit.new(true)
		for room in Identity.ORDER:
			clocks[room].commit(source.clocks[room].removed)
		rooms = source.rooms.duplicate(true)
		kit.items = source.kit.items.duplicate()
		race_gold = source.race_gold
		valley_swept = source.valley_swept
		valley_cleared = source.valley_cleared
		boss_defeated = source.boss_defeated
		refresh_skill_points()

var t: Fixture
var j := Practice.new()
var samples: Array[Practice] = []
var path := {}
var _claims := {}
var _events := []
var _sources := {"start":0,"quarter":0,"clear":0,"finale_bonus":0,"game":0,"set":0}

func _event(key: String, source: String, amount: int, label: String, requires: Array = []) -> void:
	if amount!=UNITS[source]:
		t.check(false,"%s paid %d instead of %d" % [key,amount,UNITS[source]])
	_sources[source] += amount
	_events.append({"key":key,"source":source,"sp":amount,"units":1,"name":label,
		"optional":source=="game" or (source=="set" and key!="set/1"),"requires":requires})

## Require exactly the named stamp, including no new stamp at a near miss
## or a replay. Split Aurora's single receipt for independent what-if edits.
func _receipt(key := "") -> bool:
	j.refresh_skill_points()
	var actual := j._stamps()
	if not key.is_empty():
		if _claims.has(key) or not actual.has(key):
			return t.check(false,"%s missing or duplicate %s" % [path.id,key])
		var sp: int = actual[key]
		_claims[key] = sp
		var fields := key.split("/")
		var room := int(fields[1])
		var requires := []
		match fields[0]:
			"start":
				_event(key,"start",sp,"Starting grant")
			"quarter":
				_event(key,"quarter",sp,fields[2]+"% swept")
			"stage":
				var extra := Training.FINALE_BONUS if room==Venue.FINAL else 0
				_event(key,"clear",sp-extra,"First victory" if room==Journey.FIGHT else "Clear")
				if room==Venue.FINAL:
					_event(key,"finale_bonus",extra,"Aurora bonus")
			"game":
				var site := int(fields[2])
				if room in [Games.EMBER,Games.EXPRESS]:
					for prior in site:
						requires.append("game/%d/%d" % [room,prior])
				# Match the game guide. Orbital's saved trials still use their old names.
				var title: String = OrbitalScope.TITLES[site] if room==Games.ORBIT else Cabinet.Arcade.NAMES[room][site]
				_event(key,"game",sp,title,requires)
			"set":
				if Games.PARTS.has(room):
					for site in 3:
						requires.append("game/%d/%d" % [room,site])
				_event(key,"set",sp,j.place_title(room)+" collection",requires)
		for previous in requires:
			if not _claims.has(previous):
				return t.check(false,"%s missing prerequisite %s" % [key,previous])
	if actual!=_claims or j.notified+Training.START!=j.skill_points():
		return t.check(false,"%s after '%s' receipts %s, notices %d" % [path.id,key,actual,j.notified])
	return true

func _stage(id: String, label: String) -> bool:
	var rewards := j.skill_rewards()
	var before: int = path.earned
	path.earned = rewards.earned
	path.arcade_cash = j.kit.cash # No paper sales or other cash transactions on these paths.
	path.sources = _sources.duplicate()
	path.stages.append({"id":id,"name":label,"earned":rewards.earned,"delta":rewards.earned-before,
		"sources":path.sources,"events":_events,"arcade_cash":path.arcade_cash})
	_events = []
	var sample := Practice.new()
	sample.progress_from(j)
	samples.append(sample)
	var exact: bool = rewards.start==_sources.start and rewards.stages==_sources.quarter+_sources.clear+_sources.finale_bonus \
		and rewards.sets==_sources.set and rewards.games==_sources.game and rewards.legacy==0 and rewards.spent==0
	return t.check(exact and rewards.earned==sample.skill_points() and _receipt(),
		"%s through %s earns %d SP" % [path.id,label,rewards.earned])

func _hotel(room: int) -> bool:
	var field: Journey.Paper = j.hotel.fields[room]
	var last := field.left-1
	field.remove(PackedInt32Array(range(last)),last)
	if not j.sync() or not _receipt() or j.can_leave():
		return false
	if room==1:
		# All normal and skill pickups in main.gd discover both items as
		# their piles empty. A full After Hours clear cannot skip this set.
		if field.remaining(field.relic_begin,field.pile_begin) or field.remaining(field.remote_begin,field.relic_begin):
			return false
		if not j.earn("skate") or not _receipt():
			return false
		j.hotel.remote = true
		if not j.sync() or not _receipt("set/1") or j.earn("remote"):
			return false
	field.remove(PackedInt32Array([last]),1)
	return j.sync() and _receipt("stage/%d" % room)

func _sweep(room: int, swept: int) -> bool:
	if room==Journey.WORKS:
		j.valley_swept = swept
		return true
	j.tour.removed = swept
	return j.sync({"total":Venue.TOTALS[room],"live":Venue.TOTALS[room]-swept,"furnished":true})

func _floor(room: int) -> bool:
	var total: int = Venue.WORKS_TOTAL if room==Journey.WORKS else Venue.TOTALS[room]
	for part in range(1,5):
		var target: int = (total*part+3)/4
		if not _sweep(room,target-1) or not _receipt() or (room!=Journey.WORKS and j.can_leave()):
			return false
		if not _sweep(room,target):
			return false
		if part<4 and not _receipt("quarter/%d/%d" % [room,part*25]):
			return false
	if room==Venue.room_for("sunrise"):
		var snap := j.tour.saved_field.duplicate()
		snap.gallery_found = Journey.Hunt.ALL
		snap.gallery_mask = Journey.Hunt.ALL-1
		if not j.sync(snap) or not _receipt() or j.can_travel(j.next_room()):
			return false
		snap.gallery_mask = Journey.Hunt.ALL
		if not j.sync(snap):
			return false
	return _receipt("stage/%d" % room)

func _extras(room: int, take_keys: bool, games: int) -> bool:
	if take_keys:
		# Revealing a key on the last sweep and approaching it are separate.
		var snap := j.tour.saved_field.duplicate()
		snap.lost_key = true
		if not j.sync(snap) or not _receipt("" if Games.PARTS.has(room) else "set/%d" % room):
			return false
		if not j.kit.items.has(Venue.guest_key(room)) or not j.sync(snap) or not _receipt():
			return false
	var playable := room in Games.DIRECT or Games.PARTS.has(room)
	if playable!=Cabinet.Arcade.available(room):
		return t.check(false,"arcade availability and SP venues disagree at "+Venue.key(room))
	if not playable or not games:
		return true
	var hall := Cabinet.new(j)
	var ok := _games(hall,room,games)
	hall.room.free()
	return ok

func _games(hall: Cabinet, room: int, games: int) -> bool:
	if room==Games.EMBER:
		if hall.play(0) or not j.swept(room):
			return false
		hall.forge.mask = Games.ALL # All three seal sites are bare after a full sweep.
	if room in [Games.EMBER,Games.EXPRESS] and hall.play(1):
		return false
	if room==Games.EXPRESS and path.id=="missing_part":
		games -= 1
	for site in games:
		var key := "game/%d/%d" % [room,site]
		if room==Games.OCEAN and site==2:
			# The first finish pays cash. Only first place pays SP, even on replay.
			if not hall.play(site) or not _receipt():
				return false
			if path.id=="no_gold":
				continue
		if not hall.play(site,true) or not _receipt(key) or not hall.play(site,true) or not _receipt():
			return false
	if hall.service:
		if hall.service.completed()!=3:
			return not hall.service.claim_direct() and _receipt()
		if not hall.take_part() or not _receipt("set/%d" % room) or hall.service.claim_direct():
			return false
	return true

## Detonation tops up missed quarters before the fight. That credit is too
## late to change the opening loadout, but can be spent on a retry.
func _works() -> bool:
	if not j.can_reach(Journey.WORKS) or j.can_reach(Journey.FIGHT):
		return false
	for part in 5:
		var attempt := Practice.new()
		attempt.progress_from(j)
		attempt.valley_swept = Venue.WORKS_TOTAL*part/4
		attempt.refresh_skill_points()
		var available := attempt.skill_points()
		var notified := attempt.notified
		if not attempt.record_valley_cleared() or not attempt.can_reach(Journey.FIGHT):
			return false
		var total := attempt.skill_points()
		if available!=path.earned+part*Training.CLEAR or total!=path.earned+4*Training.CLEAR \
				or not attempt.record_valley_cleared() or attempt.skill_points()!=total \
				or attempt.notified-notified!=total-available:
			return false
		path.works.append({"percent":part*25,"swept":attempt.valley_swept,"spendable":available,
			"at_detonation":total,"catch_up":total-available})
	return _floor(Journey.WORKS) and j.record_valley_cleared() and _receipt() \
		and _stage("works",j.place_title(Journey.WORKS))

func _boss() -> bool:
	var win := {"victory":true,"time_seconds":120.0}
	j.note_proprietor_loss()
	return j.can_reach(Journey.FIGHT) and not j.record_proprietor_victory({"victory":false}) and _receipt() \
		and j.record_proprietor_victory(win) and _receipt("stage/%d" % Journey.FIGHT) \
		and not j.record_proprietor_victory(win) and _receipt() and _stage("boss",j.place_title(Journey.FIGHT))

func run(test: Fixture, id: String, label: String, description: String, take_keys: bool, games: int) -> bool:
	t = test
	path = {"id":id,"name":label,"description":description,"earned":0,"stages":[],"works":[]}
	j.collection = true
	j.kit = Journey.Kit.new(true)
	j.profile = Journey.Campaign.new()
	j.hotel = Journey.Ledger.new()
	j.hotel.fields = j.hotel.hotel_fields(Journey.Paper.FRINGE)
	j.started = true
	j._bind()
	if not _receipt("start/0") or not _stage("start","Clean slate"):
		return false
	for room: int in Venue.ORDER:
		var next := j.next_room()
		if room!=j.current or j.can_travel(next) or j.can_enter_factory():
			return t.check(false,"wrong door at "+Venue.key(room))
		var ok := _hotel(room) if room<Venue.HOTEL_COUNT else _floor(room) and _extras(room,take_keys,games)
		if not ok or not j.can_leave() or not j.can_travel(next) or not j.travel(next):
			return t.check(false,"%s cannot complete %s" % [id,Venue.key(room)])
		if not _stage(Venue.key(room),j.place_title(room)):
			return false
	return j.completed and _works() and _boss()
