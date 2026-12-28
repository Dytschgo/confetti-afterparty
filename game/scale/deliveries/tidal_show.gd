extends "res://game/scale/deliveries/show.gd"
## The tides. A whale calls, the sea outside darkens and water spills from the
## window sills. Then a roller crosses the hall on the way its number gives (see
## tidal_recipe.gd). The player can stand in it. Paper rides on it and stays
## behind in wave lines.
const Errand = preload("res://game/scale/deliveries/tidal_errand.gd")
const Front = preload("res://game/scale/deliveries/tidal_recipe.gd")
const WATER = preload("res://game/scale/maps/tidal/tide_water.gdshader")
const SUBMERGED = preload("res://game/scale/maps/tidal/tide_submerged.gdshader")
const PAPER = preload("res://game/scale/maps/tidal/tide_paper.gdshader")
const SPILL = preload("res://game/scale/maps/tidal/tide_spill.gdshader")
const Sheets = preload("res://game/buried/packed_pile_view.gd")
const WAKE = preload("res://assets/audio/tidal/swell.wav")
const SURGE = preload("res://assets/audio/aurora/surge.wav")
const RAIN = preload("res://assets/audio/valley/paper_rain.wav")
const SURGE_AT := 2.2
const SECONDS := [11.0,15.0,17.0,18.0]
const CALM_SECONDS := [46.0,46.0,37.0,50.0]
const CREST := 4.8
const LINES := ["Wave from the whales  ·  You can sprint through the crest",
	"Wave from the liner  ·  Bottles need steady suction",
	"Two waves  ·  The outer shells wash away first",
	"Ebb  ·  The trail runs clockwise around the tank"]
