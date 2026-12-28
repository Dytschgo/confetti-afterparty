extends RefCounted
## ID = first[cell] + layer. The vacuum takes contiguous ranges from the top,
## so every disappeared piece can be reconstructed from one counter per cell.
const WIDTH := 240
const DEPTH := 200
const CELLS := WIDTH * DEPTH
const PITCH := 0.1
const Plan = preload("res://game/campaign/hall_plan.gd")
const Finish = preload("res://game/campaign/paper_finish.gd")
# A view of the live, furnished campaign only. No change to the saved
# height recipe, ID order, landing queue, or standalone field benchmarks.
var finishes: Finish
const MIN_X := -Plan.HALF_X
const MIN_Z := -Plan.HALF_Z
# Classic constants above remain the old save contract. New hall grids stay
# on the same world-aligned 10 cm lattice, including far wings and bridges.
# Group both dimensions into whole 8x8 rendering chunks.
const TILE_SPAN := 8
const MAX_CELLS := 1024*1024
var cols := WIDTH
var rows := DEPTH
var cell_count := CELLS
var min_x := MIN_X
var min_z := MIN_Z
const PASS_HEIGHT := 0.24
const VERSION := 2
# Old shifts retain the original footprint, ID spans and 32-bit save
# format until the player moves on to the next hall.
const OLD_WIDTH := 192
const OLD_DEPTH := 144
const OLD_COL := 24
const OLD_ROW := 20
const Access := preload("res://game/campaign/tour_access.gd")
const Station := preload("res://game/scale/service_station.gd")
const WalkGrid = preload("res://game/scale/maps/walk_grid.gd")
var paths: WalkGrid
var access: Access
var floor_area: Plan.Surface
var links := PackedInt32Array()
# A shutter restricts access to whole rows without mutating the saved pile.
var open_min_z := MIN_Z
# Transient Winter press bounds. Its saved room reconstructs these on lift.
var sight_box := Rect2()
var sight_base := AABB()
var sight_crown := AABB()
var furnished := false
var lost_key := false
var layout := VERSION
var gold_foil := false
var towers := false
const BOOTH_FRINGE := 1
const FRINGE := 2
# Later halls share the ragged edge but have no certified window apron.
const HALL_FRINGE := 3
const MAP_FRINGE := 4
# Sunrise once more, with one pile worth a strong skill near the station. A
# floor saved with recipe 2 keeps recipe 2, piece for piece.
const HEAP_FRINGE := 5
const HEAP := Vector2(-4.6,4.7)
const HEAP_REACH := 2.7
const HEAP_WEIGHT := 1.85
var fringe := false
var fringe_recipe := 0
# Relief is part of the saved ID recipe. Never infer it from the current
# room, the number of remaining pieces or a launch preference on restore.
const RELIEF := 1
const HEIGHTS := [0.85,1.47,2.40,3.10,3.35,3.75,4.00,4.50]
const MILLIONS := [1,3,10,30,40,60,70,100]
var encore := -1
const ENCORE_COUNTS := [40000000, 70000000, 100000000]
const MAX_TOTAL := 100000000
var total := 0
var seed_value := 0
var live_count := 0
var rise := 0.0
var centers := PackedVector2Array()
var first := PackedInt32Array()
var remaining := PackedInt32Array()
## Triples of (column, lowest taken ID, number taken) in this pulse.
var taken := PackedInt32Array()
# Optional prefix in int slots covering every changed column. Zero means use all spans.
var dirty_prefix := 0
var pulse := 0
var last_eye := Vector3.ZERO
var last_hit := Vector3.ZERO
var last_take := 0
var _weight := PackedFloat32Array()
var _candidates := PackedInt32Array()
## Deliveries: pieces of this hall that reach the floor later. live_count
## counts them from the start, remaining never does until they land.
const Deliveries = preload("res://game/scale/deliveries/recipe.gd")
const WAVES_VERSION := 1
var recipe: RefCounted
var waves := 0
var released := 0
var _held: Array[PackedInt32Array] = []
var held_count := 0
# Columns of the delivery in the air, in landing order, and the next to land.
var _landing := PackedInt32Array()
var _landing_front := PackedFloat32Array()
var _landing_at := 0
# How many portions each of these columns still gets, this one included.
var _landing_parts := PackedByteArray()

# The lap contribution vanishes modulo 997. A plain v2 snapshot without
# the optional encore marker always decodes under its old room recipe.
static func _encore_index(seed_id: int, amount: int) -> int:
	var contract := Plan.Identity.seed_contract(seed_id)
	for i in ENCORE_COUNTS.size():
		if contract == (Plan.FOUNDRY+i)*Plan.Identity.STAGE_STEP and amount == ENCORE_COUNTS[i]:
			return i
	return -1

func _encore_weight(p: Vector2, phase: float, edge: float) -> float:
	var u := p.x + 0.18*sin(1.3*p.y+phase)
	var v := p.y + 0.16*sin(1.14*p.x-phase)
	var h := 0.0
	match encore:
		0:
			# A channel of hot brass splits three cooling slag cones.
			var r2 := minf(Vector2(u-4.4,v-2.0).length_squared(), minf(
				Vector2(u+4.5,v-2.9).length_squared(), Vector2(u,v+4.5).length_squared()))
			var channel := u-1.15*sin(0.63*v+phase)
			h = 0.616 + 0.394*exp(-0.16*r2) - 0.41*exp(-0.31*channel*channel)
		1:
			# Two curling wave fronts rotate around a low, circular eye.
			var r := Vector2(u,v+1.0).length()
			var crest := 0.5+0.5*cos(1.24*r-2.0*atan2(u,v+1.0)+phase)
			h = lerpf(0.27,0.835+0.125*crest-0.38*pow(1.0-crest,9),smoothstep(0.0,2.0,r))
			# A low saddle opens the sightline to the central porthole.
			# Its broad entrance frames the two pendant jellyfish.
			var mouth := smoothstep(1.5,7.5,p.y)
			var shoulder := smoothstep(0.48+1.46*mouth,1.68+1.62*mouth,absf(u))
			h *= lerpf(0.42,1.0,shoulder)
		2:
			# Two parallel banks and a rail cut down the central aisle.
			var rail := sin(0.56*u)
			h = 0.885 + 0.075*cos(1.46*v+0.48*u+phase) - 0.57*pow(1.0-rail*rail,9)
			h -= 0.21*exp(-u*u*0.6)
	var ripples := 0.026*sin(3.1*p.x+p.y)*cos(p.y*2.1+phase)+0.018*cos(0.85*u+1.56*v-phase)
	var rim := smoothstep(0.38,1.85,edge)
	var entry := smoothstep(0.68,2.30,p.distance_to(Vector2(0,8)))
	return 0.032 + maxf(0.0,h+ripples)*rim*entry

static func _crest(amount: int) -> float:
	var millions := amount / 1000000.0
	for i in range(1,MILLIONS.size()):
		if millions <= MILLIONS[i]:
			return remap(millions,MILLIONS[i-1],MILLIONS[i],HEIGHTS[i-1],HEIGHTS[i])
	return HEIGHTS.back()

