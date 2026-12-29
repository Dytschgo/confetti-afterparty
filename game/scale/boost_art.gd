extends Node3D
## The badge, motor lamps and folding wings move with the authored parts.
## Rebuild only on a purchase or contract change. No per-frame mesh uploads.
const Mould = preload("res://game/scale/maps/mould.gd")
const BoostFx = preload("res://ui/boost_fx_overlay.gd")
const Art := preload("res://ui/ui_assets.gd")
const DYES := ["29dece", "ff9c48", "49deff", "b596ff", "ffcc52", "77ffc8", "ff823d", "6bffff", "ffc34d"]
const STEEL := Color("c5c3bc")
const BRASS := Color("dfac5d")
const SKILL_ART := ["icon_speed", "icon_width", "icon_capacity"]
static var _icons := {}

# Local enamel overrides preserve the showroom machine, grip, hose and sockets.
# A pale crown and contrasting chassis make each upgrade readable even in Low.
const PAINT := [
	["156565","f2dfbc","ec6846"],
	["343d43","ef8b38","ffda82"],
	["125175","b9ecf6","29cbee"],
	["472969","8368b3","f6c674"],
	["39464a","f0b430","292c34"],
	["0a4051","d5e3e3","39f4ce"],
	["542420","c78641","ff6e27"],
	["087f96","e8e1ff","58fff4"],
	["312832","202733","ffbf50"]
]
const SHELL := preload("res://game/scale/drive_enamel.gdshader")
const FITTINGS := preload("res://game/scale/drive_fittings.gdshader")
# Named parts from scripts/blender/polish_hotel.py, already in socket space.
const KIT := preload("res://assets/props/rebuild/hotel_vacuum_kit.glb")
static var _parts := {}
var _metal: ShaderMaterial
var _model: Node3D
var _shoulder: Node3D
var _rack: Node3D
var _engines: Array[Node3D] = []
var _pleats: Array[Node3D] = []
var _crosshead: Node3D
var _coupler: Node3D
var _cartridges: Array[Node3D] = []
var _fins: Array[MeshInstance3D] = []
const MOTOR_SEATS := [0.0225, 0.0545, 0.097, 0.106, 0.096, 0.1075, 0.104, 0.109, 0.082]
const FIN_PITCH := 0.033
const FIT_TRAVEL := 0.019
const PISTON_DURATION := 0.32
var piston_time := 0.0
# Three independent water wheels, built once on fitting / room change.
var _turbines: Array[MeshInstance3D] = []
var _jets := false
var _riptide_low := false
var riptide_time := 0.0
var _turbine_turn := 0.0
const JET_DURATION := 0.36
var _piston_low := false
var _purchase_slot := -1
var _deploy := 0.0
var _badge: Node3D
var _shoe: Node3D
var _arms: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _lamps: Array[MeshInstance3D] = []
# Shared lamps are cast white and take the colour of the fitted machine.
var _lamp_dyes: Array[Color] = []
var _level := -1
var _star_finish := false
var _star: MeshInstance3D
var _motor := 0
var _pressure := 0.0
var _overdrive := 0.0
var _flywheel := 0.0
var _boost_wheel := 0.0
var _load := 0.0
var _compression := 0.0
var _enamels: Array[ShaderMaterial] = []
var _last_light := Vector3(-1,0,0)
var _phase := 0.0
var _drive := 0.0
var _style := ""
var _flash := 0.0
var _boost_intensity := 0.0
var _boost_color := Color("ffab35")
var _boost_phase := 0.0
var _boost_quiet := false
var _model_y := 0.0
var _thrum_active := false
var _accent := Color.TRANSPARENT
var _base_dye := STEEL

func set_boost_visual(intensity: float, tag: StringName, quiet := false) -> void:
	_boost_intensity = clampf(intensity, 0.0, 1.0)
	if _boost_intensity > 0.01:
		_boost_color = BoostFx.color_for(tag)
	_boost_quiet = quiet

