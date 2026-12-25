extends "res://game/scale/maps/express/ironwork.gd"
## The three counters are visible entrances to the existing service activities.
## Interaction, the actual playfields and all rewards belong to the tour.
const DIORAMA = preload("res://assets/props/rebuild/express_diorama.glb")
const LUGGAGE = preload("res://assets/props/minigames/express_velvet.glb")
const PITCH := 10.3
var _cars: Array[Node3D] = []
var _on_landmark := false
var _railway := Transform3D.IDENTITY
var _engine: MeshInstance3D
var _wagon: MeshInstance3D
var _still := false
const RAIL := Vector3(0,0.922,-0.155)
const RADIUS := Vector3(1.36,0,0.68)

func build(root: Node3D, junction: Vector2, van: Vector2, summit: Vector2, reduced: bool) -> void:
	_still = reduced
	_night_train(root)
	_railway = Transform3D(Basis(Vector3.UP,PI*0.5),Vector3(junction.x,0,junction.y))
	frame = _railway
	_diorama(root)
	bake(root,"ClocktowerJunction")
	_locomotive()
	_engine = bake(root,"ParcelSpecial")
	_tender()
	_wagon = bake(root,"MailVan")
	advance(0)
	frame = Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(van.x,0,van.y))
	_carriage(root)
	bake(root,"VelvetLimited",true)
	frame = Transform3D(Basis(Vector3.UP,PI),Vector3(summit.x,0,summit.y))
	_collector(root)
	bake(root,"SummitRun",true)

func _night_train(root: Node3D) -> void:
	# The common room still clocks the NightTrain pivot one pitch at a time.
	# Replace only its mesh, leaving the pivot and visibility controls intact.
	var pivot: MeshInstance3D
	if root.get_parent():
		pivot = root.get_parent().find_child("NightTrain",true,false) as MeshInstance3D
	_on_landmark = pivot != null
	for i in 5:
		var carrier: Node3D = pivot if pivot else root
		var at := Vector3(0,0.186,0 if pivot else -15)
		_cars.append(mount(carrier,ENGINE if i == 0 else COACH,"MidnightSpecial%d" % i,at))
	var sky := root.get_node("WinterSky") as MeshInstance3D
	(sky.material_override as ShaderMaterial).set_shader_parameter("shimmer",not _still and not low)
	var stone := root.get_node("MidnightTerrazzo") as MeshInstance3D
	if low:
		(stone.material_override as StandardMaterial3D).albedo_color = Color("263755")
	else:
		(stone.get_active_material(0) as ShaderMaterial).set_shader_parameter("stone",Color("263755"))

## The deliveries run the main line themselves. They take the engine and two
## coaches of the endless loop. The rest is not needed any more.
func lend_trains() -> Array[Node3D]:
	var lent: Array[Node3D] = []
	for i in _cars.size():
		if i < 3:
			lent.append(_cars[i])
		else:
			_cars[i].queue_free()
	_cars.clear()
	return lent

func advance(seconds: float) -> void:
	# Recycle individual cars well inside the portals. Cancel the inherited
	# pitch when using absolute time so the locomotive never teleports in view.
	var distance := seconds*3.7
	var phase := fposmod(distance,PITCH) if _on_landmark else 0.0
	for i in _cars.size():
		var x := wrapf(i*PITCH-(0.0 if _still else distance),-2.5*PITCH,2.5*PITCH)
		_cars[i].position.x = x+phase
		_cars[i].visible = absf(x)<18.6
	var time := 1.78 if _still else 1.78+seconds*0.57
	_engine.transform = _train_position(time)
	# Solve for a fixed coupling length. A fixed angle on an ellipse would
	# push the mail van through the cab at the tight ends of the line.
	var near := 0.0
	var far := 0.81
	var head := RADIUS*Vector3(cos(time),0,sin(time))
	for i in 8:
		var span := (near+far)*0.5
		var tail := RADIUS*Vector3(cos(time-span),0,sin(time-span))
		if head.distance_squared_to(tail) < 0.474*0.474:
			near = span
		else:
			far = span
	_wagon.transform = _train_position(time-far)

func _train_position(t: float) -> Transform3D:
	var o := RAIL+RADIUS*Vector3(cos(t),0,sin(t))
	var x := Vector3(-RADIUS.x*sin(t),0,RADIUS.z*cos(t)).normalized()
	return _railway * Transform3D(Basis(x,Vector3.UP,x.cross(Vector3.UP)),o)

