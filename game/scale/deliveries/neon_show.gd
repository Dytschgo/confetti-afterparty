extends "res://game/scale/deliveries/show.gd"
## The band plays an encore. The scoreboard calls it and counts down, the two
## cannons on the curtain arches fire on the beat of the room music, and each
## shot draws one part of a figure of light in which its paper comes down.
## Every part stays lit until it is swept clean, and then pays a tip into the
## pot that hangs beside the sign. The last one pays out the whole pot.
##
## The first encore explains itself in this order: the crowd calls and wants to
## see the player clean again (begin), the pot comes down and the sign promises
## new confetti (_call_beat), the first cannon shot (_fire, where the voices of
## the first encore start), the lit floor with the pot as its price (goal).
const Recipe = preload("res://game/scale/deliveries/neon_recipe.gd")
const Cannon = preload("res://game/scale/deliveries/neon_cannon.gd")
const PAPER := preload("res://game/scale/deliveries/neon_paper.gdshader")
const LIGHT := preload("res://game/scale/deliveries/neon_light.gdshader")
const Pot = preload("res://game/scale/deliveries/neon_pot.gd")
const Paper = preload("res://game/buried/packed_pile_view.gd")
const ThemeKit = preload("res://ui/ui_theme.gd")
const RoomMusic = preload("res://game/room_music.gd")
const CROWD := preload("res://assets/audio/arena/encore_crowd.wav")
const TOM := preload("res://assets/audio/arena/drum_tom.wav")
const KICK := preload("res://assets/audio/arena/drum_kick.wav")
const CYMBAL := preload("res://assets/audio/arena/drum_cymbal.wav")
const BLAST := preload("res://assets/audio/boss/blast.wav")
const RAIN := preload("res://assets/audio/boss/paper_cascade.wav")
## The first beat of neon.ogg, in seconds.
const UPBEAT := 0.4168
const BEAT := Recipe.BEAT
const FLIGHT := 1.1
## Beats of the call. The first one takes its time to say what an encore is.
const CALL := [16,8]
const PROMISE := 11 # The beat before the first shot on which the pot comes down.
const ARCHES := [Vector3(-9.48,4.99,-10.74),Vector3(9.48,4.99,-10.74)]
const HUES := [Color("4ceaff"),Color("ff438b"),Color("ffc85a"),Color("53ffd0"),Color("b976ff")]
## What a clean section adds to the pot, in the price of this many scraps.
## Twice as much before the next one lands. The crowd pays the whole pot when
## the last section is clean: at most 5 million scraps' worth in this hall.
const TIP := [115000,90000]
## With nothing left to sweep, the next section comes this many beats away.
const SOON := 4
const LEFT := 0.04
## The next section glows faintly this many beats ahead.
const PREVIEW := 5.0
const SCRAPS := 2400
const CURTAIN := 2.1
const STAGE := Vector2(0,-9.4)
## How bright the tube of a section waits to be swept.
const REST := 0.8

class Part:
	var cells := PackedInt32Array()
	var outline: PackedVector2Array # The veil and the arrow use the same floor points.
	var limit := 0
	var landed := false
	var done := false
	var veil: MeshInstance3D
	var ink: ShaderMaterial
	var glow := 0.0
	var fading := 0.0
	var volley: Array[Vector3i] = [] # (beat, cannon, barrel)
	var fired := 0

var cannons: Array[Cannon] = []
var parts: Array[Part] = []
var figure := -1
var _clock := 0.0
var _beat_offset := 0.0
var _counted := 99
var tip_pot: Pot
var _sorted := 0
var _loaded := 0
var _opening := 0
var _rain_mat: ShaderMaterial
var _rain: MultiMeshInstance3D
var _batch: MultiMesh
## All tips paid since the hall opened, and those waiting for a clean floor.
var tips := 0
var pot := 0
var _turn := 0
var _poll := 0.0
var _board_left := 0.0
var _bow := false
var _swept := false
var _crowd: AudioStreamPlayer
var _drum: AudioStreamPlayer
var _shot: Array[AudioStreamPlayer3D] = []
var _fall: AudioStreamPlayer

