extends Node3D
## Tidal Observatory, in local XZ metres. The pressure hull, both open
## reef wells and the central tank own the actual walk and sweep edges.
## The shared room supplies doors, service, booth clusters and marine life.
const Surface = preload("res://game/campaign/room_surface.gd")
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")
const Interior = preload("res://game/scale/maps/tidal/interior.gd")
const Aquarium = preload("res://game/scale/maps/tidal/aquarium.gd")
const Wreck = preload("res://game/scale/maps/tidal/wreck.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const SKY = preload("res://game/scale/horizon.gdshader")
const BED = preload("res://game/scale/encore_landmark.gdshader")
# Blender sculpt: a lacquered shell-and-coral curio vitrine with a spotlit
# bathyscaphe diorama and pearl sconces, seated on the west window sills.
const CURIO = preload("res://assets/props/rebuild/tidal_curio_gallery.glb")
const RIM = preload("res://game/scale/maps/tidal/whale_rim.gdshader")
# Blender sculpt: the curved Art-Deco brass mezzanine around the rear arc
# of the jellyfish tank (deck soffit 4.0 m, every part >= 3.4 m), its twin
# sweeping stairs up to the north gallery and two pearl-shell chandeliers.
const MEZZANINE = preload("res://assets/props/rebuild/tidal_mezzanine_bridge.glb")
const WHALE_SCALE := 1.07
const HUB := Vector2(0.0,-1.30)
const RADIUS := 1.87
const WHALE := Vector2(-12.53,-1.85)
const PEARL := Vector2(0.0,0.73)
const SONAR := Vector2(12.53,0.70)
const FRONT := -10.0
const BACK := 10.0
const UP := Vector3.UP
var _tank: Aquarium
var _ship: Wreck
var _reef: Node3D
var _rims: Array[ShaderMaterial] = []

static func shape(area: Surface) -> void:
	# The broad windows stay inside the near fish circuits. A pinched
	# north end frames the onward door. The three straight south aprons
	# keep the original station and both return landings on solid paving.
	area.floor_bounds = Rect2(-12.95,-10.90,25.90,21.80)
	area.outline = PackedVector2Array([
		Vector2(-2.32,FRONT),Vector2(2.32,FRONT),
		Vector2(3.86,-9.10),Vector2(6.60,-9.62),Vector2(8.06,-9.32),
		Vector2(9.65,-8.10),Vector2(11.85,-7.55),Vector2(12.64,-6.82),
		Vector2(12.74,-4.30),Vector2(12.95,-2.75),Vector2(12.95,2.75),
		Vector2(12.74,3.34),Vector2(12.66,6.15),Vector2(11.85,7.33),
		Vector2(10.43,8.78),Vector2(9.77,BACK),Vector2(5.24,BACK),
		Vector2(4.35,10.74),Vector2(2.24,10.74),Vector2(1.65,BACK),
		Vector2(-1.65,BACK),Vector2(-2.24,10.74),Vector2(-4.35,10.74),
		Vector2(-5.24,BACK),Vector2(-9.77,BACK),Vector2(-10.35,8.82),
		Vector2(-11.73,7.47),Vector2(-12.70,6.10),Vector2(-12.74,3.28),
		Vector2(-12.95,2.65),Vector2(-12.95,-3.22),Vector2(-12.73,-4.50),
		Vector2(-12.72,-6.85),Vector2(-11.82,-7.79),Vector2(-9.75,-8.38),
		Vector2(-8.50,-10.20),Vector2(-6.48,-10.86),Vector2(-4.89,-10.58)])
	var cylinder := PackedVector2Array()
	for i in 20:
		cylinder.append(HUB+Vector2.from_angle(TAU*i/20.0)*RADIUS)
	area.islands.append(cylinder)
	# Two offset crescents split each promenade into a window walk and
	# an inner return. Keep the guest key at (-4.8,-2.4) on the west bank.
	area.islands.append(PackedVector2Array([
		Vector2(-7.34,-3.60),Vector2(-7.86,-2.24),Vector2(-7.54,-0.43),
		Vector2(-6.58,1.47),Vector2(-5.00,2.61),Vector2(-3.56,2.86),
		Vector2(-3.24,2.40),Vector2(-4.81,1.43),Vector2(-6.39,-0.36),
		Vector2(-6.82,-2.02),Vector2(-6.94,-3.47)]))
	area.islands.append(PackedVector2Array([
		Vector2(7.64,3.64),Vector2(8.05,2.02),Vector2(7.79,-0.15),
		Vector2(6.75,-2.48),Vector2(5.28,-4.18),Vector2(3.72,-4.78),
		Vector2(3.18,-4.30),Vector2(4.72,-2.97),Vector2(6.10,-1.08),
		Vector2(6.95,1.10),Vector2(7.18,3.47)]))
	# The widened pane leaves a slim strip behind each upholstered back.
	# Seat a brass sill in it so the ragged edge never hides paper there.
	for side: int in [-1,1]:
		for z: float in [-5.60,4.60]:
			area.add_box(Vector2(side*12.42,z),Vector2(0.58,2.52),0.75,0.19)
	area.add_box(WHALE,Vector2(0.77,1.20),2.04,0.19)
	area.add_box(PEARL,Vector2(1.96,0.74),1.76,0.19)
	area.add_box(SONAR,Vector2(0.77,1.88),1.66,0.19)

static func landmarks() -> Dictionary:
	return {
		"site_0":Vector2(-11.0,WHALE.y), "site_1":Vector2(0,2.40), "site_2":Vector2(11.0,SONAR.y),
		"Whale window":Vector2(-11.4,0.95), "Liner window":Vector2(11.32,-1.76),
		"Northwest fanlight":Vector2(-6.48,-9.70), "Stern lounge":Vector2(3.28,9.90),
		"West spiral":Vector2(-3.76,-1.12), "East spiral":Vector2(4.18,0.60),
		"North crossing":Vector2(0.0,-5.76), "Shell mosaic":Vector2(0.0,4.95),
		"Whale return":Vector2(-9.28,-0.94), "Wreck return":Vector2(9.72,1.08)}

static func targets() -> Array[Vector3]:
	return [Vector3(WHALE.x,1.45,WHALE.y),Vector3(PEARL.x,1.25,PEARL.y),Vector3(SONAR.x,1.25,SONAR.y)]

func build(low: bool, reduced: bool) -> void:
	name = "TidalObservatory"
	var area := Surface.new()
	shape(area)
	_ocean(low or reduced)
	_paving(area,low,reduced)
	var palace := Interior.new()
	palace.assemble(self,area,low,targets(),HUB,RADIUS)
	_tank = Aquarium.new()
	add_child(_tank)
	_tank.setup(HUB,RADIUS,low,reduced)
	_ship = Wreck.new()
	add_child(_ship)
	_ship.setup(low,reduced)
	_gallery(low)
	_mezzanine(low)
	call_deferred(&"_dress_whales",low)
	advance(0.0)

func advance(seconds: float) -> void:
	if _tank:
		_tank.advance(seconds)
	if _ship:
		_ship.advance(seconds)
	# The rig advances this map just before the reef, on the same clock, so
	# use marine_life.gd's breath phase directly rather than last frame's.
	if not _rims.is_empty() and is_instance_valid(_reef):
		for i in _rims.size():
			_rims[i].set_shader_parameter("cycle",seconds*(1.68 if i==0 else 2.15)+i*2.2)

## Curio vitrines on the two west sills, behind the upholstered backs, with
## warm amber-pearl gallery light that the cool sea does not supply.
func _gallery(low: bool) -> void:
	for z: float in [-5.60,4.60]:
		var curio := CURIO.instantiate() as Node3D
		curio.name = "CurioVitrine%s" % ("North" if z<0.0 else "South")
		curio.position = Vector3(-12.42,0.75,z)
		add_child(curio)
		for mesh in curio.find_children("*","MeshInstance3D",true,false):
			(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not low:
			_amber("CurioAmber%s" % ("North" if z<0.0 else "South"),Vector3(-11.70,2.45,z),3.6,1.05)
	if not low:
		_amber("GalleryAmberNorth",Vector3(-6.40,3.30,-8.60),5.2,0.80)
		_amber("GalleryAmberStern",Vector3(0.0,3.10,8.40),5.6,0.85)

## Everything here hangs above walking headroom, so no walk cell, paper
## column or console sightline changes. Light only the chandeliers.
func _mezzanine(low: bool) -> void:
	var bridge := MEZZANINE.instantiate() as Node3D
	bridge.name = "ShellMezzanine"
	bridge.position = Vector3(HUB.x,0.0,HUB.y)
	add_child(bridge)
	for mesh in bridge.find_children("*","MeshInstance3D",true,false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if low:
		return
	for side: int in [-1,1]:
		_amber("Chandelier%s" % ("West" if side<0 else "East"),Vector3(side*6.8,8.9,HUB.y),6.5,1.1)
	_amber("MezzanineSoffit",Vector3(HUB.x,3.75,HUB.y-2.7),4.2,0.6)

func _amber(title: String, at: Vector3, reach: float, power: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = title
	lamp.position = at
	lamp.light_color = Color("ffc98a")
	lamp.light_energy = power
	lamp.light_specular = 0.5
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.1
	lamp.shadow_enabled = false
	add_child(lamp)

## The shared rig adds the whale pair after the map is furnished. Once it
## exists, enlarge both a little and chain a cyan-pearl rim onto each skin.
func _dress_whales(low: bool) -> void:
	if not is_inside_tree():
		return
	var rig := get_parent()
	if rig==null or not rig.has_method("contains_player"):
		return
	var reef := rig.get("reef") as Node3D
	if reef==null or not ("whales" in reef):
		return
	var whales: Array = reef.get("whales")
	var skins: Array = reef.get("skins")
	var rims: Array[ShaderMaterial] = []
	for i in whales.size():
		var whale := whales[i] as Node3D
		if whale==null or whale.has_meta(&"pearl_rim"):
			continue
		whale.set_meta(&"pearl_rim",true)
		for part in whale.get_children():
			var body := part as Node3D
			if body:
				body.transform = body.transform.scaled(Vector3.ONE*WHALE_SCALE)
		if low or i>=skins.size():
			continue
		var rim := ShaderMaterial.new()
		rim.shader = RIM
		rim.set_shader_parameter("calf",i==1)
		var skin := skins[i] as ShaderMaterial
		rim.set_shader_parameter("cycle",skin.get_shader_parameter("cycle"))
		skin.next_pass = rim
		rims.append(rim)
	_hold_rims(reef,rims)

func _hold_rims(reef: Node3D, rims: Array[ShaderMaterial]) -> void:
	_reef = reef
	_rims = rims

func _ocean(still: bool) -> void:
	# Enclose both whale orbits and the entire wreck. Keep the horizon
	# continuous with the original survey's seafloor light function.
	var sky := Batch.new()
	var floor_mesh := Batch.new()
	var zenith := UP*70.0
	var base := -UP*2.0
	for i in 56:
		var a := Vector3.RIGHT.rotated(UP,TAU*i/56.0)*62.0
		var b := Vector3.RIGHT.rotated(UP,TAU*(i+1)/56.0)*62.0
		sky.quad(a-UP*12.0,b-UP*12.0,b+zenith,a+zenith,Color.WHITE)
		sky.triangle(a+zenith,b+zenith,zenith,Color.WHITE)
		floor_mesh.triangle(a+base,b+base,base,Color.WHITE)
	var light := ShaderMaterial.new()
	light.shader = SKY
	light.set_shader_parameter("horizon",Color("1485bc"))
	light.set_shader_parameter("zenith",Color("154173"))
	light.set_shader_parameter("submerged",true)
	light.set_shader_parameter("animated",not still)
	sky.install(self,"OpenWater",light)
	var bed := ShaderMaterial.new()
	bed.shader = BED
	bed.set_shader_parameter("mode",1)
	bed.set_shader_parameter("animated",not still)
	floor_mesh.install(self,"Shelf",bed)

## Pair even-odd crossings inside each X slab. This triangulates the actual
## concave deck with three holes and leaves the water visible through them.
func _paving(area: Surface, low: bool, reduced: bool) -> void:
	var loops: Array[PackedVector2Array] = [area.outline]
	loops.append_array(area.islands)
	var edges: Array[Vector2] = []
	var columns := PackedFloat32Array()
	for path in loops:
		for i in path.size():
			var a := path[i-1]
			var b := path[i]
			if not columns.has(b.x):
				columns.append(b.x)
			if not is_equal_approx(a.x,b.x):
				edges.append(a)
				edges.append(b)
	columns.sort()
	var deck := Batch.new()
	for col in range(1,columns.size()):
		var left := columns[col-1]
		var right := columns[col]
		if right-left<0.00001:
			continue
		var mid := (left+right)*0.5
		var spans: Array[Vector3] = []
		for i in range(0,edges.size(),2):
			var a := edges[i]
			var b := edges[i+1]
			if mid<minf(a.x,b.x) or mid>maxf(a.x,b.x):
				continue
			var lo := remap(left,a.x,b.x,a.y,b.y)
			var hi := remap(right,a.x,b.x,a.y,b.y)
			spans.append(Vector3(lo+hi,lo,hi))
		spans.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x<b.x)
		for i in range(1,spans.size(),2):
			var p := spans[i-1]
			var q := spans[i]
			var a := Vector3(left,0,p.y)
			var b := Vector3(left,0,q.y)
			var c := Vector3(right,0,q.z)
			var d := Vector3(right,0,p.z)
			deck.triangle(a,b,c,Color.WHITE)
			deck.triangle(c,d,a,Color.WHITE)
	var finish: Material
	if low:
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color("255273")
		stone.roughness = 0.36
		stone.metallic = 0.18
		finish = stone
	else:
		# Keep the shared suction highlights and paper contact shadows.
		var polish := ShaderMaterial.new()
		polish.shader = DECK
		polish.set_shader_parameter("venue",7)
		polish.set_shader_parameter("quiet_light",reduced)
		polish.set_shader_parameter("stone",Color("224869"))
		polish.set_shader_parameter("rim",Color("86f6ff"))
		polish.set_shader_parameter("polished",true)
		polish.set_shader_parameter("base_roughness",0.26)
		polish.set_shader_parameter("base_metallic",0.28)
		finish = polish
	deck.install(self,"Promenade",finish)
