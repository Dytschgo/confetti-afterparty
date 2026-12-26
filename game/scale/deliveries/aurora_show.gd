extends "res://game/scale/deliveries/show.gd"
## The sky comes down, and each time the player has something else to do.
## First a curtain of light walks across the hall and lays its paper under its
## hem: whoever goes along with it sweeps with three times the suction. Then
## three columns of light come down one after another. A column waits until
## somebody steps in, and then opens in a ring that lays the paper round them.
## Whoever has been in the light keeps its pull until the hall is clean.
const Recipe = preload("res://game/scale/deliveries/aurora_recipe.gd")
const RIM := preload("res://game/scale/maps/aurora/layout.gd").RIM
const CURTAIN := preload("res://game/scale/deliveries/aurora_curtain.gdshader")
const RAIN := preload("res://game/scale/deliveries/aurora_rain.gdshader")
const SOLID := preload("res://game/scale/deliveries/aurora_solid_ice.gdshader")
const ICE := preload("res://game/scale/maps/aurora/grotto.gdshader")
const FROST := preload("res://assets/audio/aurora/frost.wav")
const CASCADE := preload("res://assets/audio/aurora/cascade.wav")
const TINTS := [[Color(0.05,1.0,0.62),Color(0.10,0.45,1.0)],[Color(0.92,0.30,0.95),Color(0.28,0.26,1.0)]]
const HEIGHT := 24.0
const SKY := 17.0
const NOTES := [0.75,0.8427,0.9439,1.0,1.1225]
var _light := ShaderMaterial.new()
var _paper := ShaderMaterial.new()
var _curtain := MeshInstance3D.new()
var _rain := MultiMeshInstance3D.new()
var _ice: Array[MeshInstance3D] = []
var _phase := 0.0
var _bell := 0
var _hall := PackedVector2Array(RIM)
## In the light the vacuum pulls this many times as much.
const PULL := 3
## A narrow brush could not reach that much paper, so the light widens it to
## this. A well-fitted vacuum is as wide already.
const BRUSH := 1.75
## The band along the walking hem that counts as in the light, metres behind
## and before it. The hem walks at 2.8 m/s, a little slower than a person.
const BEHIND := 7.0
const BEFORE := 2.5
const LINGER := 2.0
const COLUMN_SECONDS := 5.0
const COLUMN_WIDTH := 1.9
const TOUCH := 2.4
const SINK := 1.5
## Nobody loses the paper by staying away: a column opens by itself in the end.
const PATIENCE := 75.0
var _wave := -1
var _glow := 0.0
var _caught := false
var _column := 0
var _sink := 0.0
var _waited := 0.0
var _left := COLUMN_SECONDS # Until this ring closes.
var _at := 0.0
## Off for the bots of the checks: nobody is there to step into the light.
var attended := true

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	super(tour_host,low_graphics,reduced_motion,started)
	name = "SkyCurtains"
	attended = not host.automated
	if started:
		_glow = INF
	var steps := 90 if low else 180
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for i in steps+1:
		for k in 7:
			points.append(Vector3.ZERO)
			uv.append(Vector2(float(i)/steps,k/6.0))
			if i and k:
				var a := i*7+k
				index.append_array([a-8,a-7,a-1,a-1,a-7,a])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	var silk := ArrayMesh.new()
	silk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	_light.shader = CURTAIN
	_light.set_shader_parameter(&"height",HEIGHT)
	_curtain.mesh = silk
	_paper.shader = RAIN
	var scrap := QuadMesh.new()
	scrap.size = Vector2(1.0,1.5)
	scrap.orientation = PlaneMesh.FACE_Y
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = scrap
	many.instance_count = 1200 if low else 5200
	var rng := RandomNumberGenerator.new()
	rng.seed = 711
	for i in many.instance_count:
		many.set_instance_transform(i,Transform3D.IDENTITY)
		many.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	_rain.multimesh = many
	for item: Array in [[_curtain,_light],[_rain,_paper]]:
		var part: GeometryInstance3D = item[0]
		part.material_override = item[1]
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.custom_aabb = AABB(Vector3(-36,-1,-38),Vector3(76,36,56))
		add_child(part)
	# After the ice, then after its depth.
	_light.render_priority = 2
	_rest()

func _rest() -> void:
	_curtain.hide()
	_rain.hide()
	for part in _ice:
		part.queue_free()
	_ice.clear()

func _solid_ice() -> void:
	var mask := ShaderMaterial.new()
	mask.shader = SOLID
	mask.render_priority = 1
	for part: MeshInstance3D in host.room.find_children("*","MeshInstance3D",true,false):
		var paint := part.material_override as ShaderMaterial
		if paint and paint.shader == ICE:
			var copy := MeshInstance3D.new()
			copy.mesh = part.mesh
			copy.material_override = mask
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(copy)
			copy.global_transform = part.global_transform
			_ice.append(copy)

