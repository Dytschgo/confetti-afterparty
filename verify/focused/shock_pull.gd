extends SceneTree
## Compare ordinary LMB with the same pose, equipment, Flow and untouched
## field for each Q tier. Only the pressure/sparse controls stage spent IDs.
const Shock = preload("res://game/campaign/shock_pull.gd")
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const View = preload("res://game/scale/view.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t:=Fixture.new("shock-pull")
var q:=Shock.new()

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	run.call_deferred()

func prepare(tour:Tour) -> Field:
	var f:=Field.new()
	t.check(f.setup(tour.total(),tour.seed_value(),{},true,true),"real room recipe "+str(tour.stage))
	f.protect_floor(tour.stage)
	return f

# All compressed spans must peel from their own live tops, exactly once.
func audit(f:Field,before:PackedInt32Array,total:int,pulse:int,n:int) -> bool:
	if f.pulse!=pulse+1 or n!=q.taken or f.last_take!=n or f.live_count!=total-n or f.taken.size()%3!=0:
		return false
	var check:=before.duplicate()
	var count:=0
	var target:=Vector2(f.last_hit.x,f.last_hit.z)
	for i in range(0,f.taken.size(),3):
		var c:=f.taken[i]
		var amount:=f.taken[i+2]
		check[c]-=amount
		if amount<=0 or check[c]<0 or f.taken[i+1]!=f.first[c]+check[c]:
			return false
		if f.centers[c].y<f.open_min_z or f.centers[c].distance_to(target)>q.radius+0.001:
			return false
		count+=amount
	return count==n and check==f.remaining and q.radius<=Shock.MAX_RADIUS

func dense(stage:int, mounted:bool) -> void:
	var tour:=Tour.new()
	tour.stage=stage
	tour.rank=mini(stage,5)
	tour.skills=[2,2,1] if stage else [0,0,0]
	tour.motor=4
	tour.upgrades.wide=4
	tour.upgrades.bag=4
	var f:=prepare(tour)
	var before:=f.remaining.duplicate()
	var ride:=Ride.new()
	var pivot:=Vector2(5.95,1.85)
	if mounted:
		var park:=pivot+Vector2.DOWN*Ride.BRUSH
		t.check(ride.setup(park,0,func(p:Vector2):return absf(p.x)<11.45 and absf(p.y)<9.45) and ride.mount(park),"live roller inlets")
	var eye:=Vector3(pivot.x,1.64+f.footing(pivot),pivot.y)
	var dir:=Vector3(0.1,-1.0,0.0).normalized()
	var power:=tour.power(24)*(3 if mounted else 1)
	var normal:=ride.pull(f,power,2.25) if mounted else f.pull(eye,dir,power,tour.radius()+0.4,tour.reach())
	t.check(normal==power,"ordinary pulse reaches requested power")
	for tier in 5:
		tour.upgrades.shock=tier
		var wanted:=power*tour.shock_multiplier()
		var base:=3.6+tour.shock_radius_bonus()
		f.remaining=before.duplicate()
		f.live_count=tour.total()
		var pulse:=f.pulse
		var amount:=q.rollers(f,ride,wanted,tour.capacity(),base) if mounted else q.pull(f,eye,dir,wanted,tour.capacity(),base,tour.reach())
		print("DENSE stage=",stage," ride=",mounted," tier=",tier," normal=",normal," Q=",amount," radius=",q.radius," spans=",f.taken.size()/3," ",q.reason)
		t.check(amount==normal*(8+4*tier) and q.reason=="" and audit(f,before,tour.total(),pulse,amount),"one exact paid Q tier "+str(tier))

func shortfall() -> void:
	var tour:=Tour.new()
	tour.stage=2
	tour.rank=2
	tour.skills=[1,1,0]
	tour.motor=3
	tour.upgrades.shock=3
	var f:=prepare(tour)
	var point:=Vector2(0.05,0.05)
	var eye:=Vector3(point.x,1.64,point.y)
	var base:=3.6+tour.shock_radius_bonus()
	var normal:=tour.power()
	var wanted:=normal*tour.shock_multiplier()
	# Stage a real 17k remnant concentrated inside the normal brush.
	# Leave the outer ring unchanged. No column ever exceeds its ID range.
	var rest:=17000
	var focus:=Field.cell_at(point.x,point.y)
	rest-=f.remaining[focus]
	for c in Field.CELLS:
		var distance:=f.centers[c].distance_to(point)
		if c!=focus and distance<base:
			var n:=mini(rest,f.remaining[c]) if distance<tour.radius()-0.01 else 0
			f.live_count-=f.remaining[c]-n
			f.remaining[c]=n
			rest-=n
	tour.removed=tour.total()-f.live_count
	var before:=f.remaining.duplicate()
	var total:=f.live_count
	t.check(rest==0,"17k centre fits original ID ranges")
	f.remaining=before.duplicate()
	var primary:=f.pull(eye,Vector3.DOWN,normal,tour.radius(),tour.reach())
	f.remaining=before.duplicate()
	f.live_count=total
	var old:=f.pull(eye,Vector3.DOWN,wanted,base,tour.reach())
	f.remaining=before.duplicate()
	f.live_count=total
	var pulse:=f.pulse
	var n:=q.pull(f,eye,Vector3.DOWN,wanted,tour.capacity(),base,tour.reach())
	print("PRESSURE primary=",primary," old=",old," new=",n," wanted=",wanted," radius=",q.radius)
	t.check(primary==normal and old==17000 and n==20*primary and q.radius>base and q.radius<=base+Shock.EXTRA and audit(f,before,total,pulse,n),"20x when enough local paper survives")
	t.check(tour.collect(n) and tour.removed+f.live_count==tour.total() and tour.bin==n and tour.cash==0,"no phantom or instant cash")
	f.remaining=before.duplicate()
	f.live_count=total
	pulse=f.pulse
	n=q.pull(f,eye,Vector3.DOWN,wanted,817,base,tour.reach())
	t.check(n==817 and q.reason=="Bag full" and q.radius==base and audit(f,before,total,pulse,n),"capacity limits Q before expansion")
	pulse=f.pulse
	t.check(q.pull(f,eye,Vector3.DOWN,wanted,0,base,tour.reach())==0 and f.pulse==pulse and f.taken.is_empty() and q.reason=="Bag full","no space, no chargeable hit")

func sparse() -> void:
	var tour:=Tour.new()
	tour.stage=8
	var f:=prepare(tour)
	var far:=Field.cell_at(8.1,2)
	var near:=Field.cell_at(-5,1)
	var across:=Field.cell_at(-5,-1)
	var p:=f.centers[near]
	var eye:=Vector3(p.x,1.64,p.y)
	f.remaining.fill(0)
	for c in [far,near,across]:
		f.remaining[c]=1
	f.live_count=3
	f.open_min_z=0
	var view:=View.new()
	view.setup(f,root.world_3d.scenario,true)
	var saved:=f.remaining.duplicate()
	var n:=q.pull(f,eye,Vector3.DOWN,140000,200000,7.4,4.5,true)
	view.apply_pull(true)
	t.check(n==1 and q.reason=="Local limit" and audit(f,saved,3,0,n) and f.remaining[far]==1 and f.remaining[across]==1,"never through shutter or global")
	t.check(view.count==2 and view.flying==1 and view._flights[0][0]==f.first[near],"single real pulse drives one confirmed flight")
	view.release()
	var missed:=q.pull(f,eye,Vector3.DOWN,140000,200000,7.4,4.5)
	t.check(missed==0 and q.reason=="Aim at paper" and f.pulse==1 and not f.taken.size(),"no auto seek on spent tile")
	f.open_min_z=Field.MIN_Z
	var h:=f.centers[across]
	var shifted:=Vector3(h.x+0.4,1.64,h.y)
	n=q.pull(f,shifted,shifted.direction_to(Vector3(h.x,0,h.y)),140000,200000,7.4,4.5)
	t.check(n==1 and f.last_eye==shifted and f.live_count==1 and q.reason=="Local limit","moved eye and fresh local hit")
	var last:=f.centers[far]
	n=q.pull(f,Vector3(last.x,1.64,last.y),Vector3.DOWN,140000,200000,7.4,4.5)
	t.check(n==1 and f.live_count==0 and q.reason=="Room clear","last ID ends the room")

	# Both original ID ranges at one physical patch must count, and
	# only one paid pulse may arise from the three roller probes.
	var source:=f.access.displaced[0]
	var physical:=f.centers[source]
	var host:=Field.cell_at(physical.x,physical.y)
	f.remaining[source]=1
	f.remaining[host]=1
	f.live_count=2
	saved=f.remaining.duplicate()
	var pulse:=f.pulse
	n=q.pull(f,Vector3(physical.x,1.64,physical.y),Vector3.DOWN,2,2,3.6,4.5)
	t.check(n==2 and q.radius==3.6 and audit(f,saved,2,pulse,n),"two same-patch addresses counted once each")
	var ride:=Ride.new()
	var park:=Vector2(-1.05,1.93)
	ride.setup(park,0,func(_p:Vector2):return true)
	ride.mount(park)
	var inlet:=ride.brush_center()
	var left:=Field.cell_at(inlet.x-0.48,inlet.y)
	var right:=Field.cell_at(inlet.x+0.48,inlet.y)
	f.remaining[left]=1
	f.remaining[right]=1
	f.live_count=2
	saved=f.remaining.duplicate()
	pulse=f.pulse
	n=q.rollers(f,ride,2,2,3.6)
	t.check(n==2 and audit(f,saved,2,pulse,n) and absf(f.last_eye.x-inlet.x+0.48)<0.001,"empty central roller uses left inlet, one cast")

func run() -> void:
	dense(0,false)
	dense(8,false)
	dense(8,true)
	shortfall()
	sparse()
	t.finish(self)