# Pin the highest shoulders between the hanging fixtures. Keep a low,
# winding sightline down the middle and roll off before booths and doors.
# The old hall-specific windrows still sculpt the flanks of each bank.
func _relief_weight(p: Vector2, h: float, phase: float, scale: float, edge: float) -> float:
	var x := absf(p.x)
	var rim := smoothstep(0.65,3.05,edge)
	var lane := absf(p.x-0.32*sin(0.82*p.y+phase))
	var apron := smoothstep(0.55,lerpf(2.15,4.51,scale),lane)
	var carpet := lerpf(0.043,0.022,scale)
	var bank := lerpf(0.04,0.48,scale*scale) + h*(0.91-0.48*scale*scale)
	var shoulder := Vector2(x-5.95,p.y-1.85*signf(p.x))
	# Give the two final 100M drifts a thicker base than the shorter
	# foundry and observatory contracts, which have broader windrows.
	if total == MAX_TOTAL:
		bank += 0.05
	elif encore == 0:
		bank -= 0.04
	if encore == 1:
		# Pass beneath the jellyfish at both ends of the glass tunnel.
		shoulder = Vector2(x-4.35,p.y+1.65)
		bank = minf(bank-0.06,0.82+0.15*(1.0-smoothstep(1.0,2.8,absf(shoulder.y))))
	var width := lerpf(2.25,4.6 if encore == 1 else 5.2,scale)
	var crest := 1.0-smoothstep(0.075,width,shoulder.length())
	bank = maxf(apron*minf(bank,0.97),crest)
	if total == MAX_TOTAL:
		# The lowest train gantry begins at y=5.04. Keep even the rounded
		# footing sampler out of that envelope when climbing the north bank.
		bank = minf(bank,smoothstep(0.45,5.70,x))
	return carpet+(1.0-carpet)*rim*bank

# The regular room entry point owns seed, count, furniture, edge behaviour
# and protection together. A saved field still chooses its original recipe.
# Bare benchmarks and the isolated train demo use setup() directly.
func setup_hall(stage: int, lap: int, saved: Dictionary, use_towers: bool, collection: bool) -> bool:
	gold_foil = collection
	if stage<0 or stage>=Plan.Identity.HALL_TOTALS.size() or lap<0:
		return false
	var amount: int = Plan.Identity.HALL_TOTALS[stage]
	var recipe_seed := Plan.Identity.field_seed(stage,lap)
	if not setup(amount,recipe_seed,saved,true,use_towers,collection and use_towers,collection and Plan.Maps.LAYOUTS.has(stage)):
		return false
	protect_floor(stage)
	return access.valid

func _configure(amount: int, recipe_seed: int, saved: Dictionary, furnish: bool, use_towers: bool,
		use_fringe: bool, new_map: bool, validate_only := false) -> bool:
	if total or amount < 1000000 or amount > MAX_TOTAL:
		return false
	if not saved.is_empty():
		if (saved.get("version") != 1 and saved.get("version") != VERSION) or saved.get("seed") != recipe_seed or saved.get("total") != amount:
			return false
		layout = int(saved.version)
		if saved.has("relief") and (saved.relief != RELIEF or layout != VERSION):
			return false
	towers = use_towers if saved.is_empty() else saved.has("relief")
	if layout == VERSION and (saved.is_empty() or saved.has("encore")):
		encore = _encore_index(recipe_seed,amount)
		if saved.has("encore") and (encore < 0 or saved.encore != encore):
			return false
	# A saved room owns its original ID ranges. Reserve furniture only for a
	# fresh contract or a checkpoint that already used these footprints.
	furnished = furnish if saved.is_empty() else saved.get("furnished",false) == true
	# Choose once on the first visit. Reload follows the saved recipe even
	# if every column is full, or the profile was imported from another build.
	fringe = use_fringe if saved.is_empty() else saved.has("fringe")
	if fringe:
		if not furnished or not towers or layout!=VERSION:
			return false
		var stage := Plan.Identity.field_stage(recipe_seed,amount)
		var sunrise := stage==Plan.SUNRISE or (stage<0 and amount==1000000)
		var standard := MAP_FRINGE if new_map else HALL_FRINGE
		var recipe: Variant = saved.get("fringe",HEAP_FRINGE if sunrise else standard)
		if typeof(recipe) not in [TYPE_INT,TYPE_FLOAT]:
			return false
		if sunrise:
			if recipe!=BOOTH_FRINGE and recipe!=FRINGE and recipe!=HEAP_FRINGE:
				return false
		elif recipe==MAP_FRINGE:
			if not Plan.Maps.LAYOUTS.has(stage):
				return false
			floor_area = Plan.surface(stage,true)
			if not _fit_grid() or (not saved.is_empty() and saved.get("map")!=Plan.Identity.HALLS[stage]):
				return false
			if validate_only:
				if not WalkGrid.new().validate_start(floor_area):
					return false
			else:
				paths = WalkGrid.new()
				if not paths.setup(floor_area):
					return false
		elif recipe!=HALL_FRINGE or stage<=Plan.SUNRISE:
			return false
		else:
			floor_area = Plan.surface(stage)
		fringe_recipe = int(recipe)
	if saved.has("map") and fringe_recipe!=MAP_FRINGE:
		return false
	lost_key = furnished and saved.get("lost_key",false) == true
	if fringe_recipe==MAP_FRINGE and (saved.is_empty() or saved.has("waves")):
		recipe = Deliveries.of(floor_area.hall)
		waves = recipe.count() if recipe else 0
		if not saved.is_empty():
			var stored: Variant = saved.waves
			if not stored is Array or stored.size()!=2 or stored[0]!=WAVES_VERSION or not recipe \
					or not (stored[1] is int or stored[1] is float) or stored[1]!=int(stored[1]) or stored[1]<0 or stored[1]>waves:
				return false
			released = int(stored[1])
	elif saved.has("waves"):
		return false
	total = amount
	seed_value = recipe_seed
	return true

func _saved_columns(saved: Dictionary) -> PackedByteArray:
	var payload = saved.get("columns")
	var bytes := OLD_WIDTH*OLD_DEPTH*4 if layout == 1 else cell_count*2
	if typeof(payload) != TYPE_STRING or payload.length() != ((bytes+2) / 3)*4:
		return PackedByteArray()
	var raw := Marshalls.base64_to_raw(payload)
	return raw if raw.size() == bytes else PackedByteArray()

# Title-screen validation only. Zero is within every column's capacity, so
# there is no need to rebuild the original hills to prove the room is empty.
# Derive the grid from the recipe and check every byte, never just "live".
func validate_clear(amount: int, recipe_seed: int, saved: Dictionary) -> bool:
	if saved.get("live") != 0 or not _configure(amount, recipe_seed, saved, true, true, false, false, true):
		return false
	var raw := _saved_columns(saved)
	return not raw.is_empty() and raw.count(0) == raw.size()

# Weighing asks up to ten questions about each of up to 270,000 cells and used
# to be half of the time a hall takes to open. No cell depends on another, so
# bands of rows are shared out over the cores. Each band writes to its own
# slot, and they are joined in order: the result is the same to the last bit.
const BAND_ROWS := 8
const PATCH := 32
var parallel := true
var _bands: Array[Array] = []
var _shaper: RefCounted
## A recipe with level() lowers single places. Only the Tidal Observatory has one.
var _leveller: RefCounted

