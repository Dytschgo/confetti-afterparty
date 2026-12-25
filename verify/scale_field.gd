extends SceneTree

const Field = preload("res://game/scale/field.gd")
const View = preload("res://game/scale/view.gd")
const TOTALS := [1000000,3000000,10000000,30000000,60000000,100000000,40000000,70000000,100000000]
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func conserved(f: Field) -> bool:
	var live := 0
	for c in Field.CELLS:
		if f.remaining[c] < 0 or f.first[c] + f.remaining[c] > f.first[c+1]:
			return false
		live += f.remaining[c]
	return live == f.live_count and f.first[0] == 0 and f.first[-1] == f.total

func reference_nearest(f: Field, eye: Vector3) -> Vector3:
	var best := INF
	var point := Vector3.INF
	for c in Field.CELLS:
		if not f.remaining[c]:
			continue
		var p := Field.center(c)
		var target := Vector3(p.x,minf(eye.y,f.remaining[c]*f.rise),p.y)
		var distance := eye.distance_squared_to(target)
		if distance < best:
			best = distance
			point = target
	return point

func audited(f: Field, previous: PackedInt32Array, amount: int) -> bool:
	var acc := 0
	var covered := {}
	if f.dirty_prefix % 3 or f.dirty_prefix < 0 or f.dirty_prefix > f.taken.size():
		return false
	for i in range(0,f.taken.size(),3):
		var c := f.taken[i]
		if f.dirty_prefix:
			if i < f.dirty_prefix:
				covered[c] = true
			elif not covered.has(c):
				return false
		var n := f.taken[i+2]
		if n <= 0 or f.taken[i+1]+n != f.first[c]+previous[c]:
			return false
		previous[c] -= n
		acc += n
	return amount == acc and f.remaining == previous

func packet_integrity(v: View, f: Field) -> bool:
	# Decode exactly what the packet shader receives. Every column starts at its
	# current top ID. Successive packets must descend without gaps or repeats.
	var seen := PackedInt32Array()
	seen.resize(Field.CELLS)
	var submitted := 0
	for chunk in v._audit:
		var records: PackedFloat32Array = v._audit[chunk]
		for at in range(0, records.size(), 16):
			# Packet buffers start from an identity template and can grow
			# mid-cut. A missing basis would silently collapse every vertex.
			if records[at] != 1 or records[at+5] != 1 or records[at+10] != 1:
				return false
			if records[at+1] or records[at+2] or records[at+4] or records[at+6] or records[at+8] or records[at+9]:
				return false
			var c := Field.cell_at(records[at+3], records[at+11])
			if c < 0 or c / Field.WIDTH / View.SIDE * View.NX + (c % Field.WIDTH) / View.SIDE != chunk:
				return false
			var id := int(records[at+12])+2048+((int(records[at+13])+2048)<<12)+((int(records[at+14])&7)<<24)
			if records[at+14] > 2048 or records[at+14] < 52*8:
				return false
			var packet := int(records[at+15])
			var n := packet & 15
			if (packet >> 4) != v._accents[c] or (packet >> 7) < 2 or (packet >> 7) > 7:
				return false
			if n < 1 or n > View.PACKET or id != f.first[c]+f.remaining[c]-1-seen[c]*v.stride:
				return false
			if id-(n-1)*v.stride < f.first[c]:
				return false
			seen[c] += n
			submitted += n
	for c in Field.CELLS:
		if (f.remaining[c] > 0) != (seen[c] > 0):
			return false
	return submitted == v.count

func burst_integrity(v: View, f: Field, stage: int) -> bool:
	var colors := {}
	var clusters := 0
	for c in Field.CELLS:
		if f.remaining[c] == 0:
			continue
		var color := v._accents[c]&7
		if color not in View.ACCENTS[stage]:
			return false
		colors[color] = true
		if c%Field.WIDTH and f.remaining[c-1] and (v._accents[c-1]&7) == color:
			clusters += 1
	return colors.size() == 3 and clusters > 4000

func flights_match(v: View, f: Field) -> bool:
	var ids := {}
	for item in v._flights:
		var at: Vector3 = item[1]
		var c := Field.cell_at(at.x,at.z)
		if c < 0 or item[0] < f.first[c]+f.remaining[c] or item[0] >= f.first[c+1] or item[4] != (v._accents[c]<<4 | 1):
			return false
		if ids.has(item[0]):
			return false
		ids[item[0]] = true
	return true

