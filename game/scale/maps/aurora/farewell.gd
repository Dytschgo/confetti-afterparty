extends Node3D
## The end of the tour. When the last floor is clean, the eleven halls come
## back above the door of the Works, in the order they were cleaned. Each sign
## rises behind the door, is drawn large with its name while its colour washes
## over the ice, and then takes its place in a crown round the next one.
## The signs stand in the direction of the door, always at the same size and
## in front of everything, so they read the same from every corner of the hall.
## The camera is never moved. A lit way leads to the Works from the start of
## the last sign, and the door is open all the time.
const LIGHT := preload("res://game/scale/maps/aurora/farewell.gdshader")
const WAY := preload("res://game/scale/maps/aurora/way.gdshader")
const FONT := preload("res://ui/default_font.tres")
const CHIME := preload("res://assets/audio/forge/gold_key.wav")
const NAMES := ["Hotel Lobby","The After Hours","Sunrise Ballroom","Winter Garden","Ocean Terminal","Neon Arena",
	"Ember Foundry","Orbital Pavilion","Tidal Observatory","Midnight Express","Aurora Finale"]
const TINTS := ["ffb84d","ff4f9a","ffd766","9fe8ff","3d9dff","f03dff","ff6a2b","b79cff","2fe0c8","ff8f6b","5dffa8"]
## Drawn by hand in a square from -1 to 1. Every corner is a star.
const SIGNS := [
	# Reception bell
	[[-0.82,-0.32,-0.70,0.18,-0.38,0.52,0.0,0.62,0.38,0.52,0.70,0.18,0.82,-0.32,-0.82,-0.32],[0.0,0.62,0.0,0.88],[-1.0,-0.60,1.0,-0.60]],
	# Two joined notes
	[[-0.42,-0.55,-0.42,0.62,0.62,0.86,0.62,-0.30],[-0.42,-0.55,-0.68,-0.42,-0.90,-0.62,-0.66,-0.80,-0.42,-0.55],[0.62,-0.30,0.36,-0.18,0.14,-0.38,0.38,-0.56,0.62,-0.30]],
	# Rising sun
	[[-0.62,-0.45,-0.52,-0.08,-0.24,0.16,0.0,0.22,0.24,0.16,0.52,-0.08,0.62,-0.45],[-1.0,-0.45,1.0,-0.45],[0.0,0.48,0.0,0.90],[-0.46,0.34,-0.74,0.70],[0.46,0.34,0.74,0.70],[-0.76,0.02,-1.0,0.18],[0.76,0.02,1.0,0.18]],
	# Snow crystal
	[[0.0,-0.95,0.0,0.95],[-0.82,-0.475,0.82,0.475],[-0.82,0.475,0.82,-0.475],[-0.24,0.84,0.0,0.56,0.24,0.84],[-0.24,-0.84,0.0,-0.56,0.24,-0.84]],
	# Anchor
	[[0.0,0.52,0.0,-0.82],[0.0,0.52,-0.18,0.70,0.0,0.90,0.18,0.70,0.0,0.52],[-0.46,0.28,0.46,0.28],[-0.92,-0.14,-0.70,-0.58,0.0,-0.82,0.70,-0.58,0.92,-0.14]],
	# Lightning
	[[0.22,0.95,-0.56,-0.08,0.02,-0.08,-0.26,-0.95,0.60,0.18,0.02,0.18,0.22,0.95]],
	# Flame
	[[0.0,-0.88,-0.52,-0.62,-0.64,-0.10,-0.34,0.34,-0.28,0.06,0.02,0.92,0.52,0.26,0.66,-0.22,0.46,-0.68,0.0,-0.88],[0.0,-0.88,-0.22,-0.52,0.04,-0.08,0.24,-0.54,0.0,-0.88]],
	# Ringed planet
	[[0.0,0.52,-0.45,0.26,-0.45,-0.26,0.0,-0.52,0.45,-0.26,0.45,0.26,0.0,0.52],[-0.45,0.02,-0.98,-0.26,-0.80,-0.42,0.0,-0.16,0.80,0.26,0.98,0.44,0.45,0.26]],
	# Whale
	[[-0.95,-0.05,-0.70,0.34,-0.10,0.40,0.42,0.06,0.72,0.12,0.98,0.52],[0.72,0.12,0.60,0.56],[0.72,0.12,0.40,-0.34,-0.24,-0.50,-0.80,-0.38,-0.95,-0.05],[-0.50,0.58,-0.42,0.86],[-0.42,0.86,-0.66,0.98]],
	# Locomotive
	[[-0.95,-0.42,-0.95,0.62,-0.42,0.62,-0.42,0.20,0.70,0.20,0.92,-0.42,-0.95,-0.42],[0.40,0.20,0.40,0.66,0.62,0.66],[-0.62,-0.42,-0.80,-0.66,-0.56,-0.82,-0.38,-0.62,-0.62,-0.42],[0.42,-0.42,0.24,-0.66,0.48,-0.82,0.66,-0.62,0.42,-0.42]],
	# Crown of ice
	[[-0.95,-0.55,-0.86,0.34,-0.50,-0.10,-0.42,0.66,-0.12,0.06,0.0,0.95,0.12,0.06,0.42,0.66,0.50,-0.10,0.86,0.34,0.95,-0.55,-0.95,-0.55]],
]
const BEAT := 1.9
const HOLD := 5.5
## The first sign waits this long for the player to turn to the door.
const PATIENCE := 9.0
## Middle of the crown over the ground, before the crystals of the Works.
const STAGE := Vector3(0,8.8,-12.0)
const FAR := 8.5
const DOOR := Vector2(0,-10.3)
## One unit of a drawing, seen from the eye. A sign is seven units wide.
const UNIT := 0.0270
const SMALL := 0.44
const CROWN := Vector2(14.0,6.7)
## The sign that is called now stands a little lower and smaller than the oval
## is high, so that its name has a strip of night of its own between them.
const CALLED := 0.9
const LOWER := -0.9
const LOWEST := 0.17
const HIGHEST := 0.285
const HAZE := preload("res://game/scale/maps/aurora/velvet.gdshader")
const WASH := preload("res://game/scale/maps/aurora/wash.gdshader")
const ICE := preload("res://game/scale/maps/aurora/grotto.gdshader")
const RIM := preload("res://game/scale/maps/aurora/layout.gd").RIM
const CHORD := [0.5,0.5612,0.6674,0.7492,0.8409,1.0,1.1225,1.3348,1.4983,1.6818,2.0]
var host: Node3D
var playing := false
var age := 0.0
var _calm := false
var _signs: Array[ShaderMaterial] = []
var _parts: Array[MeshInstance3D] = []
var _titles: Array[Label3D] = []
var _crown := Node3D.new()
var _haze := MeshInstance3D.new()
var _haze_paint := ShaderMaterial.new()
var _floor: MeshInstance3D
var _wash := ShaderMaterial.new()
var _ice: ShaderMaterial
var _way := MeshInstance3D.new()
var _way_paint := ShaderMaterial.new()
var _way_from := Vector2.INF
var _phase := 0.0
var _rung := 0
var _waited := 0.0

