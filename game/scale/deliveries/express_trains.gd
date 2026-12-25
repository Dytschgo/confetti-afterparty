extends Node3D
## The rolling stock of the Midnight Express. Every train keeps to one track,
## outside the walking floor, and is hidden once it is inside a tunnel.
## Distances along a track are metres past the stopping mark: negative while
## coming in, positive while leaving. The hall's own trains are borrowed.
const FREIGHT = preload("res://assets/props/rebuild/express_freight.glb")
const ENGINE = preload("res://assets/props/rebuild/express_locomotive.glb")
const COACH = preload("res://assets/props/rebuild/express_pullman.glb")
const SPILL = preload("res://game/scale/deliveries/express_spill.gdshader")
const WAGON_PITCH := 5.05
const COUPLED := 7.6
const COACH_PITCH := 10.3
const PAPER := [Color("ecd491"),Color("e58fb0"),Color("86bfd8"),Color("96cf9f"),Color("b39be0"),Color("efb06b")]
const LAMP := Vector3(-5.05,2.47,0)

class Train extends Node3D:
	var cars: Array[Node3D] = []
	var offsets: Array[float] = []
	var wagons: Array = []
	var heading := -1.0      # travel along local X
	var stop := 0.0
	var low_x := -18.6       # tunnel mouths, for the centre of a car
	var high_x := 18.6
	var size := 1.0
	var at := 0.0
	var speed := 0.0
	var halo: MeshInstance3D
	var lamp: OmniLight3D
	var _from := 0.0
	var _to := 0.0
	var _time := 0.0
	var _length := 0.0
	var _braking := false
	var steady := false

	func couple(car: Node3D, offset: float) -> void:
		cars.append(car)
		offsets.append(offset)

	func put(distance: float) -> void:
		_length = 0.0
		speed = 0.0
		_place(distance)

	# Constant braking into the platform, constant pull out of it.
	func roll(from: float, to: float, seconds: float, braking: bool) -> void:
		_from = from
		_to = to
		_time = 0.0
		_length = seconds
		_braking = braking
		steady = false
		_place(from)

	func braking() -> bool:
		return _braking

	func moving() -> bool:
		return _length > 0.0

	func tick(delta: float) -> bool:
		if _length <= 0.0:
			return false
		_time = minf(_time+delta,_length)
		var u := _time/_length
		var eased := 1.0-(1.0-u)*(1.0-u) if _braking else u*u
		speed = absf(_to-_from)/_length*(1.0 if steady else 2.0*((1.0-u) if _braking else u))
		if steady:
			eased = u
		_place(lerpf(_from,_to,eased))
		if _time >= _length:
			_length = 0.0
			speed = 0.0
			return true
		return false

	func engine_x() -> float:
		return stop+heading*at

	func _place(distance: float) -> void:
		at = distance
		for i in cars.size():
			var x := engine_x()-heading*offsets[i]*size
			cars[i].position.x = x
			cars[i].visible = visible and x > low_x and x < high_x

var low := false
var calm := false
var north: Train
var freight: Train
var goods: Train               # on the west side track, with two wagons
var stock: Array[Train] = []    # west, east, the coaches standing there first
var _lure: Node3D               # the light over the wagon the player opens next
var _map: Node3D
var _scraps: MultiMesh
var _glow: Material

