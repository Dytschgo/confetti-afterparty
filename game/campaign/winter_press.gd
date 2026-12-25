extends Node3D
## Winter Garden. The player can cross a buried press and can leave it alone.
## The owning room saves snapshot() next to this field, never across contracts.
## Collection mode turns the press into a glasshouse juice bar: both glasses
## are poured and waiting the moment the brass floor is clear, with no root
## grind. The snapshot schema is shared, so legacy saves restore unchanged.
##
## In a live collection room (a hall with a journey) there is no counter: the
## garden has its own works there, four springs and a juice press that stands in
## the paper from the start (maps/winter/works.gd). This node keeps their place
## in the save. The fixture juice bar (no hall) and the legacy press are unchanged.
const Works = preload("res://game/scale/maps/winter/works.gd")
const Boost = preload("res://game/scale/activities/activity_boost.gd")
const Field = preload("res://game/scale/field.gd")
const BOX := Field.Plan.GARDEN_COUNTER
const MAT := Vector2(-3.1, 2.2)
const ROOTS := [Vector2(-6, -4.5), Vector2(5.8, 2)]
const JARS := [Vector2(-3.88, 0.90), Vector2(-2.32, 0.90)]
const LABELS := ["Leaf", "Citrus"]
const DOSES := 12
const LIFT_TIME := 1.35
const FLOOR := 0.009
const TEAL := "115052"
const BRASS := "e4ab58"
const CREAM := "fff3ce"
const RUBY := "ec7966"
const INK := "102c39"
const JUICE := ["71e7a2", "ffab35"]
const GLASS := "afe5df"
const NAMES := ["Leaf", "Fruit"]
const BOOSTS := ["+0.6 m reach", "+50% strength"]
const HINT_REACH := 1.0
const TONICS := ["+0.8 m reach & wider sweep", "+60% speed & pull"]
const INFUSE_TIME := 1.15

var _field: Field
var opened := false
var ready_mask := 0
var spent_mask := 0
var active_jar := -1
var pulls_left := 0
var _raised_before := false
var _clean := false
var _low := false
var _age := 0.0
var _lift := 0.0
var _stroke := 0.0
var _pad := PackedInt32Array()
var _feed: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
var _total := [0, 0]
var _fill := [0.0, 0.0]
var _counter: Node3D
var _petals: Node3D
var _dial: Node3D
var _broom: Node3D
var _shutters: Array[Node3D] = []
var _gauges: Array[Node3D] = []
var _taps: Array[Node3D] = []
var _flow: Array[Node3D] = []
## Collection juice bar only. Absent in legacy rooms.
var collection := false
var _pad_left := 0
var _glasses: Array[Node3D] = []
var _cards: Array[Label3D] = []
var _card_text := ["", ""]
var _hall
var _boost: Boost
var _press_head: Node3D
var _infusion: Array[Node3D] = []
var _infusion_left := 0.0
var _chime: AudioStreamPlayer
var _tones: Array[AudioStreamWAV] = []

var _juice := false
## Bottles drunk in saves from before the works. Kept so they open unchanged.
var juice_mask := 0
var _saved_works: Variant = null
var works: Works

func setup(field: Field, low: bool, saved: Dictionary = {}, collection_mode := false, steps := false) -> bool:
	if _counter != null or _field != null or field.centers.size() != field.cell_count or field.total != 3000000:
		return false
	_low = low
	collection = collection_mode
	if collection:
		_bind_hall()
	_juice = collection and _hall != null
	_index(field, _pad, _feed, _total)
	refresh(field)
	if not saved.is_empty() and not _restore(saved):
		return false
	for i in 2:
		_fill[i] = _level(i)
	_field = field
	if _juice:
		works = Works.new()
		add_child(works)
		works.setup(_hall,field,low,_reduced_motion(),_saved_works,steps)
		return true
	_build()
	_pose()
	_sync_tonic()
	return true

static func _index(field: Field, pad: PackedInt32Array, feed: Array[PackedInt32Array], total: Array) -> void:
	pad.clear()
	for i in 2:
		feed[i].clear()
		total[i] = 0
	for c in field.centers.size():
		var p := field.centers[c]
		if BOX.has_point(p) or p.distance_squared_to(MAT) <= 0.75 * 0.75:
			pad.append(c)
		for i in 2:
			if p.distance_squared_to(ROOTS[i]) <= 1.1 * 1.1:
				feed[i].append(c)
				total[i] += field.first[c + 1] - field.first[c]


static func _clear(field: Field, pad: PackedInt32Array) -> bool:
	for c in pad:
		if field.remaining[c] > 0:
			return false
	return true


static func _ready_jars(field: Field, feed: Array[PackedInt32Array], total: Array) -> int:
	var mask := 0
	for i in 2:
		var left := 0
		for c in feed[i]:
			left += field.remaining[c]
		if total[i] > 0 and left * 5 <= total[i]:
			mask |= 1 << i
	return mask


