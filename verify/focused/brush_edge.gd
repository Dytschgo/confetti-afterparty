extends "res://verify/focused/first_routes.gd"
## Exercise the added catch on a real, already-cleared stripe. No player saves.
const CENTRE := Vector3(0.05,0,5.75)
const RADIUS := 0.72
const REACH := 4.5

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("brush-edge")
	_check_brush.call_deferred()

func _cut(f: Field, p: Vector3, width: float) -> int:
	return f.pull(p+Vector3.UP*1.64,Vector3.DOWN,100000,width,REACH)

func _geometry(f: Field) -> void:
	var eye := Vector3(0,1.64,8)
	var ray := eye.direction_to(CENTRE)
	t.check(not f.aim(eye,ray,REACH).is_finite() and f.pull(eye,ray,500,RADIUS,REACH)==0,
		"old centre ray and direct pull still miss")
	var previous := f.remaining.duplicate()
	var taken := f.taken.duplicate()
	var pulse := f.pulse
	var live := f.live_count
	var offered := f.floor_preview(eye,ray,RADIUS,REACH)
	t.check(offered.is_equal_approx(CENTRE) and f.remaining==previous and f.live_count==live and f.pulse==pulse and f.taken==taken,
		"preview on spent floor leaves ledger and scratch receipt alone")
	t.check(not f.floor_preview(eye,ray,0.15,REACH).is_finite() and f.pull_floor(eye,ray,10,0.15,REACH)==0,
		"no search beyond brush")
	t.check(f.pull_floor(eye,ray,10,RADIUS,2.50)==0 and not f.floor_preview(eye,ray,RADIUS,2.50).is_finite(),
		"short reach rejects even if nearer edge contains live paper")
	t.check(f.pull_floor(eye,Vector3.UP,10,RADIUS,REACH)==0 and f.pull_floor(eye,Vector3.FORWARD,10,RADIUS,REACH)==0,
		"upward and horizontal rays do not seek the floor")
	t.check(f.pull_floor(eye,ray,0,RADIUS,REACH)==0 and f.pulse==pulse,"refused attempts never pay")
	var count := f.pull_floor(eye,ray,17,RADIUS,REACH)
	t.check(count==17 and f.live_count==live-17 and f.pulse==pulse+1 and f.last_hit.is_equal_approx(CENTRE),
		"original centre and exact budget")
	var valid := true
	var total := 0
	for i in range(0,f.taken.size(),3):
		var c := f.taken[i]
		var n := f.taken[i+2]
		total += n
		valid = valid and f.centers[c].distance_to(Vector2(CENTRE.x,CENTRE.z))<RADIUS and previous[c]==n+f.remaining[c] and f.taken[i+1]==f.first[c]+f.remaining[c]
	t.check(valid and total==count,"exact top ID spans in original disc")
	var short_reach := eye.distance_to(CENTRE)+0.01
	var right_inside := f.pull_floor(eye,ray,100000,RADIUS,short_reach)
	valid = true
	for i in range(0,f.taken.size(),3):
		var p := f.centers[f.taken[i]]
		valid = valid and eye.distance_to(Vector3(p.x,0,p.y))<=short_reach
	t.check(right_inside>0 and valid and not f.floor_preview(eye,ray,RADIUS,short_reach).is_finite()
		and f.floor_preview(eye,ray,RADIUS,REACH).is_finite(),"range-clipped disc leaves the far edge in place")

func _boundaries(f: Field) -> void:
	var target := Vector3(0.05,0,0.05)
	var eye := target+Vector3.UP*1.64
	_cut(f,target,0.17)
	var before := f.remaining.duplicate()
	f.open_min_z = 0.0
	t.check(f.pull_floor(eye,Vector3.DOWN,100000,RADIUS,REACH)>0,"collect on open side of shutter")
	var intact := true
	for c in Field.CELLS:
		if f.centers[c].y<0.0 and f.remaining[c]!=before[c]:
			intact = false
	t.check(intact and not f.floor_preview(eye,Vector3.DOWN,RADIUS,REACH).is_finite(),"closed side neither collected nor previewed")
	var behind := Vector3(0.05,0,-0.05)
	t.check(f.pull_floor(eye,eye.direction_to(behind),32,RADIUS,REACH)==0 and f.pull_floor(behind+Vector3.UP,Vector3.DOWN,32,RADIUS,REACH)==0,
		"closed floor and closed origin rejected")
	f.open_min_z = Field.MIN_Z
	t.check(f.floor_preview(eye,Vector3.DOWN,RADIUS,REACH).is_finite(),"opening restores eligible far side")
	for p: Vector3 in [Vector3(1.45,0,9.15),Vector3(9.95,0,4.65),Vector3(12.05,0,0.05)]:
		var start := p+Vector3.UP*1.64
		t.check(not f.floor_preview(start,Vector3.DOWN,RADIUS,REACH).is_finite() and f.pull_floor(start,Vector3.DOWN,10,RADIUS,REACH)==0,
			"no preview or pull on reservation or outside field "+str(p))
	var across := Vector3(10.15,0,6.25)
	var from_side := Vector3(10.15,1.64,2.95)
	_cut(f,across,0.24)
	t.check(f.pull_floor(from_side,from_side.direction_to(across),20,RADIUS,REACH)==0
		and f.floor_preview(across+Vector3.UP,Vector3.DOWN,RADIUS,REACH).is_finite(),"lounge blocks cross-through but not local pickup")

