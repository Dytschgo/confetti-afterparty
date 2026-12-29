extends RefCounted
## Over-the-shoulder camera. Only update() advances damping and the shake RNG.
## Mouse input places the lens immediately so a same-frame click uses the new ray.

const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const RECOIL_RECOVERY := 14.0
const ADS_SENSITIVITY := 0.58
## The lens rides a little above and behind Nick, looking slightly down at the
## ground between him and the Proprietor. Only aiming moves it to his shoulder.
const FOV := 62.0
const Options = preload("res://game/options.gd")
const CAM_PIVOT := 1.55
const CAM_SHOULDER := 0.0
const CAM_DISTANCE := 4.9
const ADS_DISTANCE := 2.65
const ADS_SHOULDER := 0.82
const ADS_FOV := 50.0
const AIM_RANGE := 60.0
const CAM_PULLBACK := 0.9
const CAM_RIPOSTE := 4.3
const RIPOSTE_ASIDE := -0.85
const CAM_MIN_Y := 0.38
## Inside the ruin ring (38 m) so the lens never enters the masonry.
const CAM_MAX_RADIUS := 31.0
const CAM_BOSS_RADIUS := 1.4
const CAM_BOSS_TOP := 5.6
const CAM_BOSS_NEAR := 2.6
const HERO_PITCH := -0.14
## Lock-on looks this much lower than straight at him, within these bounds, so
## the lens stays above Nick and he never hides the arm that is about to fall.
const LOCK_DIP := 0.40
const LOCK_PITCH := [-0.30, -0.10]
## How far the view may tip up for a raised sword, and the share of the upper
## half of the frame its point may use.
const RAISE_PITCH := 0.33
const FRAME_TOP := 0.80
## The last picture. A negative shoulder puts Nick right of the middle, clear of
## the menu on the left.
const END_PITCH := 0.19
const END_DISTANCE := 6.4
const END_SHOULDER := -1.7
const PITCH_MIN := -0.48
const PITCH_MAX := 0.58
const MOUSE_SENSITIVITY := preload("res://game/look_motion.gd").RADIANS_PER_PIXEL

var camera: Camera3D
var yaw := 0.0
var pitch := HERO_PITCH
var cam_dist := CAM_DISTANCE
## Steps out from behind Nick for the riposte, so the blade is seen going in.
var aside := 0.0
var cam_extra := 0.0
## 1 when the Proprietor stands within a sword's length of Nick.
var crowded := 0.0
var sprint_pull := 0.0
var death := 0.0
var shake := 0.0
var recoil_pitch := 0.0
var fov_punch := 0.0
var fov_base := FOV
var lock_offset := Vector2.ZERO
var ads_blend := 0.0
var cam_pivot := Vector3.ZERO
var cam_shoulder := CAM_SHOULDER

## Frame inputs from the encounter. The scene decides which states can aim.
var aiming := false
var tracking := false
var wide := false
## He is in the air or crossing the arena: follow him up.
var leaping := false
## 1 while his sword is raised higher than the frame: look up and give ground.
var raised := 0.0
var defeated := false
## 0 before the end, then 0..1 on the way to the last picture: from behind Nick,
## low, with the morning and the fallen mask in front of him.
var ending := 0.0
var ending_yaw := 0.0
var sprinting := false
var rolling := false
var riposting := false
var hop := 0.0

func reset() -> void:
	yaw = 0.0
	pitch = HERO_PITCH
	cam_dist = CAM_DISTANCE
	cam_extra = 0.0
	aside = 0.0
	sprint_pull = 0.0
	death = 0.0
	ending = 0.0
	shake = 0.0
	raised = 0.0
	recoil_pitch = 0.0
	fov_punch = 0.0
	fov_base = lens()
	lock_offset = Vector2.ZERO
	ads_blend = 0.0

## The player's field of view, in proportion: this camera stands behind Nick.
static func lens() -> float:
	return FOV * Options.fov / Options.BASE_FOV

func sensitivity_scale() -> float:
	return lerpf(1.0, ADS_SENSITIVITY, ads_blend)

func look_at_mouse(relative: Vector2, sensitivity: float, locked: bool) -> void:
	var look: Vector2 = -relative * MOUSE_SENSITIVITY * sensitivity * sensitivity_scale()
	if locked:
		var nudged: Vector2 = (lock_offset + look).limit_length(0.24)
		look = nudged - lock_offset
		lock_offset = nudged
	yaw += look.x
	pitch = clampf(pitch + look.y, PITCH_MIN, PITCH_MAX)
	place_lens(_view_basis())

func _view_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw + aside, 0.0))