# Collection pours both glasses as soon as the bar can be exposed. The legacy
# press still waits for each root feed to fall to its final fifth.
static func _ready_for(field: Field, feed: Array[PackedInt32Array], total: Array, clear: bool, collection_mode: bool) -> int:
	if collection_mode:
		return 3 if clear else 0
	return _ready_jars(field, feed, total)


# Remaining counts are authoritative even when a column is below shoe height.
func refresh(field: Field) -> void:
	_clean = _clear(field, _pad)
	ready_mask = _ready_for(field, _feed, _total, _clean, collection)
	if collection:
		_pad_left = 0
		for c in _pad:
			_pad_left += field.remaining[c]


func snapshot() -> Dictionary:
	var data := {"opened":_raised_before, "spent_mask":spent_mask,
		"active_jar":active_jar, "pulls_left":pulls_left}
	if _juice:
		# The old bar has no part here. Its counters stay at rest.
		data.merge({"opened":false,"spent_mask":0,"active_jar":-1,"pulls_left":0,"juices":juice_mask},true)
		data.works = works.snapshot() if works else _saved_works
	return data


## Validate a present key before accepting a generation, without constructing
## the press, playing its lift, or consuming or granting any pulls.
## Collection rooms pass collection_mode. Every legacy-valid snapshot stays
## valid there, because legacy readiness is always a subset of both jars.
# For a verified empty Collection floor the pad is clear and both jars
# are available once the counter opens. Legacy jars still need root counts.
static func valid_clean_collection(saved: Variant) -> bool:
	return saved is Dictionary and _coherent(saved, true, 3 if saved.get("opened",false) else 0)


static func valid(field: Field, saved: Variant, collection_mode := false) -> bool:
	if not saved is Dictionary or field.total != 3000000 or field.centers.size() != field.cell_count:
		return false
	# The press now stands on part of its old floor, and paper from an older
	# save spreads out again. Its mapped room no longer needs that floor bare.
	if collection_mode and field.fringe_recipe == Field.MAP_FRINGE:
		return _coherent(saved, true, 3 if saved.get("opened",false) else 0)
	# A fully clean pad can still be waiting for the player to step aside.
	if not saved.get("opened",false):
		return _coherent(saved, false, 0)
	var pad := PackedInt32Array()
	var feed: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var total := [0, 0]
	_index(field, pad, feed, total)
	var clear := _clear(field,pad)
	return _coherent(saved, clear, _ready_for(field,feed,total,clear,collection_mode))


static func _coherent(saved: Dictionary, clear: bool, ready: int) -> bool:
	if typeof(saved.get("opened")) != TYPE_BOOL or (saved.opened and not clear):
		return false
	# Optional: which hidden juices were drunk in a collection room.
	if saved.has("juices"):
		var m = saved.juices
		if not (m is int or m is float) or not is_finite(m) or m < 0 or m > 63 or int(m) != m:
			return false
	if saved.has("works") and not Works.valid(saved.works):
		return false
	for key in ["spent_mask", "active_jar", "pulls_left"]:
		var n = saved.get(key)
		if not (n is int or n is float) or not is_finite(n) or n < -1 or n > DOSES or int(n) != n:
			return false
	var used := int(saved.spent_mask)
	var jar := int(saved.active_jar)
	var left := int(saved.pulls_left)
	if used < 0 or (used & ready) != used or (used != 0 and not saved.opened):
		return false
	if jar > 1 or left < 0 or (jar == -1) != (left == 0):
		return false
	return jar == -1 or (used & (1 << jar)) != 0


func _restore(saved: Dictionary) -> bool:
	if not _coherent(saved, _clean or _juice, 3 if _juice and saved.get("opened",false) else ready_mask):
		return false
	_saved_works = saved.get("works")
	_raised_before = saved.opened
	spent_mask = int(saved.spent_mask)
	active_jar = int(saved.active_jar)
	pulls_left = int(saved.pulls_left)
	juice_mask = int(saved.get("juices", 0))
	return true


static func _inside(point: Vector2, radius: float) -> bool:
	return point.distance_squared_to(point.clamp(BOX.position, BOX.end)) <= radius * radius

# A juice room has no counter, so nothing blocks the floor or the view.
func blocks(point: Vector2, radius := 0.28) -> bool:
	return opened and not _juice and _inside(point, radius)

func occludes(origin: Vector3, target: Vector3) -> bool:
	return opened and not _juice and _field.obstructed(origin,target)

func _choice(player: Vector3, forward: Vector3) -> int:
	if not opened or _lift < 1.0 or active_jar >= 0:
		return -1
	# Nothing is left to collect, so a glass would grant nothing real.
	if collection and _spotless():
		return -1
	return _aimed(player, forward, ready_mask & ~spent_mask)