func setup(tour_host: Node3D, low_graphics: bool, reduced_motion: bool, started: int) -> void:
	super(tour_host,low_graphics,reduced_motion,started)
	name = "Encore"
	tip_pot = Pot.new()
	add_child(tip_pot)
	tip_pot.setup(host,low,calm)
	for i in 2:
		var cannon := Cannon.new()
		add_child(cannon)
		cannon.position = ARCHES[i]
		cannon.setup(low,calm,Color("4ceaff") if i == 0 else Color("ff438b"))
		cannons.append(cannon)
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"World"
		voice.unit_size = 14.0
		voice.max_polyphony = 3
		voice.position = ARCHES[i]+Vector3.UP
		add_child(voice)
		_shot.append(voice)
	# A show used only for its clock never builds the room or owns audio nodes.
	_crowd = AudioStreamPlayer.new()
	_drum = AudioStreamPlayer.new()
	_fall = AudioStreamPlayer.new()
	for player: AudioStreamPlayer in [_crowd,_drum,_fall]:
		player.bus = &"Music" if player == _drum else &"World"
		player.max_polyphony = 3
		add_child(player)
	_swept = host.field.live_count > 0
	if started > 0 and host.field.live_count > 0:
		_restore(started-1)

func seconds(wave: int) -> float:
	return Recipe.length(wave)

## The second encore waits until the first one is clean and its pot is paid.
func ready_for(_wave: int) -> bool:
	return _done() == parts.size() and not tip_pot.paying() and _board_left <= 0.0

func warning(wave: int) -> float:
	# The first shot leaves the barrel on a beat of the music.
	var call: float = CALL[wave]*BEAT
	var ahead := call-FLIGHT
	return call+_until_beat(ahead)

func line(wave: int) -> String:
	return "The crowd wants to see you clean again!" if wave == 0 else "One last time, and bigger!"

func _until_beat(ahead: float) -> float:
	var music = host.get("music") if host else null
	if music == null or not is_instance_valid(music):
		return 0.0
	var i: int = music._slots.find(RoomMusic.NEON)
	if i < 0 or not music._players[i].playing:
		return 0.0
	var at: float = music._players[i].get_playback_position()+AudioServer.get_time_since_last_mix()+ahead
	return fposmod(UPBEAT-at,BEAT)

func begin(wave: int) -> void:
	_close()
	figure = wave
	_clock = -INF
	_beat_offset = 0.0
	_counted = 99
	_sorted = 0
	for i in Recipe.FIGURES[wave].size():
		parts.append(_part(wave,i))
	_opening = 0
	_board("ENCORE!" if wave == 0 else "BIG ENCORE!",Color("ffdf85"),"THE CROWD WANTS MORE")
	if wave:
		tip_pot.lower()
	_board_left = INF
	_play(_crowd,CROWD,0.62)
	_aim_ahead(0)

