extends "res://game/scale/activities/tidal/trials.gd"
## Site 0: Whale Gallery. A brass viewfinder behind the observatory glass.
## Pan (mouse or WASD / arrows), zoom (scroll wheel; Q / E as a fallback) and
## snap (left click or Space) to fill a four-subject field journal on one
## ten-frame roll. Photos are judged by projection math
## here: nothing is rendered, captured or written anywhere.

const SUBJECTS: Array[String] = ["Humpback", "Calf", "Manta Ray", "Sea Turtle"]
## Apparent body radius in metres, used for frame fill.
const SIZES: Array[float] = [4.6, 2.1, 1.9, 0.95]
const FILM := 10
const WIDE := 52.0
const TIGHT := 15.0
const ASPECT := 16.0 / 9.0
const YAW_LIMIT := 0.8
const PITCH_LOW := -0.38
const PITCH_HIGH := 0.34
const SHUTTER_GAP := 0.55
const FILL_LOW := 0.42
const FILL_HIGH := 1.25
const CENTRE := 0.34
## Degrees of field of view per scroll-wheel notch; the lens glides there.
const ZOOM_NOTCH := 4.5
## Radians of pan per mouse pixel at the widest zoom (finer when zoomed in).
const AIM_SENSITIVITY := 0.0021

## The shape of the player's picture. The stage keeps it up to date.
var aspect := ASPECT
var yaw := 0.0
var pitch := 0.0
var fov := WIDE
var film := FILM
var clock := 0.0
var captured: Array[bool] = [false, false, false, false]
## Every frame exposed this roll: {subject:int (-1 empty), stars:int, note:String}.
var roll: Array[Dictionary] = []
var last_photo := {}
var _yaw_vel := 0.0
var _pitch_vel := 0.0
var _shutter := 0.0
## Where the scroll wheel asked the lens to settle; < 0 when not gliding.
var _fov_goal := -1.0
## Mouse pan waiting for the next step, in pixels.
var _aim := Vector2.ZERO
## Recent hand motion (rad/s) from the mouse, so steady() stays honest.
var _hand := 0.0


func reset() -> void:
	super.reset()
	goal = SUBJECTS.size()
	yaw = 0.0
	pitch = 0.0
	fov = WIDE
	film = FILM
	captured = [false, false, false, false]
	roll.clear()
	last_photo = {}
	_yaw_vel = 0.0
	_pitch_vel = 0.0
	_shutter = 0.0
	_fov_goal = -1.0
	_aim = Vector2.ZERO
	_hand = 0.0
	# Keep the sea moving across retries so a fresh roll is not a fresh scene.
	say("Frame a subject, scroll to zoom, then click to snap", 4.0)


func _swim_rate() -> float:
	return 0.8 if reduced else 1.0


func idle(dt: float) -> void:
	clock = fmod(clock + dt * _swim_rate(), 3600.0)
	_shutter = maxf(0.0, _shutter - dt)


func step(dt: float, axis: Vector2, twist: float, _hold: bool) -> void:
	idle(dt)
	var zoom := fov / WIDE
	var rate := 0.95 * zoom
	var blend := 1.0 - exp(-11.0 * dt)
	_yaw_vel = lerpf(_yaw_vel, axis.x * rate, blend)
	_pitch_vel = lerpf(_pitch_vel, axis.y * rate * 0.8, blend)
	yaw = clampf(yaw + _yaw_vel * dt, -YAW_LIMIT, YAW_LIMIT)
	pitch = clampf(pitch + _pitch_vel * dt, PITCH_LOW, PITCH_HIGH)
	if is_equal_approx(absf(yaw), YAW_LIMIT):
		_yaw_vel = 0.0
	if pitch <= PITCH_LOW or pitch >= PITCH_HIGH:
		_pitch_vel = 0.0
	var look := _aim * AIM_SENSITIVITY * zoom
	_aim = Vector2.ZERO
	yaw = clampf(yaw + look.x, -YAW_LIMIT, YAW_LIMIT)
	pitch = clampf(pitch - look.y, PITCH_LOW, PITCH_HIGH)
	_hand = lerpf(_hand, look.length() / maxf(dt, 0.001), blend)
	if not is_zero_approx(twist):
		fov = clampf(fov - twist * 34.0 * dt, TIGHT, WIDE)
		_fov_goal = -1.0
	elif _fov_goal >= 0.0:
		fov = lerpf(fov, _fov_goal, 1.0 - exp(-12.0 * dt))
		if absf(fov - _fov_goal) < 0.05:
			fov = _fov_goal
			_fov_goal = -1.0


## Scroll wheel: positive notches zoom in. The lens glides to the new stop.
func zoom_step(notches: float) -> void:
	if won or failed or is_zero_approx(notches):
		return
	var from := _fov_goal if _fov_goal >= 0.0 else fov
	_fov_goal = clampf(from - notches * ZOOM_NOTCH, TIGHT, WIDE)


## Mouse look: relative pointer motion in pixels (right / down positive).
func aim(relative: Vector2) -> void:
	if won or failed:
		return
	_aim += relative


