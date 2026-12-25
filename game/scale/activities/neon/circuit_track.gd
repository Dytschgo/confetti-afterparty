extends RefCounted
## The Rooftop Circuit's road: one closed, smooth line round and over the arena.
## The race, its picture and the road that stands in the hall all read this file.
## Everything is in kart metres; SCALE turns them into the hall's metres.

const SCALE := 0.20
## Control points in hall metres: x, height, z, half the road's width in kart metres.
const LINE := [
	[-17.0, 9.0, 27.4, 9.0], [-7.0, 9.0, 27.8, 9.0], [4.0, 9.0, 27.8, 9.0], [15.0, 9.1, 27.8, 9.0],
	# One wide left round the south east corner, a short straight and two esses that climb.
	[29.0, 9.4, 27.0, 9.5], [37.5, 9.9, 19.5, 9.5], [37.0, 10.4, 9.0, 8.5], [34.0, 11.0, 1.5, 8.0],
	[43.0, 11.8, -7.0, 8.0], [33.6, 12.7, -15.5, 8.0], [42.5, 13.5, -24.0, 8.5],
	# The north east hairpin, still climbing, and a flick to the right.
	[43.0, 14.1, -34.5, 10.0], [36.0, 14.6, -40.0, 10.5], [30.5, 15.0, -34.0, 10.0], [26.0, 15.5, -26.0, 8.5],
	[18.5, 16.4, -26.5, 8.5],
	# Up over the glass roof, off the crown and down again.
	[12.5, 18.0, -19.5, 8.5], [8.0, 19.6, -11.5, 8.5], [2.0, 20.4, -4.0, 9.0], [-4.5, 19.6, 3.5, 9.5],
	[-10.5, 17.2, 11.0, 9.5], [-18.0, 14.8, 19.5, 9.0], [-30.0, 13.6, 22.5, 9.0],
	# North along the west side, round a slow hairpin and back down outside it.
	[-36.0, 13.0, 12.0, 8.5], [-32.0, 12.5, 2.0, 8.0], [-38.5, 12.2, -7.5, 8.0], [-34.5, 11.9, -18.0, 9.0],
	[-38.0, 11.6, -29.5, 10.5], [-47.0, 11.3, -31.5, 10.5], [-48.5, 10.8, -20.0, 9.5], [-54.0, 10.4, -9.0, 8.5],
	[-44.5, 10.0, 1.0, 8.5], [-54.0, 9.6, 10.5, 8.5], [-48.5, 9.3, 22.0, 9.0], [-38.5, 9.1, 27.0, 9.5],
	[-27.0, 9.0, 27.2, 9.0]]
const STEP := 2.0
## The start line, in metres along the road from the first sample.
const START := 0.0
const SECTORS := 6
## The launch over the arena's crown: where it starts, how long and how high.
const RAMP_LENGTH := 16.0
const RAMP_HEIGHT := 2.1
const LIP := Vector2(0.2, -1.4) # Hall x and z that the lip lies nearest to.
## Yellow bands on the road. Fraction of a lap, and side of the road from -1 to 1.
const PADS := [[0.075, 0.45], [0.205, -0.45], [0.335, 0.5], [0.585, 0.0], [0.70, -0.5], [0.885, 0.45]]
const PAD_LENGTH := 7.0
const PAD_HALF := 2.3
## Rows of boost cans, across the whole road.
const CANS := [0.13, 0.29, 0.40, 0.555, 0.655, 0.79, 0.945]

static var _shared

var length := 0.0
var step := STEP
var count := 0
var points := PackedVector2Array()
var heights := PackedFloat32Array()
var widths := PackedFloat32Array()
var tangents := PackedVector2Array()
var bends := PackedFloat32Array()  # Curvature, positive to the right.
var banks := PackedFloat32Array()  # Fall per metre to the right.
var slopes := PackedFloat32Array() # Rise per metre along the road.
var line := PackedFloat32Array()   # The quick way round, metres right of the middle.
var paces := PackedFloat32Array()  # The speed that line allows.
var lip := 0.0
var pads: Array[Vector2] = []
var cans: Array[Vector2] = []


static func shared() -> RefCounted:
	if _shared == null:
		_shared = new()
	return _shared