func _spotless() -> bool:
	return _field != null and _field.live_count <= 0

# The jar at the counter lip the player faces, among the jars in mask.
func _aimed(player: Vector3, forward: Vector3, mask: int) -> int:
	var p := Vector2(player.x, player.z)
	if p.y < BOX.end.y:
		return -1
	var best := -1
	var score := -INF
	for i in 2:
		if not (mask & (1 << i)):
			continue
		var offset: Vector2 = JARS[i] - p
		if offset.length() > 1.6:
			continue
		var aim := Vector2(forward.x, forward.z).normalized().dot(offset.normalized())
		if forward != Vector3.ZERO and aim < 0.65:
			continue
		var value := aim - 0.05 * offset.length()
		if value > score:
			score = value
			best = i
	return best

func prompt(player: Vector3, forward := Vector3.ZERO) -> String:
	if _juice:
		return works.prompt(player)
	if collection:
		return _bar_prompt(player, forward)
	var i := _choice(player, forward)
	if i < 0:
		return ""
	return "E  %s   ·   %s   ·   12 pulls" % [LABELS[i], "+0.6 m" if i == 0 else "+50% yield"]

func interact(player: Vector3, forward := Vector3.ZERO) -> bool:
	if _juice:
		# A pump has its own sound and words. The host adds neither.
		works.pump(player)
		return false
	var i := _choice(player, forward)
	if i < 0:
		return false
	spent_mask |= 1 << i
	active_jar = i
	pulls_left = DOSES
	_stroke = 0.46
	if _hall:
		_infusion_left = INFUSE_TIME
		_chime.stream = _tones[i]
		if _hall.volume > 0.0:
			_chime.volume_linear = _hall.volume*0.48
			_chime.play()
		_sync_tonic()
	return true

# Collection prompts explain every state at the bar. Only an available glass
# offers E; the rest are plain statements that never invite a guess.
func _bar_prompt(player: Vector3, forward: Vector3) -> String:
	if not opened:
		if not _near_box(player):
			return ""
		if not _clean:
			var station := "Botanical press" if _hall else "Juice bar"
			return "%s below   ·   clear the brass floor   ·   %d scraps left" % [station,_pad_left]
		return "Step off the brass floor to raise the botanical press" if _hall else "Step off the brass floor to raise the juice bar"
	if _lift < 1.0:
		return ""
	var i := _aimed(player, forward, 3)
	if i < 0:
		return ""
	if _spotless():
		return "Garden 100% clean   ·   No paper left, so the juice stays poured"
	if active_jar >= 0:
		var text := "%s %s working   ·   %s   ·   %d pulls left" % [NAMES[active_jar],_drink(),_boost_text(active_jar),pulls_left]
		var next := 1 - active_jar
		if ready_mask & ~spent_mask & (1 << next):
			text += "   ·   then take %s" % NAMES[next]
		return text
	if spent_mask & (1 << i):
		var other := 1 - i
		if ready_mask & ~spent_mask & (1 << other):
			return "%s juice already taken   ·   %s is still poured" % [NAMES[i], NAMES[other]]
		return "Both juices taken   ·   one glass of each per garden"
	if _hall:
		return "E  Press %s tonic   ·   %s   ·   %d pulls" % [NAMES[i],_boost_text(i),DOSES]
	return "E  Take %s juice   ·   %s   ·   %d pulls" % [NAMES[i], _boost_text(i), DOSES]

func _near_box(player: Vector3) -> bool:
	var p := Vector2(player.x, player.z)
	return _inside(p, HINT_REACH) or p.distance_squared_to(MAT) <= (0.75 + HINT_REACH) * (0.75 + HINT_REACH)

## The host's message after a successful interact().
func notice() -> String:
	if not collection:
		return "Fresh blend   ·   12 pulls"
	if active_jar < 0:
		return ""
	return "%s %s   ·   %s for %d pulls" % [NAMES[active_jar],_drink(),_boost_text(active_jar),pulls_left]

## A short HUD line while a collection boost is working, otherwise empty.
func status() -> String:
	if _juice or not collection or active_jar < 0:
		return ""
	return "%s %s   ·   %s   ·   %d/%d pulls" % [NAMES[active_jar],_drink(),_boost_text(active_jar),pulls_left,DOSES]

func _bind_hall() -> void:
	var node := get_parent()
	while node:
		if node.has_method("_can_draw_paper") and node.get("journey"):
			_hall = node
			return
		node = node.get_parent()

func _sync_tonic() -> void:
	if not _hall or _juice:
		return
	if active_jar == 1 and not is_instance_valid(_boost):
		_boost = Boost.for_room(_hall,get_parent())
	if is_instance_valid(_boost):
		_boost.tonic(60 if active_jar == 1 else 0)