# Before Motor I the hotel has no fitted instrument. Only show a small
# spinning indicator while charged, leaving the original paint untouched.
func setup_stock(tool_model: Node3D) -> void:
	setup(tool_model)
	_metal = _fittings(STEEL,STEEL)
	var rotor := _part("StockRotor",_badge)
	rotor.position.z = 0.035
	_spinners.append(rotor)
	_light("DialLamp",_badge,STEEL).position = Vector3(0.042,0.0445,0.012)

static func skill_icon(branch: int) -> Texture2D:
	return Art.tex(SKILL_ART[clampi(branch, 0, 2)])

static func motor_icon(motor: int) -> Texture2D:
	return _stamp(PAINT.size() + clampi(motor, 0, 4))

static func icon(rank: int) -> Texture2D:
	return Art.tex("item_vac") if rank <= 0 else _stamp(mini(rank, PAINT.size()-1))

# Small stamped-metal emblems. Paths stay separate from the UI plates, so
# they also fit existing shop wells and the small physical tool instrument.
static func _stamp(index: int) -> Texture2D:
	if _icons.has(index):
		return _icons[index]
	var ink: String = DYES[index] if index < PAINT.size() else "36ebcc"
	var stamp := ""
	match index:
		1:
			for x in [33,95]:
				stamp += '<g transform="translate(%d,64)"><circle r="30" fill="url(#rim)"/><circle r="24" fill="#14252b"/>' % x
				for a in range(0,360,72):
					stamp += '<path transform="rotate(%d)" fill="url(#dye)" stroke="none" d="M0 0Q-20 -10 -7 -21L6 -21Q-3 -15 4 -2Z"/>' % a
				stamp += '<circle r="7" fill="url(#rim)"/></g>'
		2:
			stamp = '<path fill="url(#rim)" d="M2 64L39 28V49H89V28L126 64L89 100V79H39V100Z"/>'
			stamp += '<path fill="url(#dye)" d="M23 27L32 10H96L105 27ZM23 101H105L96 118H32Z"/>'
		3:
			for a in [0,120,240]:
				stamp += '<path transform="rotate(%d,64,64)" fill="url(#dye)" d="M65 56Q80 10 17 32Q89 -28 114 44Q82 28 65 56Z"/>' % a
			stamp += '<circle cx="64" cy="64" r="15" fill="url(#rim)"/>'
		4:
			stamp = '<path fill="url(#rim)" d="M20 54L32 22H96L108 54L124 65V96H4V65Z"/><rect x="29" y="38" width="70" height="14" rx="6" fill="url(#dye)"/><rect x="10" y="70" width="108" height="30" rx="12" fill="#1d282b"/>'
			for x in [16,38,60,82]:
				stamp += '<path fill="url(#dye)" d="M%d 77h14l10 17h-14Z"/>' % x
		5:
			stamp = '<path fill="url(#rim)" d="M64 3L78 37L114 14L103 50L125 64L94 80L102 114L76 99L64 125L52 99L26 114L34 80L3 64L25 50L14 14L50 37Z"/><path fill="url(#dye)" d="M64 23L77 51L106 64L77 77L64 105L51 77L22 64L51 51Z"/>'
		6:
			stamp = '<path fill="url(#rim)" d="M9 38L52 12H94L119 40L103 48H25ZM14 98H114L108 116H20Z"/>'
			for y in [42,60,78]:
				stamp += '<path transform="translate(0 %d)" fill="url(#dye)" d="M24 0H104L118 10L103 20H25L10 10Z"/>' % y
		7:
			stamp = '<circle cx="63" cy="63" r="57" fill="url(#rim)"/><circle cx="63" cy="63" r="49" fill="#153e54"/>'
			stamp += '<path fill="url(#dye)" d="M64 109C11 109 3 39 55 23C107 7 137 76 82 90C47 100 26 58 62 46C79 41 96 60 77 71Q83 53 66 58Q51 71 72 76C106 77 95 32 60 37C22 47 36 92 64 109Z"/>'
		8:
			stamp = '<path fill="url(#dye)" d="M1 30H120V46H14ZM1 53H113V69H16ZM8 76H113V92H27Z"/>'
			stamp += '<circle cx="83" cy="65" r="42" fill="url(#rim)"/><circle cx="83" cy="65" r="33" fill="#172028"/>'
			for a in range(0,360,45):
				stamp += '<path transform="rotate(%d,83,65)" fill="url(#dye)" stroke="none" d="M79 65L80 33H86L87 65Z"/>' % a
			stamp += '<circle cx="83" cy="65" r="12" fill="url(#rim)"/><path fill="url(#rim)" d="M13 98L92 80L97 91L18 111Z"/>'
		_:
			stamp = '<rect x="4" y="26" width="120" height="78" rx="17" fill="url(#rim)"/><rect x="12" y="34" width="104" height="62" rx="10" fill="#1c282c"/>'
			for i in 4:
				stamp += '<path fill="%s" d="M%d 42h15l14 22l-14 22h-15l14 -22Z"/>' % ["url(#dye)" if i < index-PAINT.size() else "#5e6a6e",16+i*22]
	var svg := """<svg width="128" height="128" xmlns="http://www.w3.org/2000/svg"><defs>
	<linearGradient id="rim" x2="22%%" y2="100%%"><stop stop-color="#fff5db"/><stop offset=".36" stop-color="#c7bfb0"/><stop offset=".54" stop-color="#fffaeb"/><stop offset="1" stop-color="#696b71"/></linearGradient>
	<linearGradient id="dye" x2="25%%" y2="100%%"><stop stop-color="#fffbd9"/><stop offset=".28" stop-color="#%s"/><stop offset=".72" stop-color="#%s"/><stop offset="1" stop-color="#173a40"/></linearGradient>
	</defs><g stroke="#15191a" stroke-width="3" stroke-linejoin="round">%s</g></svg>""" % [ink, ink, stamp]
	var image := Image.new()
	if image.load_svg_from_string(svg, 1.5) != OK:
		return Art.tex("icon_speed")
	image.generate_mipmaps()
	_icons[index] = ImageTexture.create_from_image(image)
	return _icons[index]

