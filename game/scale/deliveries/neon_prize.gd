extends Node3D
## What a won game does on the arena floor. The drums put the player in the
## spotlight, where every scrap pays twice. The race sends the pace kart
## round the crowd floor and the pinball rolls right across it: both clear a
## lane into the bag. One prize at a time; the next one waits.
const Circuit = preload("res://game/scale/maps/neon/circuit.gd")
const Fabrication = preload("res://game/scale/maps/neon/fabrication.gd")
const SHAFT := preload("res://game/scale/shaft.gdshader")
const ThemeKit = preload("res://ui/ui_theme.gd")
const KART := preload("res://assets/audio/arcade/kart.wav")
const SURGE := preload("res://assets/audio/arcade/surge.wav")
const IMPACT := preload("res://assets/audio/arcade/impact.wav")
const PLUNGER := preload("res://assets/audio/arcade/plunger.wav")
const Show = preload("res://game/scale/deliveries/neon_show.gd")
const HOOP := 2.5
const RIG := Vector3(0,11.3,-8.72)
const SOLO := 30.0
const SOLO_BOOST := &"drum_solo"
## The spotlight pays for at most this many scraps.
const SOLO_LIMIT := 1500000
const DELAY := 1.0
const LAP := [Vector2(-11.0,-0.5),Vector2(-9.4,4.4),Vector2(-4.0,5.9),Vector2(4.0,5.9),Vector2(9.4,4.4),
	Vector2(10.4,-0.5),Vector2(9.0,-4.9),Vector2(4.0,-5.6),Vector2(-4.0,-5.6),Vector2(-9.0,-4.9),Vector2(-11.0,-0.5)]
const BOUNCES := [Vector2(11.2,-0.5),Vector2(4.2,5.9),Vector2(-3.4,-5.8),Vector2(-9.6,2.6),Vector2(-4.6,5.9),
	Vector2(2.6,-5.8),Vector2(9.4,2.4),Vector2(11.2,-0.5)]
const KART_SPEED := 8.0
const BALL_SPEED := 9.0
const LANE := 0.95
const BALL_RADIUS := 0.62

var host: Node3D
var calm := false
var waiting: Array[int] = []
var active := -1
var _wait := 0.0
var _legacy_left := 0.0
var _counted := 0
var _solo_units := 0
var _paid := 0
var _taken := 0
var _path := PackedVector2Array()
var _marks := PackedFloat32Array()
var _run := 0.0
var _length := 0.0
var _pulse := 0.0
var _height := 0.0
var _heading := Vector2.ZERO
var _corner := 0
var _runner: MeshInstance3D
var _spot: SpotLight3D
var _beam: MeshInstance3D
var _hoop: MeshInstance3D
var _mark := Vector3.ZERO
var _voice := AudioStreamPlayer3D.new()

func setup(hall: Node3D, still: bool) -> void:
	host = hall
	host.tour.paper_collected.connect(_pay_pickup)
	calm = still
	name = "GamePrize"
	_voice.bus = &"World"
	_voice.unit_size = 9.0
	_voice.max_db = -4.0
	_voice.max_polyphony = 2
	add_child(_voice)

func launch(site: int) -> void:
	if site not in waiting:
		waiting.append(site)
	_wait = DELAY

func _process(delta: float) -> void:
	if not host or not host.playing or (host.arcade and host.arcade.active()):
		if _voice.playing:
			_voice.stop()
		return
	if active < 0:
		if waiting.is_empty():
			return
		_wait -= delta
		if _wait <= 0.0:
			_start(waiting.pop_front())
		return
	if active == 0:
		_solo(delta)
	else:
		_roll(delta)

func _exit_tree() -> void:
	if active == 0 and host and host.journey:
		host.journey.boosts.end(SOLO_BOOST)

func _start(site: int) -> void:
	active = site
	_paid = 0
	_taken = 0
	match site:
		0:
			_counted = 0
			_solo_units = 0
			_light()
			if host.journey:
				host.journey.boosts.grant(SOLO_BOOST,SOLO,{"label":"Double Pay","short":"Double",
					"icon":"res://assets/art/boosts/boost_all.png","color":Color("ffe177")})
			else:
				_legacy_left = SOLO
			host._message("In the spotlight   ·   Double pay for 30 s, up to 1.5M pieces")
			_sound(SURGE,0.6)
		1:
			_track(LAP,true)
			_runner = _kart()
			host._message("Pace kart on the floor   ·   It clears a lane")
			_sound(KART,0.58)
		2:
			_track(BOUNCES,false)
			_runner = _ball()
			host._message("Multiball!   ·   It rolls you a clear lane")
			_sound(PLUNGER,0.8)
	host.notice_time = 4.0

