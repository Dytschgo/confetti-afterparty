extends RefCounted
## Persisted IDs remain the original Journey IDs. Only navigation and visible
## room numbers follow ORDER. Never use a display position as a field seed.
# Asset names, save keys, pickup counts and the shader seed must agree
# even if a door starts leading somewhere different in a later itinerary.
const HOTEL_COUNT := 2
const LOBBY := 520
const DANCE := 1380
const HALLS := ["sunrise","winter","ocean","neon","orbit","aurora","foundry","tidal","express"]
const HALL_TOTALS := [1000000,3000000,10000000,30000000,60000000,100000000,40000000,70000000,100000000]
const KEY := ["lobby","after_hours","sunrise","winter","ocean","neon","orbit","aurora","foundry","tidal","express"]
const ORDER := [0,1,2,3,4,5,8,6,9,10,7]
const TOTALS := [520,1380,1000000,3000000,10000000,30000000,60000000,100000000,40000000,70000000,100000000]
const SIDE := [6,9,10]
const FINAL := 7
const EXPRESS := 10
const END := 11
const WORKS_TOTAL := 100_000_000
const SCHEMA := 1
const STAGED := "express"
const ROUTE := "aurora"
const MAX_SAFE := 9007199254740991
const Activities = preload("res://game/campaign/activity_record.gd")

# A hall's physical recipe follows its persisted ID across itinerary changes.
# Different venues can have the same total (including both 100M floors).
const FIRST_SEED := 4819
const STAGE_STEP := 107
const LAP_STEP := 997

static func field_seed(stage: int, lap: int) -> int:
	return FIRST_SEED + STAGE_STEP*stage + LAP_STEP*lap

# Standalone fields historically also support non-campaign seeds. Keep
# their drawing and encore selection stable without widening save validation.
static func seed_contract(seed_value: int) -> int:
	return posmod(seed_value-FIRST_SEED,LAP_STEP)

static func field_stage(seed_value: int, amount: int) -> int:
	for stage in END-HOTEL_COUNT:
		var difference := seed_value-field_seed(stage,0)
		if difference>=0 and difference%LAP_STEP==0 and TOTALS[stage+HOTEL_COUNT]==amount:
			return stage
	return -1

static func key(room: int) -> String:
	return KEY[room] if room >= 0 and room < END else ""

static func room_for(name: String) -> int:
	return KEY.find(name)

static func position(room: int) -> int:
	return ORDER.find(room)

static func successor(room: int, aurora := true) -> int:
	if not aurora:
		return room+1 if room >= 0 and room < END else -1
	var at := position(room)
	if at < 0:
		return -1
	return END if room == FINAL else ORDER[at+1]

static func predecessor(room: int, aurora := true) -> int:
	if not aurora:
		return room-1 if room > 0 and room < END else -1
	var at := position(room)
	return ORDER[at-1] if at > 0 else -1

static func guest_key(room: int) -> String:
	return "key%d" % (99+room) if room >= 2 and room < END else ""

static func side_mark(room: int) -> int:
	var slot := SIDE.find(room)
	return END+slot if slot >= 0 else -1

