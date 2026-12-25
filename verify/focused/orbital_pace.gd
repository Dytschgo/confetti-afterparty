extends SceneTree
## Minutes in the Orbital Pavilion, worked out by a paced player on the real
## field, kit, bag, prices and skills. A model, not a playtest: compare runs.
##   godot --headless --audio-driver Dummy --path . --script res://verify/focused/orbital_pace.gd -- [--old=<columns file>] [--old-prices] [--hand=0.62] [--no-games]
## --old plays the hall as it was before the strikes: raw int32 pieces per
## column. --old-prices adds the prices and skill rests of 36dc407.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Kit = preload("res://game/campaign/supplies.gd")
const Skills = preload("res://game/campaign/skill_registry.gd")
const Show = preload("res://game/scale/deliveries/show.gd")
const Station = preload("res://game/scale/service_station.gd")
const Identity = Field.Plan.Identity
const HALLS := [520,1500,1000000,3000000,10000000,30000000,40000000]
const OLD := {
	"motor": [160, 340, 620, 1750, 750000, 2400000, 6000000, 12000000, 19000000, 27000000, 40000000],
	"pull": [80, 480, 2200, 42000, 180000, 950000, 2750000, 7400000, 17500000, 31000000],
	"speed": [95, 410, 2900, 35000, 145000, 700000, 2200000, 5800000, 13000000, 24000000],
	"wide": [85, 330, 1500, 25000, 170000, 650000, 2500000, 6800000, 15000000, 26000000],
	"reach": [100, 470, 2400, 30000, 200000, 850000, 2900000, 7500000, 17000000, 29000000],
	"walk": [45, 190, 1200, 24000, 180000, 1300000, 4600000, 10500000],
	"sprint": [65, 260, 1500, 30000, 240000, 1450000, 5300000, 12000000],
	"empty": [65, 320, 7400, 220000, 2750000, 9000000],
	"tips": [120, 450, 10000, 65000, 350000, 1100000, 2600000, 4500000, 6500000, 8000000],
	"annihilator": [140, 950, 5800, 32000, 160000, 750000],
	"solar_guillotine": [180, 1250, 7400, 42000, 210000, 920000],
	"chrono_singularity": [220, 1500, 9200, 52000, 260000, 1150000]}
const OLD_REST := {"annihilator":[0.0,10.0,9.0,8.0,7.0,6.0,5.0],"solar_guillotine":[0.0,11.0,10.0,9.0,8.0,7.0,5.5],
	"chrono_singularity":[0.0,12.0,11.0,9.5,8.5,7.5,6.0]}
const OLD_POWER := {"annihilator":[0,16,28,45,72,115,180],"solar_guillotine":[0,20,34,54,86,135,210],
	"chrono_singularity":[0,22,38,60,96,150,240]}
const DISC := ["annihilator","solar_guillotine","chrono_singularity"]
var kit: Kit
var field: Field
var old_prices := false
var hand := 0.62
var t := 0.0
var marks: Array = []

func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	old_prices = Fixture.flag("old-prices")
	hand = float(Fixture.arg("hand","0.62"))
	kit = Kit.new(true)
	for total in HALLS:
		for i in 10:
			kit.cash += total/10*kit.cents_per_piece()/100
			_shop()
	field = Field.new()
	var path := Fixture.arg("old")
	var saved := _before(path) if path else {}
	if not field.setup_hall(4,0,saved,true,true):
		printerr("FAIL field")
		quit(1)
		return
	print("PACE arrive ",_gear())
	_play()
	print("PACE minutes=%.2f %s" % [t/60.0," ".join(marks)])
	print("PACE leave ",_gear())
	quit()

func _before(path: String) -> Dictionary:
	var raw := FileAccess.get_file_as_bytes(path)
	var other := Field.new()
	other.setup_hall(4,0,{},true,true)
	var columns := PackedByteArray()
	columns.resize(other.cell_count*2)
	for c in other.cell_count:
		columns.encode_u16(c*2,raw.decode_s32(c*4))
	var d := other.snapshot()
	d.erase("waves")
	d.columns = Marshalls.raw_to_base64(columns)
	d.live = other.total
	return d

