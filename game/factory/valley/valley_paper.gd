extends Node3D
## The paper of the Works. It is the halls' own: Field holds the pieces, View
## draws them and flies them into the nozzle. This node only knows that there
## are two floors, the yard and the terrace nine metres up.
const Field = preload("res://game/factory/valley/valley_field.gd")
const View = preload("res://game/scale/view.gd")
const Layout = preload("res://game/factory/valley/layout.gd")
const TOTAL := preload("res://game/campaign/venue_identity.gd").WORKS_TOTAL
const TERRACE := 9_000_000
## The paving stands this much over the ground.
const DECK := 0.06
## Past this distance the paper inside a workshop is behind its walls.
const INDOORS := 34.0

class Floor:
	var field: Field
	var view: Sheet
	var up := 0.0
	var decks: Array[ShaderMaterial] = []

## The halls' view, at the height and place of its floor.
class Sheet extends View:
	var origin := Vector3.ZERO
	var rooms: Array[Vector2] = []
	var _room := PackedInt32Array() # Group -> workshop, or -1.
	var _shut: Array[bool] = []
	var shown := true

	func _init() -> void:
		grouping = 3

	func place(at: Vector3) -> void:
		origin = at
		var pose := Transform3D(Basis.IDENTITY, at)
		for instance in _group_instance:
			if instance.is_valid():
				RenderingServer.instance_set_transform(instance, pose)
		RenderingServer.instance_set_transform(_flight_instance, pose)
		_room.resize(_group_center.size())
		_room.fill(-1)
		_shut.resize(rooms.size())
		_shut.fill(false)
		for g in _group_center.size():
			for i in rooms.size():
				var off := (_group_center[g] - rooms[i]).abs()
				if off.x < 11.6 and off.y < 8.6:
					_room[g] = i

	func _upload_group(g: int) -> void:
		var fresh := not _group_instance[g].is_valid()
		super(g)
		if fresh and _group_instance[g].is_valid():
			RenderingServer.instance_set_transform(_group_instance[g], Transform3D(Basis.IDENTITY, origin))
			RenderingServer.instance_set_visible(_group_instance[g], shown)

	## Only the workshops near the player are drawn inside.
	func look_in(eye: Vector2) -> void:
		for i in rooms.size():
			var shut := eye.distance_to(rooms[i]) > INDOORS + (0.0 if _shut[i] else 3.0)
			if shut == _shut[i]:
				continue
			_shut[i] = shut
			for g in _room.size():
				if _room[g] == i and _group_instance[g].is_valid():
					RenderingServer.instance_set_visible(_group_instance[g], shown and not shut)

	func reveal(value: bool) -> void:
		shown = value
		for g in _group_instance.size():
			if _group_instance[g].is_valid():
				var room := _room[g]
				RenderingServer.instance_set_visible(_group_instance[g], value and (room < 0 or not _shut[room]))
		RenderingServer.instance_set_visible(_flight_instance, value)

var floors: Array[Floor] = []
var last_hit := Vector3.INF
var _active: Floor
var _wave := Vector4.ZERO
var _glow := Vector4.ZERO
var _glow_hold := 0.0
var _wave_age := -1.0
var _wave_reach := 0.0


## The columns. Needs no renderer, so the loading card runs beside it.
func build(low: bool, swept := 0) -> void:
	# Rounding down both shares would put a paid piece back on the floor.
	swept = clampi(swept, 0, TOTAL)
	var terrace_swept := swept * TERRACE / TOTAL
	for terrace: bool in [false, true]:
		var part := Floor.new()
		part.field = Field.new()
		part.field.gold_foil = true
		part.up = 9.0 if terrace else 0.0
		var share := TERRACE if terrace else TOTAL - TERRACE
		var laid := part.field.lay(terrace, share)
		assert(laid)
		part.field.thin(terrace_swept if terrace else swept - terrace_swept)
		part.view = Sheet.new()
		for site: Vector3 in Layout.SITES:
			if (site.y > 0.0) == terrace:
				part.view.rooms.append(Vector2(site.x, site.z))
		floors.append(part)
	_active = floors[0]
	_low = low

var _low := false


## Draws them. The loading card runs this on a thread, which may not ask the tree
## for the world or the place. The caller reads both on the main thread.
func unfold(scenario: RID, at: Vector3) -> void:
	for i in floors.size():
		var part := floors[i]
		if _low:
			part.view.grouping = 5
		part.view.setup(part.field, scenario, _low)
		part.view.place(at + Vector3.UP * (part.up + DECK))


