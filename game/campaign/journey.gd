extends RefCounted
## One active journey owns both simulation adapters. No room load grants
## equipment, pays a bag, picks an upgrade, or discards a room.
const Campaign = preload("res://game/campaign.gd")
const Ledger = preload("res://game/ledger.gd")
const Paper = preload("res://game/paper_field.gd")
const Tour = preload("res://game/scale/tour.gd")
const Field = preload("res://game/scale/field.gd")
const Identity = preload("res://game/campaign/venue_identity.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Wall = preload("res://game/campaign/item_wall.gd")
const Proprietor = preload("res://game/factory/boss/boss_book.gd")
const Hunt = preload("res://game/campaign/portrait_hunt.gd")
const Pace = preload("res://game/campaign/room_pace.gd")
const Milestones = preload("res://game/campaign/milestones.gd")
const Records = preload("res://game/campaign/profile_records.gd")
const Press = preload("res://game/campaign/winter_press.gd")
const Activities = preload("res://game/campaign/activity_record.gd")
const Training = preload("res://game/campaign/skill_training.gd")
signal skill_points_earned(reason: String, amount: int, balance: int)
var _skill_claims := {}
var _saving_finale := false
var race_gold := false
const Ship = preload("res://game/campaign/mail_ship.gd")
const Boosts = preload("res://game/campaign/boost_manager.gd")
const TOTALS := Identity.TOTALS
const LAST := Identity.END-1
const PARTS := {4:"lens",7:"impeller",8:"cam"}
const CROWN := Wall.CROWN

var audio := preload("res://game/campaign/room_audio.gd").new()
var profile: Campaign
var hotel: Ledger
var tour := Tour.new()
var records := Records.new()
var _save_thread: Thread
var _writer: Records
var milestone := Milestones.new()
# This build writes Collection saves only into its dedicated profile tree.
# The classic reader is also used on isolated imports, before conversion.
var collection := false
var _legacy_access := {}
var kit := Kit.new()
## Timed boosts (tonics, venue boosters). They belong to the session, not a
## room, so they keep running across every room and scene change. Never saved:
## a resumed or restarted run begins with none.
var boosts := Boosts.new()
var clocks: Array[Pace] = []
var current := 0
var previous := -1
var last_away := 0
## WORKS or FIGHT while that is where the player last was, otherwise 0.
var last_finale := 0
var rooms := {}
var visited := 1
var completed := false
var factory_unlocked: bool:
	get:
		return collection and (completed or cleared_aurora_this_run())
var valley_cleared := false
## The paper taken along from the Works. 0 in saves from before it counted.
var fight_paper := 0
## Hall pieces already swept in the Works. A second visit finds them gone.
var valley_swept := 0
var boss_defeated := false
## The Proprietor's book: "losses" so far, and "win", the best one: time_seconds,
## tries, half (begun at the second half) and second_try (bought help used).
var proprietor := {}
var donated := 0
var ship_award := false
var warning := ""
var started := false
# This saved flag belongs to the classic route. Collection looks up the
# next fitting by venue so the reordered doors do not change its meaning.
var drives_paced := false
# The shop hint follows a visit back to the hotel but is never saved.
var seen_drive := 0
var _announced_fitting := -1
var imported := false
var legacy_return := 0
var blocked := false

func _init() -> void:
	for amount in TOTALS:
		var p := Pace.new()
		p.setup(amount)
		clocks.append(p)

func open(campaign: Campaign, prior: Ledger) -> bool:
	profile = campaign
	hotel = prior
	if collection:
		if not _open_collection():
			return _block()
	elif not _open_previous(records):
		return _block()
	if records.generation or (collection and imported):
		profile.hotel_damaged = false
		profile.tour_damaged = false
		profile.recovery_blocked = false
		profile.unreadable = false
	if records.damaged:
		warning = "Recovered the previous checkpoint."
	_bind()
	_skill_claims = _stamps()
	return true

# The incoming Campaign still names the old root, including its latest
# numbered restart. Resolve our own restart chain before considering import.
# Redirect even on failure so New Game can never publish into the old tree.
func _open_collection() -> bool:
	var root := Records.collection_root(profile.base)
	var base := root.path_join("campaigns")
	var number := Campaign.latest_number(base)
	var folder := root if not number else base.path_join("%08d" % number)
	var ok := records.open(folder,_restore,base,number,_restore.bind(true),Records.AURORA,Records.AURORA)
	if ok and not records.generation:
		var source := Records.new()
		ok = not number and _open_previous(source)
		if ok:
			records.watch_import(source)
	profile.base = base
	profile.number = number
	profile.hotel_path = folder
	profile.tour_path = folder.path_join("grand-tour-v1")
	hotel.save_dir = folder
	return ok

func _open_previous(source: Records) -> bool:
	var latest := Records.COLLECTION if collection else Records.VERSION
	if not source.open(profile.hotel_path,_restore,profile.base,profile.number,_restore.bind(true),latest):
		return false
	if source.generation:
		imported = collection
		return true
	source.watch_split(profile.hotel_path,profile.tour_path)
	if profile.unreadable or not _import_split():
		return false
	if collection:
		if not _valid_split_source(source):
			return false
		if started or kit.cash or kit.count or kit.items.size() > 0 or kit.levels.values().max() > 0:
			_bind()
			var original := _snapshot(false)
			_legacy_access = Identity.legacy_proof(original,true)
			if _legacy_access.is_empty() or not kit.adopt_collection():
				return false
			_legacy_access.terms = kit.legacy_terms()
			_bind()
			if not Training.migrate(kit,_stamps(),{}):
				return false
			if not _restore(_snapshot(),true):
				return false
		else:
			kit = Kit.new(true)
	return true

# The old split readers can recover a prior shift or Tour. Do not freeze
# that fallback into v3 when a newer generation could not be validated.
func _valid_split_source(source: Records) -> bool:
	if profile.tour_damaged or profile.recovery_blocked:
		return false
	for slot in 2:
		var shift := profile.hotel_path.path_join("shift-%d.save" % slot)
		if FileAccess.file_exists(shift):
			var data := hotel.read_snapshot(shift)
			if not _valid_hotel(data) or int(data.revision)%2 != slot or data.revision > hotel.revision:
				return false
		var file := profile.tour_path.path_join("tour-%d.save" % slot)
		if FileAccess.file_exists(file):
			var old := source._envelope(file,true)
			if old.get("version") != 1 or not Kit.integer(old.get("seq"),tour.generation) \
					or not old.seq or int(old.seq)%2 != slot:
				return false
	return true

func _block() -> bool:
	blocked = true
	profile.unreadable = true
	profile.tour_ready = false
	warning = "Cannot read the current journey. New Game starts in a separate folder."
	return false

func _bind() -> void:
	kit.bonuses(milestone)
	kit.motor_offer = drive_gate
	kit.motor_prize_offer = collection_drive_gate.bind(true) if collection else Callable()
	kit.bag_offer = bag_gate
	hotel.bank = null
	hotel.kit = kit
	hotel.levels = kit.levels
	hotel.relic = kit.items.has("skate")
	hotel.remote = kit.items.has("remote")
	hotel.campaign_started = started
	hotel.revision = maxi(1,records.generation) if started else 0
	tour.kit = kit
	tour.upgrades = kit.levels
	tour.generation = records.generation
	_select(current)

func _select(room: int) -> void:
	current = room
	profile.tour_ready = current >= 2
	if current < 2:
		hotel.room = current
		return
	tour.stage = current - 2
	tour.saved_field = rooms.get(str(current),{})
	tour.introduction_started = bool(tour.saved_field.get("intro",false))
	tour.removed = tour.total()-int(tour.saved_field.get("live",tour.total()))

func _import_split() -> bool:
	started = profile.has_progress(hotel)
	current = hotel.room
	var legacy := {}
	kit.cash = hotel.cash
	kit.hotel_count = hotel.bag
	kit.hotel_due = hotel.pending
	kit.count = hotel.bag
	kit.levels.vacuum = hotel.level("vacuum")
	kit.hotel_tiers = hotel.level("capacity")
	if kit.hotel_tiers not in [0,1,2,3] or (kit.hotel_tiers and not kit.levels.vacuum):
		return false
	for id in Kit.HOTEL:
		kit.levels[Kit.HOTEL[id]] = hotel.level(id)
	if hotel.relic:
		kit.items.skate = true
	if hotel.remote:
		kit.items.remote = true
	if current == 1 or hotel.fields[1].left < Paper.DANCE or hotel.ending:
		visited |= 2
		last_away = 1
	for i in 2:
		clocks[i].setup(TOTALS[i],TOTALS[i]-hotel.fields[i].left)
	if not profile.recovery_blocked and not tour.restore(profile.tour_path):
		return false
	if tour.generation:
		var room := tour.stage+2
		var snap := tour.saved_field
		legacy = {"stage":tour.stage,"field":snap,"removed":tour.removed,"medals":tour.medals,"laps":tour.laps}
		# Old hotel and Tour wallets were independent. Neither was paid into
		# the other. Combining them is a one-time import, never a sale.
		kit.cash += tour.cash
		kit.count += tour.bin
		kit.carry = tour.tip_tenths*(Kit.DOLLAR/10)
		kit.split_tail = (tour.removed-tour.bin)%1000
		# This deposit predates merging in any higher hotel Tip Jar.
		kit.split_tips = tour.upgrade_level("tips") if kit.split_tail else 0
		kit.levels.vacuum = 1
		kit.levels.motor = 3+tour.machine()
		kit.former_power = tour.power()
		kit.former_capacity = maxi(kit.count,tour.capacity())
		kit.former_radius = tour.radius()
		kit.legacy_capacitor = int(tour.elite[2])
		for id in tour.upgrades:
			kit.levels[id] = maxi(kit.level(id),int(tour.upgrades[id]))
		kit.belt.garden_claimed = snap.get("garden_pass",false) == true or tour.stage>1
		kit.serviced = true # Already received a bulk drive in the old campaign.
		if not snap.is_empty():
			if not _valid_field(room,snap,tour.laps):
				return false
			snap.intro = tour.introduction_started
			rooms[str(room)] = snap
			_archive(room,snap)
		elif tour.removed:
			return false
		clocks[room].setup(tour.total(),tour.removed)
		visited |= 1 << room
		last_away = room
		legacy_return = room
		if profile.tour_ready:
			current = room
		# Only a medal proves a departed legacy contract was emptied. Keep
		# unknown partial rooms playable without inventing pickups or money.
		for stage in tour.stage:
			if tour.medals & (1 << stage):
				var clear := Field.new()
				if not clear.setup(Tour.TOTALS[stage],Identity.field_seed(stage,tour.laps),{},true,true):
					return false
				clear.remaining.fill(0)
				clear.live_count = 0
				var restored := clear.snapshot()
				if stage == 0 and tour.claim_ticket.state:
					restored.gallery_found = 7
					restored.gallery_mask = 7
				rooms[str(stage+2)] = restored
				clocks[stage+2].setup(clear.total,clear.total)
		_import_departure(legacy)
	if not milestone.import_legacy([clocks[0].removed,clocks[1].removed],legacy):
		return false
	imported = started
	return kit._configure()

# The old Tour wrote the departing room, then a blank arrival in the
# alternate slot. Once that slot pair is gone a medal proves only a clear.
# Keep the arrival wallet. A key in the departure was already paid.
func _import_departure(legacy: Dictionary) -> void:
	if tour.stage==0 or tour.generation<2 or tour.removed or tour.bin \
			or tour.introduction_started or not tour.saved_field.is_empty():
		return
	var prior := Tour.new()
	var seq := tour.generation-1
	if not prior.restore(profile.tour_path,seq) or prior.generation!=seq or prior.stage+1!=tour.stage:
		return
	var room := prior.stage+2
	var field := prior.saved_field
	var taken := prior.removed
	var intro := prior.introduction_started
	# Reproduce ordinary travel in memory. A promotion, new lap or
	# unrelated backup must not settle another run's collectibles.
	if not prior.advance(-1):
		return
	var inherited_stamp := room==2 and prior.legacy_ticket_missing and tour.legacy_ticket_missing \
			and prior.claim_ticket.stamped() and tour.claim_ticket.state==Tour.ClaimTicket.NONE
	if not inherited_stamp and prior.claim_ticket.state!=tour.claim_ticket.state:
		return
	for id in ["laps","medals","rank","skills","elite","motor","feats","cash","tip_tenths","upgrades","temper","riptide"]:
		if prior.get(id)!=tour.get(id):
			return
	if field.get("live",-1)!=TOTALS[room]-taken or not _valid_field(room,field,tour.laps):
		return
	if field.get("lost_key",false) and not field.get("furnished",false):
		return
	# A medal on a partial room can only belong to a previous lap.
	var cleared := rooms.has(str(room))
	if (not cleared and taken==TOTALS[room]) or (cleared and taken!=TOTALS[room] and tour.laps==0):
		return
	# Before tickets, the Ballroom mask is the only proof of a stamp.
	# Older unfurnished floors can prove work but never a key.
	if inherited_stamp:
		tour.claim_ticket.stamp(0,7)
	field.intro = intro
	rooms[str(room)] = field
	clocks[room].setup(TOTALS[room],taken)
	_archive(room,field)
	# The new floor is empty of progress. Import lifetime from the
	# last active floor so side work and prior laps count exactly once.
	legacy.stage = room-2
	legacy.field = field
	legacy.removed = taken

func pace() -> Pace:
	return clocks[current]

func removed() -> int:
	return TOTALS[current]-hotel.fields[current].left if current < 2 else tour.removed

func title(id: int) -> String:
	if id == LAST+1:
		return "Last Stop"
	return ["Hotel Lobby","The After Hours"][id] if id < 2 else Tour.NAMES[id-2]

const DRIVE_NUMERALS := ["","I","II","III","IV","V","VI","VII","VIII","IX","X","XI"]
const FIRST_PACED_DRIVE := 5
const DRIVE_STOPS := ["Ballroom","Winter","Ocean","Neon","Orbital","Aurora","Ember","Tidal"]

## Fit the next part at any shop once the named floor is far enough along.
## Neither a later room ID nor a souvenir key is proof of a sweep. Already
## installed parts, including equipment in older saves, never pass this check.
func collection_drive_gate(whole := false) -> Dictionary:
	var level := kit.level("motor")
	if level>=Kit.Trial.MOTOR_STOPS.size():
		return {}
	var stops: Array = Kit.Trial.MOTOR_STOPS[level]
	if stops.is_empty():
		return {}
	var step: Array = stops[0] if not whole and kit.half_next("motor") else stops.back()
	var venue: String = step[0]
	var percent: int = step[1]
	var room := WORKS if venue=="works" else Identity.room_for(venue)
	var size: int = Identity.WORKS_TOTAL if room==WORKS else TOTALS[room]
	var target := (size*percent+99)/100
	var cleaned := 0
	if room==WORKS:
		cleaned = valley_swept
	elif room==current:
		cleaned = removed()
	elif room<clocks.size():
		cleaned = clocks[room].removed
	if cleaned>=target:
		return {}
	var label := "Orbital" if venue=="orbit" else venue.capitalize()
	return {"room":room,"label":"%s %d%%"%[label,percent],"target":target,"cleaned":cleaned}

## Motor IV is within reach after the first $1,800 sale. The seven
## later machines each have a venue launch. Your access follows your
## progress to every shop, including on the way back to the hotel.
## Keys on the item wall grant early access even on voluntary replays.
func drive_gate() -> Dictionary:
	if collection:
		return collection_drive_gate()
	var next := kit.level("motor")+1
	if not drives_paced or next < FIRST_PACED_DRIVE or next > Kit.COSTS.motor.size():
		return {}
	var room := next-2
	var key := "key%d"%(room+99)
	if kit.items.has(key) or (visited >> (room+1)) != 0:
		return {}
	var target: int = TOTALS[room]/4
	var cleaned: int = removed() if current==room else clocks[room].removed
	if cleaned >= target:
		return {}
	return {"room":room,"label":DRIVE_STOPS[room-2]+" 25%","target":target,"cleaned":cleaned,"key":key}

## The regular motor offer already checks the vac, cash, and room gate.
## Leave the first three motors to the free service or deliberate purchase.
func unseen_drive() -> int:
	var tier := kit.level("motor")+1
	if tier<4 or tier<=seen_drive or not kit.affordable("motor"):
		return 0
	return 0 if not collection and kit.service_ready(hotel_clean()) else tier

## B opens Supplies on the floor. Mention a fitting once when the player
## has both the cleanup milestone and enough spendable cash, even mid-bag.
func fitting_notice() -> String:
	if not collection or kit.level("motor")<3 or not kit.count:
		return ""
	var mark := 2*kit.level("motor")+int(kit.half("motor"))
	if mark==_announced_fitting or not unseen_drive():
		return ""
	_announced_fitting = mark
	var step := "Finish Motor " if kit.half("motor") else "Fit Motor "
	return "B  Supplies   ·   "+step+DRIVE_NUMERALS[kit.level("motor")+1]

## The first bag for the big halls would swallow all of After Hours at once.
func bag_gate() -> Dictionary:
	if not collection or Kit.Bags.next_level(kit.level("bag"),kit.former_capacity) != 3 or current > 1 or visited >> 2 != 0 or hotel_clean():
		return {}
	var target: int = TOTALS[1]
	return {"room":1,"label":"After Hours 100%","target":target,"cleaned":target-hotel.fields[1].left}

func buy(id: String) -> bool:
	if not kit.buy(Kit.HOTEL.get(id,id)):
		return false
	if id=="motor" and kit.half(id):
		# Seeing the head in the shop does not acknowledge its later upgrade.
		seen_drive = mini(seen_drive,kit.level(id))
	return true

func hotel_clean() -> bool:
	return hotel.fields[0].left == 0 and hotel.fields[1].left == 0

func can_leave() -> bool:
	return removed() == TOTALS[current] and (current != 2 or int(rooms.get("2",{}).get("gallery_mask",0)) == 7)

func next_room() -> int:
	return Identity.successor(current,collection)

func lobby_targets() -> Array:
	return Identity.lobby_targets(visited,_legacy_access,last_away) if collection else [last_away]

## Confetti Works and the Proprietor are places too, with the numbers of ui/room_card.gd.
const WORKS := Identity.END
const FIGHT := Identity.END+1

## Every place that can be chosen in the Lobby, in the order of the tour.
func places() -> Array[int]:
	var known: Array[int] = []
	if not collection:
		return known
	var reached := lobby_targets()
	for room: int in Identity.ORDER:
		if room > 0 and (room in reached or (room == 1 and hotel.fields[0].left == 0)):
			known.append(room)
	for finale: int in [WORKS,FIGHT]:
		if can_reach(finale):
			known.append(finale)
	return known

## More than the next room is open: the Lobby's door asks where to go.
func can_choose() -> bool:
	return current == 0 and not blocked and places().size() > 1

func can_reach(place: int) -> bool:
	match place:
		WORKS: return can_enter_factory()
		FIGHT: return can_enter_factory() and (valley_cleared or boss_defeated)
	return can_travel(place)

## Every scrap of a place is gone.
func swept(room: int) -> bool:
	if room == current:
		return removed() == TOTALS[room]
	if room < 2:
		return hotel.fields[room].left == 0
	return clocks[room].removed == TOTALS[room]

## "Where to?" in the pause menu opens the Lobby and every place that is swept.
## A place left half done opens from the Lobby and by its own doors.
## `here` is where the player stands: the Works and the fight are places too.
func can_teleport(target: int, here := current) -> bool:
	if blocked or not started or target == here or target < 0:
		return false
	if not collection:
		return can_travel(target)
	if target >= WORKS:
		return can_reach(target)
	if target == 0:
		return true
	# A door to the neighbouring room does not unlock a pause shortcut.
	if here == 0 and current == 0 and can_travel(target):
		return true
	return target in places() and (swept(target) or (here >= WORKS and target == last_hall()))

func place_title(place: int) -> String:
	return "Confetti Works" if place == WORKS else ("The Proprietor" if place == FIGHT else title(place))

func last_place() -> int:
	return last_finale if last_finale and can_reach(last_finale) else last_away

## The hall to go back to from the Works and the fight. 0 without one.
func last_hall() -> int:
	var room := current if current >= 2 else last_away
	return room if collection and room >= 2 else 0

func finished_here() -> bool:
	if not completed:
		return false
	if not collection:
		return current == Identity.EXPRESS
	return (current == Identity.FINAL and cleared_aurora_this_run()) \
		or (current == Identity.EXPRESS and _legacy_access.get("express_complete",false))

func can_travel(target: int) -> bool:
	if blocked or current == target or target < 0 or target > Identity.END:
		return false
	if target == 0:
		return true
	var back := Identity.predecessor(current,collection)
	if not collection:
		return target == back or (target == next_room() and can_leave()) \
			or (current == 0 and target == last_away and bool(visited & (1 << target)))
	if target == Identity.END:
		return current == Identity.FINAL and not completed and can_leave() \
			and clocks[Identity.EXPRESS].removed == TOTALS[Identity.EXPRESS]
	var access := int(_legacy_access.get("access",0))
	var known := bool((visited | access) & (1 << target))
	if target == back or (current == 0 and known):
		return known
	if target != next_room():
		return false
	if known:
		return true
	# Old exits from Neon and Orbital may be proven by a split save even
	# without a field. The revised Orbital exit still requires Ember first.
	if current == Activities.ORBIT:
		if clocks[Activities.EMBER].removed != TOTALS[Activities.EMBER]:
			return false
		return can_leave() or bool(access & (1 << Identity.FINAL))
	return can_leave() or (current == Activities.NEON and bool(access & (1 << Activities.ORBIT)))

func _archive(room: int, snap: Dictionary) -> void:
	if snap.get("lost_key",false):
		kit.items[Identity.guest_key(room)] = true
	if Activities.PARTS.has(room) and Activities.bits(room,snap)==Activities.CLAIMED:
		kit.items[Activities.PARTS[room]] = true

func has_star_finish() -> bool:
	return collection and bool(Activities.bits(Activities.NEON,rooms.get(str(Activities.NEON),{})) & 4)

func can_enter_factory() -> bool:
	return started and not blocked and factory_unlocked

# During a reversible checkpoint sync() sees the proposed stamps. Only show
# them to the player once the save has actually been published.
func _checkpoint_finale() -> bool:
	_saving_finale = true
	var saved := checkpoint()
	_saving_finale = false
	if saved:
		refresh_skill_points()
	return saved

func record_valley_cleared(paper := 0) -> bool:
	if not can_enter_factory():
		return false
	if valley_cleared:
		return true
	var prior_paper := fight_paper
	valley_cleared = true
	fight_paper = paper
	if _checkpoint_finale():
		return true
	valley_cleared = false
	fight_paper = prior_paper
	return false

# The factory owns its score. The campaign records finale progress and the wall trophy.
func record_proprietor_victory(summary: Dictionary) -> bool:
	if not can_enter_factory() or boss_defeated or summary.get("victory",true) != true:
		return false
	var book := proprietor.duplicate(true)
	boss_defeated = true
	kit.items[CROWN] = true
	note_proprietor_win(summary)
	if _checkpoint_finale():
		return true
	boss_defeated = false
	proprietor = book
	kit.items.erase(CROWN)
	return false

## Keeps a win if it is the first or a better one: the whole fight before half
## of it, without bought help before with it, then the shorter time.
func note_proprietor_win(summary: Dictionary) -> bool:
	var entry := Proprietor.win(summary)
	var kept: Dictionary = proprietor.get("win", {})
	if entry.is_empty() or (not kept.is_empty() and Proprietor.rank(entry) >= Proprietor.rank(kept)):
		return false
	proprietor.win = entry
	return true

func note_proprietor_loss() -> void:
	proprietor.losses = int(proprietor.get("losses", 0)) + 1
	fight_paper = Proprietor.after_loss(fight_paper)

func earn(item: String) -> bool:
	if not item in Wall.IDS or kit.items.has(item):
		return false
	kit.items[item] = true
	if item == "skate":
		hotel.relic = true
	if item == "remote":
		hotel.remote = true
	return true

func unloading() -> bool:
	return hotel != null and hotel.unload_elapsed >= 0.0

# C and X affect only normal collection. A full or transferring bag
# cannot benefit, even though the room clock and recovery keep running.
func intake_blocked() -> bool:
	return kit.count >= kit.capacity() or unloading()

func tick(delta: float, on_floor := true, stowed := false, mounted := false) -> void:
	# The gallery and stage fan use room time while the tool is stowed.
	# The collector shares suction boosts and has its own fixed-width rollers.
	var ordinary := on_floor and not stowed and not intake_blocked()
	kit.belt.tick(delta,ordinary,ordinary and not mounted)
	# Boost timers run on any floor time, even with a full bag, and pause in
	# service rooms. The kit picks up the boosted stride and pull every frame.
	boosts.tick(delta,on_floor)
	boosts.apply_to_kit(kit,milestone)
	if ordinary:
		kit.tick_transfer(delta)
	var taken := removed()
	if on_floor:
		pace().advance(delta,taken)
	if taken:
		milestone.credit(milestone.run,current,taken,tour.laps if current >= 2 else 0)

## The frame clock runs before collection. Add successful pickups to that
## frame's open interval and update the point card before the HUD is drawn.
## Re-reading the cumulative count on pause or save adds no extra paper.
func commit_main_pickup() -> bool:
	if blocked:
		return false
	var taken := removed()
	pace().commit(taken)
	return milestone.credit(milestone.run,current,taken,tour.laps if current >= 2 else 0) >= 0

## Side paper only advances lifetime. The main graph, bag and cash stay put.
func commit_service_pickup(remaining: int) -> bool:
	return not collection and not blocked and milestone.credit_service(current,remaining,tour.laps)

func _same_service(a: Variant, b: Variant) -> bool:
	if not a is Array or not b is Array or a.size() != b.size():
		return false
	for i in a.size():
		if a[i] is bool or b[i] is bool:
			if not (a[i] is bool and b[i] is bool and a[i] == b[i]):
				return false
		elif int(a[i]) != int(b[i]):
			return false
	return true

func _valid_service(room: int, state: Variant) -> bool:
	if room not in Milestones.SIDE_ROOMS or not state is Array or state.size()!=4 or not state[3] is bool:
		return false
	for i in 3:
		if not Kit.integer(state[i],Milestones.SITE_SIZE) or (state[3] and state[i]):
			return false
	return true

func _sync_service(snap: Dictionary) -> bool:
	if snap.has("service") and not _valid_service(current,snap.service):
		return false
	if collection and Activities.PARTS.has(current):
		if not _same_service(snap.get("service",[]),tour.saved_field.get("service",[])):
			return false
	if Activities.has_record(snap) or Activities.has_record(tour.saved_field):
		if not collection or not Activities.accepts(current,tour.saved_field,snap):
			return false
		if current == Activities.EMBER and Activities.bits(current,snap) == Activities.ALL and tour.temper != Tour.Temper.FITTED:
			return false
	if current not in Milestones.SIDE_ROOMS:
		return not snap.has("service")
	if collection:
		var old: Array = snap.get("service",[640,640,640,false])
		return milestone.credit_service(current,int(old[0]+old[1]+old[2]),tour.laps)
	if not snap.has("service"):
		return commit_service_pickup(3*Milestones.SITE_SIZE)
	var sites: Array = snap.service
	if tour.saved_field.has("service"):
		var before: Array = tour.saved_field.service
		if before[3] and not sites[3]:
			return false
		for i in 3:
			if sites[i] > before[i]:
				return false
	return commit_service_pickup(int(sites[0]+sites[1]+sites[2]))

# A paper-only save has no information about the local activity. Merge
# omitted progress before checking the exit, including on a Lobby detour.
# The column payload is an immutable string. Own the small dictionaries
# and arrays so reusing a capture cannot change an accepted checkpoint.
func _room_progress(paper: Dictionary) -> Dictionary:
	var prior := tour.saved_field
	var snap := paper.duplicate(true)
	var carry := []
	match Identity.key(current):
		"sunrise":
			# A mask alone is the original format. A supplied pair also
			# owns its bonus, which may already have been spent.
			if not snap.has("gallery_mask") and not snap.has("gallery_found"):
				carry = ["gallery_mask","gallery_found","gallery_bonus"]
		"winter":
			carry = ["garden_pass","press"]
		"neon":
			carry = ["arena_show"]
	if collection:
		carry.append(Activities.field(current))
		if Activities.PARTS.has(current):
			carry.append("service")
	for id in carry:
		if not snap.has(id) and prior.has(id):
			var value: Variant = prior[id]
			snap[id] = value.duplicate() if value is Dictionary or value is Array else value
	if tour.introduction_started:
		snap.intro = true
	return snap

func sync(snap: Dictionary = {}) -> bool:
	if blocked:
		return false
	var taken := removed()
	if current >= 2:
		if not snap.is_empty():
			if snap.get("live",-1) != tour.total()-taken or snap.get("total",0) != tour.total():
				return false
			snap = _room_progress(snap)
		elif taken != tour.total()-int(tour.saved_field.get("live",tour.total())):
			return false
		if not _sync_service(tour.saved_field if snap.is_empty() else snap):
			return false
		if not snap.is_empty():
			rooms[str(current)] = snap
			tour.saved_field = snap
		_archive(current,tour.saved_field)
	else:
		if hotel.relic:
			earn("skate")
		if hotel.remote:
			earn("remote")
	if not commit_main_pickup():
		return false
	refresh_skill_points()
	return true

func _stamps() -> Dictionary:
	return Training.stamps(clocks,rooms,kit.items,valley_cleared,boss_defeated,race_gold,
		valley_swept,kit.belt.legacy_credit) if collection else {}

func refresh_skill_points() -> void:
	if not collection or _saving_finale:
		return
	var previous := _skill_claims
	_skill_claims = _stamps()
	var balance := Training.balance(_skill_claims,kit.belt.training)
	# New receipts can replace migration credit at the lifetime cap. Compare
	# the same build so a reset or purchase never counts as an award.
	var gained := balance-Training.balance(previous,kit.belt.training)
	for key: String in _skill_claims:
		if gained <= 0:
			break
		if previous.has(key) or key.begins_with("start/") or key.begins_with("legacy/"):
			continue
		var parts := key.split("/")
		var room := int(parts[1])
		var reason := place_title(room)
		match parts[0]:
			"quarter": reason += " · %s%% cleared" % parts[2]
			"stage": reason += " cleared"
			"set": reason += " collection complete"
			"game":
				reason += " · Game %d won" % (int(parts[2])+1)
				if room == Activities.OCEAN and parts[2]=="2":
					reason = "Lighthouse Island · First place"
		var amount := mini(gained,_skill_claims[key])
		gained -= amount
		skill_points_earned.emit(reason,amount,balance)

func skill_points() -> int:
	return Training.balance(_stamps(),kit.belt.training)

func skill_tree() -> Array[Array]:
	if not collection:
		return []
	return Training.tree(kit,_stamps())

func skill_rewards() -> Dictionary:
	return Training.rewards(_stamps(),kit.belt.training)

func train_skill(id: String) -> bool:
	if blocked or not collection or not kit.belt.ring:
		return false
	var cost := Training.Ring.cost(id,kit.belt.skill_level(id))
	if not cost or cost > skill_points():
		return false
	return _save_skill("train",id)

## Q, C, X occupy 0..2. Boss passives occupy 3..4. Empty string clears a slot.
## Keeping a default argument lets a stale cash offer fail without spending.
func fit_skill(id: String, socket := -1) -> bool:
	if blocked or not collection or not kit.belt.ring or socket < 0 or socket > 4:
		return false
	return _save_skill("equip",id,socket)

func reset_skills() -> bool:
	if blocked or not collection or not kit.belt.ring or kit.cash < Training.RESET_PRICE:
		return false
	if Training.Ring.spent(kit.belt.training) <= kit.level("find"):
		return false
	return _save_skill("reset","find")

func _save_skill(action: String, id: String, socket := -1) -> bool:
	var previous := kit.belt
	var candidate := Kit.Belt.new()
	candidate.collection = true
	if not candidate.restore(previous.snapshot()):
		return false
	candidate.legacy_credit = previous.legacy_credit
	var cash := kit.cash
	var find_level := kit.level("find")
	match action:
		"train":
			if not candidate.train(id):
				return false
		"equip":
			if not candidate.equip(socket,id):
				return false
		"reset":
			if not candidate.set_build({"find":1},["","",""],["",""]):
				return false
			kit.cash -= Training.RESET_PRICE
		_:
			return false
	kit.belt = candidate
	kit.levels.find = candidate.skill_level("find")
	var saved := checkpoint()
	kit.belt = previous
	if not saved:
		kit.cash = cash
		kit.levels.find = find_level
		return false
	# The Works and the arena retain this same belt by reference.
	return previous.restore(candidate.snapshot())

func contribute(ship: Ship, amount: int) -> int:
	if current != 4 or not ship or donated != ship.snapshot():
		return 0
	var units := ship.preview(mini(amount,kit.freight()))
	if not kit.donate(units):
		return 0
	ship.donate(units)
	donated = ship.snapshot()
	ship_award = ship_award or donated == Ship.GOAL
	return units

func _snapshot(include_identity := true) -> Dictionary:
	var timers := []
	for clock in clocks:
		timers.append(clock.snapshot())
	var stats := {"medals":tour.medals,"feats":tour.feats,"elite":tour.elite,"skills":tour.skills,
		"ticket":tour.claim_ticket.state,"laps":tour.laps,"intro":tour.introduction_started,
		"temper":tour.temper,"riptide":tour.riptide}
	var state := {"started":started,"drives_paced":drives_paced,"hotel":hotel.snapshot(),"kit":kit.snapshot(),"marks":milestone.snapshot(),
		"wall":kit.items,"current":current,"last_away":last_away,"visited":visited,"rooms":rooms,
		"clocks":timers,"travel":stats,"completed":completed,"legacy_return":legacy_return,"ship":donated,"award":ship_award}
	if collection and kit.belt.ring:
		# The canonical ranks and sockets live together on the belt. Receipts
		# and balance are derived at read time, never trusted from a cache.
		stats.training = {"version":2,"race_gold":race_gold}
		if kit.belt.legacy_credit > 0:
			stats.training.legacy = kit.belt.legacy_credit
	if collection and include_identity:
		stats.factory_unlocked = factory_unlocked
		stats.valley_cleared = valley_cleared
		if fight_paper > 0:
			stats.fight_paper = fight_paper
		if valley_swept > 0:
			stats.valley_swept = valley_swept
		stats.boss_defeated = boss_defeated
		if last_finale:
			stats.last_finale = last_finale
		if not proprietor.is_empty():
			stats.proprietor = proprietor
		state.venues = Identity.manifest(state,_legacy_access)
	return state

# A later restart owns Resume. Keep stale windows out of a retry loop and
# let the player deliberately reopen the new title after reading the warning.
const PUBLISHING := "Another window is saving. Please retry."
const RETIRED := "Unsaved here. Main menu opens the current save."

func save_message(fallback: String) -> String:
	if records.superseded:
		return RETIRED
	return PUBLISHING if records.busy else fallback

func autosaving() -> bool:
	return _save_thread != null

## Not for the save of a journey: only travel_saved() may take that one, or a
## refused save would be lost and the door would open all the same.
func autosave_ready() -> bool:
	return _save_thread != null and not _undo_travel.is_valid() and not _save_thread.is_alive()

func finish_autosave() -> bool:
	if not _save_thread:
		return true
	var saved: bool = _save_thread.wait_to_finish() == true
	_save_thread = null
	records.accept_writer(_writer, saved)
	_writer = null
	if saved:
		_acknowledge_save()
	return saved

# Only routine pickups may continue while the checkpoint is written.
# Purchases, travel, restart and exit wait for the prior generation.
func checkpoint(snap: Dictionary = {}, background := false, urgent := false) -> bool:
	if not finish_autosave() or not sync(snap):
		return false
	var state := _snapshot()
	if collection and state.venues.is_empty():
		return false
	if background and collection and not OS.has_feature("web"):
		_writer = records.background_writer()
		if _writer:
			# Rooms, the wall and upgrades in _snapshot() can still be
			# changed by the next input. Never share them with the writer.
			_save_thread = Thread.new()
			if _save_thread.start(_writer.save.bind(state.duplicate(true)), Thread.PRIORITY_HIGH if urgent else Thread.PRIORITY_LOW) == OK:
				return true
			_save_thread = null
			_writer = null
	if not records.save(state):
		return false
	_acknowledge_save()
	return true

func _acknowledge_save() -> void:
	hotel.revision = records.generation
	tour.generation = records.generation
	imported = false
	warning = ""

func begin() -> bool:
	if started or blocked:
		return false
	started = true
	hotel.campaign_started = true
	drives_paced = not collection
	# Restored games keep their original lane positions.
	var prior_fields := hotel.fields
	var old_wake: bool = prior_fields[1].fan_wake
	if collection:
		hotel.fields = hotel.hotel_fields(Paper.FRINGE)
	hotel.fields[1].fan_wake = true
	if not checkpoint():
		hotel.fields = prior_fields
		hotel.fields[1].fan_wake = old_wake
		drives_paced = false
		started = false
		hotel.campaign_started = false
		return false
	return true

## Behind the moving card the save of a journey is written on the side: `aside`
## returns at once, and travel_saved() waits for the disk, a picture at a time.
## If it fails there, the journey is back in the old room.
var _undo_travel := Callable()

func travel_saved() -> bool:
	while _save_thread and _save_thread.is_alive():
		await Engine.get_main_loop().process_frame
	var ok := finish_autosave()
	if not ok and _undo_travel.is_valid():
		_undo_travel.call()
	_undo_travel = Callable()
	return ok

## finale: where the player really comes from when that is the Works or the fight.
func travel(target: int, snap: Dictionary = {}, aside := false, finale := 0) -> bool:
	if not started or not sync(snap) or not (can_travel(target) or (target != Identity.END and can_teleport(target))):
		return false
	if target == Identity.END:
		var done := completed
		completed = true
		if checkpoint({},aside,true):
			_undo_travel = (func() -> void: completed = done) if autosaving() else Callable()
			return true
		completed = done
		return false
	var prior := current
	var before := previous
	var old_visit := visited
	var away := last_away
	var old_finale := last_finale
	var pose := hotel.position
	var angles := Vector2(hotel.yaw,hotel.pitch)
	var old_room := hotel.room
	visited |= 1 << target
	previous = current
	# After Hours has its own door. A hotel detour must not displace the
	# player's return to the most recently left destination.
	if current >= 2 or (current == 1 and last_away < 2):
		last_away = current if collection else maxi(legacy_return,current)
	# A look into After Hours does not change it, as with last_away above.
	if current >= 2 or target >= 2:
		last_finale = finale
	_select(target)
	if target < 2:
		hotel.position = Vector3(0,0,-7.12) if target == 0 else Vector3(2.15 if prior==0 else -2.15,0,7.7)
		hotel.yaw = PI if target == 0 else 0.0
		hotel.pitch = -0.16
	var undo := func() -> void:
		_select(prior)
		previous = before
		visited = old_visit
		last_away = away
		last_finale = old_finale
		hotel.room = old_room
		hotel.position = pose
		hotel.yaw = angles.x
		hotel.pitch = angles.y
	if not checkpoint({},aside,true):
		undo.call()
		return false
	_undo_travel = undo if autosaving() else Callable()
	hotel.unload_elapsed = -1.0
	return true

func _valid_field(room: int, data: Dictionary, lap: int, prepared_juice := false) -> bool:
	if room < 2 or room > LAST or data.is_empty() or not Hunt.valid(data):
		return false
	if (data.has("gallery_found") or data.has("gallery_mask")) and room != 2:
		return false
	for flag in ["garden_pass","arena_show","lost_key","furnished","gallery_bonus","intro"]:
		if data.has(flag) and not data[flag] is bool:
			return false
	if data.has("service") and not _valid_service(room,data.service):
		return false
	if not Activities.valid(room,data):
		return false
	var f := Field.new()
	var recipe := Identity.field_seed(room-Identity.HOTEL_COUNT,lap)
	if prepared_juice and data.get("live") == 0 and data.get("version") == Field.VERSION:
		if not f.validate_clear(TOTALS[room], recipe, data):
			return false
		return not data.has("press") or (room == 3 and Press.valid_clean_collection(data.press))
	if not f.setup(TOTALS[room],recipe,data,true,true):
		return false
	# Legacy and virtually restored fields predate the optional press.
	if not data.has("press"):
		return true
	if room != 3:
		return false
	f.protect_floor(room-2)
	return Press.valid(f,data.press,prepared_juice)

func _valid_hotel(data: Dictionary) -> bool:
	if not Paper.valid_layout(data):
		return false
	if not data.get("fan_wake",false) is bool:
		return false
	if data.get("version") != Ledger.VERSION or not Kit.integer(data.get("room"),1) or data.has("packed_recipe"):
		return false
	var seed_value: Variant = data.get("seed")
	if not Kit.integer(data.get("revision")) or not (seed_value is int or seed_value is float) or not Kit.integer(absf(seed_value)):
		return false
	for k in ["cash","bag","pending"]:
		if not Kit.integer(data.get(k)):
			return false
	for k in ["settings","levels"]:
		if not data.get(k) is Dictionary:
			return false
	for k in ["relic","remote","fan","ending"]:
		if not data.get(k) is bool:
			return false
	for k in ["aim","position","masks","cleared"]:
		if not data.get(k) is Array or data[k].size() != 2:
			return false
	for i in 2:
		if not data.masks[i] is String or not data.cleared[i] is bool:
			return false
		var raw := Marshalls.base64_to_raw(data.masks[i])
		if raw.size()!=TOTALS[i] or raw.count(0)+raw.count(1)!=raw.size():
			return false
		if not (data.aim[i] is float or data.aim[i] is int) or not (data.position[i] is float or data.position[i] is int):
			return false
	return data.get("narrator_seen",[]) is Array

# A torn split slot may leave a valid, older shift from before a bag
# purchase. Trust a source only when its two pickup counts equal the
# import baselines and every ID gone then is still gone in this run.
func _matches_shift(source: Dictionary, d: Dictionary) -> bool:
	if source.get("seed")!=d.hotel.seed or not _valid_hotel(source):
		return false
	for i in 2:
		var before := Marshalls.base64_to_raw(source.masks[i])
		if before.count(0)!=d.clocks[i].baseline:
			return false
		var now := Marshalls.base64_to_raw(d.hotel.masks[i])
		for id in before.size():
			if not before[id] and now[id]:
				return false
	return true

# Older connected writers omitted the original 52-slot hotel fittings.
# A surviving shift can prove them even with an empty bag. With only a
# copied campaign, recover a stock overfill solely from paid tiers, a
# matching pre-import pickup baseline and a bag made of hotel scraps.
func _hotel_fittings(d: Dictionary, m: Milestones) -> Dictionary:
	var saved: Dictionary = d.kit
	if saved.has("hotel_tiers") or m.run != 0 or not saved.get("levels") is Dictionary:
		return saved
	var bag = saved.levels.get("bag")
	if not Kit.integer(bag,4) or not bag or saved.levels.get("vacuum") != 1 or saved.get("former_capacity") != 0:
		return saved
	if not d.get("clocks") is Array or d.clocks.size() != TOTALS.size():
		return saved
	var baseline := 0
	for i in 2:
		if not d.clocks[i] is Dictionary or not Kit.integer(d.clocks[i].get("baseline"),TOTALS[i]):
			return saved
		baseline += int(d.clocks[i].baseline)
	if not baseline:
		return saved
	var tiers := -1 # Zero in a verified source is evidence, too.
	if hotel and not hotel.save_dir.is_empty():
		var source := hotel.latest()
		if _matches_shift(source,d):
			var paid = source.levels.get("capacity",0)
			if Kit.integer(paid,mini(3,int(bag))):
				tiers = int(paid)
	var base: int = Kit.STORAGE[0]
	var skate := 15 if d.wall.has("skate") else 0
	var ordinary := base + base*int(bag)/4 + skate
	for item in d.wall:
		if str(item).begins_with("key"):
			ordinary += 1
	if saved.levels.get("motor")==0 and Kit.integer(saved.get("count")) and saved.count>ordinary:
		if saved.count!=saved.get("hotel_count") or saved.count>baseline:
			return saved
		# The carried load proves only the minimum old tier. A fourth
		# tier or a later purchase cannot justify a larger historic load.
		var required := ceili(float(saved.count-base-skate)/Kit.SHIFT_SLOTS)
		if required>mini(3,int(bag)) or (tiers>=0 and required>tiers):
			return saved
		if tiers<0:
			tiers = required
	if tiers<=0:
		return saved
	var repaired := saved.duplicate()
	repaired.hotel_tiers = tiers
	return repaired

## Parse into disposable models. Neither the source nor the live kit may
## change when a generation fails validation or a peer checks its receipt.
func _restore(d: Dictionary, validate_only := false) -> bool:
	for k in ["travel","hotel","wall","rooms","marks","kit"]:
		if not d.get(k) is Dictionary:
			return false
	var tagged := d.has("venues")
	if tagged != d.kit.has("collection") or (tagged and not collection):
		return false
	var format_id := Records.VERSION
	if tagged:
		if d.get("drives_paced",false) or not d.venues is Dictionary or d.venues.get("route") not in [Identity.STAGED,Identity.ROUTE]:
			return false
		format_id = Records.AURORA if d.venues.route == Identity.ROUTE else Records.COLLECTION
	if d.get("format",format_id) != format_id:
		return false
	if not d.get("drives_paced",false) is bool:
		return false
	for k in ["started","completed","award"]:
		if not d.get(k) is bool:
			return false
	if not Kit.integer(d.get("current"),LAST) or not Kit.integer(d.get("last_away"),LAST) \
			or not Kit.integer(d.get("visited"),(1 << TOTALS.size())-1) or not Ship.valid(d.get("ship")):
		return false
	if not Kit.integer(d.get("legacy_return",0),LAST) or not (int(d.visited) & (1 << int(d.get("legacy_return",0)))):
		return false
	if not (int(d.visited) & 1) or not (int(d.visited) & (1 << int(d.current))) or not (int(d.visited) & (1 << int(d.last_away))):
		return false
	var stats: Dictionary = d.travel
	var won: Variant = stats.get("boss_defeated",false)
	var cleared: Variant = stats.get("valley_cleared", false)
	if not won is bool or not cleared is bool or not stats.get("factory_unlocked",false) is bool:
		return false
	if not Kit.integer(stats.get("fight_paper", 0), 1_000_000_000) or not Kit.integer(stats.get("valley_swept", 0), Identity.WORKS_TOTAL):
		return false
	if cleared and (format_id != Records.AURORA or not d.started):
		return false
	if won != d.wall.has(CROWN) or (won and format_id != Records.AURORA):
		return false
	for item in d.wall:
		if (item != CROWN and not item in Wall.IDS) or d.wall[item] != true:
			return false
	var m := Milestones.new()
	if not m.restore(d.marks) or not _valid_hotel(d.hotel):
		return false
	var k := Kit.new(tagged)
	k.items = d.wall.duplicate()
	k.bonuses(m)
	if not k.restore(d.kit if tagged else _hotel_fittings(d,m)) or d.hotel.cash != k.cash or d.hotel.bag != k.count or d.hotel.pending != k.saved_pending(d.kit):
		return false
	var lobby := Ledger.new()
	if not lobby.setup(int(d.hotel.seed),""):
		return false
	lobby.restore(d.hotel)
	var t := Tour.new()
	if not Kit.integer(stats.get("medals"),511) or not Kit.integer(stats.get("feats")) or not Kit.integer(stats.get("ticket"),2) \
			or not Kit.integer(stats.get("temper"),2) or stats.get("laps",-1)!=d.marks.lap \
			or not stats.get("riptide") is bool or not stats.get("intro") is bool:
		return false
	for id in ["elite","skills"]:
		if not stats.get(id) is Array or stats[id].size()!=3:
			return false
		for i in 3:
			if not Kit.integer(stats[id][i],3 if id=="elite" else 2):
				return false
			t.get(id)[i] = int(stats[id][i])
	t.medals = int(stats.medals)
	t.feats = int(stats.feats)
	t.claim_ticket.state = int(stats.ticket)
	t.temper = int(stats.temper)
	t.riptide = stats.riptide
	t.introduction_started = stats.intro
	t.laps = int(stats.laps)
	if not d.get("clocks") is Array or d.clocks.size()!=TOTALS.size():
		return false
	for key in d.rooms:
		if not key is String or not key.is_valid_int() or key != str(int(key)) or not d.rooms[key] is Dictionary:
			return false
		var room := int(key)
		var saved: Dictionary = d.rooms[key]
		if not _valid_field(room,saved,t.laps,tagged):
			return false
		if Activities.has_record(saved) and (not tagged or not (int(d.visited) & (1 << room))):
			return false
		# Old service claims can predate all explicit activity fields.
		var bits := Activities.bits(room,saved)
		if Activities.PARTS.has(room) and bits == Activities.CLAIMED and not k.items.has(Activities.PARTS[room]):
			return false
		if room == Activities.EMBER and bits == Activities.ALL and t.temper != Tour.Temper.FITTED:
			return false
	var timing: Array[Pace] = []
	for i in TOTALS.size():
		var left: int = lobby.fields[i].left if i < 2 else d.rooms.get(str(i),{}).get("live",TOTALS[i])
		var n: int = TOTALS[i]-left
		if n != d.marks.marks[i] or not Pace.valid(d.clocks[i],TOTALS[i],n):
			return false
		var clock := Pace.new()
		if not clock.restore(d.clocks[i]):
			return false
		timing.append(clock)
	for j in Milestones.SIDE_ROOMS.size():
		var state: Array = d.rooms.get(str(Milestones.SIDE_ROOMS[j]),{}).get("service",[640,640,640,false])
		if d.marks.marks[Milestones.MAIN+j] != 1920-state[0]-state[1]-state[2]:
			return false
	if d.completed and timing[Identity.EXPRESS].removed != TOTALS[Identity.EXPRESS]:
		return false
	var unlocked: bool = d.completed or timing[Identity.FINAL].removed == TOTALS[Identity.FINAL]
	if stats.has("factory_unlocked") and stats.factory_unlocked != unlocked:
		return false
	if not unlocked and (cleared or (won and m.run == 0)):
		return false
	if d.ship == Ship.GOAL and not d.award:
		return false
	var proof := {}
	if tagged:
		if not Identity.valid_manifest(d) or d.hotel.levels != d.kit.levels:
			return false
		var terms := k.legacy_terms()
		if not Identity.same_terms(d.venues.proof,terms):
			return false
		if terms.is_empty():
			# Only an older profile can carry a rate promise or split-sale tail.
			if k.former_capacity or k.former_power or k.former_radius or k.legacy_capacitor or k.split_tail:
				return false
			if k.hotel_due > k.hotel_count*k.piece_value():
				return false
		# Freeze access at conversion. A v3 read must never use the old
		# numeric itinerary to grant additional visits or an Express ending.
		if format_id == Records.COLLECTION:
			proof = Identity.route_proof(d)
			if proof.is_empty():
				return false
		else:
			proof = d.venues.proof.duplicate(true)
	elif collection:
		# Only now have all historical fields and both copies of the pending
		# sale passed validation. Never rewrite the source during a read.
		proof = Identity.legacy_proof(d)
		if proof.is_empty() or not k.adopt_collection():
			return false
		proof.terms = k.legacy_terms()
	var gold := false
	if collection:
		var saved: Variant = stats.get("training",{"ranks":{},"race_gold":false})
		if not saved is Dictionary or not saved.get("race_gold") is bool:
			return false
		gold = saved.race_gold
		if gold and not (Activities.bits(Activities.OCEAN,d.rooms.get("4",{})) & 4):
			return false
		# The room records determine both earned and remaining points.
		# Never trust the cached display balance or grant a claim twice.
		var claims := Training.stamps(timing,d.rooms,k.items,cleared,won,gold,int(stats.get("valley_swept",0)))
		if not Training.restore(k,claims,saved):
			return false
	if validate_only:
		return true
	_legacy_access = proof
	clocks = timing
	kit = k
	# A restored checkpoint never carries a boost. The fresh kit already has
	# only its permanent perks; clear() leaves nothing to reapply.
	boosts.clear()
	hotel = lobby
	hotel.save_dir = profile.hotel_path
	tour = t
	milestone = m
	rooms = d.rooms.duplicate(true)
	for rkey in rooms:
		var rsnap: Variant = rooms[rkey]
		if rsnap is Dictionary and rsnap.get("service") is Array and rsnap.service.size() == 4:
			rsnap.service = [int(rsnap.service[0]),int(rsnap.service[1]),int(rsnap.service[2]),bool(rsnap.service[3])]
	started = d.started
	drives_paced = not collection and d.get("drives_paced",false)
	completed = d.completed
	valley_cleared = cleared
	fight_paper = int(stats.get("fight_paper", 0))
	valley_swept = int(stats.get("valley_swept", 0))
	boss_defeated = won
	race_gold = gold
	_skill_claims = _stamps()
	var finale: Variant = stats.get("last_finale", 0)
	last_finale = int(finale) if Kit.integer(finale, FIGHT) and int(finale) >= WORKS else 0
	proprietor = Proprietor.read(stats.get("proprietor"))
	donated = int(d.ship)
	ship_award = d.award
	current = int(d.current)
	# Older connected profiles stored the narrator flag for the current room only.
	if current >= 2 and stats.intro and rooms.has(str(current)) and not rooms[str(current)].has("intro"):
		rooms[str(current)].intro = true
	visited = int(d.visited)
	last_away = int(d.last_away)
	legacy_return = int(d.get("legacy_return",0))
	# Earlier previews could overwrite the shortcut with the club. Only
	# offer a room already visited with a validated snapshot, never a new room.
	if current < 2 and last_away == 1:
		for place in range(LAST, 1, -1):
			var room: int = Identity.ORDER[place] if collection else place
			if visited & (1 << room) and rooms.has(str(room)):
				last_away = room
				break
	return true

func cleared_aurora_this_run() -> bool:
	return clocks[Identity.FINAL].removed == TOTALS[Identity.FINAL]

func _can_publish_lobby() -> bool:
	return finish_autosave() and records.current() and not profile.base.is_empty() and profile.number < 99999999

func clean_slate(seed_input: int) -> String:
	if not _can_publish_lobby():
		return ""
	return _drop_boosts(_publish_lobby(seed_input, Milestones.new(), false))

## A new run in a verified sibling folder, before Resume changes. Keeps the
## collectibles, and any bonus an older version sold for finishing.
func restart(seed_input: int) -> String:
	if not _can_publish_lobby():
		return ""
	var m := Milestones.new()
	if not blocked:
		if not m.restore(milestone.snapshot()) or not m.fresh_campaign():
			return ""
	return _drop_boosts(_publish_lobby(seed_input, m, not blocked))

# A published fresh run starts without the old run's tonics or venue
# boosters. A refused restart keeps them running.
func _drop_boosts(path: String) -> String:
	if not path.is_empty():
		boosts.clear()
		boosts.apply_to_kit(kit,milestone)
	return path

# Build and verify a separate journey before changing which folder Resume opens.
func _publish_lobby(seed_input: int, m: Milestones, carry_progress: bool) -> String:
	var path := profile.base.path_join("%08d" % (profile.number+1))
	var staging := profile.base.path_join(".new-"+Crypto.new().generate_random_bytes(8).hex_encode())
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(staging)!=OK:
		return ""
	var fresh = get_script().new()
	fresh.collection = collection
	fresh.kit = Kit.new(collection)
	fresh.profile = Campaign.new()
	fresh.profile.hotel_path = staging
	fresh.records.folder = staging
	fresh.hotel = Ledger.new()
	if not fresh.hotel.setup(seed_input,""):
		return ""
	fresh.hotel.settings = hotel.settings.duplicate()
	fresh.milestone = m
	if carry_progress:
		fresh.kit.items = kit.items.duplicate()
		fresh.ship_award = ship_award
		if collection:
			# The new run starts with fresh rooms and a fresh Valley checkpoint.
			fresh.tour.medals = tour.medals
			fresh.tour.feats = tour.feats
			fresh.boss_defeated = boss_defeated
			fresh.proprietor = proprietor.duplicate(true)
	fresh._bind()
	if not fresh.begin():
		return ""
	var check = get_script().new()
	check.collection = collection
	check.profile = fresh.profile
	if not check.records.open(staging,check._restore) or check.records.generation != 1:
		return ""
	if not records.publish(staging,path):
		return ""
	return path
