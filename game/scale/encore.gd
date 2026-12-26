extends Node
## Low-frequency room beds, tool accents and accent sweeps for the touring rig.
# In tour order. Load only the current hall, alongside its other assets.
const BEDS := [
	"ballroom.wav", "glasshouse.wav", "harbour.wav", "stands.wav", "clock.wav",
	"polar.wav", "foundry.ogg", "tank.wav", "platform.wav",
]
const HITS := [
	preload("res://assets/audio/encore/ratchet.ogg"),
	preload("res://assets/audio/encore/shockwave.ogg"),
	preload("res://assets/audio/encore/rebuild.ogg")
]
## The recordings differ in loudness. These bring the rooms level.
const TRIMS := {1: 1.6, 3: 1.45, 6: 0.68}
const CARRIAGE := "res://assets/audio/encore/carriage.wav"
var ambience := AudioStreamPlayer.new()
var hardware := AudioStreamPlayer.new()
var spots: Array[SpotLight3D] = []
var original: Array[Transform3D] = []
var clock := 0.0
var level := 0.0
var gain := 0.0
var stage := 0
var flash := 0.0
var shafts: Array[ShaderMaterial] = []
var suction := Vector4.ZERO
var light_hold := 0.0
var success := -1.0
var smooth_target := Vector3.ZERO
var live_floor: ShaderMaterial
var paving: Array[ShaderMaterial] = []
var hill: ShaderMaterial
var origin := Vector3.ZERO
var radius := 0.0
var elapsed := 1.0

func _ready() -> void:
	add_child(ambience)
	add_child(hardware)
	ambience.bus = &"Ambience"
	hardware.bus = &"World"

func load_hall(room: Node3D, index: int, volume: float, low: bool) -> void:
	stage = index
	level = volume
	clock = 0
	flash = 0
	gain = 0
	ambience.stop()
	ambience.stream = load("res://assets/audio/encore/" + BEDS[index])
	shafts.clear()
	suction = Vector4.ZERO
	light_hold = 0.0
	success = -1.0
	live_floor = null
	spots.clear()
	original.clear()
	paving.clear()
	hill = null
	elapsed = 1.0
	for part in room.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:
			continue
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i) as ShaderMaterial
			if mat and mat.shader == preload("res://game/scale/deck.gdshader"):
				paving.append(mat)
	for light in room.get_children():
		if light is SpotLight3D and not low:
			spots.append(light)
			original.append(light.transform)
			_attach_shaft(light)
	_move_lights()

func _attach_shaft(spot: SpotLight3D) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = 2.85
	mesh.height = 10.0
	mesh.radial_segments = 32
	mesh.rings = 0
	mesh.cap_top = false
	mesh.cap_bottom = false
	var fog := MeshInstance3D.new()
	fog.name = "LightShaft"
	fog.mesh = mesh
	fog.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/scale/shaft.gdshader")
	mat.set_shader_parameter("hue",spot.light_color)
	shafts.append(mat)
	fog.material_override = mat
	fog.rotation.x = PI*0.5
	fog.position.z = -5.0
	spot.add_child(fog)

func pickup(point: Vector3, floor_mat: ShaderMaterial, flow: int, complete: bool) -> void:
	if complete:
		success = 0.0
	if spots.is_empty():
		return
	live_floor = floor_mat
	if suction.w <= 0.0 or smooth_target.distance_squared_to(point)>6.25:
		smooth_target = point
	else:
		smooth_target = smooth_target.lerp(point,0.62)
	suction = Vector4(smooth_target.x,smooth_target.y,smooth_target.z,0.58+0.0175*flow)
	light_hold = 0.12

func _work_light(delta: float) -> void:
	var was_active := success >= 0.0
	if was_active:
		success += delta
		if success > 2.6:
			success = -1.0
	if not live_floor or (suction.w <= 0.0 and not was_active):
		return
	# Hold past the 100 ms collection interval, then gently fade on release.
	light_hold = maxf(0.0,light_hold-delta)
	if light_hold <= 0.0:
		suction.w = maxf(0.0,suction.w-delta*2.8)
	for mat in paving + [live_floor]:
		mat.set_shader_parameter("intake",suction)
		mat.set_shader_parameter("last_clear",success if success<2.55 else -1.0)

## The next tick brings the new bed in from silence.
func board(inside: bool) -> void:
	ambience.stop()
	gain = 0.0
	ambience.stream = load(CARRIAGE if inside else "res://assets/audio/encore/" + BEDS[stage])

# Settings can change mid-contract. Retain lighting and pickup state.
func _bed_volume() -> float:
	return gain * level

func set_level(volume: float) -> void:
	level = clampf(volume,0.0,1.0)
	if level <= 0.0001:
		ambience.stop()
		hardware.stop()
		return
	if ambience.playing:
		ambience.volume_linear = _bed_volume()
	if hardware.playing:
		hardware.volume_linear = level*0.54

func hit(which: int) -> void:
	if level > 0.0001:
		hardware.stream = HITS[which]
		hardware.volume_db = linear_to_db(level*0.54)
		hardware.play()
	flash = 1.0

func _move_lights() -> void:
	for i in spots.size():
		var side := signf(original[i].origin.x)
		var angle := clock*(0.47 if stage==3 else 0.19) + i*1.8
		var target := Vector3(side*(6.8+2.5*sin(angle)),0.7,-7.7+2.1*cos(angle))
		if stage < 3:
			# Keep the north display lit instead of drifting behind the pile.
			target = Vector3(side*(3.71+0.48*sin(angle)),1.65,-10.35+0.44*cos(angle))
		elif stage == 7:
			target = Vector3(side*(2.2+1.5*sin(angle)),0.6,-2.2+2.0*cos(angle))
		var flourish := sin(PI*success/2.6) if success>0 else 0.0
		target.x -= side*10.0*flourish
		target.z += 5.0*flourish
		shafts[i].set_shader_parameter("strength",(0.31 if stage<3 else 0.52)+0.24*flourish+0.11*flash)
		spots[i].look_at(target)
		spots[i].light_energy = (3.8+1.1*cos(angle*1.7)+flash*1.7)
		spots[i].spot_range = 13.0

func shockwave(point: Vector3, material: ShaderMaterial, size: float) -> void:
	origin = point
	hill = material
	radius = size
	# Delay the outward wave for the 56 ms intake and break in blast.wav.
	elapsed = -0.056*1.9

func _wave(delta: float) -> void:
	if elapsed >= 1.0:
		return
	elapsed = minf(1.0,elapsed+delta*1.9)
	if elapsed < 0.0:
		return
	var t := 1.0-elapsed
	var wave := Vector4(origin.x,origin.y,origin.z,t)
	for mat in paving + [hill]:
		mat.set_shader_parameter("pulse",wave)
		mat.set_shader_parameter("wave_extent",radius*(1.0-t*t))

func tick(delta: float, speaking: bool) -> void:
	_wave(delta)
	_work_light(delta)
	clock += delta
	flash = maxf(0,flash-delta*2.8)
	_move_lights()
	if ambience.stream and level>0.0001:
		# Report the actual room gain before the master slider. Scale the slew
		# with the target so every room keeps the same speech fade time.
		var trim := float(TRIMS.get(stage, 1.0))
		gain = move_toward(gain, (0.20 if speaking else 0.78) * trim, delta * 1.9 * trim)
		ambience.volume_db = linear_to_db(maxf(0.0001,_bed_volume()))
		if not ambience.playing:
			ambience.play()
		ambience.stream_paused = false

func pause() -> void:
	ambience.stream_paused = true
	hardware.stop()
