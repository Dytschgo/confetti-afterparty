extends SceneTree
## Same contract on every main hall. No profile, generated mesh, shop
## grant or debug pickup is used to prove a last visible scrap can move.
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Tour = preload("res://game/scale/tour.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const Identity = Plan.Identity
const Rooms = preload("res://game/scale/rooms.gd")
const Station = Field.Station
const Journey = preload("res://game/campaign/journey.gd")
var t := Fixture.new("collection-floors")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	t.check(Tour.TOTALS.size()==Rooms.HALLS.size() and Rooms.HALLS.size()==Identity.END-Identity.HOTEL_COUNT \
			and Tour.NAMES.size()==Rooms.HALLS.size() and Rooms.LIGHT.size()==Rooms.HALLS.size() \
			and Identity.KEY.size()==Identity.END and Identity.ORDER.size()==Identity.END,
			"every main hall has a stable identity, a physical field and a model")
	t.check(not Field.new().setup_hall(-1,0,{},true,true) and not Field.new().setup_hall(0,-1,{},true,true) \
			and not Field.new().setup_hall(Rooms.HALLS.size(),0,{},true,true),
			"negative and missing venue identities fail before building the field")
	t.check(not Plan.same_section(Plan.FOUNDRY,Vector2(10.05,-3.95),Vector2(10.05,-4.25)),
			"a booth pocket cannot steal a stack from the other side of a shutter")
	t.check(Plan.contains_player(Plan.SUNRISE,Vector2(12.2,8.85)) \
			and not Plan.contains_player(Plan.SUNRISE,Vector2(12.2,0)) \
			and not Plan.contains_player(Plan.WINTER,Vector2(12.2,8.85)),
			"only the Ballroom has an open gallery through the two end bays")
	_outline()
	for stage in Rooms.HALLS.size():
		var room := stage+Identity.HOTEL_COUNT
		t.check(Identity.key(room)==Rooms.HALLS[stage] and Identity.TOTALS[room]==Tour.TOTALS[stage] \
				and Identity.TOTALS[room]==Journey.TOTALS[room],"same ID in the room, save and paper recipe "+str(room))
		for lap in [0,1]:
			_hall(stage,lap)
		await process_frame
	_progress()
	t.finish(self)

# An L-shaped test floor with a central planter. It is deliberately
# independent of the current art, itinerary and any player's checkpoint.
func _outline() -> void:
	var area := Plan.surface(Plan.WINTER)
	area.outline = PackedVector2Array([Vector2(-10,-8),Vector2(9,-8),Vector2(9,1),
			Vector2(4,1),Vector2(4,8),Vector2(-10,8)])
	area.islands.append(PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]))
	area.add_box(Vector2(0,-5),Vector2(1.6,0.9),1.9,Station.BOOTH_MARGIN)
	var stop := area.slide_axis(Vector2(-2,-5),Vector2(2,-5),0)
	var along := area.slide_axis(stop,Vector2(stop.x,-3),1)
	t.check(is_equal_approx(stop.x,-1.081) and along==Vector2(stop.x,-3) \
			and not area.open_floor(Vector2(0,-5)) and not Plan.contains_player(Plan.WINTER,Vector2(0,-5),area) \
			and not area.clear_sight(Vector3(-2,1.64,-5),Vector3(2,0.01,-5)),
			"one kiosk blocks walking, paper and aim, while a parallel step slides along it")
	for p: Vector2 in [Vector2(7,4), Vector2.ZERO]:
		t.check(not Plan.contains_player(Plan.WINTER,p,area) and not area.open_floor(p,Station.BOOTH_MARGIN),
				"neither player nor paper inside the cut-out at "+str(p))
	t.check(not Plan.contains_player(Plan.WINTER,Vector2(1.3,0),area) \
			and area.open_floor(Vector2(1.3,0),Station.BOOTH_MARGIN) \
			and Plan.contains_player(Plan.WINTER,Vector2(2,0),area),
			"loose paper can reach closer to a planter than the player")
	t.check(not area.same_area(Vector2(3,5),Vector2(7,0)) \
			and not area.clear_sight(Vector3(-2,1.64,0),Vector3(2,0.01,0)) \
			and area.clear_sight(Vector3(-2,1.64,-2),Vector3(2,0.01,-2)),
			"no shortcut around an inside corner or pull through a planting bed")
	for indexed in [false,true]:
		if indexed:
			area.index_edges()
		for from: Vector3 in [Vector3(-3,1.64,-5),Vector3(3,2.3,5),Vector3(-6,1.64,0)]:
			var sight := area.brush_sight(from,Vector2.ZERO,10.0)
			var identical := true
			for x in range(-8,9):
				for z in range(-5,6):
					for y in [0.01,3.9]:
						var pt := Vector3(x,y,z)
						if sight.clear(Vector2(x,z),y) != area.clear_sight(from,pt):
							identical = false
			t.check(identical,"wide casts keep the same visibility across railings, corners and islands")
	var f := Field.new()
	f.floor_area = area
	var n: int = Tour.TOTALS[Plan.WINTER]
	if not t.check(f.setup(n,Identity.field_seed(Plan.WINTER,0),{},true,true),"allocate a bent test floor"):
		return
	f.protect_floor(Plan.WINTER)
	var valid := true
	for c in Field.CELLS:
		if f.remaining[c] and not area.open_floor(f.centers[c],Station.BOOTH_MARGIN):
			valid = false
			break
	t.check(valid and f.first[-1]==n and f.live_count==n,"all IDs lie on the remaining floor, with count conserved")
	var cell := Field.cell_at(2.05,0.05)
	if not t.check(f.remaining[cell]>0,"reachable test tile on far side of planter"):
		return
	var point := f.centers[cell]
	var target := Vector3(point.x,f.rise,point.y)
	f.remaining.fill(0)
	f.remaining[cell] = 1
	f.live_count = 1
	var eye := Vector3(-2,1.64,point.y)
	var ray := eye.direction_to(target)
	t.check(not f.aim(eye,ray,4.5).is_finite() and f.pressure_depth(eye,point,0.5)[cell]==0 \
			and f.pull(eye,ray,1,0.6,4.5)==0 and f.live_count==1,
			"aim, Q and primary pull agree across a planter")
	eye.x = 3.25
	ray = eye.direction_to(target)
	t.check(f.pressure_depth(eye,point,0.5)[cell]==1 and f.pull(eye,ray,1,0.6,4.5)==1 \
			and f.live_count==0 and not f.pull(eye,ray,1,0.6,4.5),
			"walking around the planter makes the last scrap collectible exactly once")

