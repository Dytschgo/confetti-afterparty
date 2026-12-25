extends SceneTree
## Headless model checks. Synthetic sparse remnants retain their real column IDs.
const Fixture = preload("res://verify/focused/fixture.gd")
const Shock = preload("res://game/campaign/shock_pull.gd")
const Ride = preload("res://game/scale/ride_collector.gd")
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("roller-contact")
var r := Ride.new()
var f := Field.new()
var denied := Vector2.INF

func _open(p: Vector2) -> bool:
	return not denied.is_finite() or p.distance_to(denied)>0.055

func _place(mid: Vector2, heading: float) -> void:
	r.yaw=heading
	r.pos=mid-Vector2.UP.rotated(-heading)*Ride.BRUSH
	f.remaining.fill(0)
	f.live_count=0
	f.open_min_z=Field.MIN_Z
	denied=Vector2.INF

func _drop(at: Vector2, n := 1) -> int:
	var c := Field.cell_at(at.x,at.y)
	t.check(c>=0 and f.first[c+1]-f.first[c]>=n and not f.remaining[c],"valid sparse column "+str(at))
	f.remaining[c]=n
	f.live_count+=n
	return c

func _original(limit: int, radius: float) -> int:
	for offset: float in [0.0,-0.48,0.48]:
		var p := r.brush_center()+Vector2.RIGHT.rotated(-r.yaw)*offset
		var n := f.pull(Vector3(p.x,f.height(p)+0.22,p.y),Vector3.DOWN,limit,radius,0.24)
		if n>0:
			return n
	return 0

func _baseline() -> void:
	for offset: float in [0.0,-0.48,0.48]:
		_place(Vector2(0.05,0.55),0)
		_drop(r.brush_center()+Vector2.RIGHT*offset,5)
		_drop(Vector2(0.25,0.55),8)
		var initial := f.remaining.duplicate()
		var expected := _original(7,1.25)
		var spans := f.taken.duplicate()
		var expected_end := f.remaining.duplicate()
		var hit := f.last_hit
		f.remaining=initial
		f.live_count=13
		var pulse := f.pulse
		t.check(expected==7 and r.pull(f,7,1.25)==expected and f.last_hit==hit and f.taken==spans and
				f.pulse==pulse+1 and f.remaining==expected_end and f.live_count==6,"ordinary probe order and exact spans "+str(offset))

func _sparse() -> void:
	# Both westbank r19 and r20 at command tick 22. The chord extends only
	# from +0.28469 to +0.31934 m, between dry centre and right rays.
	_place(Vector2(0.826539576,5.188804626),0.281802167609)
	var c := _drop(Vector2(1.15,5.15),9)
	var pulse := f.pulse
	t.check(_original(4,2.25)==0 and f.live_count==9,"reproduce old dry three-probe gap")
	t.check(r.pull(f,0,2.25)==0 and r.pull(f,4,0)==0 and f.live_count==9,"zero limit or radius")
	t.check(r.pull(f,4,2.25)==4 and f.taken==PackedInt32Array([c,f.first[c]+5,4]) and f.pulse==pulse+1,
			"real westbank pose takes one budget from one live column")
	t.check(r.pull(f,8,2.25)==5 and f.taken==PackedInt32Array([c,f.first[c],5]) and f.pulse==pulse+2 and
			f.live_count==0 and r.pull(f,8,2.25)==0 and f.taken.is_empty(),"floor reached, no duplicate span")
	for yaw in [PI/2,-PI/2,PI,0.42,-2.27]:
		_place(Vector2(0.05,0.55),yaw)
		_drop(r.brush_center()+Vector2.RIGHT.rotated(-yaw)*0.245)
		t.check(_original(1,0.5)==0 and r.pull(f,1,0.5)==1,"rotated sparse contact "+str(yaw))
	for shift: float in [-0.002,0.0,0.002]:
		_place(Vector2(0.05,0.55+shift),PI/4)
		_drop(Vector2(0.25,0.45))
		t.check(r.pull(f,1,0.4)==int(shift>0),"corner tangent, outside and 2 mm diagonal sliver "+str(shift))
	_place(Vector2(0.005,0.55),0)
	_drop(Vector2(0.55,0.55))
	_drop(Vector2(0.25,0.65))
	t.check(r.pull(f,8,2.25)==0 and f.live_count==2,"outside right tip and parallel row do not trigger")
	_place(Vector2(0.05,0.55),0)
	var left := _drop(Vector2(-0.15,0.55),3)
	var right := _drop(Vector2(0.25,0.55),3)
	t.check(r.pull(f,6,0.12)==3 and not f.remaining[left] and f.remaining[right]==3,"tie picks left, no second disc or enlarged radius")
	t.check(r.pull(f,6,0.12)==3 and not f.live_count,"second contact waits for another call")