func _end(words: String) -> void:
	active = -1
	_wait = DELAY
	if _runner:
		_runner.queue_free()
		_runner = null
	if _spot:
		_spot.queue_free()
		_spot = null
	if _hoop:
		_hoop.queue_free()
		_hoop = null
	if _beam:
		_beam.queue_free()
		_beam = null
	if not words.is_empty():
		host._message(words)

func _sound(stream: AudioStream, gain: float) -> void:
	var level: float = host.volume*gain*(0.45 if host._audio and host._audio.speaking() else 1.0)
	if level > 0.0001:
		_voice.pitch_scale = randf_range(0.94,1.08) if stream == IMPACT else 1.0
		_voice.stream = stream
		_voice.volume_linear = level
		_voice.play()

# ---- the drum solo ----

func _light() -> void:
	_mark = host.eye.global_position-Vector3(0,1.5,0)
	if not host.low:
		_spot = SpotLight3D.new()
		_spot.light_color = Color("ffd98c")
		_spot.light_energy = 7.0
		_spot.spot_range = 34.0
		_spot.spot_angle = 9.0
		_spot.spot_attenuation = 0.5
		_spot.spot_angle_attenuation = 0.4
		add_child(_spot)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.16
	cone.bottom_radius = 2.3
	cone.height = 1.0
	cone.radial_segments = 32
	cone.rings = 0
	cone.cap_top = false
	cone.cap_bottom = false
	_beam = MeshInstance3D.new()
	_beam.mesh = cone
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var haze := ShaderMaterial.new()
	haze.shader = SHAFT
	haze.set_shader_parameter("hue",Color("ffd98c"))
	haze.set_shader_parameter("strength",0.42)
	_beam.material_override = haze
	add_child(_beam)
	# The player stands inside the beam, so a gold tube shows its edge.
	var edge := PackedVector2Array()
	for i in 65:
		edge.append(Vector2(0,-HOOP).rotated(TAU*i/64))
	var gold := ShaderMaterial.new()
	gold.shader = Show.LIGHT
	gold.set_shader_parameter("tint",Color("ffc85a"))
	gold.set_shader_parameter("gain",0.9)
	_hoop = MeshInstance3D.new()
	_hoop.mesh = Show._curtain(edge)
	_hoop.material_override = gold
	_hoop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hoop)
	_shine()

func _shine() -> void:
	var to := _mark-RIG
	var axis := to.normalized()
	if _spot:
		_spot.look_at_from_position(RIG,_mark)
	_hoop.position = Vector3(_mark.x,_mark.y-0.55,_mark.z)
	var side := axis.cross(Vector3.RIGHT).normalized()
	_beam.global_transform = Transform3D(Basis(side.cross(-axis).normalized(),-axis*to.length(),side),RIG+to*0.5)

## The badge ticks in physics before a sweep. Rendering can be a frame
## ahead or behind, so only the standalone Tour needs a separate clock.
func _solo_over() -> bool:
	if _counted >= SOLO_LIMIT:
		return true
	return not host.journey.boosts.has(SOLO_BOOST) if host.journey else _legacy_left <= 0.0

## The shop can open between a pickup and the next frame. Price only the
## new pieces now and keep any change until the end of this solo.
func _pay_pickup(amount: int) -> void:
	if active != 0 or _solo_over():
		return
	var fresh := mini(amount,SOLO_LIMIT-_counted)
	_counted += fresh
	var before := _paid
	if host.journey:
		_solo_units += host.journey.kit.sale_units(fresh)
		_paid = _solo_units/host.journey.kit.DOLLAR
		host.journey.boosts.relabel(SOLO_BOOST,"Double  "+ThemeKit.short_count(SOLO_LIMIT-_counted))
	else:
		_paid = _counted/1000
	host.tour.cash += _paid-before
	host.dirty = true

func _solo(delta: float) -> void:
	if not host.journey:
		_legacy_left -= delta
	# The light stays a step ahead, so the player sees it on the paper.
	var ahead: Vector3 = -host.eye.global_basis.z
	ahead.y = 0.0
	var want: Vector3 = host.eye.global_position+ahead.normalized()*2.0
	want.y = host.field.height(Vector2(want.x,want.z))
	_mark = _mark.lerp(want,1.0-exp(-(12.0 if calm else 5.0)*delta))
	_shine()
	if _solo_over():
		if host.journey:
			host.journey.boosts.end(SOLO_BOOST)
		_end(("1.5M pieces at double pay" if _counted >= SOLO_LIMIT else "Drum solo over")+"   ·   It paid $"+ThemeKit.short_count(_paid))

# ---- the kart and the ball ----