func setup(game: Node3D, calm: bool) -> void:
	name = "Farewell"
	host = game
	_calm = calm
	add_child(_crown)
	for i in SIGNS.size():
		var paint := ShaderMaterial.new()
		paint.shader = LIGHT
		paint.render_priority = 21
		paint.set_shader_parameter(&"tint",_tone(i))
		var part := _plain(_sign(SIGNS[i]),paint)
		_crown.add_child(part)
		var title := Label3D.new()
		title.text = NAMES[i].to_upper()
		title.font = FONT
		title.font_size = 96
		title.pixel_size = 0.0165
		title.no_depth_test = true
		title.outline_render_priority = 22
		title.render_priority = 23
		title.outline_size = 26
		title.outline_modulate = Color("081130")
		title.modulate = Color("fff0cf")
		# Above the sign. Below it, the name read as a second one on the door.
		title.position = Vector3(0,5.0,0.2)
		title.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(title)
		_signs.append(paint)
		_parts.append(part)
		_titles.append(title)
	# A patch of night behind the crown, so that no lit window spoils a sign.
	_haze_paint.shader = HAZE
	_haze_paint.render_priority = 20
	var patch := QuadMesh.new()
	patch.size = Vector2(52,30)*UNIT*FAR
	_haze.mesh = patch
	_haze.material_override = _haze_paint
	_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown.add_child(_haze)
	_wash.shader = WASH
	_floor = _plain(_pavement(),_wash)
	add_child(_floor)
	_way_paint.shader = WAY
	_way.material_override = _way_paint
	_way.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_way)
	for part: Node in host.room.find_children("BlueIcePiers","MeshInstance3D",true,false):
		_ice = (part as MeshInstance3D).material_override as ShaderMaterial
	hide()