func prior_save() -> void:
	# Hashes of the exact v1 JSON after the first 650-piece pull, captured
	# before the full-floor layout. The perimeter stays empty in that shift.
	var pinned := {
		1000000: "6b2813fd2825bc7e8df77464e202352df609774ab577d99e5bcc3f17fd3cdc7d",
		100000000: "4cde4911e2a6ce750b662a925b3f23b2089709b8dd1379c8e56ff9ffe9fe96db",
	}
	for amount in pinned:
		var old := Field.new()
		old.layout = 1
		check(old.setup(amount,4819),"v1 layout")
		var eye := Vector3(0,1.64,8)
		old.pull(eye,eye.direction_to(old.nearest(eye)),650,0.72,4.5)
		var text := JSON.stringify(old.snapshot())
		check(text.sha256_text() == pinned[amount],"v1 shift checksum")
		var loaded := Field.new()
		check(loaded.setup(amount,4819,JSON.parse_string(text)) and loaded.first == old.first
			and loaded.remaining == old.remaining and JSON.stringify(loaded.snapshot()) == text,
			"v1 layout, address ranges and remaining counts survive restore")

func encore_flights(f: Field, v: View, eye: Vector3) -> void:
	# Hit the centre bank with an upgraded broad brush, then change the
	# socket every frame to cover a sweep in progress.
	var ray := eye.direction_to(Vector3(0,0,5))
	var before := f.remaining.duplicate()
	var n := f.pull(eye,ray,2000000,4.8,6.5)
	check(n >= 1000000 and audited(f,before,n), "million-piece sweep verifies all ranges")
	v.apply_pull()
	var size := v.flying
	check(size >= 70 and size <= View.CAP and flights_match(v,f), "visible distinct upgraded stream")
	v.apply_pull()
	check(v.flying == size,"repeated refresh cannot draw a duplicate")
	var intact := true
	for item in v._flights:
		var previous: Vector3 = item[1]
		for k in 31:
			var t := float(k)/30.0
			var mouth := eye + Vector3(0.35-t*0.14,-0.48,-0.87)
			var at := View.flight_position(item,mouth,t)
			if not at.is_finite() or previous.distance_to(at) > 0.82:
				intact = false
			if k == 0 and not at.is_equal_approx(item[1]):
				intact = false
			if k == 30 and not at.is_equal_approx(mouth):
				intact = false
			previous = at
	check(intact,"moving socket receives each ribbon from its real takeoff position")
	v.animate(1.0,eye)
	check(v.flying == 0,"upgraded ribbons retire")
	print("ENCORE ", f.encore," swept ",n," distinct flights ",size)

func tidal_proof(scenario: RID) -> void:
	var f := Field.new()
	check(f.setup(TOTALS[7],4819+107*7), "tidal room")
	var eye := Vector3(0,1.64,8)
	# Porthole centre, left/right edges, and the tips of the three trailing
	# jellyfish lamps, all from the unmodified player entrance.
	for landmark in [Vector3(0,2.94,-10),Vector3(-1.15,2.94,-10),Vector3(1.15,2.94,-10),
			Vector3(-6,5.74,-6),Vector3(6,5.74,-6),Vector3(0,4.9,-8)]:
		var clear := true
		for i in 200:
			var p := eye.lerp(landmark,float(i)/200.0)
			if f.height(Vector2(p.x,p.z)) > p.y - 0.12:
				clear = false
		check(clear,"entry clearance to %s" % landmark)
	var v := View.new()
	v.audit_uploads = true
	v.setup(f,scenario)
	check(v.ground_material == v._mesh.surface_get_material(0),"ground shader handle")
	for col in [0,7,8,15,16,119,120,231,232,239]:
		# Each radius selects one column. Cross a chunk seam and a venue
		# edge, and verify that no unrelated chunk was rebuilt.
		var row := 95 if col % 2 == 1 else 96
		var p := Field.center(row*Field.WIDTH+col)
		check(f.pull(Vector3(p.x,3.2,p.y),Vector3.DOWN,70000,0.04) > 0,"single column")
		v.apply_pull()
		check(v.refreshed == (2 if col in [0,239] else 3),"only edge neighbors")
	var full := View.new()
	full.audit_uploads = true
	full.setup(f,scenario)
	check(v._audit == full._audit and v.count == full.count,"all packet transforms and shading match full rebuild")
	v.release()
	full.release()