func setup(tool_model: Node3D) -> void:
	_model = tool_model
	# Both shoulders are above the wheel tread and below the hose inlet.
	# The left cheek faces the player in the 77-degree first-person framing.
	_shoulder = Node3D.new()
	_shoulder.name = "MotorHousing"
	_shoulder.rotation.y = -1.16
	_shoulder.position = Vector3(-0.256,0.403,0.145)
	tool_model.add_child(_shoulder)
	_rack = Node3D.new()
	_rack.name = "UpgradeRack"
	_rack.position = Vector3(-0.019,0.198,0.351)
	tool_model.add_child(_rack)
	_badge = Node3D.new()
	_badge.name = "DriveInstrument"
	tool_model.add_child(_badge)
	# Rear radius is measured from a moving centreline. The skirt ends
	# at z=.347 and the dome at .331 here. Seat the rim across both.
	_badge.position = Vector3(-0.036,0.407,0.343)
	_badge.rotation.x = -0.17
	_shoe = Node3D.new()
	_shoe.name = "IntakeRails"
	tool_model.get_node("Nozzle").add_child(_shoe)
	# The nozzle insert tops out at y=0.176 in model space. The deployed
	# rollers sit above the insert while the rails stay inside its shoulders.
	_shoe.position = Vector3(0,0.073,0.048)

