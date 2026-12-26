extends "res://game/scale/deliveries/show.gd"
## The great crucible. Seal one lights its burner, seal two rolls it over the
## channel, seal three opens the channel. Then it fills with heat while the
## floor is cleared, tips, and pours its load along the channel, twice. The sun
## under the magnet is built by the three games and stays in sight.
const Foley = preload("res://game/scale/deliveries/foundry_foley.gd")
const Recipe = preload("res://game/scale/deliveries/foundry_recipe.gd")
const Forge = preload("res://game/scale/forge.gd")
# Read when the Foundry opens: every hall knows this script, only one shows it.
const CRUCIBLE := "res://assets/props/rebuild/foundry_crucible.glb"
const SUN := "res://assets/props/rebuild/foundry_sun.glb"
const HEAT = preload("res://game/scale/deliveries/foundry_heat.gdshader")
const STREAM = preload("res://game/scale/deliveries/foundry_stream.gdshader")
const SCRAPS = preload("res://game/scale/deliveries/foundry_scraps.gdshader")
const CHANNEL = preload("res://game/scale/deliveries/foundry_channel.gdshader")
const PAPER := [Color("ecd491"),Color("e58fb0"),Color("86bfd8"),Color("96cf9f"),Color("b39be0"),Color("efb06b")]
const WARNING := 4.6
const SECONDS := 10.0
const RAIL_Z := -7.0
const PARK_X := 8.35
const POUR_X := 4.0
const ROLL := 3.4            # seconds from the park to the channel
const TIP := 1.36            # radians, the lip is over the basin then
const LIP := Vector3(-1.36,0.96,0)
const RUN_DRY := 7.4         # the last of the load leaves the lip
const COOLING := 9.0         # seconds the paper stays warm after the pour
const SUN_AT := Vector3(-3.3,4.72,-6.95)
const CALL_SECONDS := 15.0
const SPARKLES := 2200
## Where the second load comes down the deepest: the lifting bay.
const EAST := Vector2(8.6,-1.6)
var foley: Foley
var _rig := Node3D.new()
var _pot: Node3D
var _burner: Node3D
var _heat: Array[ShaderMaterial] = []   # gauge, melt, flames
var _stream := MeshInstance3D.new()
var _fall := ShaderMaterial.new()
var _runner := ShaderMaterial.new()
var _hop: MultiMeshInstance3D
var _splash: MultiMeshInstance3D
var _lamp: OmniLight3D
var _sun := Node3D.new()
var _petals: Array[Node3D] = []         # glass, frame, heart
var _halo: MeshInstance3D
var _gems: Array[Node3D] = []
var _released := 0
var _wave := -1
var _elapsed := -1.0         # seconds since the first paper landed, -1 when cold
var _steps := 0
var _travel := 0.0           # 0 parked, 1 over the channel
var _burn := 0.0
var _level := 0.0
var _clock := 0.0
var _rung := 0
var _notch := 0
var _dry := false
var _unscattered := false
var _opened := 0.0
var _built := PackedFloat32Array([0.0,0.0,0.0])
var _call := 0.0
var _call_site := -1
var _clean := false
var _full := 1.0             # paper on the floor when this load had landed

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	super(tour_host,low_graphics,reduced_motion,started)
	name = "Crucible"
	_released = started
	_steps = 3 if started > 0 or not host.forge else host.forge.count_lit()
	_clean = host.field.live_count == 0
	_build_crucible()
	await Card.beat("pot")
	_build_channel()
	await Card.beat("crucible")
	_build_fall()
	_build_sun()
	foley = Foley.new()
	add_child(foley)
	foley.setup(host)
	_name_the_door()
	_travel = 1.0 if _steps >= 2 and not _clean else 0.0
	_burn = 1.0 if _steps >= 1 and not _clean else 0.0
	_opened = 1.0 if _steps >= 3 else 0.0
	_full = _expected(started)
	_level = _filled()
	for i in 3:
		_built[i] = 1.0 if _sun_part(i) else 0.0
	_present(0.0)

# The pins of the seals keep off the lettering of the onward door.
func _name_the_door() -> void:
	if host.forge_show and not host.forge_show.plaque and host.doors:
		host.forge_show.plaque = host.doors.forward.get_node_or_null("SlidingLeaf/Destination")

## The last load is worth a hurry: glowing paper lifts more easily.
const HOT_PULL := 3
const HOT_SECONDS := 4.0     # after it has landed
const SPILL := Vector2(0.8,3.4)