func _corners(f: Field) -> void:
	# Each fixture has a clear eye-to-hit line, a live patch beside it,
	# and an equally live patch on the far side of a reserved corner.
	# Checking only the centre line would clear both patches.
	for side: float in [-1.0,1.0]:
		_corner(f,Vector3(side*1.85,0,9.35),Vector2(side*1.65,9.05),Vector2(side*1.45,9.05))
		_corner(f,Vector3(side*9.55,0,-4.35),Vector2(side*9.75,-4.05),Vector2(side*10.05,-4.05))
	# The observer uses the crest, but the catch requires the entire
	# column within reach. A crest alone just inside 4.5 m is insufficient.
	var far := Vector2(0.65,3.85)
	var index := Field.cell_at(far.x,far.y)
	var origin := Vector3(0,1.64,8)
	var target := Vector3(0.39,0,4.8446)
	_cut(f,target,0.19)
	var depth := f.remaining[index]
	var n := f.pull_floor(origin,origin.direction_to(target),100000,1.12,REACH)
	t.check(n>0 and depth>0 and f.remaining[index]==depth and origin.distance_to(Vector3(far.x,0,far.y))>REACH,
		"fixed-paint fringe stays untouched beyond 4.5 m")

func _corner(f: Field, target: Vector3, near_point: Vector2, protected_point: Vector2) -> void:
	var eye := target+Vector3.UP*1.64
	_cut(f,target,0.12)
	var near_id := Field.cell_at(near_point.x,near_point.y)
	var far_id := Field.cell_at(protected_point.x,protected_point.y)
	var old := f.remaining[far_id]
	var before := f.remaining[near_id]
	var offered := f.floor_preview(eye,Vector3.DOWN,RADIUS,REACH)
	var actual := f.pull_floor(eye,Vector3.DOWN,100000,RADIUS,REACH)
	t.check(old>0 and before>0 and offered.is_equal_approx(target) and actual>0 and f.remaining[near_id]==0
		and f.remaining[far_id]==old and not f.floor_preview(eye,Vector3.DOWN,RADIUS,REACH).is_finite(),
		"reservation corner clips only the obstructed part of the brush at "+str(target))

func _controls(path: String) -> void:
	var g := _open_gallery(path)
	_look_at(g,CENTRE)
	var old := g.tour.removed
	var pulse := g.field.pulse
	t.check(g.playing and g.tour.bin==old and old>0 and not g.field.aim(g.eye.position,-g.eye.basis.z,REACH).is_finite(),"loaded spent centre")
	g._show_target(false,false)
	t.check(not g.aim_indicator.visible and g._sweep(false)==0,"no released or tap-only catch")
	_primary(true)
	g._show_target(true,false)
	t.check(g.aim_indicator.visible and g.aim_indicator.position.is_equal_approx(CENTRE),"held preview remains on the actual reticle ray")
	g._show_target(true,true)
	t.check(not g.aim_indicator.visible and g._sweep(true)==0 and g._sweep(false,true)==0 and g.field.pulse==pulse,
		"secondary and Q stay ray-only at rank zero")
	g.tour.elite[1] = 3
	t.check(not g._held_floor_brush(false),"Wild Sweep keeps its own fallback")
	g.tour.elite[1] = 0
	g.ride.mounted = true
	t.check(not g._held_floor_brush(false),"collector cannot enter floor path")
	g.ride.mounted = false
	g._physics_process(DT)
	_primary(false)
	var amount := g.tour.removed-old
	t.check(amount>0 and amount<=g.tour.power(0) and g.tour.bin==g.tour.removed and g.field.pulse==pulse+1
		and g.charge==1 and g.field.last_hit.is_equal_approx(CENTRE),"one actual held primary enters the stock reward path")
	var saved := Tour.new()
	t.check(g._checkpoint() and saved.restore(path) and saved.removed==g.tour.removed and saved.bin==g.tour.bin
		and saved.saved_field.columns==g.field.snapshot().columns,"save matches live and spent columns")
	# On a direct hit the held brush still produces the original exact spans.
	var twin := Field.new()
	var expected := g.field.nearest(g.eye.position)
	_look_at(g,expected)
	var ok := twin.setup(g.tour.total(),g.tour.seed_value(),g.field.snapshot(),true,true)
	var direct := twin.pull(g.eye.position,-g.eye.basis.z,g.tour.power(g.chain),g._brush_radius(false),REACH)
	_primary(true)
	var actual := g._sweep(false)
	_primary(false)
	t.check(ok and direct>0 and actual==direct and g.field.taken==twin.taken and g.field.remaining==twin.remaining,"direct hit keeps the original order and amount")
	g.free()

func _check_brush() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("brush-edge")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	var tour := Tour.new()
	tour.root = path
	var f := Field.new()
	if t.check(f.setup(tour.total(),tour.seed_value(),{},true,true) and tour.collect(_cut(f,CENTRE,0.32)) and tour.save(f.snapshot()),"prepare isolated partial Ballroom"):
		_geometry(f)
		_boundaries(f)
		_corners(f)
		_controls(path)
	await create_timer(0.45).timeout
	t.finish(self)