func setup(map: Node3D, simple: bool, quiet: bool) -> void:
	low = simple
	calm = quiet
	_map = map
	_glow = _halo_material()
	_scraps = _paper(700 if low else (1100 if calm else 3000))
	var borrowed: Array = map.lend_trains()
	north = _train(Transform3D(Basis.IDENTITY,Vector3(0,0.186,-15)),-1.0,-8.8,1.0,Vector2(-18.6,18.6))
	for i in 3:
		borrowed[i].reparent(north,false)
		borrowed[i].transform = Transform3D.IDENTITY
		north.couple(borrowed[i],i*COACH_PITCH)
	_light(north)
	freight = _train(north.transform,-1.0,-12.6,1.0,Vector2(-18.6,18.6))
	freight.couple(_mount(freight,ENGINE),0.0)
	for i in 4:
		_wagon(freight,COUPLED+i*WAGON_PITCH,18.0)
	_light(freight)
	for east in [false,true]:
		var frame: Transform3D = map.siding(east)
		var ahead := 1.0 if east else -1.0
		# The deck ends at a buffer stop in the south, the tunnel is north.
		var mouth := Vector2(-9.6,99) if east else Vector2(-99,10.5)
		var standing := _train(frame,ahead,ahead*3.914,0.76,mouth)
		var words := "Velvet" if east else "Junction"
		for part in ["Engine","Pullman"]:
			var car: Node3D = map.find_child(words+part,true,false)
			car.reparent(standing,false)
			car.transform = Transform3D(Basis.from_euler(Vector3(0,PI if east and part == "Engine" else 0.0,0)).scaled(Vector3.ONE*0.76),Vector3.ZERO)
			standing.couple(car,0.0 if part == "Engine" else COACH_PITCH)
		stock.append(standing)
		standing.put(0.0)
		if east:
			continue
		goods = _train(frame,ahead,ahead*3.8,0.76,mouth)
		goods.couple(_mount(goods,ENGINE),0.0)
		for i in 2:
			_wagon(goods,COUPLED+i*WAGON_PITCH,22.0)
		_light(goods)
	for train: Train in [north,freight,goods]:
		hide_train(train)
	_lure = _beacon()
	freight.add_child(_lure)

# A green arrow over the door, in its own glow.
func _beacon() -> Node3D:
	var root := Node3D.new()
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*4.4
	glow.mesh = quad
	var green: StandardMaterial3D = _glow.duplicate()
	green.albedo_color = Color("5cffb4")
	glow.material_override = green
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(glow)
	var arrow := MeshInstance3D.new()
	var wedge := PrismMesh.new()
	wedge.size = Vector3(1.05,0.72,0.16)
	arrow.mesh = wedge
	arrow.rotation.z = PI
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = Color("7dffc6")
	arrow.material_override = lit
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(arrow)
	root.visible = false
	return root

## Light wagon index as the next one to open. pull 0 to 1 rattles its doors.
func lure(index: int, seconds: float, pull := 0.0, near := false) -> void:
	_lure.visible = index >= 0
	if index < 0:
		return
	var w: Dictionary = freight.wagons[index]
	_lure.position = Vector3(freight.engine_x()+freight.offsets[index+1],(1.75 if near else 4.15)+(0.0 if calm else 0.13*sin(seconds*3.4)),1.75)
	# Close up it sits where the two doors meet, below the plates on the screen.
	_lure.scale = Vector3.ONE*(0.42 if near else 1.0)
	var gap := 0.10*pull+(0.0 if calm else 0.03*pull*sin(seconds*46.0))
	w.left.position.x = w.rest[0]-gap
	w.right.position.x = w.rest[1]+gap

func hide_train(train: Train) -> void:
	train.visible = false
	train.put(train.at)

func show_train(train: Train, at := 0.0) -> void:
	train.visible = true
	train.put(at)

func _train(frame: Transform3D, heading: float, stop: float, size: float, mouth: Vector2) -> Train:
	var train := Train.new()
	train.transform = frame
	train.heading = heading
	train.stop = stop
	train.size = size
	train.low_x = mouth.x
	train.high_x = mouth.y
	add_child(train)
	return train

func _mount(train: Train, art: PackedScene, turn := 0.0) -> Node3D:
	var car := art.instantiate() as Node3D
	car.transform = Transform3D(Basis.from_euler(Vector3(0,turn,0)).scaled(Vector3.ONE*train.size),Vector3.ZERO)
	_unshaded(car)
	train.add_child(car)
	return car

static func _unshaded(car: Node) -> void:
	for part in car.find_children("*","MeshInstance3D",true,false)+[car]:
		if part is GeometryInstance3D:
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _wagon(train: Train, offset: float, reach: float) -> void:
	var car := _mount(train,FREIGHT)
	for extra in ["Signal","Stop","Clear"]:
		car.find_child(extra,true,false).free()
	train.couple(car,offset)
	var paper := MultiMeshInstance3D.new()
	paper.multimesh = _scraps
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper.custom_aabb = AABB(Vector3(-6,-3,-1),Vector3(12,9,32))
	var flow := ShaderMaterial.new()
	flow.shader = SPILL
	flow.set_shader_parameter("far_throw",reach/train.size)
	flow.set_shader_parameter("near_throw",4.4 if train.size == 1.0 else 6.4)
	flow.set_shader_parameter("ground",0.3 if train.size == 1.0 else -2.2)
	paper.material_override = flow
	paper.visible = false
	car.add_child(paper)
	var left: Node3D = car.find_child("DoorLeft",true,false)
	var right: Node3D = car.find_child("DoorRight",true,false)
	train.wagons.append({"left":left,"right":right,"rest":[left.position.x,right.position.x],
		"chute":car.find_child("Chute",true,false),"load":car.find_child("Load",true,false),"paper":paper,"flow":flow})