func suction() -> int:
	if _released != 2 or _elapsed < 0.0 or not host.field.last_hit.is_finite():
		return 1
	var at: Vector3 = host.field.last_hit
	var since := _elapsed-SECONDS*Recipe.reached(1,Vector2(at.x,at.z))
	return HOT_PULL if since > -0.3 and since < HOT_SECONDS else 1

func brush() -> float:
	return 0.0

func seconds(_which: int) -> float:
	return SECONDS

func warning(_which: int) -> float:
	return WARNING

## The goal line says it all.
func line(_which: int) -> String:
	return ""

## The receipt when a seal opens. The third one keeps the Night Key's own.
func seal_line(lit: int) -> String:
	return "Seal %d of 3   ·   %s" % [lit,"The crucible is lit" if lit == 1 else "The crucible rolls in"]

# ------------------------------------------------------------- The machine
func _parts(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		part.owner = null
		part.get_parent().remove_child(part)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		found[String(part.name)] = part
	model.free()
	return found

func _build_crucible() -> void:
	var parts := _parts(load(CRUCIBLE))
	_rig.name = "TravellingCrucible"
	_rig.position.z = RAIL_Z
	add_child(_rig)
	_pot = parts["Pot"]
	_burner = parts["Flames"]
	for title in ["Trolley","Burner","Pot","Flames"]:
		_rig.add_child(parts[title])
	for i in 3:
		var part: MeshInstance3D = parts[["Ports","Melt","Flames"][i]]
		var paint := ShaderMaterial.new()
		paint.shader = HEAT
		paint.set_shader_parameter("part",i)
		part.material_override = paint
		_heat.append(paint)
		if i < 2:
			part.position = Vector3.ZERO
			_pot.add_child(part)
	if not low:
		_lamp = OmniLight3D.new()
		_lamp.light_color = Color("ff8433")
		_lamp.omni_range = 11.0
		_lamp.omni_attenuation = 1.1
		_lamp.light_specular = 0.5
		_lamp.shadow_enabled = false
		add_child(_lamp)
	var map: Node3D = host.room.map_view if host.room else null
	if map:
		for i in 3:
			var gem := map.find_child("Gem%d" % i,true,false) as Node3D
			if gem:
				_gems.append(gem)

# Laid flush in the paving, like the hall's other inlays.
func _build_channel() -> void:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var count := 52
	var length := 0.0
	var was := Vector2.INF
	for i in count+1:
		var z := lerpf(Recipe.HEAD.y+0.55,Recipe.TAIL_Z,float(i)/count)
		var at := Vector2(Recipe.channel_x(z),z)
		var ahead := Vector2(Recipe.channel_x(z+0.05),z+0.05)
		var side := at.direction_to(ahead).orthogonal()*0.44
		length += at.distance_to(was) if was.is_finite() else 0.55
		was = at
		for k in 2:
			var p := at+side*(1.0-2.0*k)
			points.append(Vector3(p.x,0.0042,p.y))
			uv.append(Vector2(length,1.0-2.0*k))
		if i > 0:
			var a := i*2
			index.append_array([a-2,a-1,a,a-1,a+1,a])
	# The basin under the lip.
	var hub := points.size()
	points.append(Vector3(Recipe.HEAD.x,0.0052,Recipe.HEAD.y))
	uv.append(Vector2.ZERO)
	for i in 33:
		var ray := Vector2.from_angle(TAU*i/32.0)*0.80
		points.append(Vector3(Recipe.HEAD.x+ray.x,0.0052,Recipe.HEAD.y+ray.y))
		uv.append(Vector2(0.05,1.0))
		if i > 0:
			index.append_array([hub,hub+i,hub+i+1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var inlay := MeshInstance3D.new()
	inlay.name = "BrassChannel"
	inlay.mesh = mesh
	_runner.shader = CHANNEL
	inlay.material_override = _runner
	inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inlay)

func _build_fall() -> void:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var rows := 14 if low else 26
	var sides := 8 if low else 14
	for i in rows+1:
		for j in sides+1:
			points.append(Vector3.ZERO)
			uv.append(Vector2(float(i)/rows,float(j)/sides))
			if i > 0 and j > 0:
				var a := i*(sides+1)+j
				index.append_array([a-sides-2,a-sides-1,a,a-sides-2,a,a-1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_stream.name = "Stream"
	_stream.mesh = mesh
	_stream.custom_aabb = AABB(Vector3(0,-0.5,-9),Vector3(6,8,4))
	_fall.shader = STREAM
	_fall.set_shader_parameter("calm",calm)
	_stream.material_override = _fall
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.visible = false
	add_child(_stream)
	var chance := RandomNumberGenerator.new()
	chance.seed = 1450
	_hop = _scraps(700 if low else SPARKLES,AABB(Vector3(-28,-1,-23),Vector3(57,9,42)),false,chance)
	_splash = _scraps(70 if low else 200,AABB(Vector3(-3,-1,-3),Vector3(6,6,6)),true,chance)
	_splash.position = Vector3(Recipe.HEAD.x,0,Recipe.HEAD.y)
	for i in _splash.multimesh.instance_count:
		_splash.multimesh.set_instance_transform(i,Transform3D(Basis(Vector3.UP,chance.randf()*TAU),Vector3(0,0.5,0)))

func _scraps(count: int, box: AABB, cyclic: bool, chance: RandomNumberGenerator) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.115,0.078)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = count
	for i in count:
		var spark := i%4 == 0
		many.set_instance_transform(i,Transform3D.IDENTITY)
		many.set_instance_color(i,PAPER[i%PAPER.size()])
		many.set_instance_custom_data(i,Color(chance.randf(),(chance.randf_range(0.7,1.5) if spark else chance.randf_range(0.25,0.9))*(0.55 if calm else 1.0),chance.randf(),1.0 if spark else 0.0))
	var node := MultiMeshInstance3D.new()
	var paint := ShaderMaterial.new()
	paint.shader = SCRAPS
	paint.set_shader_parameter("cyclic",cyclic)
	paint.set_shader_parameter("span",1.5 if cyclic else SECONDS)
	node.multimesh = many
	node.material_override = paint
	node.custom_aabb = box
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node

# Put one jumping scrap on every few columns that this load will reach.
func _scatter(wave: int) -> void:
	var field = host.field
	var part: PackedInt32Array = field._held[wave]
	var many := _hop.multimesh
	var chance := RandomNumberGenerator.new()
	chance.seed = 77+wave
	for i in many.instance_count:
		var c := 0
		for attempt in 24:
			c = chance.randi_range(0,field.cell_count-1)
			if part[c]:
				break
		var p: Vector2 = field.centers[c]
		var along := clampf(p.y,Recipe.HEAD.y,Recipe.TAIL_Z)
		var away := Vector2(p.x-Recipe.channel_x(along),p.y-along)
		many.set_instance_transform(i,Transform3D(Basis(Vector3.UP,-away.angle()),
			Vector3(p.x,(field.remaining[c]+part[c])*field.rise if part[c] else -4.0,p.y)))
		var own := many.get_instance_custom_data(i)
		own.r = field.recipe.front(wave,p)
		many.set_instance_custom_data(i,own)

func _build_sun() -> void:
	var parts := _parts(load(SUN))
	_sun.name = "FoundrySun"
	_sun.position = SUN_AT
	add_child(_sun)
	for title in ["Mould","Glass","Frame","Heart"]:
		_sun.add_child(parts[title])
		if title != "Mould":
			_petals.append(parts[title])
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*4.4
	_halo = MeshInstance3D.new()
	_halo.mesh = quad
	_halo.material_override = _halo_paint()
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun.add_child(_halo)

func _halo_paint() -> Material:
	var fade := Gradient.new()
	fade.set_color(0,Color(1,0.90,0.62,0.55))
	fade.set_color(1,Color(1,0.55,0.15,0))
	fade.add_point(0.30,Color(1,0.76,0.36,0.26))
	fade.add_point(0.62,Color(1,0.62,0.22,0.07))
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5,0.5)
	disc.fill_to = Vector2(1.0,0.5)
	disc.width = 128
	disc.height = 128
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = disc
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m

# --------------------------------------------------------------- The pours
func begin(wave: int) -> void:
	_wave = wave
	_released = wave+1
	_elapsed = -1.0
	_steps = 3
	_rung = 0
	_notch = 0
	_dry = false
	_call = 0.0
	# Not in the frame that already sorts the load; the paper lands much later.
	_unscattered = true

func advance(which: int, t: float, _delta: float) -> void:
	if _unscattered:
		_unscattered = false
		_scatter(which)
	_elapsed = t*SECONDS

func finish(wave: int) -> void:
	_wave = -1
	_elapsed = SECONDS
	_full = maxf(1.0,host.field.floor_left())
	_level = 0.0
	foley.cue("couple",_pot.global_position,0.6,0.9)
	_ring_for_a_game()

func _now() -> float:
	return _elapsed if _wave >= 0 else 99.0

## How far the pot has tipped, 0 to 1.
func _tip(now: float) -> float:
	var over := 0.42*smoothstep(-3.5,-2.3,now)+0.42*smoothstep(-1.6,-0.4,now)+0.16*smoothstep(0.0,4.0,now)
	return over*(1.0-smoothstep(RUN_DRY,SECONDS,now))

func _expected(started: int) -> float:
	var field = host.field
	var lying: int = field.get_meta(&"survey") if field.has_meta(&"survey") else survey(field)
	field.remove_meta(&"survey")
	# What is still there of the loads before, as the trigger left it.
	return maxf(1.0,lying if started == 0 else field.total*(0.29+field.recipe.trigger(started-1)))

## The paper that lies there before the loads. grand_tour.gd counts it beside the card.
static func survey(field) -> int:
	var lying := 0
	for c in field.cell_count:
		lying += field.first[c+1]-field.first[c]
	for wave in range(field.released,field.waves):
		for n: int in field._held[wave]:
			lying -= n
	return lying

func _left() -> int:
	var field = host.field
	if _released < field.waves:
		return maxi(0,field.floor_left()-int(field.total*field.recipe.trigger(_released)))
	return field.live_count

## The gauge on the pot: how close the next pour is.
func _filled() -> float:
	if _steps < 1 or _clean or _released >= host.field.waves:
		return 0.0
	var clear: float = maxf(1.0,_full-host.field.total*host.field.recipe.trigger(_released))
	return clampf(0.12+0.88*(1.0-_left()/clear),0.12,1.0)

func _process(delta: float) -> void:
	if not foley or not is_instance_valid(host):
		return
	_name_the_door()
	foley.tick(delta)
	if not host.playing:
		return
	_clock += delta
	if not _clean and host.field.live_count == 0:
		_clean = true
		_call = 0.0
		foley.cue("bell",_sun.global_position,0.7,0.62)
	if _wave < 0 and _elapsed >= 0.0:
		_elapsed += delta
		if _elapsed > SECONDS+COOLING:
			_elapsed = -1.0
	var lit: int = host.forge.count_lit() if host.forge else 3
	if lit > _steps:
		_steps = lit
		if lit == 1:
			foley.cue("ignite",_pot.global_position,0.7,1.25,1.6)
		elif lit == 3:
			foley.cue("steam",Vector3(Recipe.HEAD.x,0.5,Recipe.HEAD.y),0.5,1.1)
	# The call to a game waits until the last hot paper has gone dark.
	if not _hot():
		_call = maxf(0.0,_call-delta)
	if _call > 0.0 and (not host.arcade or host.arcade._next() != _call_site):
		_call = 0.0
	_present(delta)

func _present(delta: float) -> void:
	var now := _now()
	# The burner, then the trolley, then the channel follow the seals. A pour
	# that starts early hurries them along.
	var haste := 2.2 if _wave >= 0 else 1.0
	_burn = move_toward(_burn,1.0 if _steps >= 1 and not _clean and _released < host.field.waves+int(_wave >= 0) else 0.0,delta*0.9*haste)
	var was := _travel
	_travel = move_toward(_travel,1.0 if _steps >= 2 and not _clean else 0.0,delta/ROLL*haste)
	_opened = move_toward(_opened,1.0 if _steps >= 3 and _released < host.field.waves else 0.0,delta*0.8)
	var eased := smoothstep(0.0,1.0,_travel)
	_rig.position.x = lerpf(PARK_X,POUR_X,eased)
	var rolling := _travel != was
	if rolling and (_travel == 0.0 or _travel == 1.0):
		foley.cue("couple",_rig.position+Vector3.UP*8.8,0.7)
	var pour := _tip(now)
	var sway := 0.0 if calm else 0.05*sin(_clock*3.1)*sin(PI*_travel)
	_pot.rotation.z = TIP*pour+sway
	if _wave >= 0:
		_announce(now)
	var tipping := _wave >= 0 and ((now > -3.6 and now < -0.3) or now > RUN_DRY)
	var running := _wave >= 0 and now > -0.55 and now < RUN_DRY+0.8
	foley.bed("hoist",_rig.position+Vector3.UP*7.0,0.36 if rolling or tipping else 0.0,0.9 if rolling else 0.72)
	foley.bed("molten",Vector3(Recipe.HEAD.x,1.5,Recipe.HEAD.y),0.46 if running else 0.0,1.0 if _wave == 0 else 0.90)
	# Heat.
	var goal := 1.0-smoothstep(1.0,RUN_DRY,now) if _wave >= 0 else _filled()
	_level = lerpf(_level,goal,1.0-exp(-delta*2.5)) if delta > 0.0 else goal
	_heat[0].set_shader_parameter("level",_level)
	_heat[1].set_shader_parameter("level",_level)
	_heat[2].set_shader_parameter("level",_burn*(0.55+0.45*_level))
	for paint in _heat:
		paint.set_shader_parameter("clock",_clock*(0.35 if calm else 1.0))
	_burner.visible = _burn > 0.02
	# The fall. Its foot stands on whatever paper lies in the basin.
	_stream.visible = running
	if running:
		var lip := _rig.transform*(_pot.position+Basis(Vector3.BACK,_pot.rotation.z)*LIP)
		var foot := Vector3(Recipe.HEAD.x,maxf(0.02,host.field.height(Recipe.HEAD)),Recipe.HEAD.y)
		_fall.set_shader_parameter("lip",lip)
		_fall.set_shader_parameter("foot",foot)
		_fall.set_shader_parameter("clock",_clock)
		_fall.set_shader_parameter("head",clampf((now+0.55)/0.55,0.0,1.0))
		_fall.set_shader_parameter("tail",clampf((now-RUN_DRY)/0.7,-1.0,1.05))
		_splash.position.y = foot.y-0.5
	_splash.visible = _wave >= 0 and now > 0.0 and now < RUN_DRY+2.4
	if _splash.visible:
		_splash.material_override.set_shader_parameter("clock",now)
		_splash.material_override.set_shader_parameter("close",RUN_DRY+0.4)
	_hop.visible = _elapsed >= 0.0 and _elapsed < SECONDS+1.8
	if _hop.visible:
		_hop.material_override.set_shader_parameter("clock",_elapsed)
	# The metal runs down the channel ahead of the paper that wells up from it.
	var pace := (1.9 if _released < 2 else 4.4)*Recipe.REACH/Recipe.PITCH_DOWN/SECONDS
	_runner.set_shader_parameter("clock",_clock*(0.4 if calm else 1.0))
	_runner.set_shader_parameter("ready",_opened*(0.0 if _wave >= 0 else 1.0))
	_runner.set_shader_parameter("flow",_elapsed*pace+0.4 if _elapsed >= 0.0 and _elapsed < SECONDS+3.0 else -1.0)
	_runner.set_shader_parameter("drain",(_elapsed-RUN_DRY)*pace if _elapsed > RUN_DRY else -2.0)
	_runner.set_shader_parameter("cooling",exp(-0.45*maxf(0.0,_elapsed-RUN_DRY)) if _elapsed > RUN_DRY else 0.0)
	if host.view and host.view.ground_material:
		host.view.ground_material.set_shader_parameter("pour_age",_elapsed)
		host.view.ground_material.set_shader_parameter("pour_seconds",SECONDS)
		host.view.ground_material.set_shader_parameter("pour_back",1.0 if _released == 2 else 0.0)
	if _lamp:
		var hot := smoothstep(-0.5,0.6,now)*(1.0-smoothstep(RUN_DRY,SECONDS,now)) if _wave >= 0 else 0.0
		_lamp.visible = _burn > 0.02
		_lamp.light_energy = 1.1*_burn+3.6*hot*(1.0 if calm else 0.93+0.07*sin(_clock*5.0))
		_lamp.position = _rig.position+Vector3(lerpf(0.0,-1.3,hot),lerpf(3.7,2.6,hot),1.3)
	for i in _gems.size():
		_gems[i].visible = i < _steps
	_show_sun(delta)

func _announce(now: float) -> void:
	if _rung < 3 and now > -WARNING+0.1+_rung*0.62:
		_rung += 1
		foley.cue("bell",_rig.position+Vector3.UP*6.8,0.85,0.5,0.9)
	if _notch < 2 and now > [-3.4,-1.5][_notch]:
		_notch += 1
		foley.cue("ratchet",_pot.global_position,0.8,0.8)
	if now >= 0.0 and _rung == 3:
		_rung = 4
		foley.cue("paper",Vector3(Recipe.HEAD.x,1.0,Recipe.HEAD.y),1.0,0.62)
	elif now >= 2.6 and _rung == 4:
		_rung = 5
		foley.cue("paper",Vector3(0,1.0,1.0),0.9,0.55)
	elif now >= 5.4 and _rung == 5:
		_rung = 6
		foley.cue("paper",Vector3(-6.0 if _wave == 0 else 6.0,1.0,4.0),0.7,0.5)
	if now > RUN_DRY and not _dry:
		_dry = true
		foley.cue("steam",Vector3(Recipe.HEAD.x,0.6,Recipe.HEAD.y),0.65,0.9)

# ----------------------------------------------------------------- The sun
func _sun_part(site: int) -> bool:
	return host.get("arcade") != null and host.arcade != null and host.arcade._mask & (1 << site) != 0

func _show_sun(delta: float) -> void:
	var busy: bool = host.arcade != null and host.arcade.active()
	for i in 3:
		if _built[i] < 1.0 and _sun_part(i) and not busy:
			if _built[i] == 0.0:
				# It hangs high under the magnet: heard in the room, not from up there.
				host.sound._play_world(&"sun_petal",Foley.CLIPS.seat,1.3,[1.25,0.85,1.0][i])
			_built[i] = minf(1.0,_built[i]+delta/0.8)
		var u := _built[i]
		_petals[i].visible = u > 0.0
		_petals[i].scale = Vector3.ONE*maxf(0.01,1.0+(0.0 if calm else 0.22*sin(PI*u)*(1.0-u))-pow(1.0-u,3.0))
	var glow := _built[2]*(0.85 if calm else 0.85+0.10*sin(_clock*1.3))
	if _clean and _built[0] > 0.0:
		glow = maxf(glow,0.5)
	_halo.visible = glow > 0.02
	_halo.scale = Vector3.ONE*maxf(0.05,0.6+0.4*glow)
	(_halo.material_override as StandardMaterial3D).albedo_color.a = glow

## What the last pour laid down still glows, and pays.
func _hot() -> bool:
	return _wave < 0 and _released == 2 and _elapsed >= SECONDS and _elapsed < SECONDS+HOT_SECONDS

func _ring_for_a_game() -> void:
	if host.arcade and host.arcade._next() >= 0 and host.forge and host.forge.mask == 7:
		_call = CALL_SECONDS
		_call_site = host.arcade._next()

# ------------------------------------------------------------------- Goals
## One job at a time for the goal line. Empty leaves the usual text.
func goal() -> String:
	if _clean:
		return ""
	if _wave >= 0:
		return "Pour 1 of 2: watch the crucible" if _wave == 0 else "Pour 2 of 2: %dx suction while it glows" % HOT_PULL
	# What landed last glows on, and pays, after the pot is empty.
	if _hot():
		return "Pour 2 of 2: %dx suction while it glows" % HOT_PULL
	if host.forge and host.forge.mask != 7 and _released == 0:
		return ["Vacuum under a diamond: light the crucible","Vacuum under a diamond: roll the crucible in",
			"Vacuum the last diamond: aimed skills +1 m"][host.forge.count_lit()]
	if _call > 0.0:
		return host.arcade._goal_for(_call_site)
	var left := _left()
	var count: String = "%dM" % ceili(left/1e6) if left >= 1000000 else host.short_count(left).replace(".0k","k")
	return ["Clear %s: the crucible pours","Clear %s: the last pour",
		"Clear %s: the Orbital door opens"][_released] % count

## Where the goal line points, or infinity when it has no single place.
func waypoint() -> Vector2:
	if _clean:
		return Vector2.INF
	var here := Vector2(host.eye.position.x,host.eye.position.z)
	if _wave == 0:
		# Whoever already watches the crucible needs no arrow over it.
		var ahead := Vector2(-host.eye.global_basis.z.x,-host.eye.global_basis.z.z).normalized()
		return Vector2.INF if ahead.dot(here.direction_to(Recipe.HEAD)) > 0.8 else Recipe.HEAD
	if _wave > 0 or _hot():
		# It wells up at the sun first and lies deepest by the lifting bay.
		var spot := SPILL if _elapsed < 5.5 else EAST
		return spot if here.distance_to(spot) > 3.0 else Vector2.INF
	if host.forge and host.forge.mask != 7 and _released == 0:
		var best := Vector2.INF
		for i in 3:
			var at: Vector2 = Forge.SITES[i]
			if not host.forge.mask & (1 << i) and (not best.is_finite() or here.distance_to(at) < here.distance_to(best)):
				best = at
		return best
	if _call > 0.0 and host.arcade and host.arcade._mapped():
		var stand: Vector2 = host.arcade._floor.landmarks["site_%d" % _call_site]
		return host.field.paths.next_landmark(here,stand) if host.field.paths and here.distance_to(stand) > 1.0 else stand
	return Vector2.INF