func _drink() -> String:
	return "tonic" if _hall else "juice"

func _boost_text(i: int) -> String:
	return TONICS[i] if _hall else BOOSTS[i]

## In a juice room the session boosts carry the reach (Leaf: +0.8 m).
func radius_bonus() -> float:
	if _juice:
		return 0.0
	if active_jar != 0:
		return 0.0
	return 0.8 if _hall else 0.6

func pull_limit(base: int) -> int:
	# Juice boosts raise pull power on the kit itself, in every room.
	if _juice or active_jar != 1:
		return base
	return base + (base*3/5 if _hall else base/2)

func consume_primary(taken: int) -> void:
	if taken > 0 and active_jar >= 0 and not _juice:
		pulls_left -= 1
		if pulls_left == 0:
			active_jar = -1
			_sync_tonic()

func _level(i: int) -> float:
	if active_jar == i:
		return float(pulls_left) / DOSES
	return 1.0 if (ready_mask & ~spent_mask & (1 << i)) else 0.0

func tick(delta: float, player: Vector3) -> void:
	if _juice:
		works.tick(delta, player)
		return
	if _clean and not opened and not _inside(Vector2(player.x, player.z), 0.36):
		opened = true
		_lift = 1.0 if _raised_before else 0.0
		_raised_before = true
	if (not opened or (_low and _lift >= 1.0 and _counter.visible and _stroke == 0.0 and _infusion_left == 0.0)) and _fill[0] == _level(0) and _fill[1] == _level(1):
		return
	if not _low and opened:
		_age = fmod(_age + delta, TAU * 4.0)
	if opened:
		_lift = minf(1.0, _lift + delta / LIFT_TIME)
	_stroke = maxf(0, _stroke - delta)
	_infusion_left = maxf(0.0,_infusion_left-delta)
	for i in 2:
		_fill[i] = move_toward(_fill[i], _level(i), 1.25 * delta)
	_pose()

func _pose() -> void:
	var rise := smoothstep(0.19, 0.87, _lift)
	_counter.visible = rise > 0.0
	var offset := -2.31 * (1.0 - rise)
	if _counter.position.y != offset:
		_counter.position.y = offset
		# The cosmetic lift and the sight test share the same height. Keep
		# the envelope conservative around both dispensers and moving petals.
		if opened and rise > 0.0:
			_field.sight_box = BOX
			_field.sight_base = AABB(Vector3(BOX.position.x,offset,BOX.position.y),Vector3(BOX.size.x,1.0,BOX.size.y))
			_field.sight_crown = AABB(Vector3(-4.16,1.0+offset,-0.72),Vector3(2.12,1.31,1.38))
	if _press_head:
		var progress := 1.0-_infusion_left/INFUSE_TIME
		var stroke := smoothstep(0.03,0.28,progress)*(1.0-smoothstep(0.55,0.94,progress))
		_press_head.position.y = 1.64-stroke*0.30
		for i in 2:
			_infusion[i].visible = i == active_jar and stroke > 0.01
			_infusion[i].scale.y = maxf(0.01,stroke)
	_petals.scale.x = lerpf(0.19, 1.0, smoothstep(0.58, 1.0, _lift))
	_petals.scale.z = _petals.scale.x
	_dial.rotation.z = -(_age * 0.25 if not _low else 0.0) - TAU * smoothstep(0.5, 1, _lift)
	_broom.rotation.z = 0.27 * sin(_age * 5.0) if not _low else 0.12
	for i in 2:
		_shutters[i].scale.x = maxf(0.001, 1.0 - smoothstep(0, 0.23, _lift))
		_shutters[i].visible = _lift < 0.23
		_gauges[i].visible = _fill[i] > 0.0
		_gauges[i].scale.y = maxf(0.001, _fill[i])
		_taps[i].position.y = 1.54 - (0.11 * sin(PI * _stroke / 0.46) if i == active_jar else 0.0)
		if i < _flow.size():
			_flow[i].visible = _fill[i] > 0.0
			_flow[i].scale.z = maxf(0.001, _fill[i])
		if i < _glasses.size():
			_glasses[i].visible = (ready_mask & ~spent_mask & (1 << i)) != 0
			var card := _card(i)
			if card != _card_text[i]:
				_card_text[i] = card
				_cards[i].text = card

func _card(i: int) -> String:
	var head := "LEAF" if i == 0 else "FRUIT"
	var boost := _boost_text(i).to_upper().replace(" M ", " m ")
	if active_jar == i:
		return "%s  ACTIVE\n%s\n%d PULLS LEFT" % [head, boost, pulls_left]
	if spent_mask & (1 << i):
		return "%s\n%s\nENJOYED" % [head, boost]
	return "%s\n%s\nPOURED · %d PULLS" % [head, boost, DOSES]