# One per real core. More only take turns and hold up sound and streaming.
static func _hands() -> int:
	return clampi(OS.get_processor_count()/2,1,8)

func _weigh_floor(key_site: Vector2) -> void:
	var count := ceili(float(rows)/BAND_ROWS)
	_bands.resize(count)
	if parallel and _hands() > 1:
		var task := WorkerThreadPool.add_group_task(_weigh_band.bind(key_site),count,_hands(),true,"Paper weights")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for band in count:
			_weigh_band(band,key_site)
	centers.clear()
	_weight.clear()
	for band in _bands:
		centers.append_array(band[0])
		_weight.append_array(band[1])
	_bands.clear()

# Reads the plan of the hall and nothing that changes. Safe on any thread.
func _weigh_band(band: int, key_site: Vector2) -> void:
	var from := band*BAND_ROWS*cols
	var end := mini(from+BAND_ROWS*cols,cell_count)
	var spots := PackedVector2Array()
	var weights := PackedFloat32Array()
	spots.resize(end-from)
	weights.resize(end-from)
	var phase := float(posmod(seed_value, 1009)) * TAU / 1009.0
	var scale := clampf(log(float(total) / 1000000.0) / log(100.0), 0, 1)
	var custom_outline := floor_area!=null and floor_area.shaped()
	var mapped := fringe_recipe==MAP_FRINGE
	var map_stage := floor_area.hall if mapped else -1
	var key_cell := grid_at(key_site.x,key_site.y) if mapped else -1
	for left in range(0,cols,PATCH):
		# The edge is never more than one tile (3.2 m) away. A fitting farther
		# off cannot change it, so each patch asks only about its own.
		var boxes: Array[Rect2] = []
		var faces: Array[Vector3] = []
		if mapped:
			var area := Rect2(cell_center(from+left),Vector2(PATCH,BAND_ROWS)*PITCH).grow(Plan.Surface.TILE+0.2)
			for box in floor_area.keep_out:
				if area.intersects(box):
					boxes.append(box)
			area = area.grow(1.05)
			for face in floor_area.targets:
				if area.has_point(Vector2(face.x,face.z)):
					faces.append(face)
		for row in range(from,end,cols):
			for c in range(row+left,mini(row+left+PATCH,row+cols)):
				var p := cell_center(c)
				spots[c-from] = p
				var old := _old_index(c) if layout==1 else -1
				if layout == 1 and old < 0:
					continue
				if layout != VERSION:
					p = Vector2(-9.6 + (old % OLD_WIDTH + 0.5)*PITCH, -8.0 + (old / OLD_WIDTH + 0.5)*PITCH)
				if furnished and Station.reserved(p,mapped):
					continue
				# Exclude whole courtyards before apportioning IDs. The ordinary
				# grid remains exact for existing rooms, including the legacy saves.
				var edge := floor_area.bank_distance(p) if custom_outline else Plan.wall_distance(p)
				if custom_outline and edge<=Station.BOOTH_MARGIN:
					continue
				# For a new recipe, cut the skirt before assigning IDs. No displaced
				# stack has to cross a moat, closed shutter or a narrow causeway.
				if mapped:
					if Access.blocked(map_stage,true,p,true,true):
						continue
					if Plan.Surface.touches_box(boxes,p,0.0):
						continue
					edge = Plan.Surface.ceiling_near(boxes,faces,p,edge)
					var clearance := minf(edge,Station.fringe_distance(p))
					if (c!=key_cell and Access.gap_at(p,phase,c,seed_value,clearance)) or paths.stance(p)<0:
						continue
				# A hall with its own strikes may also shape its own hills.
				if _shaper:
					weights[c-from] = _shaper.relief(p,edge)
					continue
				if encore >= 0:
					var bank := _encore_weight(p,phase,edge)
					weights[c-from] = _relief_weight(p,bank,phase,scale,edge) if towers else bank
					if _leveller:
						weights[c-from] *= _leveller.level(p,key_site)
					continue
				var x := p.x + 0.48 * sin(p.y * 1.6 + phase)
				var z := p.y + 0.32 * sin(p.x * 1.04 - phase)
				var wide := lerpf(3.3, 6.2, scale)
				var forward := lerpf(3.1, 4.8, scale)
				# A broken crest meanders from the front of the venue towards the opposite corner.
				var a := Vector2((x + 2.8 + cos(phase)) / wide, (z - 2.46) / forward)
				var b := Vector2((x - 2.62 + 1.18 * sin(phase)) / wide, (z + 0.40) / forward)
				var d := Vector2((x + 1.43 - sin(phase)) / (wide + 1.50), (z + 4.32) / forward)
				var h := maxf(0.0, 1.0 - minf(a.length_squared(), minf(b.length_squared(), d.length_squared())))
				h *= smoothstep(0.05, 1.22, minf(9.6 - absf(p.x), 7.2 - absf(p.y + 0.8)))
				h *= 0.92 + 0.06 * sin(2.18*x + phase)*cos(1.7*z) + 0.02 * sin(6.1*z + 3.7*x)
				if layout == VERSION:
					# Interlocking windrows spread out to the walls as the contracts
					# escalate. Leave a low bed underfoot at entry and on the perimeter.
					var rim := smoothstep(0.41, 2.15, edge)
					var entry := smoothstep(0.58, 1.85, p.distance_to(Vector2(0,8)))
					var wave := sin(0.63*x + 0.44*z + phase + 0.7*sin(z*1.3))
					var rollers := 0.65 + 0.19*wave + 0.11*cos(1.06*z - 0.43*x) + 0.06*sin(2.7*x + z*1.7)
					var shoulder := exp(-0.24*x*x - 0.52*(z-5.46)*(z-5.46))
					var banks := maxf(h, maxf(0.68*shoulder, (0.075+0.91*scale*scale)*rollers))
					var scatter := 0.5 + 0.5*sin(3.8*x+z)*cos(2.7*z+phase)
					h = lerpf(0.067,0.035,scale)*(0.91+0.18*scatter) + banks * rim * entry
				weights[c-from] = _relief_weight(p,h,phase,scale,edge) if towers else h
	_bands[band] = [spots,weights]

# Optional source of pristine columns after recipe selection, before any
# saved counts or access adjustments. Each field owns its arrays and queue.
static var basis_store: RefCounted

func setup(amount: int, recipe_seed: int, saved: Dictionary = {}, furnish := false, use_towers := false,
		use_fringe := false, new_map := false) -> bool:
	if not _configure(amount, recipe_seed, saved, furnish, use_towers, use_fringe, new_map):
		return false
	_candidates.resize(cell_count)
	var mapped := fringe_recipe==MAP_FRINGE
	var key_site: Vector2 = Plan.GUEST_KEYS[floor_area.hall] if mapped else Vector2.ZERO
	# The Foundry keeps its shape even when nothing is held back for a pour.
	_shaper = recipe if recipe else Deliveries.of(Plan.FOUNDRY) if encore == 0 and mapped else null
	if _shaper and not _shaper.has_method("relief"):
		_shaper = null
	_leveller = recipe if recipe and recipe.has_method("level") else null
	if _shaper:
		# A recipe may keep a table. A point far outside only makes it, here on
		# one thread; afterwards each thread writes nothing but its own cells.
		_shaper.relief(Vector2(9999,9999),0.0)
	if basis_store and basis_store.restore(self):
		_prepare_order()
	else:
		if not _generate_basis(key_site):
			return false
		if basis_store:
			basis_store.publish(self)
	live_count = total
	return saved.is_empty() or _restore_columns(saved,mapped)