func _gear() -> String:
	return "%s skills=%s cash=%d bag=%d pull=%d every %.3f s" % [kit.levels,DISC.map(func(id): return kit.level(id)),kit.cash,kit.capacity(),kit.power(24),kit.cadence()]

func _price(id: String) -> int:
	if old_prices and OLD.has(id):
		var n := kit.level(id)
		return OLD[id][n] if n < OLD[id].size() else -1
	return kit.price(id)

# Buys the cheapest thing on the wall, as long as money lasts.
func _shop() -> void:
	while true:
		var best := ""
		var cost := 0
		for id: String in kit.costs().keys()+DISC:
			var c := _price(id)
			if c > 0 and c <= kit.cash and not kit.requires_vacuum(id) and (best.is_empty() or c < cost):
				best = id
				cost = c
		if best.is_empty() or not kit._equip(best):
			return
		kit.cash -= cost

func _rest(id: String) -> float:
	return OLD_REST[id][kit.level(id)] if old_prices else Skills.stage_cooldown(id,kit.level(id))

func _power(id: String, chain: int) -> int:
	return kit.power(chain)*(OLD_POWER[id][kit.level(id)] if old_prices else Skills.stage_multiplier(id,kit.level(id)))

# The heap worth walking to: most paper for the way there.
func _target(p: Vector2) -> Vector2:
	var blocks := {}
	for c in field.cell_count:
		var n := field.remaining[c]
		if n:
			var key := Vector2i((field.centers[c]/1.2).floor())
			var sum: Array = blocks.get(key,[0,Vector2.ZERO])
			sum[0] += n
			sum[1] += field.centers[c]*n
			blocks[key] = sum
	var best := Vector2.INF
	var top := 0.0
	var enough := kit.power(24)*3
	for key in blocks:
		var at: Vector2 = blocks[key][1]/blocks[key][0]
		var worth := minf(blocks[key][0],enough)/(1.2+p.distance_to(at))
		if worth > top:
			top = worth
			best = at
	return best