func _diorama(root: Node3D) -> void:
	mount(root,DIORAMA,"ClocktowerModel",Vector3.ZERO)
	box(Vector3(0,0.444,1.257),Vector3(2.07,0.271,0.071),BRASS,METAL)
	box(Vector3(0,0.444,1.298),Vector3(2.015,0.221,0.042),PINE)
	signboard(root,"CLOCKTOWER JUNCTION",Vector3(0,0.446,1.326),0.00262)
	# The console's mint focus marker remains on the east face of the table.
	box(Vector3(0,1.012,1.276),Vector3(0.5,0.062,0.03),BRASS,METAL)
	box(Vector3(0,1.012,1.289),Vector3(0.45,0.026,0.012),MINT,GLOW)

func _wheels() -> void:
	box(Vector3(0,0.069,0),Vector3(0.399,0.067,0.179),INK,METAL)
	for x: float in [-0.117,0.117]:
		for z: float in [-0.088,0.088]:
			drum(Vector3(x,0.051,z),0.057,0.035,BRASS,METAL,10,-1.0,Basis(Vector3.RIGHT,PI*0.5))

func _locomotive() -> void:
	_wheels()
	var axle := Basis(Vector3.BACK,PI*0.5)
	drum(Vector3(0.076,0.172,0),0.084,0.216,RUBY,PAINT,12,-1.0,axle)
	drum(Vector3(0.193,0.17,0),0.089,0.028,BRASS,METAL,12,-1.0,axle)
	drum(Vector3(0.217,0.17,0),0.036,0.025,LAMP,GLOW,8,-1.0,axle)
	drum(Vector3(0.117,0.286,0),0.028,0.112,INK,METAL,8,0.051)
	box(Vector3(-0.111,0.197,0),Vector3(0.149,0.217,0.208),WINE)
	box(Vector3(-0.111,0.249,0),Vector3(0.082,0.073,0.215),LAMP,GLOW)
	box(Vector3(-0.111,0.323,0),Vector3(0.194,0.036,0.242),BRASS,METAL)

func _tender() -> void:
	_wheels()
	box(Vector3(0,0.125,0),Vector3(0.302,0.061,0.202),PINE)
	box(Vector3(0,0.222,0),Vector3(0.228,0.138,0.128),Color("ffe2ac"))
	for side: float in [-1.0,1.0]:
		beam(Vector3(0,0.218,0.068),Vector3(side*0.114,0.29,0.068),0.008,0.008,WINE)
	drum(Vector3(0,0.218,0.076),0.026,0.021,RUBY,PAINT,8,-1.0,Basis(Vector3.RIGHT,PI*0.5))

func _carriage(root: Node3D) -> void:
	# An open section of the parked post van. The running train stays on the north track.
	stamp(meshes(KIT)["BaggageVan"])
	signboard(root,"THE VELVET LIMITED",Vector3(0,2.757,1.466),0.00386)
	signboard(root,"SUITCASE 101",Vector3(0,0.783,1.399),0.0021)
	# The case of the game waits in front of the other luggage.
	stamp(meshes(LUGGAGE)["Suitcase101"],Transform3D(Basis.from_scale(Vector3.ONE*0.71),Vector3(0,0.932,1.01)))

func _collector(root: Node3D) -> void:
	# The driver's desk of a Rail Collector, with its wheel toward the player.
	var kit := meshes(KIT)
	stamp(kit["DriverDesk"])
	signboard(root,"SUMMIT RUN",Vector3(0,0.388,0.876),0.004)
	for k: float in [-1.0,1.0]:
		crest(Vector3(k*0.86,0.385,0.872),0.066)
		stamp(kit["StationLantern"],Transform3D(Basis.from_scale(Vector3.ONE*0.86),Vector3(k,1.1,-0.5)),MINT)
	# Start lane framed by green beacons and chevrons.
	for k: float in [-1.0,1.0]:
		line(Vector3(k*1.304,-0.003,1.12),Vector3(k*1.304,-0.003,2.907),0.068,MINT,GLOW)
		for z: float in [1.57,2.08]:
			line(Vector3(0,-0.003,z-0.214),Vector3(k*0.403,-0.003,z),0.09,LAMP,GLOW)
	line(Vector3(-1.304,-0.003,2.907),Vector3(1.304,-0.003,2.907),0.068,MINT,GLOW)