func _generate_basis(key_site: Vector2) -> bool:
	first.resize(cell_count + 1)
	remaining.resize(cell_count)
	_weigh_floor(key_site)
	# In the order of the cells: every save relies on the exact float sum.
	var sum := 0.0
	for w in _weight:
		sum += w
	if sum<=0.0:
		return false
	var tall := 1.0
	if fringe_recipe==HEAP_FRINGE:
		tall = _heap()
		sum = 0.0
		for c in cell_count:
			sum += _weight[c]
	var acc := 0.0
	var peak := 0
	for c in cell_count:
		acc += _weight[c]
		first[c+1] = roundi(total * acc / sum)
		remaining[c] = first[c+1] - first[c]
		peak = maxi(peak, remaining[c])
	if layout==VERSION and peak>65535:
		return false
	var crest := 2.78 if encore >= 0 else lerpf(2.14, 2.78, clampf(log(float(total) / 1000000.0) / log(100.0), 0, 1))
	if _shaper and _shaper.has_method("crest"):
		crest = _shaper.crest()
	rise = (_crest(total)*tall if towers and not (_shaper and _shaper.has_method("crest")) else crest) / peak
	_hold_back(key_site)
	return true

func _restore_columns(saved: Dictionary, mapped: bool) -> bool:
	var raw := _saved_columns(saved)
	if raw.is_empty():
		return false
	var restored := 0
	if layout == VERSION:
		for c in cell_count:
			var count := raw.decode_u16(c*2)
			if count > remaining[c]:
				return mapped and _adopt(raw,saved)
			remaining[c] = count
			restored += count
	else:
		for c in cell_count:
			var old := _old_index(c)
			if old < 0:
				continue
			var count := raw.decode_u32(old*4)
			if count > remaining[c]:
				return false
			remaining[c] = count
			restored += count
	if restored + held_count != saved.get("live"):
		return mapped and saved.has("waves") and _adopt(raw,saved)
	live_count = restored + held_count
	return true

# Raise one round hill over the finished recipe. Returns how much higher than
# the old crest it stands, so every other bank keeps its height in metres.
func _heap() -> float:
	var before := 0.0
	var after := 0.0
	for c in cell_count:
		var w := _weight[c]
		if w <= 0.0:
			continue
		before = maxf(before,w)
		var d := centers[c].distance_to(HEAP)/HEAP_REACH
		if d < 1.0:
			var slope := 1.0-d
			w = maxf(w,HEAP_WEIGHT*slope*(2.0-slope)*(0.97+0.03*sin(5.1*centers[c].x+3.3*centers[c].y)))
			_weight[c] = w
		after = maxf(after,w)
	return after/before

# The hall was laid out differently when this save was made: a sign moved, a
# pile got lower, a delivery grew. Keep the count of pieces, not their exact
# places. What no longer fits goes to the next pile in the row, and to bare
# floor only when every pile is full.
func _adopt(raw: PackedByteArray, saved: Dictionary) -> bool:
	var live := int(saved.get("live",-1))
	var lying := 0
	for c in cell_count:
		lying += raw.decode_u16(c*2)
	var coming := live-lying
	if live > total or coming < 0 or (coming > 0 and not saved.has("waves")):
		return false
	if coming != held_count:
		# The worker still reads these columns.
		_join_order()
		released = waves
		for part in _held:
			part.clear()
		held_count = 0
	var surplus := live-held_count
	var room := PackedInt32Array()
	room.resize(cell_count)
	for c in cell_count:
		var cap := first[c+1]-first[c]
		for part in _held:
			if not part.is_empty():
				cap -= part[c]
		var n := mini(raw.decode_u16(c*2),cap)
		remaining[c] = n
		room[c] = cap-n
		surplus -= n
	for bare in [false,true]:
		# Places nearest in the row first: forward, then back.
		var owed := 0
		for turn in 2:
			for i in cell_count:
				if surplus <= 0:
					break
				var c := i if turn == 0 else cell_count-1-i
				if not bare and turn == 0:
					# Only what was cut from the columns passed so far.
					owed += maxi(0,raw.decode_u16(c*2)-remaining[c])
				var n := mini(room[c],surplus if bare or turn == 1 else mini(owed,surplus))
				if n <= 0 or (remaining[c] == 0 and not bare):
					continue
				remaining[c] += n
				room[c] -= n
				surplus -= n
				owed -= n
	live_count = live
	return surplus == 0

# Take every coming delivery off the floor. A saved room has already had the
# first ones, so only the rest is held back.
func _hold_back(key_site: Vector2) -> void:
	_held.clear()
	held_count = 0
	if waves == 0:
		return
	var count := ceili(float(rows)/BAND_ROWS)
	_bands.resize(count)
	if parallel and _hands() > 1:
		var task := WorkerThreadPool.add_group_task(_hold_band.bind(key_site),count,_hands(),true,"Held paper")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for band in count:
			_hold_band(band,key_site)
	for wave in waves:
		var part := PackedInt32Array()
		if wave >= released:
			for band in _bands:
				part.append_array(band[2+wave])
		_held.append(part)
	remaining.clear()
	for band in _bands:
		held_count += band[0]
		remaining.append_array(band[1])
	_bands.clear()
	_prepare_order()

func _hold_band(band: int, key_site: Vector2) -> void:
	var from := band*BAND_ROWS*cols
	var end := mini(from+BAND_ROWS*cols,cell_count)
	var lying := remaining.slice(from,end)
	var result := [0,lying]
	var kept := 0
	var tidy := recipe.has_method("bare")
	for wave in waves:
		var part := PackedInt32Array()
		if wave >= released:
			part.resize(end-from)
			for c in range(from,end):
				var full := first[c+1]-first[c]
				if full == 0 or centers[c].distance_squared_to(key_site) < 1.44:
					continue
				var n := floori(full*clampf(recipe.share(wave,centers[c]),0.0,1.0))
				if tidy and wave == waves-1 and recipe.bare(centers[c]):
					# Counted from the recipe, so a reload comes to the same number.
					n = full
					for other in waves-1:
						n -= floori(full*clampf(recipe.share(other,centers[c]),0.0,1.0))
				n = clampi(n,0,lying[c-from])
				part[c-from] = n
				lying[c-from] -= n
				kept += n
		result.append(part)
	result[0] = kept
	result[1] = lying
	_bands[band] = result

## Pieces lying on the floor now, without those still to be delivered.
func floor_left() -> int:
	return live_count-held_count

## Start the next delivery. Its pieces then land through land().
func release_wave() -> bool:
	if released >= waves:
		return false
	land(2.0)
	_join_order()
	_landing = _order[0]
	_landing_front = _order[1]
	_landing_at = 0
	_landing_parts = _order[2]
	released += 1
	_prepare_order()
	return true

# Lining up 150,000 columns takes a fifth of a second. A worker does it long
# before the delivery starts. It only reads copies of its own.
var _order: Array = []
var _order_task := -1