func update(delta: float, player_position: Vector3, rig: Rig, rng: RandomNumberGenerator, reduced: bool) -> void:
	var instant := delta <= 0.0
	ads_blend = lerpf(ads_blend, 1.0 if aiming else 0.0, 1.0 if instant else 1.0 - exp(-17.0 * delta))
	var shoulder := lerpf(CAM_SHOULDER, ADS_SHOULDER, ads_blend)
	var pivot := player_position + Vector3(0, CAM_PIVOT + hop * 0.5, 0)
	cam_pivot = cam_pivot.lerp(pivot, 1.0 if instant else 1.0 - exp(-lerpf(11.0, 20.0, ads_blend) * delta))
	if not tracking:
		raised = lerpf(raised, 0.0, 1.0 if instant else 1.0 - exp(-3.5 * delta))
	if tracking and rig != null and not rig.is_shattered():
		# Lean a little towards the hand that is about to strike.
		var watch := rig.core_position()
		if rig.move != &"":
			watch = watch.lerp(rig.hand_position(1 if rig.move in [&"claw", &"snatch"] else 0), 0.18)
		var d := watch - cam_pivot
		var distance := maxf(Vector2(d.x, d.z).length(), 0.01)
		var want_yaw := atan2(-d.x, -d.z) + asin(clampf(shoulder / distance, 0.0, 1.0))
		var want_pitch := atan2(d.y, sqrt(maxf(0.0, distance * distance - shoulder * shoulder)))
		var dip := LOCK_DIP * (0.4 if leaping else 1.0) 
		want_pitch = lerpf(clampf(want_pitch - dip, LOCK_PITCH[0], LOCK_PITCH[1] + (0.12 if leaping else 0.0)), want_pitch, ads_blend)
		# Whatever he raises has to stay inside the frame: it is the cue.
		var over := 0.0
		if rig.move != &"":
			var points: Array = [rig.blade_segment()[1], rig.head_position() + Vector3.UP * 0.9]
			if rig.move in [&"wing_cut", &"plummet"] and rig.move_clock() < 0.68:
				# Lead the takeoff. As he rises, give the framing back to the
				# actual mask and blade so the floor stays in view on descent.
				var lift := 3.25 if rig.move == &"plummet" else 2.0
				points.append(rig.head_position() + Vector3.UP * (0.9 + maxf(0.0, lift - rig.lift_height())))
			if rig.move in [&"overhead", &"false_hour", &"leap"] and rig.move_clock() > 0.15 and rig.move_clock() < float(Rig.MOVES[rig.move].tell) + 0.2:
				# It goes over the top on its way down: leave room for that now.
				points.append(rig.blade_segment()[0] + Vector3.UP * (Rig.BLADE_TO - Rig.BLADE_FROM) * 1.15)
				if rig.move == &"leap" and rig.move_clock() < 0.84:
					# Look up with him as he crouches, not after he is gone.
					points.append(rig.head_position() + Vector3.UP * 3.2)
			for point: Vector3 in points:
				var to := point - (cam_pivot + _view_basis() * Vector3(cam_shoulder, 0.0, cam_dist))
				var ahead := Vector2(to.x, to.z).length()
				over = maxf(over, atan2(to.y, maxf(ahead, 0.5)) - want_pitch - deg_to_rad(lens()) * 0.5 * FRAME_TOP)
		var high := clampf(over / RAISE_PITCH, 0.0, 1.0) * (1.0 - ads_blend)
		raised = lerpf(raised, high, 1.0 if instant else 1.0 - exp(-(15.0 if high > raised else 3.5) * delta))
		want_pitch += RAISE_PITCH * raised
		var k := 1.0 if instant else 1.0 - exp(-(9.0 + 7.0 * raised) * delta)
		yaw = lerp_angle(yaw, want_yaw + lock_offset.x, k)
		pitch = lerpf(pitch, clampf(want_pitch + lock_offset.y, PITCH_MIN, PITCH_MAX), k)
		lock_offset *= exp(-2.8 * delta)
	if defeated:
		death = minf(1.0, death + delta * 0.8)
		if not reduced:
			yaw += delta * 0.18
		pitch = lerpf(pitch, -0.3, 1.0 - exp(-2.0 * delta))
	if ending > 0.0:
		var hold := 1.0 if instant else 1.0 - exp(-lerpf(0.4, 1.9, ending) * delta)
		yaw = lerp_angle(yaw, ending_yaw, hold)
		pitch = lerpf(pitch, END_PITCH, hold)
		shoulder = lerpf(shoulder, END_SHOULDER, smoothstep(0.0, 1.0, ending))
	cam_extra = lerpf(cam_extra, CAM_PULLBACK if wide else 0.0, 1.0 if instant else 1.0 - exp(-2.5 * delta))
	var pull := 0.45 if sprinting and not reduced else 0.0
	sprint_pull = lerpf(sprint_pull, pull, 1.0 if instant else 1.0 - exp(-9.0 * delta))
	var want := lerpf(CAM_DISTANCE + cam_extra + sprint_pull, ADS_DISTANCE, ads_blend)
	crowded = 0.0
	if rig != null and not rig.is_shattered():
		# Give a little ground when he is on top of Nick.
		var gap := Vector2(player_position.x - rig.position.x, player_position.z - rig.position.z).length()
		crowded = 1.0 - smoothstep(3.5, 7.0, gap)
		# Sighting down the gun at his knees must not lose his sword.
		want += 1.4 * ads_blend * crowded
		want += 1.4 * (1.0 - smoothstep(2.0, 5.5, gap)) * (1.0 - ads_blend)
	want += 2.6 * raised
	if riposting:
		want = CAM_RIPOSTE
	elif defeated:
		want = CAM_DISTANCE + 0.8
	elif ending > 0.0:
		want = lerpf(CAM_DISTANCE, END_DISTANCE, smoothstep(0.0, 1.0, ending))
	aside = lerpf(aside, RIPOSTE_ASIDE if riposting and not reduced else 0.0, 1.0 if instant else 1.0 - exp(-(9.0 if riposting else 5.0) * delta))
	var view := _view_basis()
	var offset := view * Vector3(shoulder, 0.0, want)
	var settle := 0.0 if instant else exp(-RECOIL_RECOVERY * delta)
	recoil_pitch *= settle
	fov_punch *= settle
	var allowed := want * clearance(cam_pivot, offset, null)
	# He pushes the lens in, but never onto Nick's neck: up close it looks
	# through him instead.
	var beside := maxf(minf(want, CAM_BOSS_NEAR), want * clearance(cam_pivot, offset, rig))
	var response := 20.0 if ads_blend > 0.01 or riposting else 7.0
	# Contract immediately for walls. The ADS blend already eases the boom in.
	cam_dist = minf(allowed, lerpf(cam_dist, minf(want, beside), 1.0 if instant else 1.0 - exp(-(response if beside >= cam_dist else 13.0) * delta)))
	cam_shoulder = shoulder * cam_dist / maxf(want, 0.01)
	shake = maxf(0.0, shake - delta * 2.5)
	var jitter := Vector3.ZERO
	if shake > 0.0 and not reduced:
		jitter = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), 0.0) * shake * 0.09
	place_lens(view, jitter)
	var want_fov := lens()
	if not reduced:
		if sprinting:
			want_fov += 3.0
		if riposting:
			want_fov -= 9.0
		# A slight lift of the frame at the top of a jump.
		want_fov += 2.0 * clampf(hop / 1.88, 0.0, 1.0)
	fov_base = lerpf(fov_base, want_fov, 1.0 if instant or reduced else 1.0 - exp(-response * delta))
	camera.fov = lerpf(fov_base, lerpf(ADS_FOV, 60.0, crowded), ads_blend) + fov_punch

