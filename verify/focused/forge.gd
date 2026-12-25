extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
const Forge = preload("res://game/scale/forge.gd")
const Game = preload("res://game/scale/grand_tour.gd")
var t := Fixture.new("forge")
var cues := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	var base := Fixture.arg("save-dir")
	var path := base.path_join("forge")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	_route(path)
	_boundary()
	_legacy()
	_live.call_deferred(path.path_join("live"))

func _cue(id: StringName) -> void:
	if id==&"forge":
		cues += 1

func _open(path: String) -> Game:
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	g.sound.cue_dispatched.connect(_cue)
	root.add_child(g)
	return g

func _live(path: String) -> void:
	var tour := Tour.new()
	tour.root = path
	tour.stage = 6
	tour.rank = 5
	tour.skills = [2,1,2]
	tour.motor = 4
	tour.upgrades.shock = 4
	tour.upgrades.bag = 4
	tour.medals = 63
	t.check(tour.save({}),"stage live Ember")
	var g := _open(path)
	if not t.check(g.playing and g.forge!=null and not g.forge_show._key.visible and cues==0,"fresh game has no key or cue"):
		g.free()
		t.finish(self)
		return
	var initial := g._shock_radius()
	# Staged aim, real sweep and Q budgets. Test dispatch as the third
	# plate lights, then use a separate shot to exercise the new radius.
	for i in 3:
		for attempt in 16:
			var pos := _target(g.field,Forge.SITES[i])
			if not pos.is_finite():
				break
			g.eye.position = Vector3(pos.x,g.field.height(pos)+1.64,pos.y)
			g.eye.rotation = Vector3(-PI/2,0,0)
			if g._sweep(false,true)==0 or g.forge.mask & (1<<i):
				break
		t.check(g.forge.count_lit()==i+1 and cues==i+1,"one live sound dispatch at plate %d"%(i+1))
		t.check(g.forge_show._key.visible==(i==2) and is_equal_approx(g.pull_radius,initial),"triggering shot keeps original reach and key appears only at 3/3")
	var removed := g.tour.removed
	g.free()
	g = _open(path)
	t.check(g.tour.removed==removed and g.forge.mask==7 and g.forge_show._key.visible and cues==3,"checkpoint restores key silently")
	var next := g.field.nearest(g.eye.position)
	g.eye.position = next + Vector3.UP*1.64
	g.eye.rotation = Vector3(-PI/2,0,0)
	t.check(g._sweep(false,true)>0 and is_equal_approx(g.pull_radius,initial+1.0) and cues==3,"next live burst gains one metre without duplicate sound")
	g.free()
	await create_timer(0.45).timeout
	t.finish(self)

# Independent oracle using every real column rather than cached site bounds.
func _measure(f: Field, site: Vector2) -> Vector2i:
	var counts := Vector2i.ZERO
	for c in Field.CELLS:
		if f.centers[c].distance_to(site)<=1.25:
			counts.x += f.first[c+1]-f.first[c]
			counts.y += f.remaining[c]
	return counts

func _target(f: Field, site: Vector2) -> Vector2:
	var target := Vector2.INF
	var best := 1.25*1.25
	for c in Field.CELLS:
		if f.remaining[c]>0 and f.centers[c].distance_squared_to(site)<best:
			target = f.centers[c]
			best = target.distance_squared_to(site)
	return target

func _pull(f: Field, site: Vector2, power: int, radius: float) -> int:
	var target := _target(f,site)
	if not target.is_finite():
		return 0
	return f.pull(Vector3(target.x,f.height(target)+1.64,target.y),Vector3.DOWN,power,radius)