## Position of a subject relative to the viewfinder eye (metres, -Z ahead).
func subject_pos(i: int, at := -1.0) -> Vector3:
	var t := clock if at < 0.0 else at
	match i:
		0:
			var w := TAU / 36.0
			return Vector3(sin(w * t) * 15.0, 1.2 + sin(2.0 * w * t) * 1.6, -30.0 + cos(w * t) * 6.0)
		1:
			var mother := subject_pos(0, maxf(0.0, t - 1.4))
			return mother + Vector3(sin(t * 0.9) * 2.6, -2.4 + sin(t * 1.7) * 0.7, 3.2)
		2:
			var w := TAU / 22.0
			return Vector3(sin(w * t) * 10.5, -3.6 + sin(2.0 * w * t) * 0.9, -16.0 + sin(2.0 * w * t) * 4.0)
		_:
			var w := TAU / 28.0
			return Vector3(2.0 + sin(w * t) * 6.5, 2.0 + cos(w * t * 1.3) * 1.1, -10.5 + cos(w * t) * 2.4)


## Heading the subject is travelling, for the view to orient bodies.
func subject_heading(i: int) -> Vector3:
	var a := subject_pos(i, clock)
	var b := subject_pos(i, clock + 0.25)
	var d := b - a
	return d.normalized() if d.length_squared() > 0.000001 else Vector3.LEFT


func pan_speed() -> float:
	return Vector2(_yaw_vel, _pitch_vel).length() + _hand


func steady() -> bool:
	return pan_speed() < 0.45 * 0.95 * (fov / WIDE)


func zoom_ratio() -> float:
	return WIDE / fov


func shutter_ready() -> bool:
	return _shutter <= 0.0 and film > 0


## Judge one subject in the current framing.
func judge(i: int) -> Dictionary:
	var rel := subject_pos(i)
	var dist := maxf(0.5, rel.length())
	var half_v := deg_to_rad(fov) * 0.5
	# Where the lens itself shows it, at the shape the picture really has.
	var seen := Basis.from_euler(Vector3(pitch, -yaw, 0.0)).inverse() * rel
	var ahead := maxf(0.001, -seen.z)
	var ny := seen.y / ahead / tan(half_v)
	var nx := seen.x / ahead / (tan(half_v) * aspect)
	var fill := atan(SIZES[i] / dist) / half_v
	var inside := absf(nx) < 0.9 and absf(ny) < 0.9 and seen.z < 0.0
	var stars := 0
	var note := "Out of frame"
	if inside:
		stars = 1
		note = "Too small: zoom in"
		if fill > FILL_HIGH:
			note = "Too close: zoom out"
		elif fill >= FILL_LOW:
			stars += 1
			note = "Good size"
		# The drawn circle is round on every screen.
		var off := Vector2(nx * aspect / ASPECT, ny).length()
		if off < CENTRE:
			stars += 1
			if stars == 3:
				note = "Perfect composition"
		elif stars == 2:
			note = "Good size, centre it"
	return {"subject": i, "stars": stars, "fill": fill, "x": nx, "y": ny, "note": note}


## Best subject in the current frame without spending film (live HUD meter).
func preview() -> Dictionary:
	var best := {"subject": -1, "stars": 0, "fill": 0.0, "x": 0.0, "y": 0.0, "note": "Open water"}
	var best_rank := -1.0
	for i in SUBJECTS.size():
		var j := judge(i)
		var stars: int = j["stars"]
		if stars <= 0:
			continue
		var fill: float = j["fill"]
		# Prefer more stars, then subjects still missing, then closer to ideal fill.
		var rank := float(stars) * 10.0 + (4.0 if not captured[i] else 0.0) - absf(fill - 0.8)
		if rank > best_rank:
			best_rank = rank
			best = j
	return best


func press() -> void:
	if won or failed:
		return
	if _shutter > 0.0:
		return
	if film <= 0:
		return
	_shutter = SHUTTER_GAP
	film -= 1
	flash = 0.35
	tick()
	var shot := preview()
	var subject: int = shot["subject"]
	var stars: int = shot["stars"]
	var note: String = shot["note"]
	if subject >= 0 and not steady():
		stars = maxi(1, stars - 1)
		note = "Blurry: hold still as you shoot"
	var photo := {"subject": subject, "stars": stars, "note": note}
	roll.append(photo)
	last_photo = photo
	if subject < 0:
		say("Empty frame: only water and bubbles", 2.2)
	elif stars >= 2 and not captured[subject]:
		captured[subject] = true
		score += 1
		say("%s photographed  %s" % [SUBJECTS[subject], "*".repeat(stars)], 2.6)
	elif captured[subject]:
		say("%s: you have this one" % SUBJECTS[subject], 2.2)
	else:
		say("%s: %s" % [SUBJECTS[subject], note], 2.4)
	if score >= goal:
		won = true
		say("All 4 creatures photographed", 4.0)
	elif film <= 0:
		failed = true
		say("Roll finished: press R or Space for a fresh roll", 6.0)
