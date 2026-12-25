extends SceneTree
## Independent last-piece states: real field rays and pulls from a standing
## eye, no F, no nearest, no masteries and no spending radius beyond LMB.
const Field = preload("res://game/scale/field.gd")
const Rooms = preload("res://game/scale/rooms.gd")
const Tour = preload("res://game/scale/tour.gd")
const Station = preload("res://game/scale/service_station.gd")
const Access = preload("res://game/campaign/tour_access.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const View = preload("res://game/scale/view.gd")
const Locator = preload("res://game/scale/scrap_locator.gd")
var t:=Fixture.new("tour-access")
var folder: String
var exhaustive:=false
var room:=Rooms.new()
var walks: Dictionary
var hits:=0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or Fixture.arg("save-dir").is_empty():
		quit(2)
		return
	folder=t.work_dir("tour-access")
	exhaustive=Fixture.flag("exhaustive")
	run.call_deferred()

# Four connected walking directions from spawn, avoiding even a stationary
# machine. Additional margins clear the physical posts and the player's body.
func open(p:Vector2,stage:int,furnished:bool) -> bool:
	if absf(p.x)>11.45 or not room.contains_player(p) or not Station.accessible(p,furnished):
		return false
	if absf(p.x)<1.72 and p.y>9.0:
		return false
	if stage in [4,7,8] and p.distance_to(Access.Plan.service(stage))<0.50:
		return false
	if stage==8 and absf(p.x-1.16)<0.88 and absf(p.y-6.66)<1.44:
		return false
	return true

func map_floor(stage:int,furnished:bool) -> void:
	room._venue=stage
	var queue: Array[Vector2i]=[Vector2i(0,40)]
	walks={queue[0]:true}
	var i:=0
	while i<queue.size():
		var at:=queue[i]
		i+=1
		for step:Vector2i in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
			var next:=at+step
			if walks.has(next):
				continue
			var p:=Vector2(next)*0.2
			if open(p,stage,furnished) and open(p-Vector2(step)*0.1,stage,furnished):
				walks[next]=true
				queue.append(next)

func stance(p:Vector2,stage:int,furnished:bool) -> Vector3:
	# Try close quarters first, then a clear sightline from the room side.
	for offset:Vector2 in [Vector2.ZERO,Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN,
			Vector2(1,1),Vector2(1,-1),Vector2(-1,1),Vector2(-1,-1)]:
		var grid:=Vector2i(((p+offset).clamp(Vector2(-11.4,-9.4),Vector2(11.4,9.4))*5).round())
		if not walks.has(grid):
			continue
		var foot:=Vector2(grid)*0.2
		if foot.distance_to(p)<0.04:
			continue
		var ok:=true
		if foot.distance_to(p)>0.19:
			for i in range(1,12):
				var q:=foot.lerp(p,i/12.0)
				if Access.blocked(stage,furnished,q) or (furnished and Station.reserved(q)):
					ok=false
					break
		if ok:
			return Vector3(foot.x,1.64,foot.y)
	return Vector3.INF

func single(f:Field,c:int,eye:Vector3) -> bool:
	var p:=f.centers[c]
	var point:=Vector3(p.x,f.rise,p.y)
	var dir:=eye.direction_to(point)
	f.remaining[c]=1
	f.live_count=1
	if eye.distance_to(point)>4.5 or dir.y<sin(-1.56) or f.column_at(p.x,p.y)!=c:
		return false
	var n:=f.pull(eye,dir,1,0.6,4.5)
	hits+=1
	return n==1 and f.taken==PackedInt32Array([c,f.first[c],1]) and f.live_count==0 and f.remaining[c]==0

func pair_check(f:Field,c:int) -> void:
	var p:=f.centers[c]
	var host:=Field.cell_at(p.x,p.y)
	var eye:=Vector3(p.x,1.64,p.y)
	f.remaining[c]=2
	f.remaining[host]=1
	f.live_count=3
	t.check(f.height(p)==2*f.rise and f.nearest(eye).is_equal_approx(Vector3(p.x,2*f.rise,p.y)), "taller of two live addresses exposed")
	var first:=f.pull(eye,Vector3.DOWN,1,0.05)
	var before:=f.taken.duplicate()
	var second:=f.pull(eye,Vector3.DOWN,2,0.05)
	var valid:=first==1 and second==2 and not f.live_count and f.remaining[host]==0 and f.remaining[c]==0
	var seen:={}
	before.append_array(f.taken)
	for i in range(0,before.size(),3):
		for id in range(before[i+1],before[i+1]+before[i+2]):
			seen[id]=true
	t.check(valid and seen.size()==3 and seen.has(f.first[c]) and seen.has(f.first[c]+1) and seen.has(f.first[host]),"shared patch preserves both ID ranges")

func reopened(f:Field,tour:Tour,chosen:int,eye:Vector3) -> void:
	f.remaining[chosen]=1
	f.live_count=1
	tour.removed=tour.total()-1
	tour.medals=(1<<tour.stage)-1
	var snapshot:=f.snapshot()
	if not t.check(tour.save(snapshot),"one live ID retained"):
		return
	var d:=Tour.new()
	var copy:=Field.new()
	if not t.check(d.restore(tour.root) and copy.setup(d.total(),d.seed_value(),d.saved_field) and d.removed+copy.live_count==d.total(),"legacy checkpoint accepted"):
		return
	copy.protect_floor(d.stage)
	t.check(copy.snapshot()==snapshot and copy.first==f.first and copy.centers==f.centers and copy.remaining==f.remaining,"save restores the same physical address, counts and ranges")
	var v:=View.new()
	v.audit_uploads=true
	v.setup(copy,root.world_3d.scenario,d.stage%2==0)
	var deck:=ShaderMaterial.new()
	v.bind_deck(deck)
	var p:=copy.centers[chosen]
	var key:=Field.cell_at(p.x,p.y)
	var expected:=mini(255,roundi(copy.rise*255.0/0.40))
	var locator:=Locator.new()
	locator.focus(copy,Vector3(p.x,copy.rise,p.y),true)
	t.check(locator.column==chosen and v._contact[key]==expected and v.count==1,"contact, packet and optional locator use the visible slot")
	locator.free()
	var collected:=single(copy,chosen,eye)
	v.apply_pull()
	t.check(v.flying==1 and v._flights[0][0]==copy.first[chosen] and (v._flights[0][1] as Vector3).distance_to(Vector3(p.x,copy.rise,p.y))<0.1,"matching flight from the displayed stack")
	t.check(collected and v._contact[key]==0 and v.count==0 and d.collect(1) and d.removed==d.total() and d.bin==1,"final direct pickup clears render once")
	t.check(copy.pull(eye,eye.direction_to(Vector3(p.x,copy.rise,p.y)),1)==0 and d.unload()==1 and d.unload()==0 and d.cash==1,"no duplicate pickup or payout")
	v.release()

func check_room(stage:int,old:bool,version:=2) -> void:
	var tour:=Tour.new()
	tour.root=folder.path_join("%s-%s-%s"%[stage,old,version])
	tour.stage=stage
	var f:=Field.new()
	f.layout=version
	if not t.check(f.setup(tour.total(),tour.seed_value(),{},not old,not old),"build "+Rooms.HALLS[stage]):
		return
	var snapshot:=f.snapshot()
	var first:=f.first.duplicate()
	f.protect_floor(stage)
	t.check(f.snapshot()==snapshot and f.first==first and f.live_count==tour.total(),"setup never awards or removes pieces")
	map_floor(stage,f.furnished)
	var n:=0
	var checked:=0
	var choice:=-1
	var longest:=0.0
	var stand:=Vector3.INF
	var ok:=true
	var previous:=hits
	f.remaining.fill(0)
	for c in Field.CELLS:
		if f.first[c+1]==f.first[c]:
			continue
		n+=1
		var p:=f.centers[c]
		var slot:=Field.cell_at(p.x,p.y)
		var eye:=stance(p,stage,f.furnished)
		ok=eye.is_finite() and not Access.blocked(stage,f.furnished,p) and not (f.furnished and Station.reserved(p)) and slot>=0 and f.links[slot]>=0
		if f.links[c]<0:
			checked+=1
			ok=ok and slot==-1-f.links[c] and f.links[slot]==c+1
			var span:=Field.center(c).distance_to(p)
			if span>longest:
				longest=span
				choice=c
				stand=eye
		if ok and (exhaustive or f.links[c]!=0 or c%127==0):
			ok=single(f,c,eye)
		if not ok:
			printerr("unreachable id ",f.first[c]," slot ",c," source ",Field.center(c)," at ",p," eye ",eye," pair ",f.links[c])
			break
	print("TOUR ACCESS stage=",stage," v=",version," legacy=",old," physical stands=",walks.size()," columns=",n," shifted=",checked," direct pulls=",hits-previous," max m=",longest)
	if t.check(ok and checked==f.access.displaced.size() and (choice>=0 or version==1),"connected approaches, no hidden floor and exact ID pickup"):
		if choice>=0 and f.first[choice+1]-f.first[choice]>=2:
			pair_check(f,choice)
		if choice<0:
			for c in Field.CELLS:
				if f.first[c+1]>f.first[c]:
					choice=c
					break
			stand=stance(f.centers[choice],stage,f.furnished)
		reopened(f,tour,choice,stand)

func run() -> void:
	var only:=int(Fixture.arg("stage","-1"))
	for stage in 9:
		if only>=0 and only!=stage:
			continue
		check_room(stage,false)
		if Fixture.flag("legacy") or stage in [0,8]:
			check_room(stage,true)
			check_room(stage,true,1)
		await process_frame
	room.free()
	print("TOUR ACCESS total direct pulls ",hits)
	t.finish(self)