# Batch rigid parts by finish and pivot. No physics bodies, dynamic lighting
# or extra viewports. All moving parts retract inside the collision envelope.
var _batches := {}
var _paints := {}

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _part(parent: Node3D, paint: String, mesh: PrimitiveMesh, at: Vector3, rot := Vector3.ZERO) -> void:
	if not _batches.has(parent):
		_batches[parent] = {}
	if not _batches[parent].has(paint):
		_batches[parent][paint] = SurfaceTool.new()
	var batch: SurfaceTool = _batches[parent][paint]
	batch.append_from(mesh, 0, Transform3D(Basis.from_euler(rot), at))

func _finish() -> void:
	for parent in _batches:
		for paint in _batches[parent]:
			if not _paints.has(paint):
				var mat := StandardMaterial3D.new()
				mat.albedo_color = Color(paint)
				mat.metallic = 0.58 if paint == BRASS else 0.1
				mat.roughness = 0.31 if paint == BRASS else 0.54
				if paint in JUICE or paint == CREAM:
					mat.emission_enabled = true
					mat.emission = Color(paint)
					mat.emission_energy_multiplier = 0.38
				_paints[paint] = mat
			var model := MeshInstance3D.new()
			model.mesh = _batches[parent][paint].commit()
			model.material_override = _paints[paint]
			model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(model)
	_batches.clear()
	_paints.clear()