func configure(rank: int, motor: int, skills: Array, jets := false, low := false) -> void:
	_jets = jets
	_riptide_low = low
	var key := str([rank,motor,skills,jets,low and jets])
	if _style == key:
		return
	var repaint := rank != _level
	_flash = 0.0 if _level < 0 else 1.0
	if repaint:
		_deploy = _flash
	_style = key
	_purchase_slot = motor-1 if _level == rank and motor > _motor else -1
	_level = clampi(rank,0,PAINT.size()-1)
	_badge.show()
	piston_time = 0.0
	_motor = clampi(motor,0,4)
	_turbines.clear()
	_turbine_turn = 0.0
	riptide_time = 0.0
	_arms.clear()
	_spinners.clear()
	_lamps.clear()
	_lamp_dyes.clear()
	_engines.clear()
	_pleats.clear()
	_crosshead = null
	_coupler = null
	_cartridges.clear()
	_fins.clear()
	for holder in [_badge,_shoe,_rack,_shoulder]:
		for part in holder.get_children():
			part.free()
	var dye := Color(DYES[_level])
	_base_dye = dye
	_metal = _fittings(dye,BRASS if _level >= 3 else STEEL)
	if repaint:
		_paint()
	_engine()
	if _motor:
		_cooling_stack()
	_power_cells(dye)
	# The backlight below the slide rails stays visible from the player's end
	# of the shoe even as the hose draws up to the lens.
	_part("IntakeSpine",_shoe)
	_light("IntakeBand%d" % (5+2*mini(_level,5)),_shoe,dye)
	# Brass notches record permanent branches independently of the motor.
	var face: Array = [["Instrument",Vector3.ZERO]]
	for branch in 3:
		for pip in 2:
			face.append(["SkillPip" if skills[branch] > pip else "SkillPipOff",
				Vector3(0.014+branch*0.023,-0.028+pip*0.012,0)])
	_cluster(face,_badge)
	var bulbs: Array = [["DialLamp",Vector3.ZERO]]
	for pip in _motor:
		bulbs.append(["MotorLamp",Vector3(0.017+pip*0.017,0.016,0)])
	_lamp(_cluster(bulbs,_badge),dye)
	if _level <= 1:
		# Upgrade the single turbine to two opposed rotors.
		for side in ([0] if _level == 0 else [-1,1]):
			var rotor := _part("Needle%d" % _level,_badge)
			rotor.position = Vector3(-0.042+0.0185*side,0.003,0.0295)
			_spinners.append(rotor)
	else:
		var emblem := Sprite3D.new()
		emblem.texture = icon(_level)
		emblem.position = Vector3(-0.042,0.003,0.0325)
		emblem.pixel_size = 0.070 / maxf(emblem.texture.get_width(),emblem.texture.get_height())
		emblem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_badge.add_child(emblem)
		if _level in [3,5,7]:
			_spinners.append(emblem)
		for side in [-1,1]:
			_arm(side,dye)
	if jets and _level==7:
		# Frame the two existing pearl rotors and the visible shoulder clock.
		# The three faces stand just proud of the bolt heads and axle.
		for side in [-1,1]:
			_water_wheel("RiptideLeft" if side<0 else "RiptideRight",_arms[0 if side<0 else 1],
				Vector3(side*0.058,0.039,0.191))
		_water_wheel("RiptideShoulder",_shoulder,Vector3(0,0,0.058))
	animate(0.0,false,false)

func _water_wheel(part: String, parent: Node3D, centre: Vector3) -> void:
	var wheel := _part(part,parent)
	# The jet tints this face alone, on top of its own enamel and brass.
	var face := StandardMaterial3D.new()
	face.vertex_color_use_as_albedo = true
	face.vertex_color_is_srgb = true
	face.metallic = 0.25
	face.roughness = 0.3
	face.rim_enabled = true
	face.rim = 0.35
	wheel.material_override = face
	wheel.name = "Riptide"
	wheel.position = centre
	_turbines.append(wheel)

func jet() -> void:
	# Only the Nautilus has the visible wheels. Every fitted head gets the HUD cue.
	if _jets:
		riptide_time = JET_DURATION