static func _plain(mesh: Mesh, paint: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part

static func _tone(i: int) -> Vector3:
	var tone := Color(TINTS[i])
	return Vector3(tone.r,tone.g,tone.b)

static func _pavement() -> ArrayMesh:
	var points := PackedVector3Array()
	for spot: Vector2 in RIM:
		points.append(Vector3(spot.x,0.017,spot.y))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(PackedVector2Array(RIM))
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

## Restored in a hall that was already clean: only the lit way.
func rest() -> void:
	age = length()
	playing = true
	_rung = SIGNS.size()
	show()
	tick(0.0)

func start() -> void:
	age = -0.6
	_rung = 0
	_waited = 0.0
	playing = true
	show()

func length() -> float:
	return BEAT*SIGNS.size()+HOLD

## While the halls light up one by one, the sky is all there is to do.
func calling() -> bool:
	return playing and age < BEAT*(SIGNS.size()-1)+1.2

## Until the whole crown has faded, the last picture included.
func busy() -> bool:
	return playing and age < length() and _apart() > 0.5

## The goal line for that time, with the count of halls shown so far.
func words() -> String:
	if _apart() < 0.5:
		return "Step back: your halls return above"
	if _rung == 0:
		return "Look above the Works: your halls return"
	return "Watch your halls return   ·   %d/%d" % [_rung,SIGNS.size()]

## A spot on the ground below the crown, for the arrow.
func below() -> Vector2:
	if _apart() < 0.5:
		return Vector2.INF
	return Vector2(STAGE.x,STAGE.z)

## To the last picture at once, for whoever has seen enough.
func skip() -> bool:
	if not calling():
		return false
	age = BEAT*(SIGNS.size()-1)+1.2
	_rung = SIGNS.size()
	return true

## The crown would cover the name on the door for whoever stands before it.
func _apart() -> float:
	return smoothstep(5.0,7.5,Vector2(host.eye.position.x,host.eye.position.z).distance_to(DOOR))

## In the picture, not merely in that direction: he may be looking at the floor.
func _looks() -> bool:
	if _apart() < 0.5:
		return false
	_follow()
	return host.eye.is_position_in_frustum(_crown.global_position)

# The crown hangs over the door as seen from here, but never so high or so low
# that it leaves the picture of somebody who looks straight ahead.
func _follow() -> void:
	var at: Vector3 = host.eye.global_position
	var to := STAGE-at
	var flat := Vector2(to.x,to.z)
	var lift := clampf(atan2(to.y,flat.length()),LOWEST,HIGHEST)
	var turn := atan2(-to.x,-to.z)
	var out := Vector3(-sin(turn)*cos(lift),sin(lift),-cos(turn)*cos(lift))
	_crown.global_transform = Transform3D(Basis.looking_at(out),at+out*FAR)

# Place of a sign in the crown, in units: ten round the eleventh.
static func _seat(i: int) -> Vector2:
	if i == SIGNS.size()-1:
		return Vector2.ZERO
	# Wider steps at the sides, where the oval is steep, keep the gaps alike.
	var side := 2.0*i/float(SIGNS.size()-2)-1.0
	var a := deg_to_rad(90.0-104.0*signf(side)*pow(absf(side),1.15))
	return Vector2(cos(a)*CROWN.x,sin(a)*CROWN.y)

func tick(delta: float) -> void:
	if not playing:
		return
	# Asked before the first sign is due: a step past zero would already light it.
	if _rung == 0 and age+delta > 0.0:
		_waited += delta
		if not _looks() and _waited < PATIENCE and not host.automated:
			delta = 0.0
	# The next hall waits a moment for whoever turned away or sells the last bag.
	elif _rung > 0 and _rung < SIGNS.size() and age+delta > _rung*BEAT and not host.automated \
			and (not _looks() or host._unloading()) and _waited < PATIENCE:
		_waited += delta
		delta = 0.0
	# Close to the door the crown is hidden. The halls wait until it can be seen.
	if _rung < SIGNS.size() and _apart() < 0.5 and not host.automated:
		delta = 0.0
	age = minf(length(),age+delta)
	_phase += delta*(0.3 if _calm else 1.0)
	var settle := (1.0-smoothstep(length()-1.8,length(),age))*_apart()
	_crown.visible = settle > 0.0 and not host._on_ice() and not host._inside_service()
	if _crown.visible:
		_follow()
	_haze_paint.set_shader_parameter(&"lit",smoothstep(-0.6,0.8,age)*settle)
	for i in _signs.size():
		_draw(i,age-i*BEAT,settle)
		if i >= _rung and age-i*BEAT > 0.0:
			_rung = i+1
			_waited = 0.0
			if host.sound:
				host.sound._play_world(&"hall_sign",CHIME,0.26,CHORD[i])
	_paint_ice(settle)
	_lead(smoothstep(BEAT*9.0,BEAT*10.0+1.0,age))

# One sign: up from behind the door, still for a moment, off to its seat.
func _draw(i: int, t: float, settle: float) -> void:
	var on := smoothstep(0.0,0.7,t)
	var part := _parts[i]
	part.visible = on*settle > 0.0
	if not part.visible:
		return
	var last := i == _signs.size()-1
	var off := 0.0 if last else smoothstep(BEAT-0.15,BEAT+0.65,t)
	var at := Vector2(0,LOWER-(0.0 if _calm else 7.0*(1.0-on))).lerp(_seat(i),off)
	part.position = Vector3(at.x,at.y,0.02*off)*UNIT*FAR
	part.scale = Vector3.ONE*UNIT*FAR*lerpf(CALLED,SMALL,off)
	var glow := on*settle
	_signs[i].set_shader_parameter(&"lit",glow)
	_signs[i].set_shader_parameter(&"drawn",1.05 if _calm else 1.05*smoothstep(0.05,0.95,t))
	_signs[i].set_shader_parameter(&"ribbon",1.0-off)
	_signs[i].set_shader_parameter(&"bold",1.0+1.1*off)
	_signs[i].set_shader_parameter(&"phase",_phase)
	var shown := smoothstep(0.15,0.6,t)*(1.0-smoothstep(BEAT-0.35,BEAT,t) if not last else 1.0)*settle
	_titles[i].modulate.a = shown
	_titles[i].outline_modulate.a = shown*0.85
	_titles[i].visible = shown > 0.01

# The colour of the sign runs out over the ice from the foot of the door.
func _paint_ice(settle: float) -> void:
	var i := clampi(floori(age/BEAT),0,_signs.size()-1)
	var t := age-i*BEAT
	_floor.visible = age > 0.0 and settle > 0.0
	if _floor.visible:
		_wash.set_shader_parameter(&"now",_tone(i))
		_wash.set_shader_parameter(&"before",_tone(i-1) if i else Vector3.ZERO)
		_wash.set_shader_parameter(&"reach",100.0 if _calm else maxf(0.0,t-0.15)*30.0)
		_wash.set_shader_parameter(&"lit",settle*(smoothstep(0.0,0.8,t) if _calm else 1.0))
	if _ice:
		var from := _tone(i-1) if i else Vector3.ZERO
		_ice.set_shader_parameter(&"wash",from.lerp(_tone(i),smoothstep(0.5,1.3,t))*settle if age > 0.0 else Vector3.ZERO)

# A band of golden chevrons from the player's feet along the free floor to the
# door of the Works. It follows the same route as the compass.
func _lead(power: float) -> void:
	_way_paint.set_shader_parameter(&"phase",_phase)
	var eye: Vector3 = host.eye.position
	var at := Vector2(eye.x,eye.z)
	var paths = host.field.paths
	if paths == null or host._on_ice():
		_way.hide()
		return
	_way.visible = power > 0.0
	_way_paint.set_shader_parameter(&"lit",power)
	if power <= 0.0 or at.distance_to(_way_from) < 1.2:
		return
	_way_from = at
	var points := PackedVector2Array([at])
	for i in 24:
		var next: Vector2 = paths.next_step(points[-1],false)
		if next.distance_to(points[-1]) < 0.05:
			break
		points.append(next)
		if next.y < -10.0 and absf(next.x) < 0.1:
			break
	_way.mesh = _band(points) if points.size() > 1 else null
	if points.size() < 2:
		return
	var total := 0.0
	for i in range(1,points.size()):
		total += points[i].distance_to(points[i-1])
	_way_paint.set_shader_parameter(&"reach",total)

static func _band(route: PackedVector2Array) -> ArrayMesh:
	# Round the corners twice, then lay the band flat just above the paving.
	var line := route
	for pass_index in 3:
		var soft := PackedVector2Array([line[0]])
		for i in range(1,line.size()):
			soft.append(line[i-1].lerp(line[i],0.25))
			soft.append(line[i-1].lerp(line[i],0.75))
		soft.append(line[-1])
		line = soft
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var run := 0.0
	for i in line.size():
		if i:
			run += line[i].distance_to(line[i-1])
		var way := line[mini(i+1,line.size()-1)]-line[maxi(i-1,0)]
		var side := way.normalized().orthogonal()*0.62
		for k: int in [-1,1]:
			var p := line[i]+side*k
			points.append(Vector3(p.x,0.022,p.y))
			uv.append(Vector2(0.5+0.5*k,run))
		if i:
			var n := 2*i
			index.append_array([n-2,n-1,n,n,n-1,n+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func _quad(tool: SurfaceTool, a: Vector2, b: Vector2, wide: float, z: float, tone: Color, tail := 0.0) -> void:
	var along := (b-a).normalized()
	var side := along.orthogonal()*wide
	var corners := [a-along*tail-side,a-along*tail+side,b+along*tail+side,b+along*tail-side]
	var uv := [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,0)]
	for k: int in [0,1,2,0,2,3]:
		tool.set_color(tone)
		tool.set_uv(uv[k])
		tool.add_vertex(Vector3(corners[k].x,corners[k].y,z))

static func _sign(strokes: Array) -> ArrayMesh:
	const SIZE := 3.5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The ribbon behind stands on the name and rises into the sky.
	tool.set_smooth_group(-1)
	for strip in 10:
		for tri: Vector2 in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(1,0)]:
			var v := (strip+tri.y)/10.0
			tool.set_color(Color(0,0,0,0.3))
			tool.set_uv(Vector2(tri.x,v))
			tool.add_vertex(Vector3((tri.x*2.0-1.0)*6.4+1.2*sin(v*4.0),-4.2+v*22.0,-1.0-v*2.0))
	var whole := 0.0
	for stroke: Array in strokes:
		for i in range(2,stroke.size(),2):
			whole += Vector2(stroke[i]-stroke[i-2],stroke[i+1]-stroke[i-1]).length()
	var run := 0.0
	var stars := {}
	for stroke: Array in strokes:
		for i in range(0,stroke.size(),2):
			var p := Vector2(stroke[i],stroke[i+1])
			if i:
				var from := Vector2(stroke[i-2],stroke[i-1])
				var pieces := 6
				for k in pieces:
					_quad(tool,from.lerp(p,float(k)/pieces)*SIZE,from.lerp(p,(k+1.0)/pieces)*SIZE,0.42,0.0,
							Color((run+from.distance_to(p)*k/pieces)/whole,0,0,0.7))
				run += from.distance_to(p)
			if not stars.has(p):
				stars[p] = run/whole
	for p: Vector2 in stars:
		_quad(tool,(p*SIZE)-Vector2(0.72,0),(p*SIZE)+Vector2(0.72,0),0.72,0.05,Color(stars[p],0,0,1.0))
	return tool.commit()