func seconds(wave: int) -> float:
	return 22.0 if wave==0 else COLUMN_SECONDS*Recipe.COLUMNS.size()

func warning(wave: int) -> float:
	return 3.6 if wave==0 else 0.5

func line(wave: int) -> String:
	return "The northern lights bring 30 million pieces" if wave==0 else "Three columns of light hold 30 million pieces"

func begin(wave: int) -> void:
	_last_power = 0.0
	_last = Vector2.INF
	_last_goal = Vector2.INF
	_meeting = Vector2.INF
	_wave = wave
	_bell = 0
	_column = 0
	_sink = 0.0
	_waited = 0.0
	_solid_ice()
	for mat: ShaderMaterial in [_light,_paper]:
		mat.set_shader_parameter(&"across",Recipe.ACROSS)
		mat.set_shader_parameter(&"ring",float(wave))
	_light.set_shader_parameter(&"low_tint",Vector3(TINTS[wave][0].r,TINTS[wave][0].g,TINTS[wave][0].b))
	_light.set_shader_parameter(&"high_tint",Vector3(TINTS[wave][1].r,TINTS[wave][1].g,TINTS[wave][1].b))
	advance(wave,-warning(wave)/seconds(wave),0.0)
	_curtain.show()
	_rain.show()
	_sing(0.62,0)

func advance(wave: int, t: float, delta: float) -> void:
	_phase += delta*(0.35 if calm else 1.0)
	for mat: ShaderMaterial in [_light,_paper]:
		mat.set_shader_parameter(&"phase",_phase)
	if wave==0:
		_cross(t)
	else:
		_open(t*seconds(wave),delta)

# The first curtain. It hangs over the first paving, not over the valley,
# while it sinks.
func _cross(t: float) -> void:
	_at = lerpf(Recipe.SPAN.x,Recipe.SPAN.y,maxf(t,0.0))
	var drop := smoothstep(0.0,1.0,1.0+t*seconds(0)/warning(0)) if t<0.0 else 1.0
	var rise := smoothstep(0.95,1.0,t)
	var chord := _chord(_at)
	for mat: ShaderMaterial in [_light,_paper]:
		mat.set_shader_parameter(&"along",_at)
		mat.set_shader_parameter(&"ends",chord)
	_light.set_shader_parameter(&"lift",SKY*(1.0-drop)+7.0*rise)
	_light.set_shader_parameter(&"power",minf(1.0,drop*1.6)*(1.0-rise))
	_paper.set_shader_parameter(&"power",smoothstep(0.72,1.0,drop)*(1.0-smoothstep(0.96,1.0,t)))
	if t >= 0.0 and in_light():
		_glow = LINGER
		_caught = true
	# Five calls while it crosses, each a step higher.
	if t>0.0 and _bell<4 and t>0.06+0.22*_bell:
		_bell += 1
		_sing(0.46,_bell)

# The columns. The clock of the delivery stands still while one of them waits.
func _open(now: float, delta: float) -> void:
	var from := _column*COLUMN_SECONDS
	if now >= from+COLUMN_SECONDS and _column < Recipe.COLUMNS.size()-1:
		_column += 1
		_sink = 0.0
		_waited = 0.0
		from = _column*COLUMN_SECONDS
	if _waited >= 0.0:
		_sink = minf(1.0,_sink+delta/SINK)
		_waited += delta
		if _sink > 0.5 and (not attended or in_light() or _waited > PATIENCE):
			_waited = -1.0
			_glow = INF
			_sing(0.62,_column+2)
		elif now > from:
			host.deliveries.clock -= now-from
			now = from
	var since := (now-from)/COLUMN_SECONDS if _waited < 0.0 else 0.0
	_left = (1.0-since)*COLUMN_SECONDS
	var reach: float = (since-0.02)/(Recipe.RING_SHARE-0.02)*Recipe.RING
	var fade := 1.0-smoothstep(0.80,0.98,since)
	var drop := smoothstep(0.0,1.0,_sink)
	for mat: ShaderMaterial in [_light,_paper]:
		mat.set_shader_parameter(&"centre",Recipe.COLUMNS[_column])
		mat.set_shader_parameter(&"along",maxf(COLUMN_WIDTH,reach))
	_light.set_shader_parameter(&"lift",SKY*(1.0-drop))
	_light.set_shader_parameter(&"power",drop*fade)
	_paper.set_shader_parameter(&"power",smoothstep(0.6,1.0,drop)*fade*(0.6 if _waited >= 0.0 else 1.0))

