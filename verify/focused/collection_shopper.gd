extends RefCounted
## Test fixture for both price and timing runs. Bind the real shop gates.
## Position the player at a given sale without serializing a field every time.
const Journey = preload("res://game/campaign/journey.gd")
const Kit = Journey.Kit
const IDS := ["vacuum","tips","luck","motor","bag"]
const PRIORITY := {
	"eco":["tips","luck","motor"],
	"motor":["motor","pull","speed"],
	"bank":IDS,
}
var game := Journey.new()
var kit := Kit.new(true)
const EQUIPMENT := Kit.Trial.EQUIPMENT
var purchases := 0
var spent := 0
var fittings: Array[int] = []
var final_room := -1
var final_at := 0
var strategy: String
var caps: Dictionary # Optional spending limits, never granted levels.
var _quotes := {}

func _init(build := "route", limits := {}) -> void:
	strategy = build
	caps = limits
	game.collection = true
	game.kit = kit
	game.hotel = Journey.Ledger.new()
	if caps.is_empty():
		game.hotel.setup(4819,"")
	else:
		# Only the remaining counts enter the hotel gates. Skip layout generation per pair.
		for room in Journey.Identity.HOTEL_COUNT:
			var field := Journey.Paper.new()
			field.left = Journey.TOTALS[room]
			game.hotel.fields.append(field)
	game.tour.kit = kit
	game.tour.upgrades = kit.levels
	kit.motor_offer = game.drive_gate
	kit.motor_prize_offer = game.collection_drive_gate.bind(true)
	kit.bag_offer = game.bag_gate

func advance(room: int, swept: int) -> void:
	if room==Journey.WORKS:
		game.valley_swept = swept
		return
	game.current = room
	game.visited |= 1<<room
	game.clocks[room].removed = swept
	if room<2:
		game.hotel.fields[room].left = Journey.TOTALS[room]-swept
	else:
		game.tour.stage = room-2
		game.tour.removed = swept

func _quote(id: String) -> int:
	if caps.is_empty():
		return kit.price(id)
	# Capped runs only buy equipment. A track's next quote stays fixed until
	# it is bought. Check live affordability (including gates) on every visit.
	if not _quotes.has(id):
		_quotes[id] = -1 if id in caps and kit.level(id)>=caps[id] else kit.price(id)
	return _quotes[id]

func _next(room: int) -> String:
	var best := ""
	var cheapest := Kit.LIMIT
	var priorities: Array = PRIORITY.get(strategy,[])
	var owned := kit.level("vacuum") > 0
	for id: String in EQUIPMENT:
		if not owned and id!="vacuum" and not (strategy=="bag" and id=="bag" and not kit.level(id)):
			continue
		if room!=Journey.WORKS and strategy==id+"-last":
			continue
		# The hoarder reproduces the cash exploit, saving for just five
		# lines until the last Motor. Other builds spend spare cash too.
		if strategy=="bank" and final_room<0:
			if id not in IDS or (id=="bag" and room>=2 and room!=Journey.WORKS and kit.capacity()>=Journey.TOTALS[room]/10):
				continue
		var cost := _quote(id)
		if cost<=0 or cost>kit.cash:
			continue
		var index := priorities.find(id)
		var score := cost+(priorities.size() if index<0 else index)*1000000000
		if score<cheapest and kit.affordable(id):
			cheapest = score
			best = id
	return best

func shop(room: int, swept: int, one_tune := false, receipt := Callable()) -> bool:
	advance(room,swept)
	while purchases<300:
		var id := _next(room)
		if not id:
			return true
		var cost := kit.price(id)
		if _quotes.get(id,cost)!=cost or not kit.buy(id):
			return false
		_quotes.erase(id)
		purchases += 1
		spent += cost
		if receipt.is_valid():
			receipt.call(id,cost)
		if id=="motor":
			fittings.append(swept)
			if kit.level(id)==kit.max_level(id):
				final_room = room
				final_at = swept
			if one_tune and not kit.level(id):
				return true
	return false

func rate() -> float:
	var mean: float = kit.mean_power_hundredths()/100.0 if kit.level("vacuum") else Kit.HANDFUL
	return mean/kit.cadence()

func drive() -> float:
	return kit.level("motor")+(0.5 if kit.half("motor") else 0.0)