func _run_jets(delta: float, turbo: float) -> void:
	# A dry miss cannot re-trigger a stroke. A sustained pull keeps the
	# turbine turning without snapping the angle on each fresh packet.
	var old := riptide_time
	if delta <= 0.0:
		return
	riptide_time = maxf(0.0,old-delta)
	var load := smoothstep(0.0,0.24,riptide_time)
	if not _riptide_low:
		var travel := minf(delta,old)*load*(1.0+turbo) + delta*0.32*turbo*(1.0-load)
		_turbine_turn = fposmod(_turbine_turn+travel*9.5,TAU)
	for i in _turbines.size():
		var face := _turbines[i]
		var mat := face.material_override as StandardMaterial3D
		mat.albedo_color = Color(1.0-0.58*load,1.0,1.0)
		if not _riptide_low:
			face.rotation.z = _turbine_turn*(-1.0 if i==0 else 1.0)
			face.position.z = (0.058 if i==2 else 0.191)+0.008*load

# The saddle slides on top of the straight shoe. The three late heads share
# its centreline and the same end stops, while their crowns clear the hose.
func _arm(side: int, dye: Color) -> void:
	var tag := ("%d" % maxi(_level,6) if _level >= 6 else "2") + ("Left" if side < 0 else "Right")
	var arm := _part("Arm"+tag,_shoe)
	_arms.append(arm)
	# Late heads carry their own lamp colours in the casting.
	_light("ArmLamp"+tag,arm,dye if _level < 6 else Color.WHITE)
	if _level >= 6:
		arm.name = ["BlastStacks","PearlNacelle","ExpressWing"][_level-6] + ("Left" if side < 0 else "Right")
		if _level == 7:
			var impeller := _part("ArmRotor7",arm)
			impeller.position = Vector3(side*0.058,0.039,0.166)
			_engines.append(impeller)
	elif _level >= 4:
		var fan := _part("IntakeReel",arm)
		fan.position = Vector3(side*0.007,0.038,0.019)
		fan.rotation.x = -PI/2
		_spinners.append(fan)

func take_load(count: int, limit: int) -> void:
	if count <= 0 or limit <= 0:
		return
	# A loaded pulse pulls the engine against its mounts. Leave room for
	# successive impacts and never kick the camera or the intake pivot.
	var hit := sqrt(clampf(float(count)/limit,0.0,1.0))
	_load += (1.0-_load)*hit

# Called only by a committed charged pull. A dry trigger, an ordinary
# intake stroke and a shockwave must never wind the eccentric.
func strike_piston(low := false) -> void:
	if _level == 8:
		piston_time = PISTON_DURATION
		_piston_low = low

# Exact integral of smoothstep(x) along a linear ramp, including any
# time spent at the stop. Phase stays continuous at reversals and hitches.
func _travel(a: float, b: float, rate: float, dt: float) -> float:
	var ramp := absf(b-a)/rate
	var area := b*b*b*(1.0-0.5*b) - a*a*a*(1.0-0.5*a)
	return absf(area)/rate + maxf(0.0,dt-ramp)*smoothstep(0,1,b)