var previous_high := 0

func sample(stage: int, scenario: RID) -> void:
	var f := Field.new()
	var t := Time.get_ticks_usec()
	check(f.setup(TOTALS[stage],4819+107*stage), "setup")
	var model_time := Time.get_ticks_usec()-t
	check(f.can_walk(Vector2(0,8)) and conserved(f), "entry and address ranges")
	var minimum := Field.MAX_TOTAL
	var peak := 0
	var high := 0
	for n in f.remaining:
		minimum = mini(minimum,n)
		peak = maxi(peak,n)
		high += int(n*f.rise > 1.64)
	check(minimum >= 5 and peak <= 65535 and Field.CELLS == 48000, "every 10 cm square covered, counts fit v2")
	check(Field.center(0).is_equal_approx(Vector2(-11.95,-9.95)) and Field.center(Field.CELLS-1).is_equal_approx(Vector2(11.95,9.95)), "all the way to the walls")
	check(high > previous_high and (stage < 5 or high >= Field.CELLS/2), "growing above-eye footprint")
	previous_high = high
	print("FLOOR ",f.total," minimum ",minimum," peak ",peak," above_eye ",high,"/",Field.CELLS)
	var eye := Vector3(0,1.64,8)
	var near := f.nearest(eye)
	check(near.is_finite() and eye.distance_to(near) < 4.5, "first reach")
	var ray := eye.direction_to(near)
	check(f.pull(eye,Vector3.BACK,1) == 0 and f.pull(eye,ray,0) == 0, "refused")
	var v := View.new()
	v.audit_uploads = true
	t = Time.get_ticks_usec()
	v.setup(f,scenario)
	var view_time := Time.get_ticks_usec()-t
	var initial := v.count
	check(initial > 0 and initial <= f.live_count and v.buffer_bytes <= 48*1024*1024, "bounded draw")
	check(packet_integrity(v,f), "real exposed ID source")
	check(burst_integrity(v,f,stage), "all three venue colours have local clusters")
	var accents := v._accents.duplicate()
	if stage >= 6:
		check(f.encore == stage-6,"matching encore layout")
		encore_flights(f,v,eye)
		var wrong := f.snapshot()
		wrong.encore = (f.encore+1)%3
		check(not Field.new().setup(f.total,f.seed_value,wrong),"reject mismatched encore address space")
		var again := Field.new()
		check(again.setup(f.total,f.seed_value+997) and again.encore == f.encore and again.can_walk(Vector2(0,8))
			and again.first != f.first, "replay changes crest while retaining hall identity")
	else:
		check(f.encore == -1 and not f.snapshot().has("encore"), "original contracts keep their v2 format")
	var previous := f.remaining.duplicate()
	var max_pull := 0
	var peak_us := 0
	for tick in 6:
		near = f.nearest(eye)
		var query := Vector3(sin(tick*0.91)*11.0,1.64,cos(tick*0.41)*9.0)
		check(f.nearest(query) == reference_nearest(f,query), "nearest agrees with full scan")
		ray = eye.direction_to(near)
		t = Time.get_ticks_usec()
		var n := f.pull(eye,ray,50000,2.5,10.0)
		check(n > 0 and n <= 50000, "pulse")
		v.apply_pull()
		v.animate(0.05,eye+Vector3(0.4,-0.5,-0.6))
		peak_us = maxi(peak_us,Time.get_ticks_usec()-t)
		max_pull = maxi(max_pull,n)
		check(audited(f,previous,n), "unique ranges")
		check(v.flying <= View.CAP and v.count <= f.live_count, "active instance cap")
		check(flights_match(v,f), "flight preserves takeoff dye")
	check(max_pull == 50000 or stage == 0, "bulk collection")
	check(packet_integrity(v,f), "refreshed packet IDs")
	var active_bytes := v.buffer_bytes
	var reopened := Field.new()
	var text := JSON.stringify(f.snapshot())
	check(text.length() < 150000 and reopened.setup(f.total,f.seed_value,JSON.parse_string(text)), "snapshot")
	check(reopened.remaining == f.remaining and reopened.live_count == f.live_count, "reload")
	var snapshot := f.snapshot()
	snapshot.live += 1
	check(not Field.new().setup(f.total,f.seed_value,snapshot), "injected duplicate")
	v.animate(1.0,eye)
	check(v.flying == 0, "flights retired")
	v.release()
	v.setup(reopened,scenario,true)
	check(v.count > 0 and v.count <= f.live_count and packet_integrity(v,reopened), "Low draw")
	var matched := true
	for c in Field.CELLS:
		if f.remaining[c] and v._accents[c] != accents[c]:
			matched = false
	check(matched, "same accents on Low and after reload")
	v.release()
	# Full volume stress. Stage the nozzle above each 5m work zone. All IDs
	# must be collected through the public surface API, without editing counts.
	var pulls := 0
	var removed := 0
	while f.live_count > 1 and pulls < 160:
		var here := f.nearest(eye)
		var start := Vector3(here.x,3.2,here.z)
		var n := f.pull(start,Vector3.DOWN,f.live_count-1,3.5,4.0)
		if not n or not audited(f,previous,n):
			break
		removed += n
		pulls += 1
	var last := f.nearest(eye)
	check(f.live_count == 1 and last.is_finite(), "single remaining scrap")
	if last.is_finite():
		var standing := Vector3(last.x+0.6,1.64,last.z+0.8)
		var final := f.pull(standing,standing.direction_to(last),50000,0.65)
		check(final == 1 and audited(f,previous,final), "single last scrap addressable")
		removed += final
	check(f.live_count == 0 and conserved(f) and removed == reopened.live_count, "full clear")
	check(f.pull(eye,ray,50000,3.5) == 0 and not f.nearest(eye).is_finite(), "clear cannot duplicate")
	print("LEVEL ",f.total," stride ",v.stride," setup_us ",model_time," view_us ",view_time," exposed ",initial," active_bytes ",active_bytes," peak_pulse_us ",peak_us," save ",text.length()," full_zone_pulls ",pulls)