func _box(parent: Node3D, paint: String, at: Vector3, size: Vector3, rot := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_part(parent, paint, mesh, at, rot)

func _drum(parent: Node3D, paint: String, at: Vector3, r: float, h: float, face := false) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 12 if _low else 20
	mesh.rings = 1
	mesh.top_radius = r
	mesh.bottom_radius = r
	mesh.height = h
	_part(parent, paint, mesh, at, Vector3(PI/2, 0, 0) if face else Vector3.ZERO)

func _bud(parent: Node3D, paint: String, pos: Vector3, r: float, length: float, angle: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 8 if _low else 12
	mesh.rings = 4
	mesh.radius = r
	mesh.height = length
	_part(parent, paint, mesh, pos, Vector3(0, 0, angle))

func _label(parent: Node3D, title: String, pos: Vector3, size: float) -> void:
	_tag(parent, title, pos, size)

func _tag(parent: Node3D, title: String, pos: Vector3, size: float) -> Label3D:
	var tag := Label3D.new()
	tag.text = title
	tag.font_size = 48
	tag.pixel_size = size / 48
	tag.modulate = Color(CREAM)
	tag.outline_size = 5
	tag.outline_modulate = Color(INK)
	tag.double_sided = false
	tag.position = pos
	parent.add_child(tag)
	return tag

func _build() -> void:
	var plate := _pivot(self, Vector3(-3.1, 0, 0))
	_box(plate, BRASS, Vector3.ZERO, Vector3(2.8, 0.008, 1.8))
	_drum(plate, BRASS, Vector3(0, 0, MAT.y), 0.75, 0.01)
	_drum(plate, TEAL, Vector3(0, 0.004, MAT.y), 0.70, 0.006)
	for i in 8:
		var a := TAU*i/8
		_box(plate, CREAM, Vector3(0.42*sin(a), FLOOR, MAT.y+0.42*cos(a)),
			Vector3(0.052, 0.004, 0.34), Vector3(0,a,0))
	_counter = _pivot(plate, Vector3.ZERO)
	_box(_counter, TEAL, Vector3(0, 0.45, 0), Vector3(2.46, 0.90, 1.45))
	for i in 13:
		_box(_counter, INK, Vector3((i-6)*0.18,0.45,0.73), Vector3(0.13,0.66,0.018))
	_box(_counter, BRASS, Vector3(0,0.86,0), Vector3(2.62,0.08,1.57))
	_box(_counter, CREAM, Vector3(0,0.925,0), Vector3(2.68,0.05,1.62))
	_box(_counter, BRASS, Vector3(0,0.08,0), Vector3(2.56,0.10,1.52))
	_box(_counter, BRASS, Vector3(0,0.55,0.755), Vector3(1.06,0.31,0.03))
	_box(_counter, TEAL, Vector3(0,0.55,0.78), Vector3(1.01,0.26,0.025))
	_label(_counter, "BOTANICAL PRESS" if _hall else "THE LAST SIP", Vector3(0,0.55,0.8), 0.092 if _hall else 0.126)
	_box(_counter, INK, Vector3(0,0.276,0.754), Vector3(1.15,0.172,0.02))
	if collection:
		_label(_counter, "LEAF & FRUIT TONICS" if _hall else "POURED  ·  TAKE ONE", Vector3(0,0.276,0.768),0.076 if _hall else 0.084)
	else:
		# The copper leaf route passes the north arch on the way back to the
		# station. Physical pointer and inscription, independent of key bindings.
		_label(_counter, "STATION ARCH", Vector3(0.085,0.276,0.768),0.096)
		var arrow := _pivot(_counter, Vector3(-0.46,0.276,0.769))
		_box(arrow, CREAM, Vector3.ZERO, Vector3(0.019,0.14,0.006), Vector3(0,0,PI/4))
		_box(arrow, CREAM, Vector3(-0.021,0.05,0), Vector3(0.074,0.019,0.006))
		_box(arrow, CREAM, Vector3(-0.05,0.021,0), Vector3(0.019,0.074,0.006))
	for i in 2:
		var side := -1 if i == 0 else 1
		var panel := _pivot(plate, Vector3(side*1.36,0,0))
		_shutters.append(panel)
		_box(panel, "96cecb", Vector3(-side*0.675,0.006,0), Vector3(1.35,0.006,1.72))
		for j in 5:
			_box(panel, TEAL, Vector3(-side*(0.13+j*0.26),0.010,0), Vector3(0.012,0.002,1.62))
		_jar(i, side)
		# The juice bar needs no feed, so no copper route invites a grind.
		if not collection:
			_root(i)
	_crown()
	if collection:
		_cafe()
	if _hall:
		_build_infusion()
	_finish()


func _build_infusion() -> void:
	var at := Vector3(0,0.96,0.34)
	_drum(_counter,BRASS,at+Vector3.UP*0.055,0.31,0.10)
	_drum(_counter,TEAL,at+Vector3.UP*0.17,0.21,0.16)
	for side in [-1.0,1.0]:
		_drum(_counter,BRASS,Vector3(side*0.22,1.31,0.34),0.032,0.58)
		_bud(_counter,JUICE[0],Vector3(side*0.30,1.18,0.38),0.05,0.19,-side*0.77)
	_drum(_counter,BRASS,Vector3(0,1.62,0.34),0.30,0.09)
	_press_head = _pivot(_counter,Vector3(0,1.64,0.34))
	_drum(_press_head,BRASS,Vector3(0,-0.16,0),0.18,0.09)
	_drum(_press_head,CREAM,Vector3(0,-0.23,0),0.14,0.055)
	for i in 2:
		var stream := _pivot(_counter,at+Vector3((i-0.5)*0.18,0.11,0.02))
		_infusion.append(stream)
		_drum(stream,JUICE[i],Vector3(0,0.21,0),0.068,0.42)
		for j in 7:
			var phase := j*TAU/7.0
			_bud(stream,JUICE[i],Vector3(cos(phase)*0.14,(0.065+0.042*j),sin(phase)*0.14),0.019,0.074,phase)
		_tones.append(_tonic_cue(i))
	_chime = AudioStreamPlayer.new()
	_chime.bus = &"Music"
	add_child(_chime)

const Recorded = preload("res://game/recorded.gd")

func _tonic_cue(i: int) -> AudioStreamWAV:
	var take := Recorded.clip("winter/tonic_winter" if i == 0 else "winter/tonic_citrus")
	if take:
		return take
	const RATE := 24000
	var samples := PackedByteArray()
	samples.resize(RATE)
	var notes := Vector3(659.25,783.99,987.77) if i == 0 else Vector3(349.23,523.25,698.46)
	for frame in RATE/2:
		var t := float(frame)/RATE
		var wave := 0.0
		for j in 3:
			var age := t-j*0.074
			if age >= 0.0:
				var phase := TAU*notes[j]*age
				wave += (sin(phase)+0.26*sin(phase*2.61))*exp(-age*13.0)*minf(1.0,age*180.0)
		samples.encode_s16(frame*2,roundi(wave*9500.0*minf(1.0,(0.5-t)*45.0)))
	var voice := AudioStreamWAV.new()
	voice.mix_rate = RATE
	voice.format = AudioStreamWAV.FORMAT_16_BITS
	voice.data = samples
	return voice

func _root(i: int) -> void:
	var start: Vector2 = ROOTS[i]
	var end := Vector2(JARS[i].x, -0.53 if i == 0 else 0.46)
	var route := _pivot(self, Vector3(start.x, 0, start.y))
	route.rotation.y = (end - start).angle_to(Vector2.DOWN)
	var length := start.distance_to(end)
	_box(route, "c98152", Vector3(0, 0.002, length/2), Vector3(0.09, 0.004, length))
	var flow := _pivot(route, Vector3.ZERO)
	_flow.append(flow)
	_box(flow, JUICE[i], Vector3(0, 0.005, length/2), Vector3(0.044, 0.002, length))
	_drum(route, BRASS, Vector3(0,0.004,0), 0.48, 0.006)
	_drum(route, INK, Vector3(0,0.007,0), 0.435, 0.004)
	var emblem := _pivot(route, Vector3(0,0.014,0))
	emblem.rotation.x = -PI/2
	_bud(emblem, JUICE[i], Vector3.ZERO, 0.155 if i == 0 else 0.242, 0.63 if i == 0 else 0.49, -0.51)
	# The ripe fruit and leaf are embossed on the walkable mat.
	emblem.scale.z = 0.016
	_box(emblem, CREAM, Vector3(0,0,0.24), Vector3(0.028,0.49,0.02), Vector3(0,0,-0.51))

func _jar(i: int, side: int) -> void:
	var jar := _pivot(_counter, Vector3(0.78*side, 0, 0.27))
	_drum(jar, BRASS, Vector3(0,1.0,0), 0.205,0.1)
	_drum(jar, INK, Vector3(0,1.23,0), 0.135,0.37)
	var gauge := _pivot(jar, Vector3(0,1.045,0))
	_gauges.append(gauge)
	_drum(gauge, JUICE[i], Vector3(0,0.18,0), 0.16,0.36)
	for k in [-1,1]:
		_box(jar, "afe5df", Vector3(k*0.159,1.22,0.07), Vector3(0.025,0.37,0.042))
	_drum(jar, BRASS, Vector3(0,1.433,0), 0.198,0.06)
	_drum(jar, INK, Vector3(0,1.48,0), 0.061,0.08)
	var tap := _pivot(jar, Vector3(0,1.54,0))
	_taps.append(tap)
	_drum(tap, JUICE[i], Vector3.ZERO, 0.105,0.052)
	_box(jar, TEAL, Vector3(0,1.035,0.264), Vector3(0.58,0.167,0.044))
	if collection:
		_label(jar, "LEAF" if i == 0 else "FRUIT", Vector3(0,1.035,0.29),0.09)
	else:
		_label(jar, "LEAF  +0.6 m" if i == 0 else "FRUIT  +50%", Vector3(0,1.035,0.29),0.076)

func _crown() -> void:
	_drum(_counter, BRASS, Vector3(0,1.35,-0.32),0.087,0.84)
	_petals = _pivot(_counter, Vector3(0,1.77,-0.32))
	for j in range(-3,4):
		var a := j*0.46
		_bud(_petals, RUBY if j%2 else "f8b382", Vector3(-0.39*sin(a),0.29*cos(a),0),
			0.119,0.46,a)
	for side in [-1,1]:
		_box(_petals, BRASS, Vector3(0.31*side,-0.11,-0.01),Vector3(0.49,0.04,0.04),Vector3(0,0,-side*0.35))
		_bud(_petals, JUICE[1], Vector3(0.53*side,-0.24,0),0.105,0.218,0)
		_bud(_petals, TEAL, Vector3(0.61*side,-0.116,0),0.045,0.19,-side*0.98)
	_drum(_counter, BRASS, Vector3(0,1.77,-0.18),0.277,0.17,true)
	_drum(_counter, TEAL, Vector3(0,1.77,-0.082),0.246,0.036,true)
	for i in 12:
		var a := TAU*i/12
		_box(_counter, BRASS, Vector3(-0.214*sin(a),1.77+0.214*cos(a),-0.060),
			Vector3(0.012,0.042,0.012),Vector3(0,0,a))
	_dial = _pivot(_counter, Vector3(0,1.77,-0.045))
	_box(_dial, CREAM, Vector3(0,0.082,0),Vector3(0.021,0.18,0.012))
	_box(_dial, CREAM, Vector3(-0.056,0,0),Vector3(0.12,0.022,0.012))
	_drum(_dial, BRASS, Vector3.ZERO,0.031,0.047,true)
	_drum(_counter, TEAL, Vector3(0,1.06,0.46),0.14,0.22)
	_drum(_counter, BRASS, Vector3(0,1.17,0.46),0.146,0.018)
	_drum(_counter, JUICE[1], Vector3(0,1.18,0.46),0.128,0.008)
	_label(_counter, "102", Vector3(0,1.06,0.606),0.097)
	_broom = _pivot(_counter, Vector3(0,1.18,0.46))
	_drum(_broom, BRASS, Vector3(0,0.093,0),0.014,0.22)
	_box(_broom, RUBY, Vector3(0,0.20,0),Vector3(0.10,0.043,0.052))
	for i in 5:
		_box(_broom, CREAM, Vector3((i-2)*0.024,0.26,0),Vector3(0.020,0.082,0.042))

# Art deco glasshouse café dressing for the collection juice bar. It stays
# inside the counter's own footprint, below the 2.31 m lift height and within
# the crown sight envelope, so blocking and sightlines are unchanged.
const ARCH_Y := 1.95
const ARCH_RISE := 0.31
const ARCH_Z := -0.6

func _cafe() -> void:
	# Brass columns topped with lamp globes carry a sunburst glass transom.
	for side in [-1, 1]:
		_drum(_counter, BRASS, Vector3(side*1.0,1.58,ARCH_Z), 0.03, 1.26)
		_drum(_counter, BRASS, Vector3(side*1.0,0.97,ARCH_Z), 0.055, 0.04)
		_bud(_counter, CREAM, Vector3(side*1.0,2.255,ARCH_Z), 0.045, 0.09, 0)
	_box(_counter, BRASS, Vector3(0,ARCH_Y,ARCH_Z), Vector3(2.0,0.035,0.035))
	var steps := 6 if _low else 10
	for k in steps:
		# Stepped glass panes under the elliptical arch.
		var mid := -1.0 + 2.0*(k+0.5)/steps
		var h := ARCH_RISE * sqrt(maxf(0.0, 1.0 - mid*mid))
		_box(_counter, GLASS, Vector3(mid,ARCH_Y+h*0.5,ARCH_Z-0.01), Vector3(2.0/steps-0.012,h,0.008))
		# Brass rib along the arch.
		var a := Vector2(cos(PI*k/steps), ARCH_RISE*sin(PI*k/steps))
		var b := Vector2(cos(PI*(k+1)/steps), ARCH_RISE*sin(PI*(k+1)/steps))
		var m := (a + b) * 0.5
		_box(_counter, BRASS, Vector3(m.x,ARCH_Y+m.y,ARCH_Z), Vector3((b-a).length()+0.01,0.03,0.03),
			Vector3(0,0,(b-a).angle()))
		# Sunburst spoke from the lintel centre to each rib joint.
		if k > 0:
			_box(_counter, BRASS, Vector3(a.x*0.5,ARCH_Y+a.y*0.5,ARCH_Z),
				Vector3(0.014,a.length(),0.014), Vector3(0,0,atan2(-a.x,a.y)))
	# Planters of winter blooms on the back corners of the counter.
	for side in [-1, 1]:
		_drum(_counter, TEAL, Vector3(side*0.72,1.02,-0.5), 0.085, 0.14)
		_drum(_counter, BRASS, Vector3(side*0.72,1.095,-0.5), 0.092, 0.018)
		for j in 5:
			var a: float = TAU*j/5 + side*0.4
			_bud(_counter, RUBY if j % 2 else "f8b382", Vector3(side*0.72+0.05*cos(a),1.16,-0.5+0.05*sin(a)), 0.04, 0.08, 0)
		_bud(_counter, TEAL, Vector3(side*0.72,1.2,-0.5), 0.03, 0.17, side*0.3)
	# A poured glass at each jar's lip. It leaves the counter when taken, and
	# the jar gauge and card beneath it count the boost down pull by pull.
	for i in 2:
		var side := -1 if i == 0 else 1
		var glass := _pivot(_counter, Vector3(1.0*side,0.95,0.62))
		_glasses.append(glass)
		_drum(glass, BRASS, Vector3(0,0.008,0), 0.085, 0.016)
		_drum(glass, GLASS, Vector3(0,0.03,0), 0.03, 0.03)
		_drum(glass, JUICE[i], Vector3(0,0.13,0), 0.052, 0.17)
		_drum(glass, GLASS, Vector3(0,0.225,0), 0.06, 0.022)
		_box(glass, CREAM, Vector3(0.022,0.28,0), Vector3(0.012,0.14,0.012), Vector3(0,0,-0.25))
		if i == 0:
			_bud(glass, TEAL, Vector3(-0.045,0.265,0.02), 0.03, 0.12, 0.7)
			_bud(glass, TEAL, Vector3(-0.02,0.275,0.035), 0.022, 0.09, -0.4)
		else:
			_drum(glass, JUICE[1], Vector3(-0.055,0.235,0), 0.045, 0.012, true)
			_drum(glass, CREAM, Vector3(-0.055,0.235,0.007), 0.034, 0.004, true)
		# Framed menu card on the fascia below each glass.
		_box(_counter, BRASS, Vector3(0.9*side,0.43,0.757), Vector3(0.6,0.44,0.015))
		_box(_counter, INK, Vector3(0.9*side,0.43,0.766), Vector3(0.56,0.40,0.012))
		_cards.append(_tag(_counter, "", Vector3(0.9*side,0.43,0.775), 0.05))


func _reduced_motion() -> bool:
	var journey = _hall.get("journey") if _hall else null
	var hotel = journey.get("hotel") if journey != null else null
	if hotel != null and hotel.get("settings") is Dictionary:
		return bool(hotel.settings.get("reduce_motion", false))
	return false

## The hall's goal line and arrow while the works have something to do.
func goal() -> String:
	return works.goal() if works else ""

func waypoint() -> Vector2:
	return works.waypoint() if works else Vector2.INF