func advance(wave: int, t: float, delta: float) -> void:
	# A long encore can drift by a fraction of a beat. Ease the cannons and
	# their paper back onto the record without moving the delivery deadline.
	_clock = t*seconds(wave)
	# Pick the nearest beat in the gap. Once a pair is about to fire,
	# follow that same beat even if the phase crosses the half-beat mark.
	var phase := fposmod((_clock+FLIGHT)/BEAT+1.0,Recipe.EVERY[wave])-1.0
	var centre := _beat_offset if phase < 3.0 else 0.0
	var error := wrapf(-_until_beat(-_clock-FLIGHT),centre-BEAT/2,centre+BEAT/2)
	_beat_offset = move_toward(_beat_offset,clampf(error,-0.35,0.35),delta*0.45)
	_skip_ahead()
	var cue_time := _clock+_beat_offset
	# The heavy preparations take a frame each, so the call does not stutter.
	_opening += 1
	if _opening == 3:
		_load_paper()
	elif _opening == 6 and not calm:
		_house_lights()
	_sort_cells(2000)
	_fill_paper(400)
	if _rain_mat:
		_rain_mat.set_shader_parameter(&"clock",cue_time)
	var beats := ceili((-FLIGHT-cue_time)/BEAT)
	if beats < _counted and beats >= 1:
		_counted = beats
		_call_beat(wave,beats)
	var coming := 0.0
	for i in parts.size():
		var part := parts[i]
		var from := Recipe.start(wave,i)
		while part.fired < part.volley.size() and cue_time >= from+part.volley[part.fired].x*BEAT-FLIGHT:
			var beat := part.volley[part.fired].x
			var guns: Array[Vector2i] = []
			while part.fired < part.volley.size() and part.volley[part.fired].x == beat:
				guns.append(Vector2i(part.volley[part.fired].y,part.volley[part.fired].z))
				part.fired += 1
			_fire(i,guns,beat == 0,part.fired == part.volley.size())
		if part.fired == 0:
			coming = maxf(coming,1.0-(from-FLIGHT-cue_time)/(BEAT*8.0))
		if part.landed:
			continue
		# First a faint trace of what comes next, then the light draws itself.
		var drawn := clampf((_clock-from+0.5)/(Recipe.LANDS*BEAT),0.0,1.0)
		var trace := smoothstep(-PREVIEW*BEAT,-PREVIEW*BEAT+0.8,_clock-from)
		part.ink.set_shader_parameter(&"reveal",1.0 if calm else drawn)
		part.ink.set_shader_parameter(&"trace",0.30*trace)
		part.glow = trace
		_shine(part)
		if _clock >= from+Recipe.LANDS*BEAT:
			part.landed = true
	for cannon in cannons:
		cannon.charge = clampf(coming,0.0,1.0)

## One beat of the call, counted down to the first shot.
func _call_beat(wave: int, beats: int) -> void:
	if beats <= 3:
		_board(str(beats),Color("70faff"),"NEW CONFETTI")
		_play(_drum,TOM,0.60)
	elif wave == 0 and beats > PROMISE:
		# The crowd stamps for more, two and a rest.
		if beats%4 != 0:
			_play(_drum,KICK,0.45)
	elif wave == 0 and beats == PROMISE:
		tip_pot.lower()
		_board("CLEAN IT UP",Color("70faff"),"AND THE TIP POT IS YOURS")
		_play(_drum,CYMBAL,0.35)

## Nothing left to sweep: bring the next section forward by whole beats.
func _skip_ahead() -> void:
	var next := 0
	while next < parts.size() and parts[next].landed:
		if not parts[next].done:
			return
		next += 1
	if next == 0 or next == parts.size() or parts[next].fired:
		return
	var beats := floori((Recipe.start(figure,next)-_clock)/BEAT)-SOON
	if beats > 0:
		host.deliveries.clock += beats*BEAT
		_clock += beats*BEAT

func finish(_wave: int) -> void:
	_sort_cells(1 << 30)
	_batch = null
	if _rain:
		_rain.queue_free()
		_rain = null
		_rain_mat = null
	for part in parts:
		part.landed = true
	for cannon in cannons:
		cannon.rest()
	_board_left = 2.0

## One short line for the goal, or nothing to leave it to the hall.
func goal() -> String:
	var field = host.field
	var playing: bool = host.deliveries and host.deliveries.active()
	if playing and _clock < 0.0:
		return "Watch the stage: new confetti is coming"
	var done := _done()
	if done < parts.size():
		var prize := "$%s tip pot" % _money(pot) if pot else "fill the tip pot"
		return "Clear the lit floor %d/%d: %s" % [done,parts.size(),prize]
	# The hall's own lines come first: the light show, then the games.
	# The encore takes over when the floor is nearly clean enough for it.
	if field.released < field.waves and field.floor_left() < field.total*(field.recipe.trigger(field.released)+0.15) \
			and (not host.arena_show or host.arena_show.discovered):
		return "Clean the floor: "+("an encore" if field.released == 0 else "the big encore")
	return ""