func _hall(stage: int, lap: int) -> void:
	var title := "%s lap %d" % [Rooms.HALLS[stage],lap]
	var tour := Tour.new()
	tour.stage = stage
	tour.laps = lap
	var n := tour.total()
	var seed_id := tour.seed_value()
	var old := Field.new()
	var fresh := Field.new()
	# Exercise the pre-expansion handoff explicitly. A fresh Collection visit
	# to any later room now uses its own outline (see collection_maps.gd).
	if not t.check(Identity.field_stage(seed_id,n)==stage and old.setup(n,seed_id,{},true,true) \
			and fresh.setup(n,seed_id,{},true,true,true),title+" build both rectangular layouts"):
		return
	fresh.protect_floor(stage)
	if not t.check(fresh.access!=null and fresh.access.valid,title+" prior floor remains usable"):
		return
	var expected := Field.HEAP_FRINGE if stage==Plan.SUNRISE else Field.HALL_FRINGE
	var before := old.snapshot()
	var saved := fresh.snapshot()
	# Sunrise gathers part of its million into one tall pile.
	var same: bool = stage==Plan.SUNRISE or (fresh.first==old.first and fresh.remaining==old.remaining)
	t.check(saved.get("fringe")==expected and same \
			and fresh.first[-1]==n and fresh.live_count==n,title+" identical ID spans, amount and height recipe")
	old.protect_floor(stage)
	var prior := Field.new()
	if not t.check(prior.setup_hall(stage,lap,before,true,true) and not prior.fringe,title+" markerless checkpoint wins"):
		return
	t.check(prior.snapshot()==before and prior.centers==old.centers and prior.links==old.links \
			and fresh.snapshot()==saved,title+" legacy positions unchanged, placement earns nothing")
	if stage==Plan.SUNRISE:
		# Placement exercises both historic Sunrise recipes and every window tip.
		t.check(not fresh.access.windows.is_empty(),title+" certified glazing apron")
		return
	t.check(fresh.access.windows.is_empty(),title+" no unverified spill behind architecture")
	var bad := saved.duplicate()
	for flag in [1,2,4,3.1,true,"3",null]:
		bad.fringe = flag
		t.check(not Field.new().setup(n,seed_id,bad),title+" reject wrong border recipe "+str(flag))
	var chosen := _placement(stage,fresh,title)
	if chosen.is_empty():
		return
	var c := chosen[0]
	fresh.remaining[c] -= 1
	fresh.live_count -= 1
	saved = fresh.snapshot()
	var resumed := Field.new()
	if not t.check(resumed.setup_hall(stage,lap,saved,false,false),title+" partial checkpoint chooses its own layout"):
		return
	t.check(resumed.centers==fresh.centers and resumed.links==fresh.links \
			and resumed.snapshot()==saved and resumed.remaining==fresh.remaining,title+" restore every physical address")
	resumed.remaining.fill(0)
	var success := true
	for slot in chosen:
		if not _last(resumed,slot):
			printerr(title," unreachable ID ",resumed.first[slot]," at ",resumed.centers[slot])
			success = false
			break
	t.check(success,title+" every loose booth stack collectible by hand-aimed primary pull, "+str(chosen.size()))