func _here() -> Vector2:
	return Vector2(host.eye.global_position.x,host.eye.global_position.z)

## The player stands in the light that is down now.
func in_light() -> bool:
	if host._on_ice() or host._inside_service():
		return false
	if _wave == 0:
		var off := Recipe.run(_here())-_at
		return off > -BEHIND and off < BEFORE
	return _wave == 1 and _here().distance_to(Recipe.COLUMNS[_column]) < TOUCH

## How many times the ordinary pull the vacuum has now.
func suction() -> int:
	if _under_last():
		return LAST_PULL
	return PULL if _glow > 0.0 else 1

## The least width of the brush in the light, in metres.
func brush() -> float:
	if _under_last():
		return LAST_BRUSH
	return BRUSH if _glow > 0.0 else 0.0

func _process(delta: float) -> void:
	if _glow > 0.0 and host.playing:
		_glow = maxf(0.0,_glow-delta)
	if host.playing and _wave < 0:
		_lead(delta)

# The last light. When all the paper has come down and the sky is gold, one
# column goes ahead of the player: it stands over the highest bank that is left
# and pulls twice as hard as the rest. Swept there, it moves on to the next.
const LAST_PULL := 6
const LAST_BRUSH := 3.2
const LAST_WIDE := 3.6
const LAST_FROM := 65000000
const LAST_TINTS := [Color(1.0,0.72,0.20),Color(0.95,0.32,0.62)]
const BIN := 3.0
const EACH_FRAME := 2500
var _last := Vector2.INF
var _last_goal := Vector2.INF
var _last_power := 0.0
var _look_at := -1
var _bins := {}

func _leads() -> bool:
	var field = host.field
	return field.released >= field.waves and field.total-field.live_count >= LAST_FROM \
		and field.live_count > field.total/100 and not host._inside_service()

## It is the paper that must lie in the light, not the player who must stand in it.
func _under_last() -> bool:
	var hit: Vector3 = host.field.last_hit
	return _last_power > 0.5 and hit.is_finite() and Vector2(hit.x,hit.z).distance_to(_last) < LAST_WIDE+0.6 \
		and not host._on_ice() and not host._inside_service()

func _lead(delta: float) -> void:
	var on := _leads()
	if not on and _last_power <= 0.0:
		return
	if on:
		_look()
	_last_power = move_toward(_last_power,1.0 if on and _last.is_finite() else 0.0,delta*0.8)
	if not _last.is_finite():
		return
	if _last_goal.is_finite():
		_last = _last.move_toward(_last_goal,delta*6.0)
	if not _curtain.visible:
		_light.set_shader_parameter(&"across",Recipe.ACROSS)
		_light.set_shader_parameter(&"ring",1.0)
		_light.set_shader_parameter(&"low_tint",Vector3(LAST_TINTS[0].r,LAST_TINTS[0].g,LAST_TINTS[0].b))
		_light.set_shader_parameter(&"high_tint",Vector3(LAST_TINTS[1].r,LAST_TINTS[1].g,LAST_TINTS[1].b))
		_light.set_shader_parameter(&"along",LAST_WIDE)
		if _ice.is_empty():
			_solid_ice()
		_curtain.show()
		_sing(0.5,3)
	_phase += delta*(0.35 if calm else 1.0)
	_light.set_shader_parameter(&"phase",_phase)
	_light.set_shader_parameter(&"centre",_last)
	_light.set_shader_parameter(&"lift",SKY*(1.0-smoothstep(0.0,1.0,_last_power)))
	_light.set_shader_parameter(&"power",_last_power*0.9)
	if not on and _last_power <= 0.0:
		_last = Vector2.INF
		_last_goal = Vector2.INF
		_rest()

# Counts the paper in squares, a part in each frame, and goes to the fullest one
# once the square it stands on has less than a quarter of that.
func _look() -> void:
	var field = host.field
	if _look_at < 0:
		_bins.clear()
		_look_at = 0
	var end := mini(field.cell_count,_look_at+EACH_FRAME)
	for c in range(_look_at,end):
		var many: int = field.remaining[c]
		if many:
			var key := Vector2i((field.centers[c]/BIN).floor())
			_bins[key] = int(_bins.get(key,0))+many
	_look_at = end
	if end < field.cell_count:
		return
	_look_at = -1
	var best := Vector2i.ZERO
	var most := 0.0
	var start := _last_goal if _last_goal.is_finite() else _here()
	for key: Vector2i in _bins:
		# A near bank before one of the same size at the other end.
		var worth: float = _bins[key]/(1.0+0.12*start.distance_to((Vector2(key)+Vector2(0.5,0.5))*BIN))
		if worth > most:
			most = worth
			best = key
	if most <= 0.0:
		return
	var held := 0.0
	if _last_goal.is_finite():
		held = float(_bins.get(Vector2i((_last_goal/BIN).floor()),0))
	if held < most*0.25:
		_last_goal = (Vector2(best)+Vector2(0.5,0.5))*BIN
		if not _last.is_finite():
			_last = _last_goal
		elif host.sound:
			_sing(0.34,4)