func redistribution() -> void:
	# The centre has only one scrap. A second pass spends the rest at
	# the east neighbour, which may have received zero in round one.
	var f := Field.new()
	check(f.setup(100000000,5675,{},true,true),"redistribution field")
	var c := Field.cell_at(5.95,1.85)
	var at := f.centers[c]
	var eye := Vector3(at.x,2.0,at.y)
	for kind: String in ["miss","floor miss","no capacity","core","zero share","spent floor"]:
		f.remaining.fill(0)
		f.remaining[c] = 1
		f.remaining[c+1] = 70
		f.live_count = 71
		var before := f.remaining.duplicate()
		var amount := f.pull(eye,Vector3.DOWN,10,0.125)
		check(amount==10 and audited(f,before,amount) and f.dirty_prefix==6 and f.taken.size()==9,
				"second pass preserves every flight while marking each column once")
		match kind:
			"miss":
				amount = f.pull(eye,Vector3.UP,10)
			"floor miss":
				amount = f.pull_floor(eye,Vector3.UP,10,0.125,4.0)
			"no capacity":
				amount = f.pull(eye,Vector3.DOWN,0)
			"spent floor":
				f.remaining[c-1] = 1
				f.live_count += 1
				before = f.remaining.duplicate()
				amount = f.pull_floor(eye,Vector3.DOWN,10,0.125,4.0)
				check(amount==10 and f.dirty_prefix==6 and audited(f,before,amount),"floor shares use the same coverage rule")
				continue
			_:
				f.remaining[c] = 1
				f.live_count += 1
				before = f.remaining.duplicate()
				var core := kind=="core"
				amount = f.pull(eye,Vector3.DOWN,10,0.125 if core else 0.101,4.0,core)
				check(amount==10 and f.taken.size()==6 and f.dirty_prefix==0 and audited(f,before,amount),
						kind+" must refresh both columns")
				continue
		check(amount==0 and f.taken.is_empty() and f.dirty_prefix==0,kind+" must discard stale prefix")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	var scenario := RenderingServer.scenario_create()
	prior_save()
	redistribution()
	tidal_proof(scenario)
	for stage in TOTALS.size():
		sample(stage,scenario)
	RenderingServer.free_rid(scenario)
	print("SCALE FIELD ", "PASS" if not failures else "FAIL", " checks ",checks," failures ",failures)
	quit(1 if failures else 0)
