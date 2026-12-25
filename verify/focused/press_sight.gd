extends SceneTree
## A staged set of survivors from the actual Winter recipe. No controller
## changes, synthetic pickups or separate pressure model.
const Press = preload("res://game/campaign/winter_press.gd")
const Rooms = preload("res://game/scale/rooms.gd")
const Field = preload("res://game/scale/field.gd")
const Shock = preload("res://game/campaign/shock_pull.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const EYE := Vector3(-3.05,1.64,2.15)
const HIDDEN := Vector3(-3.05,0,-1.05)
const NEAR := Vector3(-3.05,0,1.05)
const WING := Vector3(-0.15,0,1.05)
var t := Fixture.new("press-sight")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not Fixture.arg("save-dir").is_absolute_path():
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for low in [false,true]:
		_room(low)
	t.finish(self)

func _stage(f: Field, survivors: Array) -> bool:
	f.remaining.fill(0)
	f.live_count = 0
	for p: Vector3 in survivors:
		var c := f.column_at(p.x,p.z)
		if c<0 or f.first[c+1]<=f.first[c] or f.remaining[c]!=0:
			return false
		f.remaining[c] = 1
		f.live_count += 1
	return true

# Sample a continuous walking route along the east side of the
# open counter. At each position the eye must be a legal grounded stance.
func _approach(p: Press, f: Field, end: Vector3) -> bool:
	var hall := Rooms.new()
	var point := Vector2(EYE.x,EYE.z)
	var valid := true
	for goal: Vector2 in [Vector2(-1,2.15),Vector2(-1,end.z),Vector2(end.x,end.z)]:
		while point != goal:
			point = point.move_toward(goal,0.05)
			if p.blocks(point) or not hall.contains_player(point) or not Field.Station.accessible(point,f.furnished) or f.footing(point)>0:
				valid = false
				break
	hall.free()
	return valid

func _room(low: bool) -> void:
	var f := Field.new()
	if not t.check(f.setup(3000000,4926,{},true,true),"Winter field"):
		return
	f.protect_floor(1)
	var p := Press.new()
	root.add_child(p)
	var direct := EYE.direction_to(HIDDEN)
	var edge := EYE.direction_to(NEAR)
	t.check(_stage(f,[HIDDEN]) and p.setup(f,low),"one real ID behind counter, low="+str(low))
	var hidden := f.column_at(HIDDEN.x,HIDDEN.z)
	var q := Shock.new()
	var initial := f.snapshot()
	p.tick(0.1,EYE)
	t.check(p.opened and not p._counter.visible and f.aim(EYE,direct,4.5).is_finite(),"no invisible blocker while below floor")
	p.tick(1.5,EYE)
	t.check(p._counter.visible and not f.aim(EYE,direct,4.5).is_finite(),"raised counter hides ordinary preview")
	t.check(f.pull(EYE,direct,650,2.6,4.5)==0 and q.pull(f,EYE,direct,5200,5200,3.6,4.5)==0 and q.reason=="Aim at paper","direct and Q blocked")
	t.check(not f.floor_preview(EYE,direct,2.6,4.5).is_finite() and f.pull_floor(EYE,direct,650,2.6,4.5)==0,"cannot reach through a blocked floor centre")
	t.check(not f.floor_preview(EYE,edge,2.6,4.5).is_finite() and f.pull_floor(EYE,edge,650,2.6,4.5)==0,"visible spent tile cannot catch hidden fringe")
	t.check(f.snapshot()==initial and not f.pulse and f.taken.is_empty(),"failed shots preserve every counter")
	var saved := p.snapshot()
	p.free()

	var restored := Field.new()
	t.check(restored.setup(3000000,4926,initial),"restore remaining column")
	restored.protect_floor(1)
	p = Press.new()
	root.add_child(p)
	t.check(p.setup(restored,low,saved),"restore open press")
	p.tick(0,EYE)
	var north := Vector3(-3.05,1.64,-2.25)
	t.check(not restored.aim(EYE,direct,4.5).is_finite() and _approach(p,restored,north)
		and restored.aim(north,north.direction_to(HIDDEN),4.5).is_finite(),"walk around to aim at final survivor from north")
	t.check(restored.pull(north,north.direction_to(HIDDEN),650,2.6,4.5)==1 and restored.live_count==0
		and restored.taken==PackedInt32Array([hidden,restored.first[hidden],1]),"last scrap pays its own ID once")
	t.check(restored.pull(north,north.direction_to(HIDDEN),650,2.6,4.5)==0,"no repeat")

	for shot in ["primary","floor","shock"]:
		t.check(_stage(restored,[NEAR,HIDDEN,WING]),shot+" two exposed, one obstructed")
		var n := 0
		match shot:
			"primary":
				n = restored.pull(EYE,edge,3,3.4,4.5)
			"floor":
				var gap := EYE.direction_to(NEAR+Vector3(0.2,0,0))
				t.check(restored.floor_preview(EYE,gap,3.4,4.5).is_finite(),"visible edge can still preview")
				n = restored.pull_floor(EYE,gap,3,3.4,4.5)
			"shock":
				n = q.pull(restored,EYE,edge,2,2,2.5,4.5)
				t.check(is_equal_approx(q.radius,3.3) and q.reason=="","hidden paper cannot satisfy first Q band")
		t.check(n==2 and restored.live_count==1 and restored.remaining[hidden]==1 and restored.taken.size()==6 and restored.snapshot().columns==initial.columns,
			shot+" keeps hidden ID intact and removes visible pair")

	# Sightlines crossing above the counter can still clip its narrower crown.
	var high := Vector3(-3.05,2.45,1.25)
	var back := Vector3(-3.05,0,-3.05)
	var clear := Vector3(-1.3,0,0)
	t.check(_stage(restored,[back,back+clear]),"matched raised sightlines")
	t.check(not restored.aim(high,high.direction_to(back),6.5).is_finite()
		and restored.aim(high+clear,high.direction_to(back),6.5).is_finite(),"over the countertop outside the petals")
	t.check(restored.pull(high+clear,high.direction_to(back),650,2.6,6.5)==1 and restored.live_count==1,
		"high sweep reaches exposed side only")
	p.free()
