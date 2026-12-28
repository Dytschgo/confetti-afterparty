extends RefCounted
## Cockpit mix for the Rooftop Circuit. Gearing is a sonification of kart
## metres per second. Nothing here feeds torque or input back to the race.
const Race = preload("res://game/scale/activities/neon/kart_race.gd")
const BLOCK := preload("res://assets/audio/circuit/block.wav")
const HEADERS := preload("res://assets/audio/circuit/headers.wav")
const SCRUB := preload("res://assets/audio/circuit/scrub.wav")
const SHIFT := preload("res://assets/audio/circuit/shift.wav")
const OVERRUN := preload("res://assets/audio/circuit/overrun.wav")
const GRID := preload("res://assets/audio/circuit/grid.wav")
const GREEN := preload("res://assets/audio/circuit/green.wav")
const ROAD := preload("res://assets/audio/circuit/road.wav")
const VALVE := preload("res://assets/audio/circuit/valve.wav")
const CHASSIS := preload("res://assets/audio/circuit/chassis.wav")
const LATCH := preload("res://assets/audio/circuit/latch.wav")
const LIMITS := [10.5, 15.5, 20.5, 25.5, 32.0, 38.0, 45.0]
const REDLINE := 16400.0
const IDLE := 3550.0

class PowerUnit:
	var gear := 0
	var rpm := IDLE
	var load := 0.0
	var shift := 0.0
	var blip := 0.0

	func update(kart: Race.Kart, clock: float, index: int, delta: float) -> int:
		var pace := kart.pace()
		var speed := absf(pace)
		var previous := gear
		var gas := maxf(0.0, -kart.pedal if pace < -0.5 else kart.pedal)
		if kart.boost > 0.0:
			gas = 1.0
		# A dead band keeps a held corner from hunting between gears.
		while gear < LIMITS.size() - 1 and speed > LIMITS[gear]:
			gear += 1
		while gear > 0 and speed < LIMITS[gear - 1] * 0.89:
			gear -= 1
		shift = maxf(0.0, shift - delta)
		var change := signi(gear - previous)
		blip = maxf(0.0, blip - delta)
		if change > 0:
			shift = 0.075
			blip = 0.0
		elif change < 0:
			blip = 0.066
			shift = 0.0
		var target := REDLINE * speed / float(LIMITS[gear])
		if gear == 0:
			target = lerpf(IDLE + 3800.0 * gas, REDLINE, speed / LIMITS[0])
		if clock < 0.0 and speed < 0.1:
			# Stagger the rest of the grid as the lights count down.
			if index:
				gas = smoothstep(-2.9, -0.2, clock) * (0.65 + 0.28 * sin(9.0 * clock + index))
			target = IDLE + gas * 8700.0
		elif kart.flying:
			target = lerpf(target, REDLINE, gas)
		elif kart.drift or kart.loose > 0.0:
			target += gas * 1100.0
		if blip > 0.0:
			gas = maxf(gas, 0.80)
			target += 1450.0 * blip / 0.066
		# The two takes already have their own natural pitch variation.
		var response := 32.0 if shift > 0.0 or blip > 0.0 else 15.0
		if clock < 0.0 and speed < 0.1:
			response = 6.5 if target > rpm else 5.0
		rpm = lerpf(rpm, minf(target, REDLINE), 1.0 - exp(-delta * response))
		var throttle := 24.0 if gas > load else 17.0
		load = lerpf(load, gas, 1.0 - exp(-delta * throttle))
		return change

	func revs() -> float:
		return clampf((rpm - IDLE) / (REDLINE - IDLE), 0.0, 1.0)

	func exhaust_pitch() -> float:
		# The recording is already a high-revving V10. It plays at native
		# pitch around 13,000 rpm, where the gearbox spends most of a lap.
		return lerpf(0.74, 1.09, revs())


var engine := PowerUnit.new()
var rivals: Array[AudioStreamPlayer2D] = []
var motors: Array[PowerUnit] = []
var _last_lift := -10.0
var _last_shift := -10.0
var _driver: Race.Kart

func _init(mix: Node) -> void:
	# Use screen panning independent of where the miniature stage is mounted
	# in the hall. Distance and radial velocity are measured at the driver.
	for i in Race.RIVALS:
		var source := AudioStreamPlayer2D.new()
		source.stream = HEADERS
		source.bus = &"World"
		source.volume_linear = 0.0
		source.attenuation = 0.0
		source.max_distance = 100000.0
		mix.add_child(source)
		rivals.append(source)
		motors.append(PowerUnit.new())