func animate(delta: float, active: bool, alt: bool) -> void:
	var charged := _boost_intensity > 0.01
	var turbo := 0.0
	if _level < 0:
		_badge.visible = charged
	if charged and not _boost_quiet and not _riptide_low:
		if not _thrum_active:
			_model_y = _model.position.y
			_thrum_active = true
		_boost_phase = fposmod(_boost_phase + delta * 8.0, TAU)
		turbo = 1.6 * sqrt(_boost_intensity)
		_model.position.y = _model_y + 0.0022 * _boost_intensity * sin(_boost_phase * 6.0)
	elif _thrum_active:
		_model.position.y = _model_y
		_thrum_active = false
	if riptide_time > 0.0 or (turbo > 0.0 and not _turbines.is_empty()):
		_run_jets(delta, turbo)
	var rate := 5.0 if active else 2.0
	var boost_rate := 4.0 if alt else 2.7
	var next := move_toward(_flywheel,float(active),delta*rate)
	var boost_next := move_toward(_boost_wheel,float(alt),delta*boost_rate)
	var travel := _travel(_flywheel,next,rate,delta)*(1.0+0.14*_motor)
	travel += _travel(_boost_wheel,boost_next,boost_rate,delta)
	# Integrate the extra RPM into the same shaft, including a low idle spin.
	travel = maxf(travel * (1.0 + turbo), delta * turbo * 0.48)
	_flywheel = next
	_boost_wheel = boost_next
	_pressure = smoothstep(0,1,next)
	_overdrive = smoothstep(0,1,boost_next)
	# Integrate two coupled dampers analytically. A sudden hit flexes
	# the mounts over 40 ms, then the assembly settles under its own load.
	var fall := exp(-14.0*delta)
	var mount := exp(-40.0*delta)
	_compression = _compression*mount + _load*(40.0/26.0)*(fall-mount)
	_load *= fall
	if _compression < 0.00001 and _load < 0.00001:
		_compression = 0.0
		_load = 0.0
	_flash = maxf(0.0,_flash-delta*1.8)
	_drive = fposmod(_drive+travel*5.6,TAU)
	_phase = fposmod(_phase+travel*7.5,TAU)
	var rotor_angle := _drive
	var ignition := 0.0
	if piston_time > 0.0:
		piston_time = 0.0 if piston_time <= delta+0.000001 else piston_time-delta
	if piston_time > 0.0:
		# Exactly one extra revolution. The power stroke lands first,
		# the exhaust coasts home. Never disturb the base phase or
		# integrate an extra velocity that could drift across frame rates.
		var u := 1.0-piston_time/PISTON_DURATION
		var throw_fraction := u*(2.0-u) if not _piston_low else u*(1.55-0.55*u)
		rotor_angle += TAU*smoothstep(0.0,1.0,throw_fraction)
		ignition = smoothstep(0.0,0.19,u)*(1.0-smoothstep(0.24,0.94,u))
		if _piston_low:
			ignition *= 0.52
	# Slide the newly purchased cell up its rails with one small detent rebound.
	if _purchase_slot >= 0:
		var t := 1.0-_flash
		_cartridges[_purchase_slot].position.y = -0.073*(1.0-smoothstep(0.0,0.65,t)) + 0.005*sin(PI*smoothstep(0.56,1.0,t))
		if _flash <= 0.0:
			_purchase_slot = -1
	# The new module comes out of its socket during equip and seats on
	# the last third of the lift. The grip, nozzle pivot and hose are fixed.
	_deploy = maxf(0.0,_deploy-delta*1.7)
	var seating := smoothstep(0.0,0.88,1.0-_deploy)
	# A carried motor has a taller manifold near the hose when a rank-five
	# player enters the next hall. Give the seated unit a shorter insertion.
	var insertion := FIT_TRAVEL if _motor else 0.042
	_shoulder.position.x = -0.256 + insertion*(1.0-seating) - 0.006*_pressure - 0.006*_overdrive + 0.009*_compression
	_shoulder.rotation.z = 0.025*_compression
	# The innermost end stays on the manifold while the shrouds telescope.
	# Delay the new vane until the tool has risen into frame after shopping.
	for i in _fins.size():
		var travel_ratio := 1.0 + _pressure*0.17 + _overdrive*0.08 - _compression*0.06
		if i == _purchase_slot:
			var fit := 1.0-_flash
			travel_ratio *= 0.34 + 0.66*smoothstep(0.30,0.86,fit) + 0.043*sin(PI*smoothstep(0.69,1.0,fit))
		if not is_equal_approx(_fins[i].scale.x,travel_ratio):
			_fins[i].scale.x = travel_ratio
	for i in _engines.size():
		_engines[i].rotation.z = rotor_angle * (-1.0 if i%2 else 1.0)
	if _level == 6:
		# Pull up the brass crown while keeping the foot on its seat.
		var stroke := 0.5 + 0.5*cos(_drive*2.0)
		var pitch := lerpf(0.023,0.015+stroke*0.014,_pressure)
		for i in _pleats.size():
			_pleats[i].position.y = -0.070+i*pitch
	if _level == 8:
		# Slider-crank. The connecting rod holds a constant length while
		# both its bearings track the eccentric and the piston crosshead.
		var crank := Vector2.from_angle(rotor_angle) * 0.028
		var run := sqrt(0.114*0.114-crank.y*crank.y)
		_crosshead.position.x = -0.062 + crank.x + run
		_coupler.position.x = -0.062 + crank.x
		_coupler.position.y = crank.y
		_coupler.rotation.z = atan2(-crank.y,run)
	for i in _arms.size():
		_arms[i].position.x = (-1.0 if i==0 else 1.0)*(0.215+0.042*seating+0.027*_pressure+0.030*_overdrive)
	for i in _spinners.size():
		var spinner := _spinners[i]
		var base := Basis.IDENTITY if spinner.get_parent() == _badge else Basis(Vector3.RIGHT,-PI/2)
		spinner.basis = base * Basis(Vector3.BACK, _drive * (-1 if i%2 else 1))
	# Energy reflected in the lacquer follows the motor, including coast.
	# Skip driver traffic while the vacuum is parked.
	if not charged and _last_light.x == 0.0 and _pressure + _overdrive + _flash + _compression + ignition == 0.0:
		return
	var shine := Vector3(0.18*_pressure + 0.42*_overdrive + 0.32*_compression + 0.24*_flash + 0.86*ignition,
		0.5+0.5*sin(rotor_angle),_overdrive)
	var wave_gain := 0.72 if _boost_quiet else 0.72 + 0.18 * sin(_boost_phase)
	var energy := _boost_intensity * wave_gain if charged else 0.0
	shine.x += energy
	var dye := _base_dye.lerp(_boost_color, minf(1.0, energy * 2.0)) if charged else _base_dye
	var retint := dye != _accent
	_accent = dye
	_last_light = shine
	for enamel in _enamels:
		if retint:
			enamel.set_shader_parameter("accent", dye)
		enamel.set_shader_parameter("drive", shine)
	for i in _lamps.size():
		var source := _lamps[i].material_override as StandardMaterial3D
		var wave := 0.5+0.5*cos(_phase-i*1.08)
		var light := 0.75+_pressure*(0.14+0.22*wave)+0.23*_overdrive+0.30*_flash+0.22*_compression
		# Only the pair of rail lamps beside the crosshead run white hot.
		# Keep the upgrade indicators and the moving intake at normal load.
		var tint := Color(light,light,light)
		if i == 0 and ignition > 0.0:
			tint = Color(light+0.51*ignition,light+0.86*ignition,light+1.95*ignition)
		if charged:
			tint += _boost_color * energy * (1.25 + 0.45 * wave)
			tint.a = 1.0
		source.albedo_color = tint * _lamp_dyes[i]