## seconds since this wagon's doors began to open, pouring for so long.
func unload(train: Train, index: int, seconds: float, pouring: float) -> void:
	var w: Dictionary = train.wagons[index]
	var open := smoothstep(0.0,0.7,seconds)*(1.0-smoothstep(pouring+1.4,pouring+2.2,seconds))
	w.left.position.x = w.rest[0]-1.12*open
	w.right.position.x = w.rest[1]+1.12*open
	w.chute.rotation.x = 1.95*smoothstep(0.35,0.9,seconds)*(1.0-smoothstep(pouring+0.9,pouring+1.4,seconds))
	var left := 1.0-0.97*smoothstep(0.5,pouring+0.4,seconds)
	w.load.scale.y = left
	w.load.visible = left > 0.04
	var flowing := seconds > 0.5 and seconds < pouring+3.2
	w.paper.visible = flowing
	if flowing:
		w.flow.set_shader_parameter("clock",seconds-0.5)
		w.flow.set_shader_parameter("close",pouring)

func full(train: Train) -> void:
	for i in train.wagons.size():
		unload(train,i,0.0,1.0)

func empty(train: Train) -> void:
	for i in train.wagons.size():
		unload(train,i,99.0,1.0)

func _paper(count: int) -> MultiMesh:
	var scrap := QuadMesh.new()
	scrap.size = Vector2(0.115,0.075)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = scrap
	many.instance_count = count
	var chance := RandomNumberGenerator.new()
	chance.seed = 2359
	for i in count:
		many.set_instance_transform(i,Transform3D.IDENTITY)
		many.set_instance_color(i,PAPER[i%PAPER.size()])
		many.set_instance_custom_data(i,Color(chance.randf(),chance.randf_range(-1,1),pow(chance.randf(),1.25),chance.randf()))
	return many

# A soft headlamp glow that reads from every side of the hall.
func _halo_material() -> Material:
	var fade := Gradient.new()
	fade.set_color(0,Color(1,0.93,0.74,0.95))
	fade.set_color(1,Color(1,0.72,0.3,0))
	fade.add_point(0.16,Color(1,0.86,0.55,0.62))
	fade.add_point(0.45,Color(1,0.76,0.36,0.14))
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
	return m

func _light(train: Train) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*3.4
	train.halo = MeshInstance3D.new()
	train.halo.mesh = quad
	train.halo.material_override = _glow
	train.halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	train.halo.visible = false
	train.add_child(train.halo)
	if not low:
		train.lamp = OmniLight3D.new()
		train.lamp.light_color = Color("ffd590")
		train.lamp.omni_range = 9.0
		train.lamp.omni_attenuation = 1.2
		train.lamp.light_energy = 0.0
		train.lamp.visible = false
		train.add_child(train.lamp)

## strength 0 to 1. While the engine is still in the tunnel the light shows
## at the mouth first and grows.
func shine(train: Train, strength: float) -> void:
	var lit := strength > 0.01
	train.halo.visible = lit
	if train.lamp:
		train.lamp.visible = lit
	if not lit:
		return
	var nose := train.engine_x()+train.heading*5.2*train.size
	var mouth := -train.heading*(12.85 if train.size == 1.0 else 8.6)
	var x := minf(nose,mouth) if train.heading < 0.0 else maxf(nose,mouth)
	# Inside the far tunnel there is nothing left to see.
	if absf(x) > 13.0 and signf(x) == train.heading:
		train.halo.visible = false
	train.halo.position = Vector3(x,LAMP.y*train.size,0.0)
	train.halo.scale = Vector3.ONE*(0.35+0.65*strength)
	if train.lamp:
		train.lamp.position = Vector3(x+train.heading*1.4,2.6*train.size,1.2)
		train.lamp.light_energy = 3.4*strength