func _prepare_order() -> void:
	_join_order()
	_order = []
	if released < waves:
		_order_task = WorkerThreadPool.add_task(_line_up.bind(recipe,released,_held[released],centers,_order),false,"Landing order")

func _join_order() -> void:
	if _order_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_order_task)
		_order_task = -1

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _order_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_order_task)

static func _line_up(plan: RefCounted, wave: int, part: PackedInt32Array, at: PackedVector2Array, result: Array) -> void:
	var keys := PackedInt64Array()
	# A recipe with rise() lands a column in portions, so its edge is a slope.
	var portions: int = plan.PORTIONS if plan.has_method("rise") else 1
	for c in part.size():
		if part[c] and portions > 1:
			for k in portions:
				keys.append((roundi(clampf(plan.rise(wave,at[c],k),0.0,1.0)*16777216.0) << 20) | c)
		elif part[c]:
			keys.append((roundi(clampf(plan.front(wave,at[c]),0.0,1.0)*16777216.0) << 20) | c)
	keys.sort()
	var cells := PackedInt32Array()
	var fronts := PackedFloat32Array()
	cells.resize(keys.size())
	fronts.resize(keys.size())
	for i in keys.size():
		cells[i] = keys[i] & (MAX_CELLS-1)
		fronts[i] = (keys[i] >> 20)/16777216.0
	var parts := PackedByteArray()
	parts.resize(keys.size())
	parts.fill(1)
	if portions > 1:
		var seen := PackedByteArray()
		seen.resize(part.size())
		for i in cells.size():
			parts[i] = portions-seen[cells[i]]
			seen[cells[i]] += 1
	result.append(cells)
	result.append(fronts)
	result.append(parts)

## Land every column whose turn has come by t (0 to 1). Returns them.
func land(t: float) -> PackedInt32Array:
	var from := _landing_at
	if from >= _landing.size():
		return PackedInt32Array()
	var part := _held[released-1]
	var coat := finishes!=null and finishes.renews
	while _landing_at < _landing.size() and (_landing_front[_landing_at] <= t or t >= 1.0):
		var c := _landing[_landing_at]
		var n := ceili(float(part[c])/_landing_parts[_landing_at])
		remaining[c] += n
		if coat and n:
			finishes.tags[c] = finishes.sample(centers[c],released)
		held_count -= n
		part[c] -= n
		_landing_at += 1
	_held[released-1] = part
	return _landing.slice(from,_landing_at)

## Put everything still held back on the floor at once.
func land_all() -> void:
	while release_wave():
		land(2.0)

func landing() -> bool:
	return _landing_at < _landing.size()

# Keep one unfinished sweep only once the eye has stayed put. A landing
# can refill an earlier column, and slides can do so without changing any
# counter. Compare the packed arrays themselves before trusting the cursor.
var _gather_here := Vector2.INF
var _gather_open := -INF
var _gather_order := PackedVector2Array()
var _gather_at := 0
var _gather_depth := PackedInt32Array()
var _gather_centers := PackedVector2Array()

## The last scraps come in from anywhere. Takes up to limit pieces, starting
## with the columns nearest the eye.
func gather(eye: Vector3, limit: int) -> int:
	taken.clear()
	dirty_prefix = 0
	if limit <= 0:
		return 0
	var here := Vector2(eye.x,eye.z)
	var stationary := here == _gather_here and open_min_z == _gather_open
	var reuse := stationary and not _gather_order.is_empty() \
			and remaining == _gather_depth and centers == _gather_centers
	if not reuse:
		_gather_here = here
		_gather_open = open_min_z
		_gather_at = 0
		_gather_order = PackedVector2Array()
		# Keep the exact Vector2 ordering, including the cell index at ties.
		for c in cell_count:
			if remaining[c] and centers[c].y >= open_min_z:
				_gather_order.append(Vector2(centers[c].distance_squared_to(here),c))
		_gather_order.sort()
	# Release the old snapshot before writing to the live counts.
	_gather_depth = PackedInt32Array()
	var budget := limit
	var end := _gather_order.size()
	var cursor := end
	for i in range(_gather_at,end):
		var c := int(_gather_order[i].y)
		var depth := remaining[c]
		var n := mini(depth,budget)
		remaining[c] = depth-n
		taken.append(c)
		taken.append(first[c]+depth-n)
		taken.append(n)
		budget -= n
		if budget == 0:
			# A partial column is still the nearest on the next visit.
			cursor = i+1 if n == depth else i
			break
	if stationary and cursor < end:
		_gather_at = cursor
		_gather_depth = remaining.duplicate()
		if not reuse:
			_gather_centers = centers.duplicate()
	else:
		_gather_order = PackedVector2Array()
		_gather_centers = PackedVector2Array()
	var result := limit-budget
	if result:
		live_count -= result
		last_eye = eye
		var p := centers[taken[0]]
		last_hit = Vector3(p.x,0.05,p.y)
		last_take = result
		pulse += 1
	return result

## Take all that lies in these columns, without a brush. Returns the pieces.
func lift(columns: PackedInt32Array) -> int:
	var sum := 0
	for c in columns:
		sum += remaining[c]
		remaining[c] = 0
	live_count -= sum
	return sum

## Every depth as two bytes, low byte first. setup() allows no more than 65535.
## Read as pictures, the four bytes of a number are red to alpha and the two
## that count are red and green, so the engine drops the rest in one go. Cell
## by cell this took up to 25 ms, in the middle of play.
func _pack_columns(depth: PackedInt32Array) -> PackedByteArray:
	var wide := Image.create_from_data(cols,rows,false,Image.FORMAT_RGBA8,depth.to_byte_array())
	wide.convert(Image.FORMAT_RG8)
	return wide.get_data()

func snapshot() -> Dictionary:
	var raw := PackedByteArray()
	if layout == 1:
		raw.resize(OLD_WIDTH*OLD_DEPTH*4)
		for c in cell_count:
			var old := _old_index(c)
			if old >= 0:
				raw.encode_u32(old*4,remaining[c])
	else:
		var depth := remaining
		# Paper in the air is saved as landed. It is never lost or repeated.
		if _landing_at < _landing.size():
			depth = remaining.duplicate() # A plain assignment would share the live floor.
			var falling: PackedInt32Array = _held[released-1]
			for c in _landing.slice(_landing_at):
				# Set, not added: a column that lands in portions is listed for each.
				depth[c] = remaining[c]+falling[c]
		raw = _pack_columns(depth)
	var state := {"version": layout, "seed": seed_value, "total": total, "live": live_count,
		"columns": Marshalls.raw_to_base64(raw)}
	if towers:
		state.relief = RELIEF
	if fringe:
		state.fringe = fringe_recipe
	if fringe_recipe==MAP_FRINGE:
		state.map = Plan.Identity.HALLS[floor_area.hall]
	if encore >= 0:
		state.encore = encore
	if waves:
		state.waves = [WAVES_VERSION,released]
	if furnished:
		state.furnished = true
		state.lost_key = lost_key
	return state

static func _old_index(c: int) -> int:
	var x := c % WIDTH - OLD_COL
	var z := c / WIDTH - OLD_ROW
	return z*OLD_WIDTH+x if x >= 0 and x < OLD_WIDTH and z >= 0 and z < OLD_DEPTH else -1