## The lit section to sweep now, when the player is not already there.
func waypoint() -> Vector2:
	if parts.is_empty():
		return Vector2.INF
	var newest: bool = host.deliveries and host.deliveries.active()
	if _clock < 0.0 and newest:
		return STAGE # The goal says to watch it.
	var here := Vector2(host.eye.global_position.x,host.eye.global_position.z)
	var best := Vector2.INF
	# During the show only the last eligible section wins. Afterwards keep
	# landing order so equally near sections still favour the first one.
	for step in parts.size():
		var i: int = parts.size()-1-step if newest else step
		var part := parts[i]
		if part.done or part.fired == 0 and not part.landed:
			continue
		var path := part.outline
		var near := Vector2.INF
		for p in path:
			if p.distance_squared_to(here) < near.distance_squared_to(here):
				near = p
		if Recipe.FIGURES[figure][i][0] not in [Recipe.Kind.RING,Recipe.Kind.HALF] and Geometry2D.is_point_in_polygon(here,path):
			near = here
		if newest or near.distance_squared_to(here) < best.distance_squared_to(here):
			best = near
			if newest:
				break
	return best if best.is_finite() and best.distance_to(here) > 3.0 else Vector2.INF

func _done() -> int:
	var n := 0
	for part in parts:
		n += int(part.done)
	return n

func _process(delta: float) -> void:
	if host and _crowd.playing:
		_crowd.stream_paused = not host.playing
		_crowd.volume_linear = _gain()*0.62
	if not host or not host.playing or (host.arcade and host.arcade.active()):
		return
	for cannon in cannons:
		cannon.tick(delta)
	tip_pot.tick(delta)
	if host.deliveries and not host.deliveries.active():
		host.field.recipe.prepare(host.field,80)
	if _board_left > 0.0 and is_finite(_board_left):
		_board_left -= delta
		if _board_left <= 0.0:
			_what_is_left()
	_watch(delta)
	if _swept and not _bow and host.field.live_count == 0:
		_take_a_bow()

## Until the figure is clean the sign keeps saying what to do.
func _what_is_left() -> void:
	if _done() < parts.size():
		_board("CLEAN THE LIGHT",Color("70faff"),"%d OF %d CLEAN" % [_done(),parts.size()])
		_board_left = INF
	elif host.arena_show:
		host.arena_show.release()

# ---- the parts of the figure ----

func _part(wave: int, index: int) -> Part:
	var part := Part.new()
	var ink := ShaderMaterial.new()
	ink.shader = LIGHT
	ink.set_shader_parameter(&"tint",HUES[index%HUES.size()])
	ink.set_shader_parameter(&"gain",0.0)
	ink.set_shader_parameter(&"reveal",0.0)
	ink.set_shader_parameter(&"one_way",Recipe.FIGURES[wave][index][0] == Recipe.Kind.HALF)
	part.ink = ink
	part.volley = _volley(wave,index)
	part.outline = Recipe.outline(wave,index)
	var veil := MeshInstance3D.new()
	veil.mesh = _curtain(part.outline)
	veil.material_override = ink
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.hide()
	add_child(veil)
	part.veil = veil
	return part

static func _curtain(path: PackedVector2Array) -> ArrayMesh:
	var length := 0.0
	for i in range(1,path.size()):
		length += path[i-1].distance_to(path[i])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var run := 0.0
	for i in range(1,path.size()):
		var a := path[i-1]
		var b := path[i]
		var u := run/length
		run += a.distance_to(b)
		var v := run/length
		for corner: Array in [[a,0.0,u],[b,0.0,v],[b,1.0,v],[a,0.0,u],[b,1.0,v],[a,1.0,u]]:
			tool.set_uv(Vector2(corner[2],corner[1]))
			tool.add_vertex(Vector3(corner[0].x,corner[1]*CURTAIN,corner[0].y))
	return tool.commit()

