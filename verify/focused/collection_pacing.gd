extends SceneTree
## Repeatable timing estimate, not a human completion time. Group the actual
## paper field in small patches, stop at the nearest one and return to a
## counter at a full bag or 10% of the room. In the Works, shop remotely
## between full bags and keep carrying the paper. Travel is straight-line.
## No actives, chain, replays or side jobs. Take the offered hotel service.
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Station = preload("res://game/scale/service_station.gd")
const Hotel = preload("res://game/campaign/hotel_access.gd")
const Works = preload("res://game/factory/valley/valley_paper.gd")
const Kit = Journey.Kit
const Shopper = preload("res://verify/focused/collection_shopper.gd")
const Foil = Journey.Tour.Foil
const PATCH_M := 1.0
const FRAME := 1.0/30
# Hotel service is claimed after the final hotel shop. In the Works,
# sell only when full or at the end, so Motor XI can arrive on the last sale.
const SERVICE := {
	"route":{"sunrise":16, "cash":118002073, "finish":100},
	"eco":{"sunrise":15, "cash":145925638, "finish":90},
	"motor":{"sunrise":17, "cash":80038570, "finish":100},
}
var t := Fixture.new("collection-pacing")
const EQUIPMENT := Kit.Trial.EQUIPMENT
var sales := 0
var shopping := 0
var walking := 0.0
var cleaning := 0.0
var unloading := 0.0
var brushes := {}

func _initialize() -> void:
	_run.call_deferred()

func _patch(banks: Dictionary, pos: Vector2, count: int, width := PATCH_M) -> void:
	var p := (pos/width).floor()*width+Vector2.ONE*(width*0.5)
	banks[p] = int(banks.get(p,0))+count

func _columns(banks: Dictionary, field: Journey.Field) -> void:
	# 'first' includes the confetti held for later deliveries.
	for i in field.cell_count:
		var count := field.first[i+1]-field.first[i]
		if count>0:
			_patch(banks,field.cell_center(i),count)

func _map(room: int) -> Dictionary:
	var banks := {}
	if room<2:
		var field := Fixture.Field.new()
		field.setup(room,4819,0,Hotel.FRINGE)
		for point in field.points:
			_patch(banks,point,1,2.0)
	elif room==Journey.WORKS:
		for terrace in [false,true]:
			var field := Works.Field.new()
			t.check(field.lay(terrace,Works.TERRACE if terrace else Works.TOTAL-Works.TERRACE),"lay the Works")
			_columns(banks,field)
	else:
		var field := Journey.Field.new()
		t.check(field.setup_hall(room-2,0,{},true,true),"generate playable room "+str(room))
		_columns(banks,field)
	return banks

func _rest(k: Kit, seconds: float) -> void:
	k.tick_transfer(seconds)
	while seconds>0.000001:
		k.step(minf(0.1,seconds),false,false)
		seconds-=0.1

func _walk(k: Kit, start: Vector2, target: Vector2, reach: float) -> Vector2:
	var length := maxf(0.0,start.distance_to(target)-reach)
	var left := length
	while left>0.00001:
		var speed := k.step(FRAME,true,true)
		walking += minf(FRAME,left/speed)
		k.tick_transfer(FRAME)
		left -= speed*FRAME
	return start.move_toward(target,length)

# A late Big Sweep covers more than one patch. Charge a single pulse for
# adjacent piles within the brush, taking the aimed-at pile first.
func _sweep(banks: Dictionary, target: Vector2, limit: int, radius: float) -> int:
	var count := mini(limit,banks[target])
	banks[target]-=count
	if not banks[target]:
		banks.erase(target)
	if count<limit and radius>=PATCH_M:
		if not brushes.has(radius):
			var offsets: Array[Vector2] = []
			var size := floori(radius/PATCH_M)
			for x in range(-size,size+1):
				for y in range(-size,size+1):
					var v := Vector2(x,y)*PATCH_M
					if v!=Vector2.ZERO and v.length()<radius:
						offsets.append(v)
			offsets.sort_custom(func(a: Vector2,b: Vector2):return a.length_squared()<b.length_squared())
			brushes[radius] = offsets
		for offset: Vector2 in brushes[radius]:
			var p := target+offset
			if not banks.has(p):
				continue
			var taken := mini(limit-count,banks[p])
			count+=taken
			banks[p]-=taken
			if not banks[p]:
				banks.erase(p)
			if count==limit:
				break
	return count

