extends Node3D
## Ember Foundry. XZ survey in metres, north toward -Z. The shared hall owns
## the three seals, both shutters, guest key, return doors, booths and Flywheel.
const Surface = preload("res://game/campaign/room_surface.gd")
const Cast = preload("res://game/scale/maps/foundry/cast.gd")
const Quay = preload("res://game/scale/maps/foundry/quay.gd")
const Works = preload("res://game/scale/maps/foundry/works.gd")
const Harbour = preload("res://game/scale/maps/foundry/harbour.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const GLAZE = preload("res://game/scale/maps/foundry/ember_glaze.gdshader")
const VAULT = preload("res://assets/props/rebuild/foundry_vault.glb")
const BRIDGE_CRANE = preload("res://assets/props/rebuild/foundry_overhead_crane.glb")
const FORGE = preload("res://assets/props/rebuild/foundry_casting_table.glb")

# The key and the full sweep of the Flywheel occupy the recess in the north
# edge. The two necks are exactly 24 m wide at BOTH shutter planes. Neither
# outboard walk comes within 0.8 m of a shutter, even behind the stanchions.
const COAST := [
	Vector2(-3.36,-10), Vector2(3.36,-10),
	Vector2(4.78,-11.48), Vector2(5.40,-13.80), Vector2(8.30,-15.80),
	Vector2(12.20,-15.80), Vector2(15.20,-13.72), Vector2(16.60,-10.70),
	Vector2(15.20,-8.06), Vector2(12.38,-7.10), Vector2(12.38,-4.88),
	Vector2(12,-4.50), Vector2(12,0.42), Vector2(12.38,0.80),
	Vector2(14.36,1.17), Vector2(17.10,0.86), Vector2(22.38,0.86),
	Vector2(25.64,2.35), Vector2(27.14,5.44), Vector2(26.60,9.40),
	Vector2(23.75,12.77), Vector2(20.46,13.80), Vector2(17.70,13.35),
	Vector2(14.76,11.34), Vector2(12.32,10), Vector2(-11.70,10),
	Vector2(-13.52,12.42), Vector2(-15.08,15.32), Vector2(-17.68,17.24),
	Vector2(-22.76,17.24), Vector2(-25.60,15.22), Vector2(-26.54,11.65),
	Vector2(-25.60,8.70), Vector2(-23.45,6.36), Vector2(-12.38,6.36),
	Vector2(-12.38,0.82), Vector2(-12,0.44), Vector2(-12,-4.50),
	Vector2(-12.38,-4.88), Vector2(-12.38,-7.10), Vector2(-15.42,-8.84),
	Vector2(-16.96,-12.10), Vector2(-16.96,-16.70), Vector2(-15.26,-19.54),
	Vector2(-12.36,-21.48), Vector2(-8.42,-21.48), Vector2(-5.28,-19.66),
	Vector2(-4.52,-17.10), Vector2(-4.52,-11.32)
]
const KILNS := Vector2(-21.23,11.45)
const PRESS := Vector2(-9.25,-15.35)
const CRANE := Vector2(19.28,4.83)
const PRESS_RADIUS := 2.68
const CONSOLES := [Vector2(-17.90,10.65),Vector2(-10.10,-12.47),Vector2(18.25,6.85)]
const FRONT := [Vector2.RIGHT,Vector2.DOWN,Vector2.DOWN]
const LABELS := ["Glassworks","Sun Press","Magnetic Crane"]
const DEPTH := 1.08
const FACE := 0.58
const STEP := 1.55
const AIM_HEIGHT := 1.21

var _works: Works
var _harbour: Harbour
var _still := false

static func shape(area: Surface) -> void:
	area.outline = PackedVector2Array(COAST)
	area.floor_bounds = Rect2(COAST[0],Vector2.ZERO)
	for corner: Vector2 in COAST:
		area.floor_bounds = area.floor_bounds.expand(corner)
	# Three holes in the paving. The plinths fill them down into the water.
	# All three sit beyond the original 24 x 20 m sweep area. The extended
	# paper lattice uses these same openings, keep-outs and sight boxes.
	var pad := PackedVector2Array()
	for j in 24:
		pad.append(PRESS+Vector2.from_angle(TAU*j/24.0)*PRESS_RADIUS)
	area.islands.append(pad)
	area.islands.append(_octagon(KILNS,Vector2(1.57,3.20),0.78))
	area.islands.append(_octagon(CRANE,Vector2(4.50,1.65),0.43))
	area.add_box(PRESS,Vector2(4.78,2.40),8.46,0.12)
	area.add_box(KILNS,Vector2(2.96,5.76),5.70,0.12)
	area.add_box(CRANE,Vector2(8.86,3.20),6.12,0.12)
	# Only the fronts of the console plaques project beyond the sight boxes.
	# No tall collider occupies an aisle or intercepts an aim at a plaque.
	for i in CONSOLES.size():
		var size := Vector2(1.68,DEPTH)
		if i == 0:
			size = Vector2(size.y,size.x)
		area.add_box(CONSOLES[i],size,2.04 if i==1 else 1.95,0.19)

static func _octagon(at: Vector2, half: Vector2, cut: float) -> PackedVector2Array:
	var a := half.x
	var b := half.y
	return PackedVector2Array([at+Vector2(-a+cut,-b),at+Vector2(a-cut,-b),
		at+Vector2(a,-b+cut),at+Vector2(a,b-cut),at+Vector2(a-cut,b),
		at+Vector2(-a+cut,b),at+Vector2(-a,b-cut),at+Vector2(-a,-b+cut)])

static func landmarks() -> Dictionary:
	var places := {
		"canal_bridge":Vector2(-13.12,8.0), "glass_ribbon":Vector2(-17.86,14.25),
		"gondola_steps":Vector2(-24.83,11.85), "kiln_return":Vector2(-21.14,15.90),
		"press_court":Vector2(-7.50,-10.35), "die_return":Vector2(-6.06,-16.48),
		"casting_gallery":Vector2(-10.18,-19.86), "tap_room":Vector2(-14.97,-13.5),
		"flywheel":Vector2(0,-8.52), "viaduct":Vector2(10.25,-14.35),
		"crater":Vector2(14.85,-10.86), "trolley_return":Vector2(20.1,2.02),
		"lava_falls":Vector2(25.55,6.28), "tram_landing":Vector2(21.3,12.2)
	}
	for i in CONSOLES.size():
		places["site_%d" % i] = CONSOLES[i]+FRONT[i]*(FACE+STEP)
	return places

static func targets() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in CONSOLES.size():
		var p: Vector2 = CONSOLES[i]+FRONT[i]*FACE
		points.append(Vector3(p.x,AIM_HEIGHT,p.y))
	return points

func build(low: bool, reduced: bool) -> void:
	name = "EmberFoundry"
	_still = low or reduced
	var survey := Surface.new()
	shape(survey)
	var metal := Cast.new(low)
	_paving(survey,metal,low)
	Quay.new().build(self,metal,survey.outline,survey.islands,PRESS,CRANE)
	_works = Works.new()
	_works.build(self,metal,KILNS,PRESS,CRANE,targets(),LABELS)
	_harbour = Harbour.new()
	_harbour.build(self,metal)
	_sculpture(metal)
	metal.install_glow(self)
	_pose(0.0)

# Cavern ribs, the travelling bridge and the casting forge are Blender work.
# All three stay outboard of the paving or above head height.
func _sculpture(m: Cast) -> void:
	_model(VAULT,Transform3D.IDENTITY)
	_model(BRIDGE_CRANE,Transform3D.IDENTITY)
	var seat := Transform3D(Basis(Vector3.UP,-.29).scaled(Vector3.ONE*1.2),Vector3(8.0,0,-19.3))
	_model(FORGE,seat)
	var across := seat.basis.x.normalized()
	var up := Vector3.UP
	m.glow(seat*Vector3(1.55,3.0,1.2),across*1.7,up*1.45,Cast.HOT,.38)
	m.glow(seat*Vector3(-1.75,4.1,.1),across*1.25,up*1.25,Cast.AMBER,.31)
	m.glow(seat*Vector3(0,1.3,2.6),across*4.4,up*1.7,Cast.HOT,.2)
	for x: float in [-3.16,3.16]:
		m.glow(seat*Vector3(x,3.02,1.96),across*.85,up*.85,Cast.PEARL,.32)
	m.glow(Vector3(-3.3,4.95,-6.6),Vector3.RIGHT*1.7,up*1.7,Cast.AMBER,.2)

func _model(scene: PackedScene, at: Transform3D) -> void:
	var model := scene.instantiate() as Node3D
	model.transform = at
	add_child(model)
	for part in model.find_children("*","MeshInstance3D",true,false):
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Host time is absolute, including during a replay. No independent _process,
# input, physics bodies, environment or clocks survive leaving the room.
func advance(seconds: float) -> void:
	if not _still:
		_pose(seconds)

func _pose(seconds: float) -> void:
	_works.advance(seconds)
	_harbour.advance(seconds)

# Even/odd scan conversion of the actual walk loops, split only at vertices.
# A sweep strip can contain two interrupted lanes, or several separate piers.
# Share the deck material with the hall's paper contact and intake lighting.
func _paving(area: Surface, m: Cast, low: bool) -> void:
	var loops: Array[PackedVector2Array] = [area.outline]
	loops.append_array(area.islands)
	var rows := PackedFloat32Array()
	for path in loops:
		for p in path:
			if not rows.has(p.y):
				rows.append(p.y)
	rows.sort()
	for index in range(1,rows.size()):
		var z0 := rows[index-1]
		var z1 := rows[index]
		if z1-z0<0.00001:
			continue
		var edges: Array[Vector3] = []
		for path in loops:
			for i in path.size():
				var a := path[i-1]
				var b := path[i]
				if minf(a.y,b.y)>z0 or maxf(a.y,b.y)<z1:
					continue
				var x0 := remap(z0,a.y,b.y,a.x,b.x)
				var x1 := remap(z1,a.y,b.y,a.x,b.x)
				edges.append(Vector3(x0+x1,x0,x1))
		edges.sort()
		for i in range(1,edges.size(),2):
			var left := edges[i-1]
			var right := edges[i]
			var a := Vector3(left.y,0,z0)
			var b := Vector3(left.z,0,z1)
			var c := Vector3(right.z,0,z1)
			var d := Vector3(right.y,0,z0)
			if c.x-b.x>0.00001:
				m.tri(a,b,c,Cast.STONE)
			if d.x-a.x>0.00001:
				m.tri(a,c,d,Cast.STONE)
	# Support the entire jamb depth beyond each walking stop line.
	m.panel(Vector3(0,0,-10.63),Vector3.BACK*0.63,Vector3.RIGHT*3.36,Cast.STONE)
	m.panel(Vector3(0,0,10.63),Vector3.BACK*0.63,Vector3.RIGHT*9.66,Cast.STONE)
	var finish: Material
	if low:
		var tile := StandardMaterial3D.new()
		tile.albedo_color = Color("574053")
		tile.roughness = 0.42
		tile.metallic = 0.13
		finish = tile
	else:
		var tile := ShaderMaterial.new()
		tile.shader = DECK
		tile.set_shader_parameter(&"venue",6)
		tile.set_shader_parameter(&"stone",Color("5c3943"))
		tile.set_shader_parameter(&"rim",Color("ffa348"))
		tile.set_shader_parameter(&"polished",true)
		tile.set_shader_parameter(&"base_roughness",0.285)
		tile.set_shader_parameter(&"base_metallic",0.26)
		tile.set_shader_parameter(&"quiet_light",_still)
		# The deck stays the live material for paper contact and brush light;
		# the furnace reflections are a second, additive pass over it.
		var sheen := ShaderMaterial.new()
		sheen.shader = GLAZE
		sheen.set_shader_parameter(&"still",_still)
		tile.next_pass = sheen
		finish = tile
	m.install(self,"ObsidianTerrazzo",finish)