# The kit is loaded once. Every fitting of it shares these meshes.
static func _mesh(part: String) -> Mesh:
	if _parts.is_empty():
		var kit := KIT.instantiate()
		for model: MeshInstance3D in kit.find_children("*","MeshInstance3D",true,false):
			_parts[String(model.name)] = model.mesh
		kit.free()
	return _parts[part]

func _fittings(dye: Color, trim: Color) -> ShaderMaterial:
	var coat := ShaderMaterial.new()
	coat.shader = FITTINGS
	coat.set_shader_parameter("dye",dye)
	coat.set_shader_parameter("trim",trim)
	return coat

func _part(part: String, parent: Node3D) -> MeshInstance3D:
	return _place(_mesh(part),part,parent)

func _place(mesh: Mesh, title: String, parent: Node3D) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = title
	model.mesh = mesh
	model.material_override = _metal
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model

# Repeated small parts join one draw.
func _cluster(items: Array, parent: Node3D) -> MeshInstance3D:
	var batch := SurfaceTool.new()
	for item: Array in items:
		batch.append_from(Mould.of(_mesh(item[0])),0,Transform3D(Basis.IDENTITY,item[1]))
	return _place(batch.commit(),items[0][0],parent)

func _light(part: String, parent: Node3D, dye := Color.WHITE) -> MeshInstance3D:
	return _lamp(_part(part,parent),dye)

# Lamps stay unshaded and readable. animate() drives their brightness.
func _lamp(model: MeshInstance3D, dye: Color) -> MeshInstance3D:
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	model.material_override = glass
	_lamps.append(model)
	_lamp_dyes.append(dye)
	return model