func _track(points: Array, smooth: bool) -> void:
	_path = lane_points(points,smooth)
	_marks.resize(_path.size())
	_length = 0.0
	for i in range(1,_path.size()):
		_length += _path[i-1].distance_to(_path[i])
		_marks[i] = _length
	_run = 0.0
	_pulse = 0.0
	_corner = 1
	_heading = (_path[1]-_path[0]).normalized()
	_height = host.field.footing(_path[0])

static func lane_points(points: Array, smooth: bool) -> PackedVector2Array:
	if not smooth:
		return PackedVector2Array(points)
	var curve := Curve2D.new()
	for i in points.size():
		var before: Vector2 = points[i-1] if i else points[-2]
		var after: Vector2 = points[i+1] if i+1 < points.size() else points[1]
		var pull := (after-before)*0.18
		curve.add_point(points[i],-pull,pull)
	return curve.tessellate_even_length(4,0.4)

func _kart() -> MeshInstance3D:
	var shop := Circuit.new()
	shop.low = host.low
	shop._pace_kart()
	var part := shop.bake(self,"LaneKart")
	return part

func _ball() -> MeshInstance3D:
	var shop := Fabrication.new()
	shop.low = host.low
	shop.sphere(Vector3.ZERO,BALL_RADIUS,Fabrication.CHROME,32)
	# Gold hoops and stars, so that it can be seen rolling.
	for axes: Basis in [Basis.IDENTITY,Fabrication.FRONT]:
		shop.ring(Vector3.ZERO,BALL_RADIUS*0.99,0.05,0.04,Fabrication.GOLD,40,axes)
	for side: float in [-1.0,1.0]:
		shop.star(Vector3(0,0,side*BALL_RADIUS*0.97),0.26,0.06,Fabrication.PINK,
				Basis.IDENTITY if side > 0.0 else Basis(Vector3.UP,PI))
	return shop.bake(self,"MultiBall")

func _roll(delta: float) -> void:
	var kart := active == 1
	_run += delta*(KART_SPEED if kart else BALL_SPEED)*smoothstep(-0.8,1.5,minf(_run,_length-_run)+0.2)
	if _run >= _length-0.25:
		_end("Lane clear   ·   %s in the bag" % ThemeKit.short_count(_taken) if _taken else "")
		return
	while _corner < _path.size()-1 and _marks[_corner] < _run:
		_corner += 1
		if not kart:
			_sound(IMPACT,0.6)
	var a := _path[_corner-1]
	var b := _path[_corner]
	var at := a.lerp(b,(_run-_marks[_corner-1])/maxf(0.001,_marks[_corner]-_marks[_corner-1]))
	var way := (b-a).normalized()
	var before := _runner.position
	var top: float = host.field.footing(at)
	_height = lerpf(_height,top,1.0-exp(-9.0*delta))
	if kart:
		_heading = _heading.slerp(way,1.0-exp(-9.0*delta)) if _heading.dot(way) > -0.99 else way
		var nose: float = host.field.footing(at+_heading*0.9)
		var tail: float = host.field.footing(at-_heading*0.9)
		var pitch := 0.0 if calm else clampf((nose-tail)*0.35,-0.35,0.35)
		_runner.transform = Transform3D(Basis(Vector3.UP,atan2(_heading.x,_heading.y))*Basis(Vector3.RIGHT,-pitch),
			Vector3(at.x,_height,at.y))
	else:
		_runner.position = Vector3(at.x,_height+BALL_RADIUS,at.y)
		if _run > 0.3:
			var step := _runner.position-before
			var turn := Vector3(step.z,0,-step.x)
			if turn.length() > 0.0001:
				_runner.basis = (Basis(turn.normalized(),turn.length()/BALL_RADIUS)*_runner.basis).orthonormalized()
	_voice.position = _runner.position
	if kart and not _voice.playing:
		_sound(KART,0.58)
	_pulse -= delta
	if _pulse <= 0.0:
		_pulse = 0.10
		_clear(at)

## Paper under the runner goes into the bag like any other sweep.
func _clear(at: Vector2) -> void:
	var field = host.field
	var space: int = host.tour.capacity()-host.tour.bin
	if space <= 0 or field.live_count <= 0 or host._unloading():
		return
	field.taken.clear()
	field.dirty_prefix = 0
	var eye := Vector3(at.x,field.height(at)+3.0,at.y)
	var count: int = field._take_disc(eye,Vector3(at.x,0,at.y),space,LANE,false)
	if count <= 0:
		return
	if not host.tour.collect(count):
		push_error("Invalid lane collection")
		return
	_taken += count
	if host.journey:
		host.journey.commit_main_pickup()
	host.dirty = true
	host.view.apply_pull(true)
	if host.link:
		host.link.refresh()
	if field.live_count == 0:
		host._after_skill_pickup()
	host._update_hud()