func _obstacles() -> void:
	_place(Vector2(0.05,0.55),0)
	denied=Vector2(0.25,0.55)
	_drop(denied,2)
	t.check(r.pull(f,2,0.8)==0 and f.live_count==2,"caller clearance veto")
	denied=Vector2.INF
	f.open_min_z=0.6
	t.check(r.pull(f,2,0.8)==0 and f.live_count==2,"closed floor row veto")
	_place(Vector2(9.05,4.65),0)
	var here := _drop(Vector2(9.25,4.65),2)
	var hidden := _drop(Vector2(10.65,3.05),3)
	var q := Shock.new()
	t.check(q.rollers(f,r,5,5,0.6)==2 and q.reason=="Local limit" and is_equal_approx(q.radius,0.6)
			and not f.remaining[here] and f.remaining[hidden]==3,"Q charges only the open side of a lounge")
	_drop(Vector2(9.25,4.65))
	t.check(r.pull(f,4,2.25)==1 and f.live_count==3 and f.remaining[hidden]==3,"roller keeps sheltered paper")
	_place(Vector2(0.05,8.55),0)
	_drop(Vector2(0.25,8.55))
	var behind := _drop(Vector2(1.75,9.45),3)
	t.check(r.pull(f,4,2.25)==1 and f.live_count==3 and f.remaining[behind]==3,"station blocks the far side only")
	# Wherever the Express parks its collector now.
	var bay := Field.Plan.park(8)+Vector2(0,-0.05)
	_place(bay-Vector2(0.2,0),0)
	var source := _drop(bay)
	t.check(f.links[source]<0 and r.pull(f,1,0.2)==0,"displaced parking source is not a target")
	var host := f.centers[source]
	r.pos=host-Vector2(0.2,0)+Vector2.DOWN*Ride.BRUSH
	t.check(r.pull(f,1,0.2)==1 and f.taken[0]==source,"visible relocated stack still collectible")

func _shock() -> void:
	_place(Vector2(0.826539576,5.188804626),0.281802167609)
	var c := _drop(Vector2(1.15,5.15),9)
	var pulse := f.pulse
	var q := Shock.new()
	t.check(q.rollers(f,r,7,0,3.95)==0 and q.reason=="Bag full" and f.pulse==pulse,"full bin does not spend Q")
	t.check(q.rollers(f,r,7,5,3.95)==5 and q.reason=="Bag full" and f.pulse==pulse+1
			and f.taken==PackedInt32Array([c,f.first[c]+4,5]),"Q can use the same diagonal chord without exceeding bag space")
	t.check(q.rollers(f,r,7,5,3.95)==4 and q.reason=="Room clear" and f.pulse==pulse+2
			and f.taken==PackedInt32Array([c,f.first[c],4]),"remaining ID prefix taken once")
	_drop(Vector2(0.85,4.95))
	t.check(q.rollers(f,r,7,5,3.95)==0 and q.reason=="Aim at paper" and f.pulse==pulse+2
			and f.taken.is_empty(),"a dry roller never grants a cast on nearby paper")
	_place(Vector2(0.05,0.55),0)
	_drop(Vector2(0.25,0.55))
	var available := _drop(Vector2(-0.25,0.55))
	denied = Vector2(0.25,0.55)
	t.check(r.pull(f,2,0.1)==1 and f.taken[0]==available,"use the next valid contact after a clearance veto")

func _accounting() -> void:
	_place(Vector2(0.05,0.55),0)
	_drop(Vector2(0.25,0.55),7)
	var tour := Tour.new()
	tour.stage=Tour.LAST
	tour.rank=5
	tour.removed=tour.total()-7
	tour.bin=tour.capacity()-3
	var pulse := f.pulse
	t.check(r.tick(1.0/60,0,0,false,true,f,tour)==3 and f.pulse==pulse+1 and tour.bin==tour.capacity()
			and f.live_count==4 and tour.removed+f.live_count==tour.total(),"live budget limited to three remaining bag slots")
	var amount := tour.unload()
	t.check(amount>0 and tour.unload()==0 and r.tick(1.0/60,0,0,false,true,f,tour)==0 and f.live_count==4,"sale once, no immediate repeated stroke")
	for i in 12:
		r.tick(1.0/60,0,0,false,true,f,tour)
	t.check(f.pulse==pulse+2 and tour.removed==tour.total() and f.live_count==0 and tour.bin==4,"one final stroke after cooldown")

func _initialize() -> void:
	var base:=Fixture.arg("save-dir")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not base.is_absolute_path():
		quit(2)
		return
	if t.check(f.setup(100000000,5675,{},true,true) and r.setup(Vector2.ZERO,0,_open) and r.mount(Vector2.ZERO),"Express and roller"):
		f.protect_floor(8)
		_baseline()
		_sparse()
		_obstacles()
		_shock()
		_accounting()
	t.finish(self)