func _placement(stage: int, f: Field, title: String) -> PackedInt32Array:
	var chosen := PackedInt32Array()
	var pockets := [0,0,0,0]
	var occupied := [0,0,0,0]
	var holes := [0,0,0,0]
	var valid := true
	for c in Field.CELLS:
		if f.first[c]==f.first[c+1]:
			continue
		var p := f.centers[c]
		var start := Field.center(c)
		var slot := Field.cell_at(p.x,p.y)
		if slot<0 or not f.floor_area.open_floor(p) or Field.Access.blocked(stage,true,p,true) or Station.reserved(p,true) \
				or not Plan.same_section(stage,start,p) or f.links[slot]<0:
			printerr(title," blocked or across a gate ",start," -> ",p)
			valid = false
			break
		if f.links[c]<0:
			if slot!=-f.links[c]-1 or f.links[slot]!=c+1:
				valid = false
				break
			if f.first[slot]==f.first[slot+1]:
				pockets[int(p.x>0)*2+int(p.y>0)] += 1
				chosen.append(c)
		var edge := -1
		if absf(start.x)>11.8:
			edge = int(start.x>0)
		elif absf(start.y)>9.8:
			edge = 2+int(start.y>0)
		if edge>=0:
			if f.links[c]<0:
				holes[edge] += 1
			else:
				occupied[edge] += 1
	t.check(valid and pockets.min()>0,title+" usable pockets at all booths "+str(pockets))
	t.check(occupied.min()>0 and holes.min()>0,title+" all four edges contain both gaps and paper "+str(occupied))
	return chosen

func _last(f: Field, c: int) -> bool:
	var p := f.centers[c]
	var foot := Vector2(signf(p.x)*9.3,p.y)
	var eye := Vector3(foot.x,1.64,foot.y)
	var ray := eye.direction_to(Vector3(p.x,f.rise,p.y))
	f.remaining[c] = 1
	f.live_count = 1
	return Station.accessible(foot,true) and not Field._over_reservation(foot,p,true) \
			and f.column_at(p.x,p.y)==c and f.pull(eye,ray,1,0.6,4.0)==1 and f.live_count==0 \
			and f.taken==PackedInt32Array([c,f.first[c],1]) and f.pull(eye,ray,1,0.6,4.0)==0

func _progress() -> void:
	var j := Journey.new()
	j.current = Identity.room_for("neon")
	j.tour.saved_field = {"arena_show":true}
	var paper := {"live":0}
	var saved := j._room_progress(paper)
	t.check(saved.get("arena_show",false) and not paper.has("arena_show"),"field-only save keeps the Neon show")
	j.current = Identity.room_for("sunrise")
	j.tour.saved_field = {"gallery_found":7,"gallery_mask":3,"gallery_bonus":true}
	saved = j._room_progress({"gallery_mask":7})
	t.check(not saved.has("gallery_found") and not saved.has("gallery_bonus") and saved.gallery_mask==7,
			"a supplied legacy mask cannot inherit an old boost")