static func center(c: int) -> Vector2:
	return Vector2(MIN_X + (c % WIDTH + 0.5)*PITCH, MIN_Z + (c / WIDTH + 0.5)*PITCH)

static func cell_at(x: float, z: float) -> int:
	var col := floori((x-MIN_X)/PITCH)
	var row := floori((z-MIN_Z)/PITCH)
	return row*WIDTH+col if col >= 0 and col < WIDTH and row >= 0 and row < DEPTH else -1

func _fit_grid() -> bool:
	var bounds := floor_area.floor_bounds
	if floor_area.outline.size()<3 or not bounds.has_area() or not bounds.is_finite():
		return false
	# Integers in tenths prevent a new wing from changing alignment at
	# a gate. Never read dimensions, bounds or allocation sizes from a save.
	var left := mini(-120,floori(bounds.position.x*10.0))
	var top := mini(-100,floori(bounds.position.y*10.0))
	cols = ceili(float(maxi(120,ceili(bounds.end.x*10.0))-left)/TILE_SPAN)*TILE_SPAN
	rows = ceili(float(maxi(100,ceili(bounds.end.y*10.0))-top)/TILE_SPAN)*TILE_SPAN
	cell_count = cols*rows
	min_x = left/10.0
	min_z = top/10.0
	open_min_z = min_z
	return cell_count<=MAX_CELLS

func cell_center(index: int) -> Vector2:
	return Vector2(min_x+(index%cols+0.5)*PITCH,min_z+(index/cols+0.5)*PITCH)

func paint_finishes(venue: int) -> void:
	finishes = Finish.new(venue,seed_value)
	var key: Vector2 = Plan.GUEST_KEYS[floor_area.hall] if waves else Vector2.INF
	finishes.paint(centers,first,_hands() if parallel else 1,released,recipe,key)

func finish_at(hit: Vector3) -> int:
	if finishes == null or not hit.is_finite():
		return Finish.PLAIN
	var c := column_at(hit.x,hit.z)
	return finishes.tags[c] if c>=0 and remaining[c]>0 else Finish.PLAIN

func grid_at(x: float, z: float) -> int:
	var col := floori((x-min_x)/PITCH)
	var row := floori((z-min_z)/PITCH)
	return row*cols+col if col>=0 and col<cols and row>=0 and row<rows else -1

# Run after setup and before building the room meshes. Only the in-game
# campaign binds furniture: bare benchmarks retain their original grid.
func protect_floor(stage:int) -> void:
	if access:
		return
	access=Access.new()
	access.floor_area = floor_area
	access.arrange(stage,furnished,centers,first,cols,PITCH,fringe,seed_value,fringe_recipe>=FRINGE)
	links=access.links

func visible_column(slot:int) -> int:
	if slot < 0 or not access:
		return slot
	var link:=links[slot]
	if link < 0:
		return -1
	# A lounge host was empty in the original recipe. After collection it
	# still denotes a spent tile for a brush that straddles live neighbours.
	return link-1 if link>0 and (remaining[link-1]>remaining[slot] or first[slot]==first[slot+1]) else slot

# Only the outer X cell can lie past the old grid. Test its physical
# 10 cm footprint so neither the old tile nor the gap can trigger it.
func physical_cell(x: float, z: float) -> int:
	if fringe_recipe in [FRINGE,HEAP_FRINGE] and access and absf(x)>=11.90:
		var c := grid_at(11.95*signf(x),z)
		if c<0 or links[c]<0 or absf(centers[c].x-x)>PITCH*0.5:
			return -1
		return c
	return grid_at(x,z)

func column_at(x:float,z:float) -> int:
	return visible_column(physical_cell(x,z))

func height(point: Vector2) -> float:
	var c := column_at(point.x, point.y)
	return remaining[c] * rise if c >= 0 else 0.0

# Sweep a rounded footprint over the live columns. The outer apron starts
# lifting us before the edge of a steep cut reaches the camera or nozzle.
# Let shoes sink into the thin carpet, including the station approach.
func footing(pos: Vector2) -> float:
	var radius := 0.92
	var left := maxi(0, floori((pos.x-radius-min_x)/PITCH))
	var right := mini(cols-1, floori((pos.x+radius-min_x)/PITCH))
	var start := maxi(0, floori((pos.y-radius-min_z)/PITCH))
	var stop := mini(rows-1, floori((pos.y+radius-min_z)/PITCH))
	var support := 0.0
	for row in range(start, stop+1):
		for c in range(row*cols+left,row*cols+right+1):
			var n:=remaining[c]
			if access and links[c]!=0:
				n=0 if links[c]<0 else maxi(n,remaining[links[c]-1])
			var top := n * rise - PASS_HEIGHT
			if top <= support:
				continue
			var distance := centers[c].distance_to(pos)
			support = maxf(support,top*(1.0-smoothstep(0.17,radius,distance)))
	return support

func can_walk(pos: Vector2, radius: float = 0.28) -> bool:
	var left := maxi(0, floori((pos.x-radius-min_x)/PITCH))
	var right := mini(cols-1, floori((pos.x+radius-min_x)/PITCH))
	var start := maxi(0, floori((pos.y-radius-min_z)/PITCH))
	var stop := mini(rows-1, floori((pos.y+radius-min_z)/PITCH))
	for row in range(start, stop+1):
		for x in range(left, right+1):
			var c := visible_column(row*cols+x)
			if c<0 or remaining[c]*rise <= PASS_HEIGHT:
				continue
			var gap := ((centers[c] - pos).abs() - Vector2.ONE * (PITCH*0.5)).max(Vector2.ZERO)
			if gap.length_squared() <= radius*radius:
				return false
	return true

func nearest(pos: Vector3) -> Vector3:
	var best := INF
	var result := Vector3.INF
	if not live_count:
		return result
	# Process the closest rows first. An exact lower bound in the XZ plane
	# rejects strips too far away to improve the nearest 3D point.
	var row0 := clampi(floori((pos.z - min_z) / PITCH), 0, rows-1)
	var first_row := roundi((open_min_z - min_z) / PITCH)
	var chosen := cell_count
	for i in 2*rows:
		var row := row0 + (i/2 if i % 2 == 0 else -(i+1)/2)
		if row < first_row or row >= rows:
			continue
		var dz := cell_center(row*cols).y - pos.z
		var reach2 := best + 0.0001 - dz*dz
		if reach2 < 0.0:
			continue
		var x0 := 0
		var x1 := cols - 1
		if is_finite(reach2):
			var dx := sqrt(reach2)
			x0 = maxi(0,floori((pos.x-dx-min_x)/PITCH))
			x1 = mini(cols-1,floori((pos.x+dx-min_x)/PITCH))
		for slot in range(row*cols+x0,row*cols+x1+1):
			var c := visible_column(slot) if access and links[slot]!=0 else slot
			if c<0 or remaining[c] == 0:
				continue
			var p := centers[c]
			var target := Vector3(p.x, minf(pos.y, remaining[c]*rise), p.y)
			var distance := pos.distance_squared_to(target)
			if distance < best or (distance == best and c < chosen):
				result = target
				best = distance
				chosen = c
	return result