# One louvre per motor. Their bright recessed faces are visible above the
# wheel even on the initial vacuum, where the rack is close to the screen
# edge. Each machine's manifold starts inside its own housing.
func _cooling_stack() -> void:
	var seat: float = MOTOR_SEATS[_level]
	var manifold := _part("Manifold%d" % _motor,_shoulder)
	manifold.name = "CoolingManifold"
	manifold.position.y = seat
	for i in _motor:
		var vane := _part("Louvre%d" % (i+1),_shoulder)
		vane.name = "MotorLouvre%d" % (i+1)
		vane.position = Vector3(-0.006,seat+0.003+i*FIN_PITCH,0)
		_fins.append(vane)

# Override only the three authored enamel slots. Each part still uses the
# original imported mesh and the display asset retains every shared material.
func star_finish(earned: bool) -> void:
	if earned == _star_finish:
		return
	_star_finish = earned
	if _level >= 0:
		_paint()
	if earned and not is_instance_valid(_star):
		# Seat the pin just above the instrument, clear of the moving shutters.
		_star = _part("PinballStar",_model)
		_star.position = Vector3(-0.036,0.481,0.353)
	if is_instance_valid(_star):
		_star.visible = earned

func _paint() -> void:
	_enamels.clear()
	_accent = Color.TRANSPARENT
	_last_light = Vector3(-1,0,0)
	for name_key in ["Canister","Nozzle"]:
		var body := _model.get_node(name_key) as MeshInstance3D
		for surface in body.mesh.get_surface_count():
			var name_tag := body.mesh.surface_get_material(surface).resource_name
			var index := ["Teal enamel","Warm ivory","Coral enamel"].find(name_tag)
			if index < 0:
				continue
			var enamel := ShaderMaterial.new()
			enamel.shader = SHELL
			var paint := Color(PAINT[_level][index])
			if _star_finish:
				paint = Color(["201841","ffe08e","ef5985"][index])
			enamel.set_shader_parameter("paint",paint)
			enamel.set_shader_parameter("accent",_base_dye)
			_enamels.append(enamel)
			enamel.set_shader_parameter("lacquer",0.8 if index == 0 else 1.0)
			body.set_surface_override_material(surface,enamel)

# Four real recessed sockets sit between the wheels. Cells slide into them
# from below; the brass caps and the lit glass move as one.
func _power_cells(dye: Color) -> void:
	_part("CellRack",_rack)
	for i in _motor:
		var cell := _part("Cell",_rack)
		cell.position.x = (i-1.5)*0.053
		_cartridges.append(cell)
		_light("CellLamp",cell,dye)

# At rest, the closest wheel shoulder reaches y=.290. The lowest housing edge
# is y=.295. Intakes expand horizontally under load.
func _engine() -> void:
	_part("Housing%d" % _level,_shoulder)
	_light("Lens%d" % _level,_shoulder)
	match _level:
		1:
			for side in [-1,1]:
				_rotor("Rotor1",Vector3(side*0.067,-0.019,0.040))
		3:
			_rotor("Rotor3",Vector3(0,0,0.037))
		5:
			_rotor("Rotor5",Vector3(0,0,0.046))
			_rotor("Crown5",Vector3(0,0,0.0425))
		6:
			for i in 6:
				var rib := _part("PleatCap6" if i == 5 else "Pleat6",_shoulder)
				rib.position.z = 0.051
				_pleats.append(rib)
		7:
			_rotor("Rotor7",Vector3(0,0,0.043))
		8:
			_rotor("Rotor8",Vector3(-0.062,0,0.040))
			_crosshead = _part("Crosshead8",_shoulder)
			_crosshead.position.z = 0.037
			_coupler = _part("Coupler8",_shoulder)
			_coupler.position.z = 0.061

func _rotor(part: String, at: Vector3) -> void:
	var rotor := _part(part,_shoulder)
	rotor.position = at
	_engines.append(rotor)