func _shine(part: Part) -> void:
	part.veil.visible = part.glow > 0.001
	part.ink.set_shader_parameter(&"gain",minf(1.0,part.glow))

func _close() -> void:
	# A pot nobody finished still belongs to the player.
	if pot:
		_pay_out()
	for part in parts:
		part.veil.queue_free()
	parts.clear()
	figure = -1

# The columns of this encore wait in landing order. Deal them out to their
# parts over a few frames of the countdown.
func _sort_cells(count: int) -> void:
	var field = host.field
	var order: PackedInt32Array = field._landing
	var stop := mini(order.size(),_sorted+count)
	while _sorted < stop:
		_give(order[_sorted])
		_sorted += 1

func _give(c: int) -> void:
	var field = host.field
	var part := parts[Recipe.section(figure,field.centers[c])]
	part.cells.append(c)
	part.limit += int((field.first[c+1]-field.first[c])*Recipe.FIGURE_SHARE*LEFT)+1

## After loading a save: light what is still to be swept.
func _restore(wave: int) -> void:
	var field = host.field
	figure = wave
	for i in Recipe.FIGURES[wave].size():
		parts.append(_part(wave,i))
	for c in field.cell_count:
		if field.first[c+1] > field.first[c] and field.recipe.share(wave,field.centers[c]) > 0.0:
			_give(c)
	for part in parts:
		part.landed = true
		part.done = _left(part) <= part.limit
		part.glow = 0.0 if part.done else REST
		part.ink.set_shader_parameter(&"reveal",1.0)
		_shine(part)
	# The save does not hold the pot. Count every clean section as in time, so
	# that nobody loses by a pause. A figure that is all clean has been paid.
	if _done() < parts.size():
		_board_left = 0.1
		pot = _done()*_tip()*2
		tip_pot.restore(_done()/float(parts.size()),"$"+_money(pot))

func _left(part: Part) -> int:
	var field = host.field
	var n := 0
	for c in part.cells:
		n += field.remaining[c]
	return n

func _watch(delta: float) -> void:
	for part in parts:
		if part.fading > 0.0:
			# One bright rise when it is clean, then it is gone.
			part.fading = maxf(0.0,part.fading-delta/0.9)
			part.glow = smoothstep(0.0,0.6,part.fading)
			part.ink.set_shader_parameter(&"rise",1.0-part.fading*part.fading)
			_shine(part)
		elif part.landed and not part.done and part.glow > REST:
			part.glow = maxf(REST,part.glow-delta*0.4)
			_shine(part)
	_poll -= delta
	# A tip never mixes with the money of a sale.
	if _poll > 0.0 or parts.is_empty() or host._unloading():
		return
	_poll = 0.06
	for i in parts.size():
		_turn = (_turn+1)%parts.size()
		if parts[_turn].landed and not parts[_turn].done:
			break
	var part := parts[_turn]
	if part.landed and not part.done and _left(part) <= part.limit:
		_pay(part)

func _tip() -> int:
	return host.journey.kit.sale_units(TIP[figure])/host.journey.kit.DOLLAR if host.journey else TIP[figure]/1000

static func _money(amount: int) -> String:
	var words := ThemeKit.short_count(amount)
	return words.replace(".00M","M").replace(".0k","k")

