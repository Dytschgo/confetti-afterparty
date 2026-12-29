extends SceneTree
## Each campaign map, real protected cells, unspent delivery layers and the live
## equipment calculations. No saves on disk, graphics device or input required.
const Fixture = preload("res://verify/focused/fixture.gd")
const Pull = preload("res://game/scale/material_pull.gd")
const Field = Pull.Field
const Finish = Pull.Finish
const Kit = Pull.Kit
const Ledger = preload("res://game/ledger.gd")
const View = preload("res://game/scale/view.gd")
var t := Fixture.new("paper-finishes")

func _initialize() -> void:
	_run.call_deferred()

func _tool() -> Kit:
	var k := Kit.new(true)
	k.grant_free_upgrade("vacuum")
	return k

func _hotel() -> void:
	var ledger := Ledger.new()
	if not t.check(ledger.setup(4819,""),"build the hotel"):
		return
	ledger.kit = _tool()
	ledger.levels = ledger.kit.levels
	ledger.bank = null
	ledger.room = 1
	var f: Ledger.Field = ledger.fields[1]
	t.check(ledger.fields[0].cling.is_empty(),"Lobby is plain")
	var share := 100.0*f.cling.count(Finish.STATIC_CLING)/f.points.size()
	print("MATERIAL room=1 share=%.2f%% pieces=%d" % [share,f.points.size()])
	t.check(share>=20.0 and share<=35.0,"static coverage in band")
	var spot := Vector2.INF
	for i in f.pile_begin:
		if not f.cling[i]:
			continue
		var ids := f.exposed(f.points[i],ledger.radius(),ledger._pickup_limit(),true,false)
		var n := ids.size()
		ledger._cling(f,ids,Vector3.INF)
		if ids.size()>n:
			spot = f.points[i]
			break
	if not t.check(spot.is_finite(),"a real static cluster draws neighbours into the sweep"):
		return
	var first := f.left
	var taken := ledger.take(spot)
	t.check(ledger.static_group.size() in range(2,8),"between two and seven papers share a flight")
	var honest := true
	for id in ledger.static_group:
		honest = honest and taken.count(id)==1 and not f.alive[id] and f.cling[id]!=0
	t.check(honest and ledger.bag==taken.size() and f.left==first-taken.size(),"one receipt for the actual static pieces")
	ledger.kit.count = ledger.capacity()-1
	for i in f.pile_begin:
		if f.cling[i] and f.alive[i]:
			t.check(ledger.take(f.points[i]).size()==1 and ledger.bag_full() and ledger.static_group.is_empty(),"last slot cannot attract a cluster")
			break
	ledger.kit.count = 0
	ledger.take(f.points[f.pile_begin])
	t.check(f.remaining(f.pile_begin,f.points.size())==f.points.size()-f.pile_begin,"charged pieces behind a stopped fan stay locked")
	ledger.shock_active = true
	ledger.take(spot)
	t.check(ledger.static_group.is_empty(),"shock keeps its own cap in After Hours")
	ledger.shock_active = false
	ledger.kit = null
	ledger.take(spot)
	t.check(ledger.static_group.is_empty(),"classic rules leave static dormant")

func _pick(f: Field, tag: int) -> Vector3:
	var best := INF
	var eye := Vector3.INF
	for c in f.cell_count:
		if f.finishes.tags[c]!=tag or f.remaining[c]<4:
			continue
		var p := f.centers[c]
		var d := p.length_squared()
		if d>=best:
			continue
		var pos := Vector3(p.x,f.remaining[c]*f.rise+1.54,p.y)
		var hit := f.aim(pos,Vector3.DOWN,2.5)
		if f.finish_at(hit)==tag:
			best = d
			eye = pos
	return eye

func _valid(f: Field, before: PackedInt32Array, total: int) -> bool:
	# Check slot ranges, not just the total. Discs in the same pulse may
	# overlap, but the lowest ID must always decrease and stay in bounds.
	var count := 0
	for i in range(0,f.taken.size(),3):
		var c := f.taken[i]
		var low := f.taken[i+1]-f.first[c]
		var n := f.taken[i+2]
		if n<=0 or low<0 or before[c]!=low+n:
			return false
		before[c] -= n
		count += n
	return total==count and before==f.remaining and total==f.last_take

