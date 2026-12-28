extends SceneTree
## How long the Neon Arena lasts. A walker with a real floor, a real kit and
## the real delivery recipe sweeps the nearest paper, turns no faster than a
## player does and walks round the islands. Loading, games and shopping are
## not counted. Its result without deliveries was matched to the two saved
## playthroughs (2.2 and 1.6 minutes).
const Fixture = preload("res://verify/focused/fixture.gd")
const Journey = preload("res://game/campaign/journey.gd")
const Recipe = preload("res://game/scale/deliveries/neon_recipe.gd")
const Show = preload("res://game/scale/deliveries/neon_show.gd")
const TICK := 0.05
const TURN := 3.0 # radians per second
const LIMIT := 900.0
var t := Fixture.new("neon-pace")

func _initialize() -> void:
	_run.call_deferred()

func _kit(motor: int, wide: int, speed: int, walk: int) -> RefCounted:
	var kit = Journey.Kit.new(true)
	kit.cash = 2000000000
	for item: Array in [["vacuum",1],["motor",motor],["bag",13],["wide",wide],["speed",speed],["walk",walk],["reach",3],["sprint",mini(walk,4)]]:
		while kit.level(item[0]) < item[1]:
			if not kit.buy(item[0]):
				break
	return kit

func _run() -> void:
	seed(7) # The walker looks about at random; the same walk each time.
	if Fixture.flag("bare"):
		# The hall as it was, to compare the walker with the saved playthroughs.
		var fast := _time(_kit(11,9,9,9),false)
		var plain := _time(_kit(10,6,6,6),false)
		print("PACE neon without encores: %.1f and %.1f minutes" % [fast/60.0,plain/60.0])
		quit(1 if t.failures else 0)
		return
	var fast2 := _time(_kit(11,9,9,9),true)
	var plain2 := _time(_kit(10,6,6,6),true)
	print("PACE neon with encores: %.1f and %.1f minutes" % [fast2/60.0,plain2/60.0])
	t.check(fast2 > 205.0 and plain2 < 330.0,"the arena lasts about four to five minutes at both upgrade levels")
	t.finish(self)