# Reproduce the previous Lobby for the timing comparison only. The former
# first Motor purchase fitted 36 at once and every 20 scraps paid for foil.
func _old_lobby(k: Kit) -> void:
	while true:
		var price := Kit.LIMIT
		var item := ""
		for id: String in EQUIPMENT:
			if id=="luck" or (not k.level("vacuum") and id!="vacuum"):
				continue
			var cost := 160 if id=="motor" and not k.level("motor") else k.price(id)
			if cost>0 and cost<=k.cash and cost<price and k.affordable(id):
				price = cost
				item = id
		if not item:
			break
		if item=="motor" and not k.level("motor"):
			# The historical head was a single $160 purchase. Today's prize
			# path installs one stock tune, so set only this control directly.
			k.cash-=price
			k.levels.motor = 1
		elif not k.buy(item):
			t.check(false,"old Lobby purchase "+item)
			return
		shopping+=1

func _stage(shopper: Shopper,room: int,banks: Dictionary) -> float:
	var k := shopper.kit
	var before := shopper.strategy=="old"
	var purchased := shopper.purchases
	var peak := 0
	var at_entry := shopper.rate()
	var at_cleanup := 0.0
	var first := 0.0
	var last := 0.0
	var desk := Station.CENTER
	if room<2:
		desk = Hotel.station_at(room,Hotel.FRINGE)
	if room==Journey.WORKS:
		desk = Vector2(Works.Layout.SERVICE.x,Works.Layout.SERVICE.z)
	var service_range := 2.05 if room<2 else Station.RANGE
	var size: int = Works.TOTAL if room==Journey.WORKS else Journey.TOTALS[room]
	# A fixed starting point keeps the A/B travel comparison consistent.
	var player := Vector2(Works.Layout.ARRIVAL.x,Works.Layout.ARRIVAL.z) if room==Journey.WORKS else desk
	var swept := 0
	var target := Vector2.INF
	var counter_limit := size/10
	walking = 0
	cleaning = 0
	unloading = 0
	sales = 0
	shopping = 0
	shopper.fittings.clear()
	while not banks.is_empty():
		if target==Vector2.INF:
			var nearest := INF
			for candidate: Vector2 in banks:
				var d := player.distance_squared_to(candidate)
				if d<nearest:
					target = candidate
					nearest = d
		player = _walk(k,player,target,0.5 if room<2 else shopper.game.tour.reach()*0.65)
		var space := mini(k.capacity()-k.count,counter_limit-swept%counter_limit) if room==Journey.WORKS else mini(k.capacity(),counter_limit)-k.count
		var strength := k.ordinary_limit(k.power()) if k.level("vacuum") else Kit.HANDFUL
		var take := _sweep(banks,target,mini(strength,space),k.floor_radius(swept,size))
		if take<=0 or not (k.deposit_hotel(take,room) if room<2 else k.deposit(take)):
			t.check(false,"valid pulse at room %d piece %d"%[room,swept])
			return -1.0
		swept+=take
		# Compare equal volumes of work, including a pulse that straddles
		# either boundary. Keep travel and unload time separate.
		first += k.cadence()*clampi(size/5-swept+take,0,take)/take
		last += k.cadence()*clampi(swept-size*4/5,0,take)/take
		if not at_cleanup and swept>size*4/5:
			at_cleanup = shopper.rate()
		if before:
			var eligible := swept-(108 if room==0 else 0)
			var groups := (maxi(0,eligible)+10)/20-(maxi(0,eligible-take)+10)/20
			k.cash += groups*(80 if room==Journey.WORKS else int(Foil.VALUE[room]))
		else:
			Foil.pickup(k,room,swept,take)
		k.record_intake(take,false)
		cleaning+=k.cadence()
		_rest(k,k.cadence())
		if not banks.has(target):
			target=Vector2.INF
		if take==space or banks.is_empty():
			if room!=Journey.WORKS or k.count==k.capacity() or banks.is_empty():
				player = _walk(k,player,desk,service_range)
				unloading+=k.unload_seconds()
				_rest(k,k.unload_seconds())
				k.unload()
				sales+=1
			if before:
				_old_lobby(k)
			else:
				var prior := shopper.purchases
				if not t.check(shopper.shop(room,swept,true),"complete purchases at counter"):
					return -1
				peak = maxi(peak,shopper.purchases-prior)
				shopping = shopper.purchases-purchased
	t.check(swept==size and not k.count and not k.pending(),"clear and settle all %d scraps"%size)
	var total := cleaning+walking+unloading
	print("PACE %s %02d clean %.2f travel %.2f unload %.2f total %.2f trips %d buys %d first %.2f last %.2f rate %.0f>%.0f steps %s peak %d" % [
		shopper.strategy,room,cleaning,walking,unloading,total,sales,shopping,first,last,at_entry,at_cleanup,shopper.fittings,peak])
	if room==1:
		t.check(k.claim_service(shopper.game.hotel_clean()),"move to the big halls with the hotel fitting")
	if not before:
		t.check(last<first,"the final fifth takes less active vacuum time than the first in room %d %s"%[room,shopper.strategy])
	if room>=2:
		t.check(at_cleanup>at_entry*1.2,"at least 20%% more sustained pull by cleanup in %d %s"%[room,shopper.strategy])
		t.check(peak<=4,"at most four purchases per checkout in %d %s"%[room,shopper.strategy])
		if room==Journey.Identity.room_for("sunrise"):
			t.check(sales==SERVICE[shopper.strategy].sunrise,"Sunrise trips with hotel service "+shopper.strategy)
	return total