static func _whole(value: Variant, limit: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= limit and int(value) == value

static func _keys(mask: int, offset: int) -> Array:
	var names := []
	for room in range(offset,END):
		if mask & (1 << (room-offset)):
			names.append(key(room))
	return names

## A second check for identity only. The owning Journey must still validate
## the original masks, physical columns, pace bins, wallet, rates and perks.
static func _binding(d: Dictionary) -> Dictionary:
	for field in ["rooms","hotel","marks","travel"]:
		if not d.get(field) is Dictionary:
			return {}
	if not d.get("completed") is bool or not d.get("clocks") is Array or d["clocks"].size() != END:
		return {}
	if not _whole(d.get("visited"),(1 << END)-1) or not (int(d["visited"]) & 1):
		return {}
	for field in ["current","last_away","legacy_return"]:
		var value: Variant = d.get(field,0) if field == "legacy_return" else d.get(field)
		if not _whole(value,END-1) or not (int(d["visited"]) & (1 << int(value))):
			return {}
	var marks: Variant = d["marks"].get("marks")
	if not marks is Array or marks.size() != END+SIDE.size():
		return {}
	var lap: Variant = d["travel"].get("laps")
	if not _whole(lap,MAX_SAFE) or d["marks"].get("lap") != lap or not _whole(d["travel"].get("medals"),(1 << (END-HOTEL_COUNT))-1):
		return {}
	var binding := {}
	for room in range(END):
		var clock: Variant = d["clocks"][room]
		if not clock is Dictionary or clock.get("total") != TOTALS[room]:
			return {}
		if not _whole(marks[room],TOTALS[room]) or clock.get("removed") != marks[room]:
			return {}
		if not _whole(clock.get("baseline"),int(marks[room])) or not _whole(clock.get("usec"),MAX_SAFE):
			return {}
		var row := {"id":room,"removed":marks[room],"baseline":clock["baseline"],"usec":clock["usec"]}
		if room >= 2:
			var saved: Variant = d["rooms"].get(str(room),{})
			if not saved is Dictionary:
				return {}
			if d["rooms"].has(str(room)):
				var seed := field_seed(room-HOTEL_COUNT,int(lap))
				if seed > MAX_SAFE or saved.get("seed") != seed or saved.get("total") != TOTALS[room]:
					return {}
				if saved.get("live") != int(TOTALS[room])-int(marks[room]):
					return {}
				if not saved.get("lost_key",false) is bool or not saved.get("intro",false) is bool:
					return {}
				if saved.get("lost_key",false) and not saved.get("furnished",false):
					return {}
				if (saved.has("gallery_mask") or saved.has("gallery_found")) and room != 2:
					return {}
				if (saved.has("garden_pass") or saved.has("press")) and room != 3:
					return {}
				if saved.has("arena_show") and room != 5:
					return {}
				row["seed"] = seed
				row["intro"] = saved.get("intro",false)
				row["key_paid"] = saved.get("lost_key",false)
			elif marks[room] != 0:
				return {}
			var slot := side_mark(room)
			if slot >= 0:
				var sites: Variant = saved.get("service",[640,640,640,false])
				if not sites is Array or sites.size() != 4 or not sites[3] is bool:
					return {}
				var taken := 1920
				for site in range(3):
					if not _whole(sites[site],640) or (sites[3] and sites[site] != 0):
						return {}
					taken -= int(sites[site])
				if not _whole(marks[slot],1920) or marks[slot] != taken:
					return {}
				row["service"] = [slot,taken,sites[0],sites[1],sites[2],sites[3]]
			elif saved.has("service"):
				return {}
			if Activities.has_record(saved):
				if not Activities.valid(room,saved) or not (int(d.visited) & (1 << room)):
					return {}
				row[Activities.field(room)] = Activities.bits(room,saved)
		binding[key(room)] = row
	for field in d["rooms"]:
		if not field is String or not field.is_valid_int() or field!=str(int(field)) or int(field)<HOTEL_COUNT or int(field)>=END:
			return {}
	return binding

## Only call on an accepted legacy record, after split import and the
## one-time departure reconciliation. Eligibility is independent of clears.
## A regular connected fan flag does not prove an old rear-door entitlement.
static func _access(d: Dictionary, split: bool) -> int:
	var mask := int(d["visited"])
	var anchor := int(d.get("legacy_return",0))
	if anchor >= 2:
		# A Tour-only source proves prior Tour access, never hotel cleanup.
		mask |= ((1 << (anchor+1))-1) & ~3
	var marks: Array = d["marks"]["marks"]
	for room in range(EXPRESS):
		if not (mask & (1 << room)):
			continue
		var earned: bool = marks[room] == TOTALS[room]
		if room == 2 and d["rooms"].get("2",{}).get("gallery_mask",0) != 7:
			earned = false
		if split:
			if room == 0 and marks[0] >= 380:
				earned = true
			if room == 1 and d["hotel"].get("ending",false) == true:
				earned = true
			if room == anchor and room >= 2 and room != FINAL and int(marks[room])*10 >= int(TOTALS[room])*7:
				earned = true
		if earned:
			mask |= 1 << (room+1)
	return mask

static func legacy_proof(d: Dictionary, split := false) -> Dictionary:
	if _binding(d).is_empty():
		return {}
	if d["completed"] and d["marks"]["marks"][EXPRESS] != TOTALS[EXPRESS]:
		return {}
	return {"access":_access(d,split),"split":split,"express_complete":d["completed"],"terms":{}}

## Default proof {} is a new campaign. Carry the same frozen proof on each
## subsequent write. Clear it on a confirmed restart, alongside the fields.
static func manifest(d: Dictionary, proof: Dictionary = {}, route := ROUTE) -> Dictionary:
	if route not in [ROUTE,STAGED]:
		return {}
	var binding := _binding(d)
	if binding.is_empty():
		return {}
	var prior_finish := false
	if not proof.is_empty():
		if proof.size() != 4 or not proof.get("terms") is Dictionary or not proof.get("split") is bool or not proof.get("express_complete") is bool:
			return {}
		if not _whole(proof.get("access"),(1 << END)-1) or not (int(proof["access"]) & 1):
			return {}
		if int(proof["access"]) & ~_access(d,proof["split"]):
			return {}
		prior_finish = proof["express_complete"]
	if prior_finish and not d["completed"]:
		return {}
	if d["completed"]:
		var marks: Array = d["marks"]["marks"]
		if marks[EXPRESS] != TOTALS[EXPRESS]:
			return {}
		if not prior_finish and route == ROUTE and marks[FINAL] != TOTALS[FINAL]:
			return {}
	return {"schema":SCHEMA,"route":route,"proof":proof.duplicate(true),"by_venue":binding,
		"current":key(int(d["current"])),"away":key(int(d["last_away"])),
		"anchor":key(int(d.get("legacy_return",0))),"visited":_keys(int(d["visited"]),0),
		"medals":_keys(int(d["travel"]["medals"]),2)}

## JSON converts whole numbers to floats. Check numeric equality at the
## leaves, keeping booleans and strings distinct even in nested arrays.
static func _same(expected: Variant, actual: Variant) -> bool:
	if expected is Dictionary:
		if not actual is Dictionary or actual.size() != expected.size():
			return false
		for field in expected:
			if not actual.has(field) or not _same(expected[field],actual[field]):
				return false
		return true
	if expected is Array:
		if not actual is Array or actual.size() != expected.size():
			return false
		for i in range(expected.size()):
			if not _same(expected[i],actual[i]):
				return false
		return true
	if expected is int or expected is float:
		return _whole(actual,MAX_SAFE) and int(actual) == int(expected)
	if expected is bool:
		return actual is bool and actual == expected
	return actual is String and actual == expected

static func same_terms(proof: Dictionary, terms: Dictionary) -> bool:
	return _same(terms,proof.get("terms",{}))


static func valid_manifest(d: Dictionary) -> bool:
	var named: Variant = d.get("venues")
	if not named is Dictionary or not named.get("proof") is Dictionary or not named.get("route") is String:
		return false
	var expected := manifest(d,named["proof"],named["route"])
	return not expected.is_empty() and _same(expected,named)

## Upgrading a staged v2 file is a separate, explicit route switch.
## Calling this on an Aurora-order file never upgrades newly earned rights.
static func route_proof(d: Dictionary) -> Dictionary:
	if not valid_manifest(d):
		return {}
	var original: Dictionary = d["venues"]["proof"]
	if d["venues"]["route"] == ROUTE:
		return original.duplicate(true)
	var proof := legacy_proof(d,false)
	if proof.is_empty():
		return {}
	if not original.is_empty():
		proof["access"] = int(proof["access"]) | int(original["access"])
		proof["split"] = original["split"]
		proof["terms"] = original["terms"].duplicate(true)
	return proof

## ReturnAway remains the most recent actual room. Offer other old
## entitlements independently at the Lobby. No automatic travel or credit.
static func lobby_targets(visited: int, proof: Dictionary, last_away: int) -> Array:
	var mask := visited | int(proof.get("access",0))
	var targets := []
	if last_away > 0 and last_away < END and mask & (1 << last_away):
		targets.append(last_away)
	for room in ORDER:
		if room > 0 and room != last_away and mask & (1 << room):
			targets.append(room)
	return targets
