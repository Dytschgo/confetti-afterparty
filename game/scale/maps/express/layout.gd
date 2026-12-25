extends Node3D
## Midnight Express. The west octagon is a model railway, the east headhouse
## holds a baggage van. The curved outside causeway ends at the summit stop.
## This resource can be used by campaign geometry without loading a hall.
const Surface = preload("res://game/campaign/room_surface.gd")
const Terminal = preload("res://game/scale/maps/express/terminal.gd")
const Exhibits = preload("res://game/scale/maps/express/exhibits.gd")
const Alps = preload("res://game/scale/maps/express/alps.gd")
const DECK = preload("res://game/scale/deck.gdshader")
const NIGHT = preload("res://game/scale/maps/express/night.gdshader")
const MODEL := Vector2(-18.45,-0.5)
const BAGGAGE := Vector2(18.5,-0.5)
const START := Vector2(27,12.45)

var _stone: ShaderMaterial
var _exhibits: Exhibits
var _lent := false
## Side tracks, clock hands, departure board and signal lamps of the station.
var station: Terminal

static func _perimeter() -> PackedVector2Array:
	# North and south edges are deliberately uninterrupted at the door landings.
	return PackedVector2Array([
		Vector2(-12.4,-10.32), Vector2(12.4,-10.32), Vector2(12.4,-4), Vector2(14.6,-4),
		Vector2(16.6,-6.6), Vector2(20.9,-6.6), Vector2(23.4,-4.1), Vector2(23.4,2.4),
		Vector2(25.5,5), Vector2(30,7.6), Vector2(31.5,11.7), Vector2(29.7,15.6),
		Vector2(25,16), Vector2(21,13.1), Vector2(18.6,8.3), Vector2(16.6,6.4),
		Vector2(14.2,4.6), Vector2(12.4,4.6), Vector2(12.4,10.32), Vector2(-12.4,10.32),
		Vector2(-12.4,3), Vector2(-14.4,3), Vector2(-16.4,5.6), Vector2(-20.5,5.6),
		Vector2(-23,3.2), Vector2(-23,-4.3), Vector2(-20.5,-6.8), Vector2(-16.4,-6.8),
		Vector2(-14.4,-4), Vector2(-12.4,-4),
	])

static func shape(area: Surface) -> void:
	area.floor_bounds = Rect2(-23,-10.32,54.5,26.32)
	area.outline = _perimeter()
	# Low counters have finite height and routes on both sides. Their controls
	# project a few cm toward the approach, so the collider never hides a hit.
	area.add_box(MODEL,Vector2(2.60,3.6),1.34,0.20)
	area.add_box(BAGGAGE,Vector2(2.96,4.28),3.38,0.20)
	area.add_box(START,Vector2(2.64,1.84),1.68,0.20)

static func landmarks() -> Dictionary:
	return {
		"site_0":Vector2(-15.7,-0.5), "site_1":Vector2(15.6,-0.5), "site_2":Vector2(27,10.05),
		"switchback":Vector2(-21.1,-0.5), "signal":Vector2(-18.45,-4.3),
		"mail":Vector2(-18.45,3.7), "porter":Vector2(18.5,-4.6),
		"van":Vector2(21.6,-0.5), "causeway":Vector2(21.8,5.9),
		"overlook":Vector2(24.6,8.5), "arrival":Vector2(29.45,12.4),
	}

static func targets() -> Array[Vector3]:
	return [Vector3(-17.13,1.14,-0.5), Vector3(16.99,1.16,-0.5), Vector3(27,1.1,11.51)]

func build(low: bool, reduced: bool) -> void:
	name = "MidnightExpress"
	var boundary := _perimeter()
	_platform(boundary,low,reduced)
	_sky(low)
	Alps.new(low).surround(self)
	station = Terminal.new(low)
	station.build(self,boundary)
	_exhibits = Exhibits.new(low)
	_exhibits.build(self,MODEL,BAGGAGE,START,reduced)
	# Warm local pools at the three stops follow the architecture even on Low.
	_lamp(Vector3(-17.9,3.65,-0.5),Color("ffc070"),8.7,2.4)
	_lamp(Vector3(16.3,3.35,-0.5),Color("ffbc83"),8.1,2.15)
	_lamp(Vector3(26.8,3.1,10.6),Color("ffd7a2"),8.0,2.65)
	if not low:
		_lamp(Vector3(21.6,2.3,6.8),Color("71e5ff"),6.6,1.24)
		_lamp(Vector3(-7.3,5.2,-8.9),Color("ffa855"),8.1,1.9)

func _platform(loop: PackedVector2Array, low: bool, reduced: bool) -> void:
	# Triangulate the very same non-convex polygon as walking. CCW in XZ
	# faces the sky under Godot's clockwise front-face rule.
	var ids := Geometry2D.triangulate_polygon(loop)
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	paving.set_normal(Vector3.UP)
	for v in loop:
		paving.add_vertex(Vector3(v.x,-0.009,v.y))
	for index in ids:
		paving.add_index(index)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "MidnightTerrazzo"
	floor_mesh.mesh = paving.commit()
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if low:
		var matte := StandardMaterial3D.new()
		matte.albedo_color = Color("514965")
		matte.roughness = 0.40
		matte.metallic = 0.17
		floor_mesh.material_override = matte
	else:
		_stone = ShaderMaterial.new()
		_stone.shader = DECK
		_stone.set_shader_parameter("venue",8)
		_stone.set_shader_parameter("stone",Color("524769"))
		_stone.set_shader_parameter("rim",Color("ffd680"))
		_stone.set_shader_parameter("polished",true)
		_stone.set_shader_parameter("base_roughness",0.29)
		_stone.set_shader_parameter("base_metallic",0.31)
		_stone.set_shader_parameter("quiet_light",reduced)
		floor_mesh.set_surface_override_material(0,_stone)
	add_child(floor_mesh)

func _sky(low: bool) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 96.0
	sphere.height = 192.0
	var sky := ShaderMaterial.new()
	sky.shader = NIGHT
	sky.set_shader_parameter("detailed",not low)
	var dome := MeshInstance3D.new()
	dome.name = "WinterSky"
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dome.mesh = sphere
	dome.material_override = sky
	add_child(dome)

func _lamp(at: Vector3, tint: Color, reach: float, power: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = tint
	light.light_energy = power
	light.omni_range = reach
	light.omni_attenuation = 1.25
	add_child(light)

## Hand the main line over to the deliveries: the engine and two coaches.
func lend_trains() -> Array[Node3D]:
	_lent = true
	reflect_coaches(0,Vector2.ZERO)
	return _exhibits.lend_trains()

func siding(east: bool) -> Transform3D:
	return station.sidings[0 if east else 1]

## Lit carriage windows mirrored in the floor, between two points of the track.
func reflect_coaches(phase: float, span: Vector2) -> void:
	if _stone:
		_stone.set_shader_parameter("carriage_x",phase)
		_stone.set_shader_parameter("carriage_span",span)

func advance(seconds: float) -> void:
	if _stone and not _lent:
		_stone.set_shader_parameter("carriage_x",-fposmod(seconds*3.7,10.3))
	if _exhibits:
		_exhibits.advance(seconds)