func _waiting() -> bool:
	return _wave == 1 and _waited >= 0.0

## One job at a time for the goal line. While the light is down it is the
## light, then the next step of the northern light comes back.
func goal() -> String:
	if not host.aurora_show or not host.field.live_count:
		return ""
	if _last_power > 0.0 and _wave < 0:
		return "Follow the last light: %dx suction" % LAST_PULL
	var job := riding_goal()
	return job if job else host.aurora_show.goal(true)

func riding_goal() -> String:
	if _wave == 0:
		return "Follow the light and sweep: %dx suction" % PULL if _glow > 0.0 else "Go to the falling light: %dx suction" % PULL
	if _waiting():
		return "Step into the light: %d of %d" % [_column+1,Recipe.COLUMNS.size()]
	if _wave == 1:
		# It closes by the clock, however much was swept.
		var left := clampi(ceili(_left),1,int(COLUMN_SECONDS))
		return "Ring %d of %d: %dx suction for %d s" % [_column+1,Recipe.COLUMNS.size(),PULL,left]
	return ""

## Where the goal line points, or infinity when it has no single place.
func waypoint() -> Vector2:
	if _last_power > 0.0 and _wave < 0:
		return Vector2.INF if _here().distance_to(_last) < 5.0 else _last
	if _wave == 0:
		if _glow > 0.0:
			return Vector2.INF
		return _meet()
	return Recipe.COLUMNS[_column] if _waiting() else Vector2.INF

# Where the player and the walking light come together first, on floor he can
# walk to. Held until the light has gone past it, so the arrow does not wander.
const STRIDE := 5.0
const HEM_PACE := 2.8
var _meeting := Vector2.INF

func _meet() -> Vector2:
	var paths = host.field.paths
	if not paths:
		return Vector2.INF
	if not _meeting.is_finite() or Recipe.run(_meeting)-_at < -BEHIND*0.6:
		_meeting = Vector2.INF
		var best := INF
		var here := _here()
		var area: Rect2 = paths.bounds()
		var p := area.position
		while p.y < area.end.y:
			p.x = area.position.x
			while p.x < area.end.x:
				var ahead := Recipe.run(p)-_at
				if ahead > -BEHIND*0.4 and paths.walkable(p):
					# Walked ways are longer than straight ones.
					var walk := here.distance_to(p)*1.25/STRIDE
					var when := maxf(walk,(ahead-BEFORE)/HEM_PACE)
					if walk < (ahead+BEHIND*0.8)/HEM_PACE and when+walk*0.1 < best:
						best = when+walk*0.1
						_meeting = p
				p.x += 1.6
			p.y += 1.6
	return paths.next_landmark(_here(),_meeting) if _meeting.is_finite() else Vector2.INF

func finish(wave: int) -> void:
	if wave == 1 or _caught:
		_glow = INF
	_wave = -1
	_rest()

func _sing(gain: float, step: int) -> void:
	if host and host.sound:
		var duck := 0.55 if host._audio and host._audio.speaking() else 1.0
		host.sound._play_world(&"sky_curtain",FROST,gain*1.45*duck,NOTES[step])
		# Under the first crack and each column, the weight of the thing.
		if step != 1 and step != 3:
			host.sound._play_world(&"sky_weight",CASCADE,0.8*duck,0.5)
		# Two long sweeps under the five short cracks. Leave the last tail clear.
		if step == 1 or step == 3:
			host.sound._play_world(&"sky_paper",CASCADE,0.85*duck,0.85 if step == 1 else 1.04)

## The stretch of the hem that lies over the hall, with room to fade.
func _chord(s: float) -> Vector2:
	var d: Vector2 = Recipe.ACROSS
	var n := d.orthogonal()
	var lo := INF
	var hi := -INF
	for k in [-1.6,0.0,1.6]:
		var at: float = s+k
		for i in _hall.size():
			var a := _hall[i-1]
			var b := _hall[i]
			var da := a.dot(d)-at
			var db := b.dot(d)-at
			if (da<0.0)!=(db<0.0):
				var u := a.lerp(b,da/(da-db)).dot(n)
				lo = minf(lo,u)
				hi = maxf(hi,u)
	if lo>hi:
		return Vector2(-1,1)*0.01
	return Vector2(lo-1.8,hi+1.8)