func _run() -> void:
	var players := [Shopper.new("route"),Shopper.new("eco"),Shopper.new("motor")]
	for room: int in Journey.Identity.ORDER+[Journey.WORKS]:
		var banks := _map(room)
		var baseline := _stage(Shopper.new("old"),room,banks.duplicate()) if not room else 0.0
		for player: Shopper in players:
			var updated := _stage(player,room,banks.duplicate())
			t.check(updated>0.0 and is_finite(updated),player.strategy+" completes room "+str(room))
			if not room and player==players[0]:
				t.check(baseline>0 and updated>baseline,"the opening keeps the player on the floor longer")
		if not room:
			var milestones: Array[int] = players[0].fittings
			t.check(milestones.size()==5 and milestones[-1]<Journey.TOTALS[room],"all five stock fittings available while Lobby paper remains")
			for i in range(1,milestones.size()):
				t.check(milestones[i]>milestones[i-1],"use tuning %d before the next purchase"%i)
			var bag := Shopper.new("bag")
			var bag_time := _stage(bag,0,banks.duplicate())
			t.check(bag_time>0 and bag.fittings.size()==5 and bag.fittings[-1]<Journey.TOTALS[0],"bag-first route can still tune five times during the Lobby")
	for player: Shopper in players:
		var expected: Dictionary = SERVICE[player.strategy]
		t.check(player.kit.cash==expected.cash and player.final_room==Journey.WORKS
			and player.final_at==Works.TOTAL*expected.finish/100,"service wallet and Motor XI timing "+player.strategy)
		for id in EQUIPMENT:
			t.check(player.kit.level(id)==player.kit.max_level(id),"complete "+id+" before the fight")
	t.finish(self)