func _route(path: String) -> void:
	var tour := Tour.new()
	tour.root = path
	tour.stage = 6
	tour.rank = 5
	tour.skills = [2,1,2]
	tour.medals = 63
	var f := Field.new()
	if not t.check(f.setup(tour.total(),tour.seed_value(),{},true,true) and f.encore==0,"40M Ember field"):
		return
	var plates := Forge.new()
	plates.setup(f)
	t.check(plates.available_mask==7 and plates.mask==0 and not plates.refresh(f),"three dormant plates")
	var north := Forge.SITES[2]
	var pulled := _pull(f,north,tour.power(),tour.radius())
	var partial := _measure(f,north)
	t.check(pulled>0 and tour.collect(pulled) and partial.y<partial.x and partial.y*5>partial.x and not plates.refresh(f),"stock sweep makes partial progress")
	for i in 64:
		pulled = _pull(f,north,tour.power(),tour.radius())
		if pulled==0 or not tour.collect(pulled):
			break
		if plates.refresh(f):
			break
	var lit := _measure(f,north)
	print("FORGE north original=",lit.x," remaining=",lit.y," total swept=",tour.removed)
	t.check(lit.y*5<=lit.x and plates.mask==4 and plates.count_lit()==1 and not plates.refresh(f),"stock north lights once")
	tour.motor = 4
	tour.upgrades.shock = 4
	var expected := 4
	for i in [0,1]:
		for j in 12:
			pulled = _pull(f,Forge.SITES[i],tour.power(24)*tour.shock_multiplier(),3.6+tour.shock_radius_bonus())
			if pulled==0 or not tour.collect(pulled):
				break
			if plates.refresh(f):
				break
		expected |= 1 << i
		var counts := _measure(f,Forge.SITES[i])
		print("FORGE site=",i," original=",counts.x," remaining=",counts.y," total swept=",tour.removed)
		t.check(counts.y*5<=counts.x and plates.mask==expected and plates.count_lit()==i+2,"Q field pull lights site %d"%i)
		t.check(tour.removed+f.live_count==tour.total() and tour.cash==0 and tour.bin==tour.removed,"normal ledger only")
		t.check(tour.save(f.snapshot()),"checkpoint actual columns")
		var copy := Tour.new()
		var restored := Field.new()
		if not t.check(copy.restore(path) and restored.setup(copy.total(),copy.seed_value(),copy.saved_field),"restore shift"):
			return
		var before := restored.snapshot()
		plates.setup(restored)
		t.check(plates.mask==expected and not plates.refresh(restored) and before==restored.snapshot(),"silent reconstruction without field mutation")
		f = restored
		tour = copy

func _boundary() -> void:
	var f := Field.new()
	if not t.check(f.setup(40000000,5461,{},true,false),"pre-tower field"):
		return
	var plates := Forge.new()
	plates.setup(f)
	# Real narrow pulls leave each plate exactly one piece short, then
	# one refresh handles all three crossings without missing a bit.
	var last: Array[Vector3] = []
	for site in Forge.SITES:
		var original := _measure(f,site).x
		var needed := original-original/5-1
		for c in Field.CELLS:
			if f.remaining[c]==0 or f.centers[c].distance_to(site)>1.25:
				continue
			var p := f.centers[c]
			var eye := Vector3(p.x,1.64+f.height(p),p.y)
			if needed>0:
				needed -= f.pull(eye,Vector3.DOWN,needed,0.01)
			if needed==0 and f.remaining[c]>0:
				last.append(eye)
				break
	t.check(last.size()==3 and not plates.refresh(f) and plates.mask==0,"one scrap short is still dark")
	for eye in last:
		t.check(f.pull(eye,Vector3.DOWN,1,0.01)==1,"remove threshold scrap")
	t.check(plates.refresh(f) and plates.mask==7 and plates.count_lit()==3 and not plates.refresh(f),"80 percent exact integer threshold and combined crossing")

func _legacy() -> void:
	var f := Field.new()
	f.layout = 1
	if not t.check(f.setup(40000000,5461),"build legacy room"):
		return
	var copy := Field.new()
	if not t.check(copy.setup(f.total,f.seed_value,f.snapshot()),"read old column format"):
		return
	var plates := Forge.new()
	plates.setup(copy)
	var expected := 0
	for i in Forge.SITES.size():
		if _measure(copy,Forge.SITES[i]).x>0:
			expected |= 1<<i
	print("FORGE legacy available_mask=",expected)
	t.check(plates.available_mask==expected and plates.mask==0 and not plates.refresh(copy),"legacy empty sites never count as discoveries")