func obstructed(origin: Vector3, target: Vector3) -> bool:
	if floor_area and not floor_area.clear_sight(origin,target):
		return true
	return sight_box.has_area() and (sight_base.intersects_segment(origin,target) != null
		or sight_crown.intersects_segment(origin,target) != null)

func _behind(eye: Vector3, c: int, guard_roller := false) -> bool:
	var p := centers[c]
	if guard_roller and furnished and _over_reservation(Vector2(eye.x,eye.z),p):
		return true
	return obstructed(eye,Vector3(p.x,remaining[c]*rise,p.y))

# Only inspect columns when the envelope back to the eye could touch
# a fixture, the raised press, or a cut-out in the room.
func _crosses(eye: Vector3, target: Vector2, radius: float, guard_roller := false) -> bool:
	# A rescued roller contact sits directly above its target. Check only
	# columns behind a fitting, keeping the near side of the disc usable.
	if guard_roller and furnished and _over_reservation(target-Vector2.ONE*radius,target+Vector2.ONE*radius):
		return true
	if not floor_area and not sight_box.has_area():
		return false
	var area := Rect2(target,Vector2.ZERO).grow(radius).expand(Vector2(eye.x,eye.z))
	return (sight_box.has_area() and area.intersects(sight_box,true)) or (floor_area!=null and floor_area.near_obstacle(area))

# The Q band selector must count the same visible tops as the final pull.
# Snapshot only for a shot that can overlap an obstacle. Include legacy columns.
func pressure_depth(eye: Vector3, target: Vector2, radius: float, guard_roller := false) -> PackedInt32Array:
	var depth := remaining
	if _crosses(eye,target,radius,guard_roller):
		depth = remaining.duplicate()
		var scan := radius + (access.padding(target,radius) if access else 0.0)
		var x0 := maxi(0,floori((target.x-scan-min_x)/PITCH))
		var x1 := mini(cols-1,floori((target.x+scan-min_x)/PITCH))
		var z0 := maxi(0,floori((target.y-scan-min_z)/PITCH))
		var z1 := mini(rows-1,floori((target.y+scan-min_z)/PITCH))
		for z in range(z0,z1+1):
			for c in range(z*cols+x0,z*cols+x1+1):
				if depth[c] and centers[c].distance_squared_to(target)<radius*radius and _behind(eye,c,guard_roller):
					depth[c] = 0
	return depth

func aim(eye: Vector3, direction: Vector3, reach: float = 4.0, catch_air := false) -> Vector3:
	if live_count <= 0 or direction.is_zero_approx() or reach <= 0:
		return Vector3.INF
	var ray := direction.normalized()
	# Short samples along the sightline. Clamp to the floor on the last step
	# so a single sheet thinner than the step is still addressable from above.
	var end := minf(reach, -eye.y/ray.y) if ray.y < 0.0 else reach
	var n := maxi(1, ceili(end / 0.033))
	var loft := catch_air and finishes!=null and finishes.loft_time>0.0
	for k in n+1:
		var p := eye + ray * (end * k / n)
		if open_min_z > min_z and p.z < open_min_z:
			return Vector3.INF
		var c := physical_cell(p.x,p.z)
		if c>=0 and access and links[c]!=0:
			c=visible_column(c)
		if c<0 or remaining[c]<=0:
			continue
		var above := p.y-remaining[c]*rise
		if above>0.003:
			if not loft or above>0.58 or not Finish.airborne(finishes.tags[c]):
				continue
			var lift := finishes.lift(finishes.tags[c],first[c]+remaining[c]-1,seed_value,centers[c])
			if lift<=0.0 or absf(above-lift)>0.052:
				continue
		if (floor_area or sight_box.has_area()) and (obstructed(eye,p) or _behind(eye,c)):
			return Vector3.INF
		return Vector3(p.x, maxf(0.0, p.y), p.z)
	return Vector3.INF

# A missed primary may still straddle paper. Keep the original ray and floor
# centre: this never redirects the nozzle towards a nearby column. A brush
# may start on spent paper only, not a void in the recipe or reserved floor.
func _spent_floor(eye: Vector3, direction: Vector3, reach: float) -> Vector3:
	if live_count<=0 or eye.y<=0 or direction.y>=0 or reach<=0 or eye.z<open_min_z:
		return Vector3.INF
	var hit := eye + direction * (-eye.y / direction.y)
	hit.y = 0.0
	if not hit.is_finite() or eye.distance_squared_to(hit)>reach*reach or hit.z<open_min_z:
		return Vector3.INF
	var c := column_at(hit.x,hit.z)
	if c<0 or remaining[c]!=0 or first[c+1]==first[c]:
		return Vector3.INF
	if obstructed(eye,hit) or (furnished and _over_reservation(Vector2(eye.x,eye.z),Vector2(hit.x,hit.z),fringe)):
		return Vector3.INF
	return hit

# Conservative XZ envelope: project the station centre and both lounge
# axes onto it. Keep the catch on the near side of the furniture, even if
# a thin corner intersects the segment. Only used after a ray miss.
static func _over_reservation(a: Vector2, b: Vector2, fringe := false) -> bool:
	var low := a.min(b)
	var high := a.max(b)
	if Station.reserved(Vector2(clampf(0.0,low.x,high.x),high.y),fringe):
		return true
	var x := maxf(absf(low.x),absf(high.x))
	for z: float in Station.LOUNGES:
		if Station.reserved(Vector2(x,clampf(z,low.y,high.y)),fringe):
			return true
	return false

# Both entry points are for a failed centre ray only. The preview stops
# on the first eligible cell without touching any sweep state or buffers.
func floor_preview(eye: Vector3, direction: Vector3, radius: float, reach: float) -> Vector3:
	var hit := _spent_floor(eye,direction,reach)
	if not hit.is_finite() or radius<=0 or _take_disc(eye,hit,0,radius,false,reach)==0:
		return Vector3.INF
	return hit

func pull_floor(eye: Vector3, direction: Vector3, limit: int, radius: float, reach: float) -> int:
	taken.clear()
	dirty_prefix = 0
	if limit<=0 or radius<=0:
		return 0
	var hit := _spent_floor(eye,direction,reach)
	return _take_disc(eye,hit,limit,radius,false,reach) if hit.is_finite() else 0

func pull(eye: Vector3, direction: Vector3, limit: int, radius: float = 0.6, reach: float = 4.0,
		clear_core := false, guard_roller := false) -> int:
	taken.clear()
	dirty_prefix = 0
	if limit <= 0 or radius <= 0.0:
		return 0
	var hit := aim(eye, direction, reach)
	if not hit.is_finite():
		return 0
	return _take_disc(eye,hit,limit,radius,clear_core,0.0,guard_roller)