func _init() -> void:
	var raw := PackedVector3Array()
	var wide := PackedFloat32Array()
	var n := LINE.size()
	for i in n:
		for k in 40:
			var t := k / 40.0
			var u := 1.0 - t
			var w := [u * u * u / 6.0, (4.0 - 6.0 * t * t + 3.0 * t * t * t) / 6.0,
				(4.0 - 6.0 * u * u + 3.0 * u * u * u) / 6.0, t * t * t / 6.0]
			var at := Vector3.ZERO
			var half := 0.0
			for j in 4:
				var p: Array = LINE[posmod(i + j - 1, n)]
				at += Vector3(p[0], p[1], p[2]) * w[j]
				half += p[3] * w[j]
			raw.append(at / SCALE)
			wide.append(half)
	raw.append(raw[0])
	wide.append(wide[0])
	var run := PackedFloat32Array([0.0])
	for i in range(1, raw.size()):
		run.append(run[-1] + Vector2(raw[i].x - raw[i-1].x, raw[i].z - raw[i-1].z).length())
	length = run[-1]
	count = roundi(length / STEP)
	step = length / count
	var from := 0
	for i in count:
		while run[from + 1] < i * step:
			from += 1
		var t := inverse_lerp(run[from], run[from + 1], i * step)
		var at := raw[from].lerp(raw[from + 1], t)
		points.append(Vector2(at.x, at.z))
		heights.append(at.y)
		widths.append(lerpf(wide[from], wide[from + 1], t))
	heights = _smooth(heights, 6)
	for i in count:
		tangents.append((points[(i + 1) % count] - points[i - 1]).normalized())
		slopes.append((heights[(i + 1) % count] - heights[i - 1]) / (2.0 * step))
	for i in count:
		bends.append(tangents[i - 1].angle_to(tangents[(i + 1) % count]) / (2.0 * step))
	bends = _smooth(bends, 4)
	banks = _smooth(bends, 10)
	for i in count:
		banks[i] = clampf(banks[i] * 3.2, -0.16, 0.16)
	banks = _smooth(banks, 6)
	var best := INF
	for i in count:
		var d := points[i].distance_squared_to(LIP / SCALE)
		if d < best:
			best = d
			lip = i * step
	for pad: Array in PADS:
		var m: float = pad[0] * length
		pads.append(Vector2(m, pad[1] * (width_at(m) - PAD_HALF - 1.0)))
	for row: float in CANS:
		for side: float in [-0.62, 0.0, 0.62]:
			cans.append(Vector2(row * length, side * (width_at(row * length) - 1.0)))


## Whether a place in the hall keeps its distance from the road, seen from above.
func clear_of(hall: Vector2, reach: float) -> bool:
	for i in range(0, count, 3):
		if (points[i] * SCALE).distance_to(hall) < widths[i] * SCALE + reach:
			return false
	return true


## The part only the race needs. The hall stands without it.
func prepare() -> void:
	if line.is_empty():
		_racing_line()