## Mouse motion and a trigger press can arrive before the next step. Update
## the lens immediately without advancing follow damping, shake or recovery.
func place_lens(view: Basis, jitter := Vector3.ZERO) -> void:
	var pos := cam_pivot + view * (Vector3(cam_shoulder, 0.0, cam_dist) + jitter)
	pos.y = maxf(pos.y, CAM_MIN_Y)
	camera.global_transform = Transform3D(view * Basis(Vector3.RIGHT, recoil_pitch), pos)

## Weapon kick on the camera: a pitch bump and an FOV punch (negative zooms in).
func kick(pitch_delta: float, fov_delta: float, reduced: bool) -> void:
	if reduced:
		return
	recoil_pitch = minf(recoil_pitch + pitch_delta, 0.12)
	fov_punch = clampf(fov_punch + fov_delta, -8.0, 0.0)

## Fraction of the boom that is clear: inside the arena rim and outside the
## Proprietor's body column.
func clearance(pivot: Vector3, offset: Vector3, rig: Rig) -> float:
	var t := 1.0
	var p := Vector2(pivot.x, pivot.z)
	var v := Vector2(offset.x, offset.z)
	var a := v.length_squared()
	if a < 0.000001:
		return 1.0
	var b := 2.0 * p.dot(v)
	var c := p.length_squared() - CAM_MAX_RADIUS * CAM_MAX_RADIUS
	if c < 0.0:
		var exit := (-b + sqrt(maxf(0.0, b * b - 4.0 * a * c))) / (2.0 * a)
		t = minf(t, exit)
	if rig != null and not rig.is_shattered():
		var q := p - Vector2(rig.position.x, rig.position.z)
		var bb := 2.0 * q.dot(v)
		var cc := q.length_squared() - CAM_BOSS_RADIUS * CAM_BOSS_RADIUS
		var disc := bb * bb - 4.0 * a * cc
		if cc > 0.0 and disc >= 0.0:
			var enter := (-bb - sqrt(disc)) / (2.0 * a)
			if enter > 0.0 and enter < t and pivot.y + offset.y * enter < CAM_BOSS_TOP:
				t = enter
	return clampf(t - 0.04, 0.15, 1.0) if t < 1.0 else 1.0