func _loft(f: Field, tag: int) -> void:
	# A short horizontal ray contained in a single 10 cm column. The
	# camera must be able to catch the fold but not the gap beneath it.
	f.finishes.loft_time = 0.90
	for c in f.cell_count:
		if f.finishes.tags[c]!=tag or f.remaining[c]<=0:
			continue
		var pos := f.centers[c]
		var y := f.remaining[c]*f.rise
		var lift := f.finishes.lift(tag,f.first[c]+f.remaining[c]-1,f.seed_value,pos)
		if lift<0.24:
			continue
		var at := Vector3(pos.x,y+lift,pos.y)
		if f._behind(at,c) or f.column_at(pos.x,pos.y)!=c:
			continue
		t.check(f.aim(at,Vector3.RIGHT,0.02,true).is_finite(),"hovering fold catches an airborne ray")
		t.check(not f.aim(at-Vector3.UP*0.16,Vector3.RIGHT,0.02,true).is_finite(),"gap below a floating fold remains empty")
		t.check(not f.aim(at,Vector3.RIGHT,0.02).is_finite(),"ordinary tool and service rays remain unchanged")
		f.finishes.loft_time = 0.0
		t.check(not f.aim(at,Vector3.RIGHT,0.02,true).is_finite(),"a still surface has no invisible floating target")
		return
	t.check(false,"floating fold found in "+Finish.NAMES[tag])

func _packets() -> void:
	# Build a high-ID edge of the 100M floor without a renderer. Round
	# each custom channel to binary16 before decoding it like ridge.gdshader.
	var v := View.new()
	var f := Field.new()
	v.field = f
	f.cols = View.SIDE
	f.rows = View.SIDE
	f.cell_count = View.SIDE*View.SIDE
	f.first.resize(f.cell_count+1)
	f.centers.resize(f.cell_count)
	f.remaining.resize(f.cell_count)
	f.rise = 0.007
	f.finishes = Finish.new(7)
	f.finishes.tags.resize(f.cell_count)
	v._nx = 1
	v._capacity.resize(1)
	v._identity.resize(f.cell_count*16)
	v._accents.resize(f.cell_count)
	for c in 9:
		v._accents[c] = 63
		f.finishes.tags[c] = c
		f.first[c] = 99999991+c
		f.remaining[c] = 1
	var data: PackedFloat32Array = v._pack_chunk(0)[0]
	var bytes := PackedByteArray()
	bytes.resize(8)
	for c in 9:
		for k in 4:
			bytes.encode_half(k*2,data[c*16+12+k])
		var z := int(bytes.decode_half(4))
		var w := int(bytes.decode_half(6))
		var id := int(bytes.decode_half(0))+2048+((int(bytes.decode_half(2))+2048)<<12)+((absi(z)&7)<<24)
		var tag := 1+(absi(z)>>9)+((w>>10)<<2) if z<0 else 0
		var shade := (z>>3) if z>=0 else 64+((absi(z)>>3)&63)
		t.check(id==99999991+c and tag==c and shade==100 and (w&1023)==1009,"surface tag %d preserves ID, light, dye and span after half precision" % c)

func _grip(f: Field, eye: Vector3, tag: int) -> void:
	for fps in [30,60,120]:
		var tool := Pull.new(f,_tool())
		var a := tool.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)
		t.check(a>0 and a<100 and tool.straining,"%d %d Hz first contact brings in real paper" % [tag,fps])
		for i in fps/3+1:
			tool.tick(1.0/fps,true)
			if tool.release_due(eye,Vector3.DOWN,4.5):
				break
		var target := float(Pull.HOLD[tag])
		t.check(tool.clock+0.00001>=target and tool.clock<target+1.0/fps+0.00001,"hold resolves within one simulation tick at %d Hz" % fps)
		var b := tool.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)
		t.check(b>100 and tool.released and not tool.straining,"held release after the grip interval")
	var p := Pull.new(f,_tool())
	p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)
	p.tick(0.11,true)
	p.tick(0.3,false)
	t.check(p.pressure()==0.0 and not p.straining,"letting go loses unearned pressure")
	p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)
	p.tick(0.33,true)
	t.check(not p.release_due(eye,Vector3.UP,4.5) and not p.straining,"a completed hold cannot fire into empty air")
	p.shock(f.last_hit,4.0)
	t.check(p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)>=100 and not p.straining,"shock loosens remaining crust")
	p = Pull.new(f,_tool())
	t.check(p.kit.belt.set_build({"find":1,"phantom_express":3,"typhoon_drones":3},["","",""],["",""]),"unlock Overdrive")
	for pulse in 3:
		p.kit.record_intake(1,false)
	t.check(p.kit.belt.overdriving() and p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)>100 and p.released,"overdrive breaks adhesion on contact")
	p = Pull.new(f,_tool())
	while p.kit.level("motor") < 8:
		if not t.check(p.kit.grant_free_upgrade("motor"),"fit the next step toward Motor VIII"):
			return
	var stronger := p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5)
	p.tick(float(Pull.HOLD[tag])*0.7,true)
	t.check(stronger>roundi(100*float(Pull.GRIP[tag])) and p.pressure()>=0.999,"an upgraded motor reduces both drag and hold time")
	if tag==Finish.TIDE:
		p = Pull.new(f,_tool())
		var n := p.pull(eye,Vector3.DOWN,100,1000,0.8,4.5,true,7.5)
		t.check(n>100 and p.released and p.radius>1.5,"Riptide peels a wider strip immediately")