func _smooth(source: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	# Two passes of a running mean. Its slope has no corners left.
	var out := source
	for _pass in 2:
		var next := PackedFloat32Array()
		next.resize(count)
		var sum := 0.0
		for k in range(-reach, reach + 1):
			sum += out[posmod(k, count)]
		for i in count:
			next[i] = sum / (reach * 2 + 1)
			sum += out[(i + reach + 1) % count] - out[posmod(i - reach, count)]
		out = next
	return out


func _racing_line() -> void:
	# Let a string pull itself tight between the two edges, less a safe margin.
	line.resize(count)
	line.fill(0.0)
	for _pass in 140:
		for i in count:
			var a := point(i - 3, line[posmod(i - 3, count)])
			var b := point(i + 3, line[(i + 3) % count])
			var right := Vector2(-tangents[i].y, tangents[i].x)
			var want := ((a + b) * 0.5 - points[i]).dot(right)
			line[i] = clampf(lerpf(line[i], want, 0.7), 2.4 - widths[i], widths[i] - 2.4)
	line = _smooth(line, 3)
	var bend := PackedFloat32Array()
	for i in count:
		var a := point(i - 4, line[posmod(i - 4, count)])
		var b := point(i, line[i])
		var c := point(i + 4, line[(i + 4) % count])
		bend.append(absf((b - a).angle_to(c - b)) / maxf(0.1, a.distance_to(c) * 0.5))
	bend = _smooth(bend, 2)
	for i in count:
		paces.append(clampf(sqrt(34.0 / maxf(0.002, bend[i])), 15.0, 60.0))
	# Brake early enough for what comes.
	for _lap in 2:
		for k in range(count - 1, -1, -1):
			paces[k] = minf(paces[k], sqrt(paces[(k + 1) % count] ** 2 + 2.0 * 17.0 * step))


func point(sample: int, right := 0.0) -> Vector2:
	var i := posmod(sample, count)
	return points[i] + Vector2(-tangents[i].y, tangents[i].x) * right


## The sample before a place on the lap, and how far along to the next.
func spot(metres: float) -> Vector2:
	var at := fposmod(metres, length) / step
	var i := mini(int(at), count - 1)
	return Vector2(i, at - i)


func _mix(list: PackedFloat32Array, metres: float) -> float:
	var at := spot(metres)
	return lerpf(list[int(at.x)], list[(int(at.x) + 1) % count], at.y)


func width_at(metres: float) -> float:
	return _mix(widths, metres)


func bend_at(metres: float) -> float:
	return _mix(bends, metres)


func bank_at(metres: float) -> float:
	return _mix(banks, metres)


func line_at(metres: float) -> float:
	return _mix(line, metres)


func pace_at(metres: float) -> float:
	return _mix(paces, metres)


func tangent_at(metres: float) -> Vector2:
	var at := spot(metres)
	return tangents[int(at.x)].lerp(tangents[(int(at.x) + 1) % count], at.y).normalized()


func at(metres: float, right := 0.0) -> Vector2:
	var s := spot(metres)
	var i := int(s.x)
	var way := tangent_at(metres)
	return points[i].lerp(points[(i + 1) % count], s.y) + Vector2(-way.y, way.x) * right


## Signed metres from the lip of the launch, negative on its way up.
func past_lip(metres: float) -> float:
	return wrapf(metres - lip, -length * 0.5, length * 0.5)


func ramp(metres: float) -> float:
	var d := past_lip(metres)
	if d <= -RAMP_LENGTH or d > 0.0:
		return 0.0
	var t := 1.0 + d / RAMP_LENGTH
	return RAMP_HEIGHT * t * t * (1.6 - 0.6 * t)


## Height of the asphalt, with the launch wedge.
func height_at(metres: float, right := 0.0) -> float:
	return _mix(heights, metres) - right * bank_at(metres) + ramp(metres)


## Rise per metre along the road, with the launch wedge.
func slope_at(metres: float) -> float:
	var d := past_lip(metres)
	var own := 0.0
	if d > -RAMP_LENGTH and d <= 0.0:
		var t := 1.0 + d / RAMP_LENGTH
		own = RAMP_HEIGHT * (3.2 * t - 1.8 * t * t) / RAMP_LENGTH
	return _mix(slopes, metres) + own


## Place on the road: x is metres along the lap, y metres right of the middle.
## `hint` is where it was last; the road passes over itself only far from there.
func locate(where: Vector2, hint := -1.0) -> Vector2:
	var first := 0
	var span := count
	if hint >= 0.0:
		first = int(hint / step) - 6
		span = 13
	var best := INF
	var found := Vector2.ZERO
	for k in span:
		var i := posmod(first + k, count)
		var j := (i + 1) % count
		# Between the two cross sections, so the place never jumps in a bend.
		var a := (where - points[i]).dot(tangents[i])
		var b := (where - points[j]).dot(tangents[j])
		if a < 0.0 or b >= 0.0:
			continue
		var t := a / (a - b)
		var way := tangents[i].lerp(tangents[j], t).normalized()
		var side := way.cross(where - points[i].lerp(points[j], t))
		if absf(side) < best:
			best = absf(side)
			found = Vector2((i + t) * step, side)
	if best == INF and hint >= 0.0:
		return locate(where)
	return found


## Position and axes of the road surface: -Z points along the lap.
func pose(metres: float, right := 0.0) -> Transform3D:
	var p := at(metres, right)
	var way := tangent_at(metres)
	var back := -Vector3(way.x, slope_at(metres), way.y).normalized()
	var across := Vector3(-way.y, -bank_at(metres), way.x)
	var up := back.cross(across).normalized()
	return Transform3D(Basis(up.cross(back).normalized(), up, back), Vector3(p.x, height_at(metres, right), p.y))