func _pay(part: Part) -> void:
	part.done = true
	part.fading = 1.0
	var next := parts.find(part)+1
	var quick: bool = host.deliveries and host.deliveries.active() and _clock < Recipe.start(figure,next)
	var tip := _tip()*(2 if quick else 1)
	pot += tip
	var done := _done()
	tip_pot.add(Recipe.outline(figure,_turn),done/float(parts.size()),"$"+_money(pot))
	host.sound.play_upgrade(1+3*done/parts.size())
	if done == parts.size():
		_board("$%s TIP!" % _money(pot),Color("88ffcf"),"THE POT IS YOURS")
		_board_left = 5.0
		_house_lights()
		_play(_crowd,CROWD,0.62)
		_play(_drum,CYMBAL,0.50)
		host._message("All clear!   ·   The crowd pays $"+_money(pot))
		_pay_out()
	else:
		_board("POT $"+_money(pot),Color("ffdf85"),"%d OF %d CLEAN" % [done,parts.size()])
		if not (host.deliveries and host.deliveries.active()):
			_board_left = 2.0
		host._message(("In time!   ·   Double: $%s for the pot" if quick else "Clear   ·   $%s for the pot") % _money(tip))
	host.hud_key = ""
	host._update_hud()

func _pay_out() -> void:
	host.tour.cash += pot
	tips += pot
	pot = 0
	tip_pot.pay()
	host.dirty = true

# ---- cannons, paper and sound ----

## The shots that bring one section: beat, cannon and barrel.
func _volley(wave: int, index: int) -> Array[Vector3i]:
	var kind: int = Recipe.FIGURES[wave][index][0]
	if kind == Recipe.Kind.WEST or kind == Recipe.Kind.EAST:
		var near := int(kind == Recipe.Kind.EAST)
		return [Vector3i(0,near,0),Vector3i(2,near,1)]
	if kind == Recipe.Kind.HALF:
		var side: int = Recipe.FIGURES[wave][index][1]%2
		return [Vector3i(0,side,0),Vector3i(2,side,1)]
	if wave == 0 and kind == Recipe.Kind.BACK:
		return [Vector3i(0,0,0),Vector3i(2,1,1)]
	return [Vector3i(0,0,0),Vector3i(0,1,1),Vector3i(2,0,1),Vector3i(2,1,0)]

func _target(index: int, cannon: int) -> Vector3:
	var p := Recipe.middle_of(figure,index)
	if Recipe.FIGURES[figure][index][0] == Recipe.Kind.RING:
		p.x += (cannon*2-1)*0.7*Recipe.RINGS[Recipe.FIGURES[figure][index][1]]
	return Vector3(p.x,0,p.y)

## Swing each cannon to the next section it has a part in.
func _aim_ahead(from: int) -> void:
	for i in 2:
		for index in range(from,parts.size()):
			var due := false
			for shot in parts[index].volley:
				due = due or shot.y == i
			if due:
				cannons[i].aim(_target(index,i))
				break

func _load_paper() -> void:
	if _rain:
		_rain.queue_free()
		_rain = null
	_batch = null
	_loaded = 0
	if host.field._landing.is_empty() or DisplayServer.get_name() == "headless":
		return
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_colors = true
	_batch.use_custom_data = true
	_batch.mesh = Paper.piece_mesh(4 if low else 8)
	_batch.instance_count = SCRAPS*parts.size()/(4 if low else (2 if calm else 1))
	_batch.visible_instance_count = 0
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = _batch
	_rain.custom_aabb = AABB(Vector3(-25,-1,-19),Vector3(54,20,30))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = PAPER
	_rain_mat.set_shader_parameter(&"calm",calm)
	_rain_mat.set_shader_parameter(&"clock",-100.0)
	_rain.material_override = _rain_mat
	add_child(_rain)