func _take_disc(eye: Vector3, hit: Vector3, limit: int, radius: float, clear_core: bool,
		floor_reach := 0.0, guard_roller := false, empty_rows := PackedInt32Array()) -> int:
	var target := Vector2(hit.x, hit.z)
	var scan := radius + (access.padding(target,radius) if access else 0.0)
	var x0 := maxi(0, floori((hit.x-scan-min_x)/PITCH))
	var x1 := mini(cols-1, floori((hit.x+scan-min_x)/PITCH))
	var z0 := maxi(roundi((open_min_z-min_z)/PITCH), floori((hit.z-scan-min_z)/PITCH))
	var z1 := mini(rows-1, floori((hit.z+scan-min_z)/PITCH))
	var sum := 0.0
	var count := 0
	var central := column_at(hit.x,hit.z)
	var area := radius*radius
	# Test one conservative box first. Cover the actual brush rather
	# than the padded search indices of displaced stacks. On open floor
	# all of the eye-to-cell and hit-to-cell envelopes are then clear.
	var origin := Vector2(eye.x,eye.z)
	var near_furniture := false
	if floor_reach>0.0 and furnished and x0<=x1 and z0<=z1:
		var low := origin.min(target-Vector2.ONE*radius)
		var high := origin.max(target+Vector2.ONE*radius)
		near_furniture = _over_reservation(low,high,fringe)
	# A mapped grid has no displaced sources. Leave one cell of slack on
	# each side for float32 positions and retain the exact boundary test.
	var regular := radius >= 0.5 and (not access or fringe_recipe == MAP_FRINGE)
	var caching := regular and floor_reach == 0.0 and not empty_rows.is_empty()
	var spans := PackedInt32Array()
	if caching:
		spans.resize(maxi(0, z1-z0+1)*2)
	for row in range(z0, z1+1):
		var offset := row*cols
		var begin := offset+x0
		var end := offset+x1+1
		if regular:
			var dz := centers[offset].y - target.y
			var half := sqrt(maxf(0.0, area-dz*dz))
			begin = maxi(begin, offset+floori((target.x-half-min_x)/PITCH)-1)
			end = mini(end, offset+floori((target.x+half-min_x)/PITCH)+2)
		var gap := end
		var stop := end
		if caching:
			# The inset lies strictly inside the disc, even at a tangent.
			if end-begin > 6:
				spans[2*(row-z0)] = begin+3
				spans[2*(row-z0)+1] = end-3
			if empty_rows[2*row+1] > begin and empty_rows[2*row] < end:
				gap = maxi(begin,empty_rows[2*row])
				stop = empty_rows[2*row+1]
		for part in (2 if stop < end else 1):
			for c in range(begin if part == 0 else stop, gap if part == 0 else end):
				if remaining[c] == 0:
					continue
				var d := centers[c].distance_squared_to(target)
				if c != central and d >= area:
					continue
				if floor_reach>0.0:
					# Whole column inside reach, from tile to crest. No new
					# access behind shutters or across reserved furniture.
					var p := centers[c]
					var depth := maxf(eye.y,remaining[c]*rise-eye.y)
					if p.y<open_min_z or origin.distance_squared_to(p)+depth*depth>floor_reach*floor_reach:
						continue
					if near_furniture and (_over_reservation(target,p,fringe) or _over_reservation(origin,p,fringe)):
						continue
					if limit==0:
						if (floor_area or sight_box.has_area()) and _behind(eye,c):
							continue
						return 1
				var weight := maxf(0.01, 1.0 - d/area)
				_weight[c] = weight
				sum += weight
				_candidates[count] = c
				count += 1
	# Compact before allocating shares, preserving the original ID order.
	if _crosses(eye,target,radius,guard_roller):
		var visible := 0
		var sight: Plan.Surface.BrushSight
		if count >= 32 and fringe_recipe == MAP_FRINGE and not guard_roller and not sight_box.has_area():
			# The central tile may still count when the radius is sub-cell.
			sight = floor_area.brush_sight(eye, target, radius + PITCH)
		sum = 0.0
		for i in count:
			var c := _candidates[i]
			var clear := sight.clear(centers[c],remaining[c]*rise) if sight else not _behind(eye,c,guard_roller)
			if clear:
				_candidates[visible] = c
				visible += 1
				sum += _weight[c]
			elif caching:
				# A blocked stack invalidates only its own row.
				var k := 2 * (c / cols - z0)
				spans[k] = 0
				spans[k+1] = 0
		count = visible
	var budget := limit
	var written := taken.size()
	var initial := written
	# Keep all prior hops and reserve at most one triple per candidate
	# per pass. No growth or copying in the per-column emit loop.
	if count > 0 and budget > 0:
		taken.resize(written + 3*mini(count,budget))
	if clear_core and count > 0:
		# A gallery charge cuts to tile before the remaining pressure fans
		# out. Twenty bits retain the cell tie-break on the larger maps.
		var order := PackedInt64Array()
		order.resize(count)
		for i in count:
			var c := _candidates[i]
			order[i] = (roundi(centers[c].distance_squared_to(target)*1000000.0) << 20) | c
		order.sort()
		var core := limit * 7 / 10
		for key in order:
			var c := key & (MAX_CELLS-1)
			var depth := remaining[c]
			if depth > core:
				break
			taken[written] = c
			taken[written+1] = first[c]
			taken[written+2] = depth
			written += 3
			remaining[c] = 0
			core -= depth
			budget -= depth
		# Retain original brush order for the fringe. Never submit a
		# cleared column twice or charge the inventory for it again.
		var left := 0
		sum = 0.0
		for i in count:
			var c := _candidates[i]
			if remaining[c] > 0:
				_candidates[left] = c
				sum += _weight[c]
				left += 1
		count = left
	# Weighted water filling. Recycle unused shares if the brush straddles
	# cleared cells, avoiding any per-piece loop even on industrial pickups.
	while count > 0 and budget > 0:
		var allotment := budget
		var cumulative := 0.0
		var allocated := 0
		var left := 0
		var next_sum := 0.0
		for i in count:
			var c := _candidates[i]
			var weight := _weight[c]
			cumulative += weight
			var target_count := allotment if i+1 == count else roundi(allotment * cumulative / sum)
			var depth := remaining[c]
			var n := mini(depth, target_count - allocated)
			allocated = target_count
			if n > 0:
				depth -= n
				remaining[c] = depth
				budget -= n
				taken[written] = c
				taken[written+1] = first[c] + depth
				taken[written+2] = n
				written += 3
			# Compact in place behind the read cursor. Sum the stored
			# float32 weights in the original order for the next round.
			if depth > 0:
				_candidates[left] = c
				next_sum += weight
				left += 1
		if budget == 0:
			break
		if allotment == limit and not clear_core and initial == 0 and written == 3 * count:
			dirty_prefix = written
		sum = next_sum
		count = left
		if count:
			taken.resize(written + 3*mini(count,budget))
	if written != taken.size():
		taken.resize(written)
	# Unspent pressure proves every visible column was emptied. Only reuse
	# spans inside this cast, and never carry them across hidden columns.
	if caching and budget > 0:
		for row in range(z0,z1+1):
			var begin := spans[2*(row-z0)]
			var end := spans[2*(row-z0)+1]
			if begin == end:
				continue
			if begin <= empty_rows[2*row+1] and end >= empty_rows[2*row]:
				begin = mini(begin,empty_rows[2*row])
				end = maxi(end,empty_rows[2*row+1])
			empty_rows[2*row] = begin
			empty_rows[2*row+1] = end
	var result := limit - budget
	live_count -= result
	if result:
		last_eye = eye
		last_hit = hit
		last_take = result
		pulse += 1
	return result