func _time(kit, encores: bool) -> float:
	var field := Journey.Field.new()
	if not t.check(field.setup_hall(3,0,{},true,true),"field"):
		return 0.0
	if not encores:
		field.land_all()
	# This walker needs the real show clock without building the room.
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var show := Show.new()
	var eye := Vector3(8.8,1.64,8.6)
	var yaw := 0.0
	var clock := 0.0
	var due := 0.0
	var air := 0.0
	var landing := false
	var fruitless := 0.0
	var skip := {}
	var goal := Vector3.INF
	var think := 0.0
	var log := []
	var idle := 0.0
	while field.live_count and clock < LIMIT:
		clock += TICK
		if not landing and field.released < field.waves and field.floor_left() <= int(field.total*field.recipe.trigger(field.released)):
			air = -show.warning(field.released)
			log.append("encore %d at %.0f s, %.1f%% left" % [field.released+1,clock,100.0*field.live_count/field.total])
			field.release_wave()
			skip.clear()
			landing = true
		elif landing:
			air += TICK
			if air > 0.0:
				field.land(air/show.seconds(field.released-1))
			landing = field.landing()
		if field.held_count == 0 and field.live_count <= int(field.total*0.01):
			clock += 16*0.16
			break
		think -= TICK
		if think <= 0.0 or not goal.is_finite():
			goal = _pick(field,eye,yaw,skip)
			think = 0.25
		if not goal.is_finite():
			idle += TICK
			if landing and air > 0.0 and not Fixture.flag("wait"):
				air = _early(field.released-1,air)
			continue
		var at := Vector2(eye.x,eye.z)
		var to := Vector2(goal.x,goal.z)
		var want := atan2(-(to.x-at.x),-(to.y-at.y))
		yaw = rotate_toward(yaw,want,TURN*TICK)
		var off := absf(angle_difference(yaw,want))
		var far := at.distance_to(to)
		var speed: float = kit.step(TICK,far > 1.4,true)
		if far > 1.4:
			var way: Vector2 = field.paths.next_landmark(at,to)
			at += (way-at).limit_length(speed*TICK*(1.0 if off < 1.2 else 0.4))
			eye = Vector3(at.x,1.64+field.footing(at),at.y)
		due -= TICK
		if due <= 0.0 and off < 0.35:
			due += kit.cadence()
			due = maxf(due,0.0)
			var dir := (goal-eye).normalized()
			var flat := Vector2(dir.x,dir.z).length()
			dir = Vector3(-sin(yaw)*flat,dir.y,-cos(yaw)*flat).normalized()
			var n: int = field.pull(eye,dir,kit.ordinary_limit(kit.power(24)),kit.sweep_radius()+0.4,4.0)
			if n == 0:
				n = field.pull(eye,(goal-eye).normalized(),kit.power(24),kit.sweep_radius(),4.0)
			if n:
				kit.record_intake(n,false)
				fruitless = 0.0
			elif far < 2.0:
				# This scrap is behind something. Leave it for later.
				fruitless += 0.1
				if fruitless > 0.6:
					skip[_tile(to)] = clock
					fruitless = 0.0
	show.free()
	t.check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphans,
			"the timing-only show leaves no orphan nodes")
	print("  radius %.2f, %d a pull, every %.2f s, walk %.1f m/s, sprint %.1f m/s, reach %.1f" % [kit.sweep_radius(),kit.power(24),kit.cadence(),kit.walk_mps(),kit.sprint_mps(),4.5+kit.direct_bonus()])
	print("  %s %s" % ["; ".join(log),"end %.0f s, %.0f s with nothing to sweep" % [clock,idle]])
	return clock

## With the floor clean, the show brings the next section forward.
static func _early(wave: int, air: float) -> float:
	for i in range(1,Recipe.FIGURES[wave].size()):
		var gap := Recipe.start(wave,i)-air
		if gap > 0.0 and air > Recipe.start(wave,i-1)+Recipe.LANDS*Recipe.BEAT:
			return air+maxf(0.0,floorf(gap/Recipe.BEAT)-Show.SOON)*Recipe.BEAT
	return air

static func _tile(p: Vector2) -> Vector2i:
	return Vector2i((p/0.5).floor())

## The nearest paper in sight, with paper behind the back counted as farther
## away. Looks close by first, then over the whole floor.
func _pick(field, eye: Vector3, yaw: float, skip: Dictionary) -> Vector3:
	var here := Vector2(eye.x,eye.z)
	var ahead := Vector2(-sin(yaw),-cos(yaw))
	for reach: float in [4.0,60.0]:
		var step := 2 if reach < 5.0 else 4
		var a := Vector2i(((here-Vector2(field.min_x,field.min_z)-Vector2.ONE*reach)/0.1).floor()).clampi(0,100000)
		var b := Vector2i(((here-Vector2(field.min_x,field.min_z)+Vector2.ONE*reach)/0.1).ceil()).min(Vector2i(field.cols,field.rows))
		var best := INF
		var found := Vector3.INF
		for row in range(a.y+randi()%step,b.y,step):
			for col in range(a.x+randi()%step,b.x,step):
				var c: int = row*field.cols+col
				if field.remaining[c] == 0:
					continue
				var p: Vector2 = field.centers[c]
				var gap := p-here
				var d := gap.length()
				if d >= best:
					continue
				var cost := d*(1.35-0.35*gap.normalized().dot(ahead))+0.4
				if cost < best and not skip.has(_tile(p)):
					var top := Vector3(p.x,field.remaining[c]*field.rise,p.y)
					if reach > 5.0 or not field.obstructed(eye,top):
						best = cost
						found = top
		if found.is_finite():
			return found
	skip.clear()
	return Vector3.INF