const SEA_DAY := [Color("1485bc"),Color("154173")]
const SEA_TIDE := [Color("0b5a92"),Color("0c2452")]
## Seconds the last film of water needs to run away.
const DRAIN := 7.0
var head := -4.0
## The job beside the paper: see tidal_errand.gd. And all it paid so far.
var errand := Errand.new()
var tips := 0
## 1 while water is on the floor or on its way.
var running := false
var _wave := 0
var _drain := 0.0
var _mood := 0.0
var _clock := 0.0
var _water: MeshInstance3D
var _wash: MeshInstance3D
var _paper: MultiMeshInstance3D
var _spills: Array[MeshInstance3D] = []
var _lamp: OmniLight3D
## Frames left in which the hidden parts are drawn once, so that their shaders
## compile while the hall opens and not when the first tide comes.
var _warm := 4
var _inks: Array[ShaderMaterial] = []
var _sky: ShaderMaterial
var _air: Environment
var _air_was: Color
var _loop: AudioStreamPlayer3D
var _hit: AudioStreamPlayer3D
var _rained := false
var _surged := false

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	# The hall also suppresses incidental effects on Low. Keep the encounter
	# on both presets unless the player specifically requested reduced motion.
	if low_graphics and tour_host.journey:
		reduced_motion = tour_host.low_motion()
	super.setup(tour_host,low_graphics,reduced_motion,started)
	name = "Tide"
	var field = host.field
	var rect := Vector4(field.min_x,field.min_z,field.cols*field.PITCH,field.rows*field.PITCH)
	var masks := _masks(field.floor_area,rect)
	_water = MeshInstance3D.new()
	_water.name = "TideWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(26.4,22.4)
	plane.subdivide_width = 110 if low else 190
	plane.subdivide_depth = 74 if low else 150
	_water.mesh = plane
	_water.material_override = _ink(WATER,masks,rect)
	(_water.material_override as ShaderMaterial).set_shader_parameter("simple",low)
	await Card.beat("water")
	_paper = MultiMeshInstance3D.new()
	_paper.name = "TidePaper"
	_paper.multimesh = _scraps(500 if low else 3200)
	_paper.material_override = _ink(PAPER,masks,rect)
	for part: GeometryInstance3D in [_water,_paper]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Spring tide is higher than both single fronts. Include the spray.
		part.custom_aabb = AABB(Vector3(-13.2,-0.1,-11.2),Vector3(26.4,8.0,22.4))
		add_child(part)
	if not calm:
		_wash = MeshInstance3D.new()
		_wash.name = "UnderTheCrest"
		_wash.mesh = QuadMesh.new()
		_wash.custom_aabb = _water.custom_aabb
		_wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wash.material_override = _ink(SUBMERGED,masks,rect)
		_wash.material_override.render_priority = 8
		add_child(_wash)
	await Card.beat("tide paper")
	for side: int in [-1,1]:
		_spills.append(_sill(field.floor_area.outline,side))
	if not low:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color("7ff2ff")
		_lamp.omni_range = 5.0
		_lamp.omni_attenuation = 1.2
		_lamp.light_specular = 0.9
		_lamp.light_energy = 0.0
		_lamp.hide()
		add_child(_lamp)
	await Card.beat("spills")
	add_child(errand)
	errand.setup(host,low,calm)
	errand.rehearse(true)
	_loop = _speaker(&"Ambience")
	# The swell lies under the hall and never masks it.
	_loop.max_db = -8.0
	var endless := WAKE.duplicate() as AudioStreamWAV
	endless.loop_mode = AudioStreamWAV.LOOP_FORWARD
	endless.loop_end = int(WAKE.get_length()*WAKE.mix_rate)
	_loop.stream = endless
	_hit = _speaker(&"World")
	var ocean: Node = host.room.find_child("OpenWater",true,false)
	if ocean is MeshInstance3D:
		_sky = (ocean as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
	var world: Array[Node] = host.room.find_children("*","WorldEnvironment",true,false)
	if not world.is_empty():
		_air = (world[0] as WorldEnvironment).environment
		_air_was = _air.ambient_light_color
	for ink in _inks:
		ink.set_shader_parameter("head",-50.0)
	_show(true)
	for part in _spills:
		part.visible = true

func _ink(shader: Shader, masks: Array[ImageTexture], rect: Vector4) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = shader
	ink.set_shader_parameter("floor_mask",masks[0])
	ink.set_shader_parameter("open_mask",masks[1])
	ink.set_shader_parameter("floor_rect",rect)
	ink.set_shader_parameter("crest",0.45 if calm else CREST)
	_inks.append(ink)
	return ink

func _speaker(bus: StringName) -> AudioStreamPlayer3D:
	var speaker := AudioStreamPlayer3D.new()
	speaker.bus = bus
	speaker.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	speaker.unit_size = 9.0
	speaker.panning_strength = 0.7
	add_child(speaker)
	return speaker

## The floor as a picture: white inside the hull, black over the wells and the
## tank. The second one is soft, so the roller sinks as it meets a rail.
func _masks(area, rect: Vector4) -> Array[ImageTexture]:
	var wide := 264
	var deep := roundi(wide*rect.w/rect.z)
	var picture := Image.create(wide,deep,false,Image.FORMAT_L8)
	_fill(picture,area.outline,rect,Color.WHITE)
	for island in area.islands:
		_fill(picture,island,rect,Color.BLACK)
	# The waves part round the benches and tables too.
	for box: Rect2 in area.furniture:
		var b := box.grow(0.12)
		_fill(picture,PackedVector2Array([b.position,Vector2(b.end.x,b.position.y),b.end,Vector2(b.position.x,b.end.y)]),rect,Color.BLACK)
	var soft := picture.duplicate() as Image
	soft.resize(wide/10,deep/10,Image.INTERPOLATE_BILINEAR)
	soft.resize(wide/3,deep/3,Image.INTERPOLATE_CUBIC)
	return [ImageTexture.create_from_image(picture),ImageTexture.create_from_image(soft)]

func _fill(picture: Image, path: PackedVector2Array, rect: Vector4, ink: Color) -> void:
	var scale := Vector2(picture.get_width()/rect.z,picture.get_height()/rect.w)
	for row in picture.get_height():
		var z := rect.y+(row+0.5)/scale.y
		var cuts := PackedFloat32Array()
		for i in path.size():
			var a := path[i-1]
			var b := path[i]
			if (a.y <= z) != (b.y <= z):
				cuts.append(remap(z,a.y,b.y,a.x,b.x))
		cuts.sort()
		for i in range(1,cuts.size(),2):
			var from := roundi((cuts[i-1]-rect.x)*scale.x)
			picture.fill_rect(Rect2i(from,row,roundi((cuts[i]-rect.x)*scale.x)-from,1),ink)

func _scraps(count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.use_colors = true
	batch.mesh = Sheets.piece_mesh(4 if low else 8)
	batch.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071
	for i in count:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(rng.randf(),(i+rng.randf())/count,rng.randf(),0))
		batch.set_instance_color(i,Sheets.COLORS[rng.randi()%Sheets.COLORS.size()])
	return batch

## One curtain of water along the window sills of one side.
func _sill(path: PackedVector2Array, side: int) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for i in path.size():
		var a := path[i-1]
		var b := path[i]
		if minf(a.x*side,b.x*side) < 11.8:
			continue
		var next := along+a.distance_to(b)
		# Falls clear of the rail and lands a hand's width into the room.
		var top := Vector3(-side*0.10,0.17,0)
		var foot := Vector3(-side*0.34,0.02,0)
		var p := Vector3(a.x,0,a.y)
		var q := Vector3(b.x,0,b.y)
		for corner: Array in [[p+top,along,0.0],[q+top,next,0.0],[q+foot,next,1.0],[q+foot,next,1.0],[p+foot,along,1.0],[p+top,along,0.0]]:
			tool.set_uv(Vector2(corner[1],corner[2]))
			tool.set_normal(Vector3(-side*0.8,0.6,0).normalized())
			tool.add_vertex(corner[0])
		along = next
	var part := MeshInstance3D.new()
	part.name = "SillWater%s" % ("West" if side < 0 else "East")
	part.mesh = tool.commit()
	var ink := ShaderMaterial.new()
	ink.shader = SPILL
	part.material_override = ink
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visible = false
	add_child(part)
	return part

func seconds(wave: int) -> float:
	return CALM_SECONDS[wave] if calm else SECONDS[wave]

func warning(_wave_id: int) -> float:
	return 5.0

func line(wave: int) -> String:
	if calm and wave == Front.WEST_TIDE:
		return "Tide from the whales  ·  The water stays low"
	return LINES[wave]

func begin(wave: int) -> void:
	_wave = wave
	running = true
	_drain = 0.0
	_rained = false
	_surged = false
	head = -1.2
	for ink in _inks:
		ink.set_shader_parameter("side",-1.0 if wave%2 else 1.0)
		ink.set_shader_parameter("turn",float(wave))
	var reef = host.room.reef
	if reef and reef.voice and host.volume > 0.0 and not reef.voice.playing:
		# The whale speaks first. Its own mixer carries the voice from there.
		reef.call_age = 0.0
		reef.cooldown = 14.0
		reef.voice.play()
	_loop.play()
	errand.begin(wave)

func advance(wave: int, t: float, delta: float) -> void:
	var goal: float = t*Front.RUN[wave] if t > 0.0 else -1.2*clampf(-t*seconds(wave)/warning(wave),0.0,1.0)
	head = goal
	# The whale has the hall to itself first. Then the water answers.
	if not _surged and t*seconds(wave) > -SURGE_AT:
		_surged = true
		_play(SURGE,Vector3([-12.5,12.5,0.0,0.0][wave],1.0,0),0.7)
	if not _rained and t > 0.12:
		# Heard where it comes down beside the player, not at the far wall.
		var here: Vector3 = host.eye.position
		var crest := _crest_at(clampf(here.z,-9.0,9.0))
		if Vector2(crest.x-here.x,crest.z-here.z).length() < 5.0 or t > 0.7:
			_rained = true
			_play(RAIN,crest,0.9)
	_draw(delta)

func finish(_wave_id: int) -> void:
	head = Front.RUN[_wave]
	_drain = 0.0001

func _process(delta: float) -> void:
	errand.settle()
	if not running:
		if _warm > 0:
			_warm -= 1
			if _warm == 0:
				_show(false)
				if errand.wave < 0:
					errand.clear()
		return
	if host == null or not host.playing:
		_loop.stream_paused = true
		return
	_loop.stream_paused = false
	if _drain > 0.0:
		head += delta*1.2
		_drain += delta/DRAIN
		_draw(delta)
		if _drain >= 1.0:
			running = false
			errand.clear()
			_show(false)
			_loop.stop()

func _crest_at(z: float) -> Vector3:
	if _wave == Front.EBB:
		var eye := Vector2(host.eye.position.x,host.eye.position.z)
		var r := clampf(eye.distance_to(Front.HUB),4.0,9.0)
		var a := (clampf(head-0.8,0.0,Front.ROUND)/Front.ROUND-r*Front.TRAIL)*TAU
		return Vector3(Front.HUB.x+sin(a)*r,0.6,Front.HUB.y-cos(a)*r)
	if _wave == Front.SPRING:
		# Of the two rollers, the one on the player's side.
		return Vector3(clampf(13.75-head,0.0,12.6)*(-1.0 if host.eye.position.x < 0.0 else 1.0),0.6,z)
	return Vector3(clampf((head-0.8-12.95)*(1.0 if _wave == 0 else -1.0),-12.6,12.6),0.6,z)

func _draw(delta: float) -> void:
	_clock += delta*(0.35 if calm else 1.0)
	errand.tick(head,delta)
	_show(true)
	for ink in _inks:
		ink.set_shader_parameter("head",head)
		ink.set_shader_parameter("clock",_clock)
		ink.set_shader_parameter("drain",smoothstep(0.0,1.0,_drain))
	for i in 2:
		var part := _spills[i]
		var flow := smoothstep(-1.2,0.0,head)*(1.0-smoothstep(5.0,11.0,head)) if i == _wave or _wave == Front.SPRING else 0.0
		part.visible = flow > 0.0
		var ink := part.material_override as ShaderMaterial
		ink.set_shader_parameter("flow",flow)
		ink.set_shader_parameter("clock",_clock)
	var strength := smoothstep(-0.8,1.5,head)*(1.0-smoothstep(Front.RUN[_wave]-5.0,Front.RUN[_wave],head))
	if _lamp:
		# It keeps abreast of the player, where its glow on the water is seen.
		var at := _crest_at(clampf(host.eye.position.z*0.7,-6.0,6.0))
		_lamp.position = Vector3(at.x,1.5,at.z)
		_lamp.light_energy = 1.6*strength
		_lamp.visible = strength > 0.01
	# The sea outside grows dark while the water is high and clears with it.
	_mood = move_toward(_mood,0.0 if _drain > 0.0 else 1.0,delta/4.5)
	_tint(smoothstep(0.0,1.0,_mood))
	var here := _crest_at(0.0)
	here.z = clampf(host.eye.position.z,-9.0,9.0)
	_loop.position = here
	var duck := 0.45 if host._audio and host._audio.speaking() else 1.0
	var loud := maxf(0.15*smoothstep(-0.6,-0.1,head),strength)*(1.0-clampf(_drain,0.0,1.0))
	_loop.volume_db = linear_to_db(maxf(0.0001,host.volume*0.75*loud*duck))

func _tint(weight: float) -> void:
	if _sky:
		_sky.set_shader_parameter("horizon",SEA_DAY[0].lerp(SEA_TIDE[0],weight))
		_sky.set_shader_parameter("zenith",SEA_DAY[1].lerp(SEA_TIDE[1],weight))
	if _air:
		_air.ambient_light_color = _air_was.lerp(Color(_air_was.r*0.55,_air_was.g*0.78,_air_was.b),weight*0.7)

func _play(clip: AudioStream, at: Vector3, loud: float) -> void:
	if host.volume <= 0.0:
		return
	_hit.position = at
	_hit.stream = clip
	_hit.volume_db = linear_to_db(maxf(0.0001,host.volume*loud))
	_hit.play()

func _show(on: bool) -> void:
	_water.visible = on
	_paper.visible = on
	if _wash:
		_wash.visible = on
	if not on:
		_tint(0.0)
		for part in _spills:
			part.visible = false
		if _lamp:
			_lamp.hide()

## The goal line while the hall still has paper and the bag has room. The
## clam speaks for itself: see venue_link.gd and crossing.gd.
func goal() -> String:
	var field = host.field
	var next: int = field.released
	if host.deliveries and host.deliveries.active():
		var job := errand.goal()
		return job if job else "Tide %d of %d: vacuum the wave lines" % [next,field.waves]
	if next >= field.waves:
		# The games are a side trip here: J shows the way. What opens the door comes first.
		var left: int = field.live_count
		return "Clear the last %s: open %s" % ["%dM" % ceili(left/1e6) if left >= 1000000 else host.short_count(left),host.link._next_title()] if left and host.link else ""
	var over: int = field.floor_left()-int(field.total*Front.TRIGGERS[next])
	return "Clear %s: tide %d of %d comes in" % ["%dM" % ceili(over/1e6) if over >= 1000000 else host.short_count(maxi(1,over)).replace(".0k","k"),next+1,field.waves]

func waypoint() -> Vector2:
	return errand.waypoint()