func fade(delta: float, volume: float) -> void:
	for source in rivals:
		source.volume_linear *= exp(-delta * 16.0) if volume > 0.001 else 0.0
		if source.volume_linear < 0.0001:
			source.stop()


func advance(mix, race: Race, delta: float, volume: float) -> void:
	var me := race.karts[0]
	if _driver != me:
		# Retrying replaces the karts, but keeps the arcade and its mixer.
		_driver = me
		engine = PowerUnit.new()
		_last_lift = -10.0
		_last_shift = -10.0
		for i in motors.size():
			motors[i] = PowerUnit.new()
		for player: AudioStreamPlayer in mix._cues.values():
			player.stop()
	var pace := me.pace()
	var speed := absf(pace)
	var ratio := speed / Race.TOP
	var clock := race.clock
	var loaded := engine.load > 0.65
	var change := engine.update(me, clock, 0, delta)
	if change and clock >= 0.0 and clock - _last_shift > 0.10:
		mix._cue(SHIFT, 0.20 if change > 0 else 0.14, 1.0 if change > 0 else 0.94)
		_last_shift = clock
	if loaded and engine.load <= 0.65 and speed > 9.0 and clock - _last_lift > 0.42 and clock - _last_shift > 0.09:
		mix._cue(OVERRUN, 0.19, 1.0)
		_last_lift = clock
	var revs := engine.revs()
	var cut := 1.0 - 0.42 * smoothstep(0.0, 0.075, engine.shift)
	# Crossfade the recordings as the motor comes on cam. Keep the intake
	# under the gear changes and let it take over when the driver lifts.
	var high := smoothstep(0.23, 0.76, revs)
	var body := (0.165 + 0.048 * engine.load) * (1.0 - 0.54 * high * engine.load)
	var pipes := (0.032 + 0.241 * engine.load + 0.038 * me.surge) * high * cut
	mix._beds[0].pitch_scale = lerpf(0.86, 1.10, revs)
	mix._beds[0].volume_linear = body * volume if volume > 0.001 else 0.0
	mix._beds[2].pitch_scale = engine.exhaust_pitch()
	mix._beds[2].volume_linear = pipes * volume if volume > 0.001 else 0.0
	mix._bed(1, delta, minf(1.25, ratio) * (0.055 + 0.026 * me.surge), 0.88 + 0.11 * ratio)
	var slip := absf(me.velocity.cross(me.forward()))
	var brake := -me.pedal if pace > 0.0 and me.boost <= 0.0 else 0.0
	var friction := maxf(smoothstep(0.6, 5.5, slip), maxf(0.64 * brake, 0.8 if me.drift else 0.0))
	friction *= 0.0 if me.flying else smoothstep(2.0, 13.0, speed)
	mix._bed(3, delta, friction * 0.155, 0.88 + ratio * 0.11 + friction * 0.05)
	_traffic(race, delta, volume)


func _traffic(race: Race, delta: float, volume: float) -> void:
	var me := race.karts[0]
	var right := Vector2(cos(race.lens.yaw), -sin(race.lens.yaw))
	var center := rivals[0].get_viewport_rect().size * 0.5
	var blend := 1.0 - exp(-delta * 28.0)
	for i in rivals.size():
		var source := rivals[i]
		var car := race.karts[i + 1]
		var motor := motors[i]
		motor.update(car, race.clock, i + 1, delta)
		var offset := car.pos - me.pos
		var distance := sqrt(offset.length_squared() + pow(car.height - me.height, 2))
		if volume <= 0.001 or distance > 38.0:
			if source.playing:
				source.stop()
			source.volume_linear = 0.0
			continue
		var direction := offset / maxf(1.0, distance)
		var closing := direction.dot(me.velocity - car.velocity)
		var doppler := clampf(170.0 / maxf(120.0, 170.0 - closing), 0.88, 1.12)
		var gain := (1.0 - smoothstep(18.0, 38.0, distance)) / (1.0 + distance * distance / 45.0)
		source.position = center + Vector2.RIGHT * center.x * 0.94 * direction.dot(right)
		# Each car occupies a narrow, quieter band behind the driver's motor.
		# A very small offset distinguishes the five starts of the same take.
		source.pitch_scale = motor.exhaust_pitch() * doppler * (0.96 + i * 0.013)
		var level := gain * (0.010 + 0.048 * motor.load) * volume
		source.volume_linear = lerpf(source.volume_linear, level, blend)
		if not source.playing:
			source.play(i * 0.29)