## The floors show the shade of the paper on them.
func dress(decks: Array) -> void:
	for i in floors.size():
		var part := floors[i]
		for deck: ShaderMaterial in decks[i]:
			part.view.bind_deck(deck)
			part.decks.append(deck)


## On the main thread, once they are drawn.
func follow_visibility() -> void:
	visibility_changed.connect(func() -> void:
		for part in floors:
			part.view.reveal(is_visible_in_tree()))


func _exit_tree() -> void:
	for part in floors:
		if part.view.field:
			part.view.release()
	floors.clear()
	_active = null


func left() -> int:
	var pieces := 0
	for part in floors:
		pieces += part.field.live_count
	return pieces


func swept() -> int:
	return TOTAL - left()


func field() -> Field:
	return _active.field


## The floor under this place, and the place as that floor counts it.
func _on(p: Vector3) -> Floor:
	return floors[1] if p.z < -45.0 else floors[0]


func _into(part: Floor, p: Vector3) -> Vector3:
	return p - Vector3.UP * (part.up + DECK)


func _out(part: Floor, p: Vector3) -> Vector3:
	return p + Vector3.UP * (part.up + DECK) if p.is_finite() else p


## How far paper lifts the player's feet here, as in the halls.
func footing(p: Vector3) -> float:
	return _on(p).field.footing(Vector2(p.x, p.z))


func depth_at(p: Vector3) -> float:
	return _on(p).field.height(Vector2(p.x, p.z))


func aim(eye: Vector3, direction: Vector3, reach: float) -> Vector3:
	var part := _on(eye)
	return _out(part, part.field.aim(_into(part, eye), direction, reach))


## Where the brush would work: on paper, or on a clean spot beside it.
func preview(eye: Vector3, direction: Vector3, radius: float, reach: float) -> Vector3:
	var hit := aim(eye, direction, reach)
	if hit.is_finite():
		return hit
	var part := _on(eye)
	return _out(part, part.field.floor_preview(_into(part, eye), direction, radius, reach))


## One pulse of the machine, in the order a hall tries: the paper under the
## crosshair, the floor beside it, then the nearest scrap for a strong tool.
func pull(eye: Vector3, direction: Vector3, limit: int, radius: float, reach: float, style := {}) -> int:
	var part := _on(eye)
	_active = part
	var from := _into(part, eye)
	var got := part.field.pull(from, direction, limit, radius, reach)
	if got == 0 and not style.get("burst", false):
		got = part.field.pull_floor(from, direction, limit, radius, reach)
	if got == 0 and style.get("seek", false) and limit > 0 and part.field.live_count:
		var near := part.field.nearest(from)
		if near.is_finite() and from.distance_to(near) <= reach:
			got = part.field.pull(from, from.direction_to(near), limit, radius, reach)
	_show(part, got, style)
	return got


## The collector's rollers: three inlets side by side, as in the halls.
func roll(at: Vector3, yaw: float, limit: int, radius: float, burst := false) -> int:
	var part := _on(at)
	_active = part
	var got := 0
	for offset: float in [0.0, -0.9, 0.9]:
		var inlet := Vector2(at.x, at.z) + Vector2.RIGHT.rotated(-yaw) * offset
		got = part.field.pull(Vector3(inlet.x, part.field.height(inlet) + 0.22, inlet.y), Vector3.DOWN, limit, radius, 0.24)
		if got > 0:
			break
	_show(part, got, {"burst": burst})
	return got


func _show(part: Floor, got: int, style: Dictionary) -> void:
	if got <= 0:
		return
	last_hit = _out(part, part.field.last_hit)
	var at := to_global(last_hit) if is_inside_tree() else last_hit
	_glow = Vector4(at.x, at.y, at.z, 0.8)
	_glow_hold = 0.12
	light(&"intake", _glow)
	part.view.apply_pull(style.get("burst", false), style.get("near", false), style.get("vortex", false),
			style.get("harvest", false), style.get("aurora", false), style.get("bellows", 0.0), style.get("tide", -1.0))


## The last scraps come in from anywhere, as in the halls.
func gather(eye: Vector3, limit: int) -> int:
	var part := _on(eye)
	if part.field.live_count == 0:
		part = floors[0] if part == floors[1] else floors[1]
	_active = part
	var got := part.field.gather(_into(part, eye), limit)
	_show(part, got, {})
	return got