## Give a few hundred scraps their shot and landing place on each frame.
func _fill_paper(count: int) -> void:
	if not _batch:
		return
	var field = host.field
	var order: PackedInt32Array = field._landing
	var fronts: PackedFloat32Array = field._landing_front
	var stop := mini(_batch.instance_count,_loaded+count)
	while _loaded < stop:
		# Walk evenly through the landing order, so early shots load first.
		var at := mini(order.size()-1,int((_loaded+randf())*order.size()/_batch.instance_count))
		var p: Vector2 = field.centers[order[at]]
		var land := fronts[at]*seconds(figure)
		var index := Recipe.section(figure,p)
		var part := parts[index]
		var late := land-Recipe.start(figure,index)
		var shots: Array[Vector3i] = []
		for shot in part.volley:
			if Recipe.FIGURES[figure][index][0] == Recipe.Kind.RING:
				if shot.y == int(p.x >= 0.0) and shot.x == (0 if late < 2.0*BEAT else 2):
					shots.append(shot)
			elif shot.x == (0 if late < 2.0*BEAT else 2):
				shots.append(shot)
		var from := shots[randi()%shots.size()]
		var leave := Recipe.start(figure,index)+from.x*BEAT-FLIGHT+randf()*0.12
		var mouth := cannons[from.y].mouth(_target(index,from.y),from.z)
		# The first column of the transform carries the landing place.
		var target := Vector3(p.x,field.remaining[order[at]]*field.rise,p.y)
		_batch.set_instance_transform(_loaded,Transform3D(Basis(target,Vector3.UP,Vector3.BACK),mouth))
		_batch.set_instance_color(_loaded,Paper.COLORS[randi()%Paper.COLORS.size()].lightened(0.12))
		_batch.set_instance_custom_data(_loaded,Color(leave,randf(),maxf(0.5,land-leave),0))
		_loaded += 1
	_batch.visible_instance_count = _loaded
	if _loaded == _batch.instance_count:
		_batch = null

func _fire(index: int, guns: Array[Vector2i], first: bool, last: bool) -> void:
	var opening := index == 0 and first
	var closing := index == parts.size()-1 and last
	for gun in guns:
		cannons[gun.x].fire(gun.y)
		_say(_shot[gun.x],BLAST,0.80 if opening or closing else 0.52,0.92 if closing else 1.0+0.03*(index%3))
	_play(_drum,CYMBAL if opening or closing else KICK,0.50)
	if opening and figure == 0 and host._audio:
		host._audio.on_first_encore(host.tour)
	if first:
		_fall.pitch_scale = 0.9+0.07*(index%4)
		_play(_fall,RAIN,0.70)
		if index == parts.size()-1:
			_board("LAST SHOT!",Color("ff9ac2"),"CLEAN THE LIGHT")
		else:
			_board("CLEAN THE LIGHT",HUES[index%HUES.size()],"DROP %d OF %d" % [index+1,parts.size()])
		if not low and not calm and host.view:
			var at := Recipe.middle_of(figure,index)
			var ring: bool = Recipe.FIGURES[figure][index][0] == Recipe.Kind.RING
			host.encore.shockwave(Vector3(at.x,0.05,at.y),host.view.ground_material,
				float(Recipe.RINGS[Recipe.FIGURES[figure][index][1]])+1.4 if ring else 5.0)
	if last:
		_aim_ahead(index+1)

func _board(words: String, tint: Color, meaning := "") -> void:
	if host.arena_show:
		host.arena_show.announce(words,tint,meaning)

func _house_lights() -> void:
	if host.arena_show:
		host.arena_show.encore()

func _gain() -> float:
	return host.volume*(0.45 if host._audio and host._audio.speaking() else 1.0)

func _play(player: AudioStreamPlayer, stream: AudioStream, gain: float) -> void:
	if _gain() <= 0.0001:
		return
	player.stream = stream
	player.volume_linear = _gain()*gain
	player.play()

func _say(player: AudioStreamPlayer3D, stream: AudioStream, gain: float, pitch: float) -> void:
	if _gain() <= 0.0001:
		return
	player.stream = stream
	player.pitch_scale = pitch
	player.volume_linear = _gain()*gain
	# Skip the Rift gun's 120 ms of intake. The pressure break is the shot.
	player.play(0.115)

## The floor is clean: the lights run once more and the sign says so.
func _take_a_bow() -> void:
	_bow = true
	_board("BRAVO!",Color("ffdf85"))
	_board_left = 0.0
	_play(_crowd,CROWD,0.62)
	_play(_drum,CYMBAL,0.50)
	_house_lights()
	for cannon in cannons:
		cannon.charge = 1.0
		cannon.aim(Vector3(cannon.position.x,40,0))