func _venue(stage: int) -> void:
	var f := Field.new()
	if not t.check(f.setup_hall(stage,0,{},true,true),"build campaign map "+str(stage)):
		return
	var start := Time.get_ticks_usec()
	f.paint_finishes(stage+2)
	var ms := (Time.get_ticks_usec()-start)/1000.0
	var size := 0
	var kinds := {}
	for c in f.cell_count:
		var tag := f.finishes.tags[c]
		if tag!=Finish.PLAIN:
			size += f.first[c+1]-f.first[c]
			kinds[tag] = true
	var share := size*100.0/f.total
	print("MATERIAL room=%d share=%.2f%% paint=%.2fms cells=%d" % [stage+2,share,ms,f.cell_count])
	t.check(share>=20.0 and share<=35.0,"special share in band")
	t.check(kinds.size()==(4 if stage==5 else 1),"Aurora combines four earlier finishes")
	if stage==5:
		var prism := Pull.new(f,_tool())
		var start_eye := _pick(f,Finish.ARC)
		var extra := prism.pull(start_eye,Vector3.DOWN,100,1000,0.82,4.5)
		t.check(extra>100 and not prism.paths.is_empty() and f.finish_at(prism.paths[0]) in [Finish.FROST,Finish.GOLD,Finish.ORBIT],"Aurora conducts across different finishes")
	var p := Pull.new(f,_tool())
	var tag: int = Finish.ROOMS[stage+2] if stage!=5 else Finish.GOLD
	var eye := _pick(f,tag)
	if not t.check(eye.is_finite(),"can aim at a "+Finish.NAMES[tag]+" patch"):
		return
	var serial := f.pulse
	var before := f.remaining.duplicate()
	var left := f.live_count
	var n := p.pull(eye,Vector3.DOWN,100,1000,0.82,4.5)
	t.check(n>0 and f.pulse==serial+1 and f.live_count==left-n and _valid(f,before,n),"one pulse with honest ranges and no duplicate intake")
	t.check(p.kind==tag,"hit matches the material tag")
	if Finish.stuck(tag):
		_grip(f,eye,tag)
	elif tag==Finish.GOLD:
		var bare := _pick(f,Finish.PLAIN)
		t.check(n==130 and p.pull(bare,Vector3.DOWN,100,1000,0.82,4.5)==130,"gold boosts the next ordinary pile")
		p.tick(2.4,false)
		t.check(p.pull(bare,Vector3.DOWN,100,1000,0.82,4.5)==100,"the short bonus expires")
	elif tag==Finish.ARC:
		t.check(n>100 and p.paths.size() in [1,2],"bounded chain reaches at least one other charged bank")
		for point in p.paths:
			t.check(not f.obstructed(eye,point),"relay endpoint in sight")
		t.check(p.pull(eye,Vector3.DOWN,100,1000,0.82,4.5)==100 and p.paths.is_empty(),"chain cannot fire on every tick")
	elif tag==Finish.DRAFT:
		print("WAKE eye=",eye," contact=",p.origin," count=",n," wake=",p.paths)
		t.check(n>110 and not p.paths.is_empty(),"wind lifts another part of the rail trail")
	elif Finish.airborne(tag):
		_loft(f,tag)
		var r := p.radius
		t.check(p.kit.belt.set_build({"find":1,"prism_ricochet":3,"chrono_singularity":3},["","",""],["",""]),"unlock Magnet")
		t.check(p.kit.belt.effects.fire("magnet",p.kit.belt.training) and p.pull(eye,Vector3.DOWN,100,1000,0.82,4.5)>n and p.radius>r,"magnet improves the airborne pull")
		t.check(p.air_aim(eye+Vector3.UP*3.8,Vector3.DOWN,4.5).is_finite(),"airborne reach beyond the usual limit")
		var dry := _pick(f,Finish.PLAIN)
		t.check(not p.air_aim(dry+Vector3.UP*3.8,Vector3.DOWN,4.5).is_finite(),"extended reach cannot collect ordinary paper")
	p.tick(0.7,false)
	t.check(p.pull(eye,Vector3.DOWN,1000,1,0.8,4.5)==1,"only one free slot")
	left = f.live_count
	t.check(p.pull(eye,Vector3.DOWN,1000,0,0.8,4.5)==0 and f.live_count==left and f.taken.is_empty(),"full bag leaves paper untouched")
	t.check(p.pull(eye,Vector3.UP,1000,1000,0.8,4.5)==0 and f.live_count==left,"no invisible pulls on a miss")
	if f.waves and f.finishes.renews:
		_deposits(stage,f,p)
		return
	if f.waves:
		f.release_wave()
		f.land(0.33)
		p.tick(0.016,true)
		if tag in [Finish.DRAFT,Finish.HEAT,Finish.TIDE]:
			t.check(p.rush>0.0,"delivery powers the paper in motion")
		f.land(1.0)
	var saved := f.snapshot()
	var copy := Field.new()
	copy.parallel = stage!=5
	if t.check(copy.setup_hall(stage,0,saved,true,true),"restore after collection"):
		copy.paint_finishes(stage+2)
		t.check(copy.remaining==f.remaining and copy.live_count==f.live_count and copy.finishes.tags==f.finishes.tags and copy.finishes.arc_sites==f.finishes.arc_sites,"save retains exact floor, properties and relay order")