func _play() -> void:
	seed(int(Fixture.arg("seed","7")))
	var show_node: Node3D = Show.of(4)
	var p := Vector2(0,8)
	var target := Vector2.INF
	var look := 0.0
	var chain := 0
	var ready := {}
	var stamina := kit.sprint_seconds()
	var wave_clock := -INF
	var pulse := 0.0
	var dt := 0.05
	var waited := 0.0
	var rings: Array = [[],[],[],[]]
	var full := [0,0,0,0]
	var gravity := 0.0
	if field.waves:
		for c in field.cell_count:
			var ring: int = field.recipe.ring_at(field.centers[c])
			if ring >= 0 and field._held[ring/2][c]:
				rings[ring].append(c)
				full[ring] += field._held[ring/2][c]
	var tick := 0
	var dry := 0
	while field.live_count and t < 420.0:
		tick += 1
		if tick%20 == 0:
			for ring in 4:
				if full[ring] and ring/2 < field.released and not (field.landing() and ring/2 == field.released-1):
					var left := 0
					for c in rings[ring]:
						left += field.remaining[c]
					if left <= full[ring]*0.04:
						full[ring] = 0
						gravity = 9.0
						marks.append("orbit%d=%.2f" % [ring+1,t/60.0])
		gravity -= dt
		if gravity > 0.0 and tick%3 == 0 and kit.count < kit.capacity():
			kit.count += field._take_disc(Vector3(p.x,1.64+field.footing(p),p.y),Vector3(p.x,0,p.y),
					mini(int(kit.power(24)*0.8),kit.capacity()-kit.count),4.4,false)
		t += dt
		if not field.landing() and field.released < field.waves and wave_clock == -INF \
				and field.floor_left() <= int(field.total*field.recipe.trigger(field.released)):
			marks.append("strike%d=%.2f" % [field.released+1,t/60.0])
			wave_clock = -show_node.warning(field.released)
			field.release_wave()
		if wave_clock > -INF:
			wave_clock += dt
			var turn: float = wave_clock/show_node.seconds(field.released-1)
			if turn > 0.0:
				field.land(turn)
			if turn >= 1.0:
				wave_clock = -INF
				marks.append("landed=%.2f" % (t/60.0))
		if kit.count >= kit.capacity():
			# Walk to the counter, empty the bag, look at the wall, walk back.
			var home := p.distance_to(Vector2(0,8.6))
			var trip := maxf(0.0,home-Station.RANGE)/kit.sprint_mps()+kit.unload_seconds()+0.8
			_skip(trip)
			kit.unload()
			var before := kit.levels.duplicate()
			_shop()
			if kit.levels != before:
				_skip(7.0)
			p = Vector2(0,7.0)
			target = Vector2.INF
			chain = 0
			if wave_clock > -INF:
				wave_clock += trip
		if field.live_count <= field.total/100 and field.held_count == 0 and not old_prices:
			t += 2.6
			field.gather(Vector3(p.x,1.6,p.y),field.live_count)
			break
		if field.live_count <= field.total/1000:
			# Before the last-scraps rule: Dylan spent a fifth on them.
			t *= 1.2
			break
		kit.belt.tick(dt)
		look -= dt
		if look <= 0.0 or target == Vector2.INF:
			look = 0.7
			target = _target(p)
			if dry > 5:
				# Something stands in the way: aim at one real column instead.
				var near := INF
				for c in field.cell_count:
					var d := field.centers[c].distance_to(target)*randf_range(0.6,1.4)
					if field.remaining[c] and d < near:
						near = d
						target = field.centers[c]
		if target == Vector2.INF:
			waited += dt
			continue
		var gap := p.distance_to(target)
		if gap > (1.7 if dry < 6 else 0.7):
			stamina -= dt
			var speed := kit.sprint_mps() if stamina > 0.0 else kit.walk_mps()
			if stamina < -3.0:
				stamina = kit.sprint_seconds()
			p = p.move_toward(field.paths.next_landmark(p,target),speed*dt)
		pulse -= dt
		if pulse > 0.0:
			continue
		pulse += kit.cadence()
		if randf() > hand:
			continue
		var eye := Vector3(p.x,1.64+field.footing(p),p.y)
		var ahead := target if gap < 2.6 else p.move_toward(target,2.4)
		var ray := (Vector3(ahead.x,field.height(ahead)*0.6,ahead.y)-eye).normalized()
		var space := kit.capacity()-kit.count
		for id in DISC:
			if kit.level(id) and t >= ready.get(id,0.0):
				var r := kit.skill_radius(id)
				var got := field.pull(eye,ray,mini(_power(id,chain),space),r,maxf(12.0,r+6.0))
				if got:
					ready[id] = t+_rest(id)
					kit.count += got
					space -= got
					break
		if kit.belt.ready("overdrive"):
			kit.belt.activate("overdrive")
		if space > 0 and t >= ready.get("shock",0.0) and kit.belt.charge >= kit.belt.charge_cost():
			var got := field.pull(eye,ray,mini(kit.shock_power({"chain":chain}),space),kit.shock_reach(),4.5+kit.direct_bonus())
			if got:
				ready["shock"] = t+(0.6 if old_prices else kit.belt.shock_rest())
				kit.belt.charge = 0
				kit.count += got
				space -= got
		if space <= 0:
			continue
		var n := field.pull(eye,ray,mini(kit.ordinary_limit(kit.power(chain)),space),kit.sweep_radius()+mini(4,chain/6)*0.1,4.5+kit.direct_bonus())
		kit.count += n
		dry = 0 if n else dry+1
		if n:
			chain = mini(24,chain+1)
			kit.record_intake(n,false)
		else:
			chain = maxi(0,chain-2)
	if field.live_count > field.total/100:
		marks.append("STUCK at %s target %s left %d released %d land %s" % [p,target,field.live_count,field.released,field.landing()])
	marks.append("waited=%.0fs" % waited)
	show_node.free()

func _skip(seconds: float) -> void:
	t += seconds