## Everything in a disc, or along a track, up to the budget. For the skills.
func collect_area(origin: Vector3, center: Vector3, radius: float, budget: int, finish := Vector3.INF) -> int:
	var part := _on(origin)
	_active = part
	var from := _into(part, origin + Vector3.UP * 1.64)
	var spots: Array[Vector3] = [center]
	if finish.is_finite():
		spots.clear()
		var steps := maxi(1, ceili(center.distance_to(finish) / radius))
		for i in steps + 1:
			spots.append(center.lerp(finish, float(i) / steps))
	var got := 0
	var ranges := PackedInt32Array()
	for spot in spots:
		if got >= budget:
			break
		part.field.taken.clear()
		part.field.dirty_prefix = 0
		var pulse := part.field.pulse
		var hit := Vector3(spot.x, 0.05, spot.z)
		var n := part.field._take_disc(from, hit, budget - got, radius, false)
		if n > 0:
			got += n
			ranges.append_array(part.field.taken)
			part.field.pulse = pulse
	if got > 0:
		part.field.taken = ranges
		# A disc's first pass covers only that disc. The track combines
		# several, so the view must read every range to redraw the lane.
		if spots.size() > 1:
			part.field.dirty_prefix = 0
		part.field.last_take = got
		part.field.pulse += 1
		_show(part, got, {"burst": true})
	return got


## The highest piles within reach, nearest first and well apart.
func crests(origin: Vector3, from: Vector3, reach: float, count: int, avoid: Array[Vector3] = [], separation := 0.0) -> Array[Vector3]:
	var part := _on(origin)
	var field := part.field
	var apart := maxf(separation, 1.6)
	var tiles := {}
	var here := Vector2(from.x, from.z)
	var step := 4 if reach < 16.0 else 8
	for row in range(maxi(0, floori((here.y - reach - field.min_z) / Field.PITCH)), mini(field.rows, ceili((here.y + reach - field.min_z) / Field.PITCH)), step):
		for col in range(maxi(0, floori((here.x - reach - field.min_x) / Field.PITCH)), mini(field.cols, ceili((here.x + reach - field.min_x) / Field.PITCH)), step):
			var c := row * field.cols + col
			var n := field.remaining[c]
			if n == 0 or field.centers[c].distance_squared_to(here) > reach * reach:
				continue
			var key := Vector2i((field.centers[c] / apart).floor())
			if not tiles.has(key) or field.remaining[tiles[key]] < n:
				tiles[key] = c
	var found: Array[Vector3] = []
	var eye := _into(part, origin + Vector3.UP * 1.64)
	var order := tiles.values()
	order.sort_custom(func(a: int, b: int) -> bool: return field.centers[a].distance_squared_to(here) < field.centers[b].distance_squared_to(here))
	for c: int in order:
		if found.size() >= count:
			break
		var p := field.centers[c]
		var top := Vector3(p.x, field.remaining[c] * field.rise, p.y)
		var fresh := not field.obstructed(eye, top)
		for old: Vector3 in avoid + found:
			fresh = fresh and Vector2(top.x - old.x, top.z - old.z).length() >= separation
		if fresh:
			found.append(_out(part, top))
	return found


func set_shock_tier(tier: int, interval: float) -> void:
	for part in floors:
		part.view.shock_tier = tier
		part.view.pulse_interval = interval


## The brush circle, the light of the pick-up and the shock ring, on the paper
## and on the floor beneath it.
func light(parameter: StringName, value: Variant) -> void:
	for part in floors:
		if part.view.ground_material:
			part.view.ground_material.set_shader_parameter(parameter, value)
		for deck in part.decks:
			deck.set_shader_parameter(parameter, value)


var _brush := Vector4.ZERO


func show_brush(at: Vector3, radius: float, strength: float) -> void:
	var brush := Vector4(at.x, at.z, radius, strength)
	if brush != _brush:
		_brush = brush
		light(&"brush", brush)


func shock_ring(center: Vector3, radius: float) -> void:
	_wave = Vector4(center.x, center.y, center.z, 1.0)
	_wave_reach = radius
	_wave_age = -0.056 * 1.9


func animate(dt: float, mouth: Vector3, eye: Vector3) -> void:
	for part in floors:
		if part == _on(eye) or part.view.flying > 0:
			part.view.animate(dt, _into(part, mouth))
		part.view.look_in(Vector2(eye.x, eye.z))
	_glow_hold = maxf(0.0, _glow_hold - dt)
	if _glow.w > 0.0 and _glow_hold <= 0.0:
		_glow.w = maxf(0.0, _glow.w - dt * 2.8)
		light(&"intake", _glow)
	if _wave_age < 1.0 and _wave_reach > 0.0:
		_wave_age = minf(1.0, _wave_age + dt * 1.9)
		if _wave_age >= 0.0:
			var t := 1.0 - _wave_age
			_wave.w = t
			light(&"pulse", _wave)
			light(&"wave_extent", _wave_reach * (1.0 - t * t))