func _deposits(stage: int, f: Field, p: Pull) -> void:
	for wave in f.waves:
		var before := f.finishes.tags.duplicate()
		var original := f.remaining.duplicate()
		t.check(f.release_wave(),"delivery starts")
		f.land(0.47)
		p.tick(0.016,true)
		var changed := 0
		var early := 0
		for c in f.cell_count:
			if f.finishes.tags[c]!=before[c]:
				changed += 1
				if original[c]==f.remaining[c]:
					early += 1
		t.check(changed>0 and early==0,"only deposited columns change as the front advances")
		t.check(p.rush>0.0,"delivery powers the paper in motion")
		var saved := f.snapshot()
		f.land(1.0)
		var copy := Field.new()
		if not t.check(copy.setup_hall(stage,0,saved,true,true),"load a checkpoint during the front"):
			return
		copy.paint_finishes(stage+2)
		var share := 0
		var misses := 0
		var load_size := 0
		var load_special := 0
		for c in f.cell_count:
			var landing := f.remaining[c]-original[c]
			load_size += landing
			if f.finishes.tags[c]:
				share += f.remaining[c]
				load_special += landing
			if f.finishes.tags[c]!=copy.finishes.tags[c]:
				misses += 1
		var percent := 100.0*share/(f.live_count-f.held_count)
		var arrival := 100.0*load_special/maxi(1,load_size)
		print("DELIVERY room=%d visit=%d moving=%d share=%.2f%% new=%.2f%% mismatches=%d" % [stage+2,wave+1,changed,percent,arrival,misses])
		t.check(copy.remaining==f.remaining and copy.live_count==f.live_count and misses==0,"landing and a mid-flight reload yield identical floors")
		t.check(percent>=20.0 and percent<=35.0,"finished surface stays a minority after arrival")
		t.check(arrival>=20.0 and arrival<=35.0,"the incoming load is mostly ordinary paper")
		p.tick(2.1,false)
		t.check(p.rush==0.0,"wake advantage fades")

func _run() -> void:
	_packets()
	_hotel()
	for stage in 9:
		_venue(stage)
	t.finish(self)
