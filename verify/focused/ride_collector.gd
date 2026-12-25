extends SceneTree
## Physics ticks are deterministic model time. No renderer, audio or wall-time benchmark.
const Fixture = preload("res://verify/focused/fixture.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const Tour = preload("res://game/scale/tour.gd")
const Paper = preload("res://game/scale/field.gd")
const Station = preload("res://game/scale/service_station.gd")
const DT := 1.0/60.0
const START := Vector2(3.15,7.4)
var t := Fixture.new("ride-collector")
var field := Paper.new()
var tour := Tour.new()
var route_open := true

func _allowed(p: Vector2) -> bool:
	return route_open and absf(p.x)<=11.45 and absf(p.y)<=9.45 and not Station.reserved(p) and Station.accessible(p,true)

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	var base := Fixture.arg("save-dir")
	tour.root = base.path_join("ride-collector")
	if base.is_empty() or DirAccess.dir_exists_absolute(tour.root):
		quit(2)
		return
	tour.stage = Tour.LAST
	tour.rank = 5
	tour.skills = [2,2,1]
	tour.motor = 4
	tour.medals = 255
	if t.check(field.setup(tour.total(),tour.seed_value(),{},true,true),"fresh Express 100M"):
		_movement()
		_lane()
		_bin()
	t.finish(self)

func _movement() -> void:
	var ride := Ride.new()
	t.check(not ride.setup(Vector2(0,8.95),0,_allowed),"refuse parking across the station")
	t.check(ride.setup(START,0,_allowed) and not ride.mount(Vector2.ZERO),"no remote boarding")
	t.check(ride.mount(START+Vector2.LEFT) and not ride.mount(START),"board once")
	for i in 60:
		ride.tick(DT,1,0,false,false,field,tour)
	t.check(is_equal_approx(ride.speed,Ride.TOP_SPEED) and ride.pos.y<START.y and ride.wheel_angle!=0,"accelerate forward")
	var start := ride.pos
	var wheel := ride.wheel_angle
	t.check(not ride.dismount().is_finite(),"moving dismount refused")
	ride.tick(0,-1,1,true,true,field,tour)
	t.check(ride.pos==start and ride.wheel_angle==wheel and ride.speed==Ride.TOP_SPEED and not tour.bin,"menu freeze")
	for i in 26:
		ride.tick(DT,1,0,true,false,field,tour)
	var distance := start.distance_to(ride.pos)
	t.check(ride.speed==0 and ride.brake_light and absf(distance-1.445)<0.005,"stop from 6.8 m/s in %.3f m"%distance)
	for i in 42:
		ride.tick(DT,-1,1,false,false,field,tour)
	t.check(is_equal_approx(ride.speed,-Ride.REVERSE) and ride.yaw>0.0 and ride.pos.y>start.y-distance,"reverse steering")
	for i in 20:
		ride.tick(DT,0,0,true,false,field,tour)
	route_open = false
	t.check(not ride.dismount().is_finite() and ride.mounted,"stay aboard when no safe exit")
	route_open = true
	var foot := ride.dismount()
	var parked := ride.pos
	t.check(foot.is_finite() and _allowed(foot) and not ride.mounted and ride.tick(DT,1,0,false,true,field,tour)==0 and ride.pos==parked,"return to walking and park")
	t.check(ride.setup(Vector2(0,0),0,_allowed) and ride.mount(Vector2.RIGHT),"turn course")
	for i in 66:
		ride.tick(DT,1,1,false,false,field,tour)
	var center := ride.pos
	var heading := ride.yaw
	for i in 24:
		ride.tick(DT,1,1,false,false,field,tour)
	var angle := wrapf(ride.yaw-heading,-PI,PI)
	var radius := center.distance_to(ride.pos)/(2*sin(absf(angle)*0.5))
	t.check(angle<0 and absf(radius-3.5)<0.02,"right turn at speed has %.3f m radius"%radius)
	for i in 30:
		ride.tick(DT,0,0,true,false,field,tour)
	ride.dismount()
	t.check(ride.setup(Vector2(3,-7),0,_allowed) and ride.mount(Vector2(2,-7)),"approach north wall")
	for i in 54:
		ride.tick(DT,1,0.15,false,false,field,tour)
	t.check(ride.blocked and ride.speed==0 and ride.pos.y>=-9.45+Ride.HALF_LENGTH,"turning nose stops before wall")
	for i in 32:
		ride.tick(DT,-1,0,false,false,field,tour)
	t.check(not ride.blocked and ride.speed<0,"reverse away from wall")

func _lane() -> void:
	var ride := Ride.new()
	var walk := Paper.new()
	t.check(walk.setup(tour.total(),tour.seed_value(),{},true,true) and walk.snapshot()==field.snapshot(),"matched loaded lane")
	t.check(ride.setup(START,0,_allowed) and ride.mount(START+Vector2.LEFT),"board at course")
	var m := 0
	var spans := 0
	var walking := 0
	var driver_ticks := 0
	var foot_ticks := 0
	var drive_hits := 0
	var foot_hits := 0
	# Match a 12 m lane with identical front offset, primary only, no
	# chain bonuses on either side. On foot the aim is assisted vertically.
	for tick in 300:
		if ride.pos.y>START.y-12.0:
			var n := ride.tick(DT,1,0,false,true,field,tour)
			driver_ticks += 1
			if n>0:
				drive_hits += 1
				m += n
				for j in range(2,field.taken.size(),3):
					spans += field.taken[j]
		if foot_ticks*3.4*DT<12.0:
			foot_ticks += 1
			if tick%6==0:
				var p := START+Vector2.UP*(foot_ticks*3.4*DT+Ride.BRUSH)
				var n := walk.pull(Vector3(p.x,walk.height(p)+0.22,p.y),Vector3.DOWN,tour.power(),tour.radius(),0.24)
				walking += n
				foot_hits += int(n>0)
	t.check(driver_ticks<foot_ticks and driver_ticks<160 and foot_ticks<300 and walking>0,"both finish the same lane")
	t.check(m==tour.bin and m==tour.removed and spans==m and m+field.live_count==tour.total(),"one live-ID debit per pickup")
	t.check(m*foot_ticks>walking*driver_ticks,"ride improves lane throughput")
	print("RIDE_LANE ",JSON.stringify({"ticks":driver_ticks,"scraps":m,"productive":drive_hits,"scraps_s":m*60.0/driver_ticks,
		"walk_ticks":foot_ticks,"walk_scraps":walking,"walk_productive":foot_hits,"walk_scraps_s":walking*60.0/foot_ticks}))
	# The live adapter passes suction=false for movement and owns payout.
	var before := field.live_count
	for i in 7:
		ride.tick(DT,1,0,false,false,field,tour)
	t.check(ride.pull(field,0,1.0)==0 and field.live_count==before,"motion and zero budget leave the lane alone")
	var raw := ride.pull(field,137,1.0)
	t.check(raw==137 and field.live_count==before-raw and tour.bin==m and tour.removed==m,
		"raw inlet pull respects caller budget without paying")
	t.check(tour.collect(raw) and tour.removed+field.live_count==tour.total(),"live caller credits the same spans once")

func _bin() -> void:
	# Stage a nearly full load by moving real spans into the same ledger.
	var cap := tour.capacity()
	for i in 500:
		if tour.bin>=cap-1:
			break
		var p := field.nearest(Vector3(4,0,4))
		var n := field.pull(p+Vector3.UP*0.1,Vector3.DOWN,cap-1-tour.bin,2.5,0.2)
		if not t.check(n>0 and tour.collect(n),"fill with field IDs"):
			return
	var point := field.nearest(Vector3(-4.3,0,5.0))
	var park := Vector2(point.x,point.z)+Vector2.DOWN*Ride.BRUSH
	var ride := Ride.new()
	t.check(ride.setup(park,0,_allowed) and ride.mount(park+Vector2.LEFT),"mount for last pickup")
	t.check(ride.tick(DT,0,0,false,true,field,tour)==1 and tour.bin==cap,"last slot limits brush")
	var left := field.live_count
	for i in 15:
		ride.tick(DT,1,0,false,true,field,tour)
	t.check(field.live_count==left and tour.bin==cap and ride.pos!=park,"drive home full without losing paper")
	t.check(tour.save(field.snapshot()),"save actual field")
	var reopened := Tour.new()
	var restored := Paper.new()
	t.check(reopened.restore(tour.root) and restored.setup(reopened.total(),reopened.seed_value(),reopened.saved_field)
		and restored.snapshot()==field.snapshot() and reopened.bin==cap,"recover the unsold load and field")
	t.check(reopened.unload()==cap/1000 and reopened.unload()==0 and reopened.cash==cap/1000,"one payout after reload")
