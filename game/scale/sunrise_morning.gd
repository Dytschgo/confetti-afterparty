extends Node3D
## The hour in the Sunrise Ballroom. The sun stands behind the north windows and
## climbs with the floor that is cleaned and the portraits that are hung. The
## window light on paper and tile is worked out in stage_light.gdshaderinc from
## the same direction as the sun in the sky. At run time only uniforms change.

const SKY := preload("res://game/scale/dawn.gdshader")
const WATER := preload("res://game/scale/sunrise_water.gdshader")
const CURTAIN := preload("res://game/scale/curtain.gdshader")
const MODEL := preload("res://assets/props/rebuild/hotel_ballroom_morning.glb")
## The box hides the old painted sun at z = -42 and keeps the city in front.
const SKY_HALF := 40.3
## Degrees over the horizon: before the player looks, on arrival, floor clean.
const DAWN := 1.1
const ARRIVAL := 5.6
const MORNING := 23.0
const ARRIVAL_SECONDS := 6.5
const NORTH_BAYS := [-3, 3]
const HALF_BAY := 1.70
const CLEAN_SHARE := 0.62

## Where the hour is heading, 0 to 1, and where it stands now.
var target := 1.0
var hour := 1.0
## 0 while the sun is still under the roofs, 1 once it has come up.
var arrived := 1.0
var curtains := 1.0
var lustres := Vector3.ONE
## 1 holds the daylight back for a breath, before the third portrait's finale.
var hush := 0.0
var gilt: ShaderMaterial
var lustre_paint: ShaderMaterial
var city: ShaderMaterial

var _sky := ShaderMaterial.new()
var _velvet := ShaderMaterial.new()
var _bay := ShaderMaterial.new()
var _floors: Array[ShaderMaterial] = []
var _env: Environment
var _ambient := 0.0
var _ambient_color := Color.WHITE
var _sun: DirectionalLight3D
var _sun_energy := 0.0
var _fills: Array[OmniLight3D] = []
var _fill_energy: Array[float] = []
var _fill_color: Array[Color] = []
var _shown := PackedFloat32Array()


func _ready() -> void:
	name = "Morning"
	_dome()
	_hang()
	_flood()
	for node in get_parent().get_parent().get_children():
		if node is WorldEnvironment:
			_env = node.environment
			_ambient = _env.ambient_light_energy
			_ambient_color = _env.ambient_light_color
		elif node is DirectionalLight3D:
			_sun = node
			_sun_energy = _sun.light_energy
		elif node is OmniLight3D:
			_fills.append(node)
			_fill_energy.append(node.light_energy)
			_fill_color.append(node.light_color)
	paint()


## The hall's flat water and its foam slats become one moving bay.
func _flood() -> void:
	var room := get_parent().get_parent()
	_bay.shader = WATER
	var low: bool = room.get("low") == true
	_bay.set_shader_parameter("detailed", not low)
	_bay.set_shader_parameter("drift", 0.0 if low or room.get("reduced") == true else 1.0)
	for part: MeshInstance3D in room.find_children("SunriseHall*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(i).resource_name in ["Tide", "Distance"]:
				part.set_surface_override_material(i, _bay)


func _dome() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(SKY_HALF * 2.0, 90.0, SKY_HALF * 2.0)
	_sky.shader = SKY
	var dome := MeshInstance3D.new()
	dome.name = "Sky"
	# A plain mesh: the room checks read every surface.
	var walls := ArrayMesh.new()
	walls.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,box.get_mesh_arrays())
	dome.mesh = walls
	dome.position.y = 38.0
	dome.material_override = _sky
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)


## Six bays on the west wall and the two outermost bays of the north wall.
func _hang() -> void:
	_velvet.shader = CURTAIN
	var bays: Array[Transform3D] = []
	var custom: Array[Color] = []
	for k: int in NORTH_BAYS:
		bays.append(Transform3D(Basis.IDENTITY, Vector3(k * 26.0 / 7.0, 0, -11)))
		custom.append(Color(1, 0, 0))
	for k in 6:
		bays.append(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-13, 0, (k - 2.5) * 22.0 / 6.0)))
		custom.append(Color(0, (k + 1) / 6.0, 0))
	var halves: Array[Transform3D] = []
	var turns: Array[Color] = []
	var left: Array[Transform3D] = []
	var right: Array[Transform3D] = []
	for i in bays.size():
		halves.append(bays[i] * Transform3D(Basis.IDENTITY, Vector3(-HALF_BAY, 0, 0)))
		halves.append(bays[i] * Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3(HALF_BAY, 0, 0)))
		left.append(halves[-2])
		right.append(bays[i] * Transform3D(Basis.IDENTITY, Vector3(HALF_BAY, 0, 0)))
		turns.append(custom[i])
		turns.append(custom[i])
	var model := MODEL.instantiate()
	_many(model, "Curtain", halves, _velvet, turns)
	_many(model, "Holdback", left, gilt)
	_many(model, "HoldbackRight", right, gilt)
	model.free()


func _many(model: Node, part: String, places: Array[Transform3D], material: Material, custom: Array[Color] = []) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = not custom.is_empty()
	many.mesh = (model.find_child(part, true, false) as MeshInstance3D).mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		if many.use_custom_data:
			many.set_instance_custom_data(i, custom[i])
	var view := MultiMeshInstance3D.new()
	view.name = part
	view.multimesh = many
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## The paper, the paper in the air and the tile. All carry the same light.
func bind(materials: Array) -> void:
	for material: ShaderMaterial in materials:
		if material and not _floors.has(material):
			_floors.append(material)
	_shown.clear()
	paint()


static func share(cleaned: float, hung: int) -> float:
	return clampf(CLEAN_SHARE * cleaned + (1.0 - CLEAN_SHARE) * hung / 3.0, 0.0, 1.0)


func advance(delta: float) -> void:
	arrived = minf(1.0, arrived + delta / ARRIVAL_SECONDS)
	# A big sale or a skill moves the floor in a jump. The sun never jumps.
	hour = move_toward(hour, target, delta * maxf(0.012, absf(target - hour) * 0.35))
	paint()


func elevation() -> float:
	return lerpf(lerpf(DAWN, ARRIVAL, smoothstep(0.0, 1.0, arrived)), MORNING, hour)


## Towards the sun, as a unit vector.
func sunward() -> Vector3:
	var up := deg_to_rad(elevation())
	var turn := deg_to_rad(lerpf(4.0, 15.0, hour))
	return Vector3(sin(turn) * cos(up), sin(up), -cos(turn) * cos(up))


func paint() -> void:
	var now := PackedFloat32Array([hour, arrived, curtains, hush, lustres.x, lustres.y, lustres.z])
	if now == _shown:
		return
	_shown = now
	var toward := sunward()
	var warmth := smoothstep(0.0, 1.0, hour) * 0.86 + 0.14 * arrived
	var strength := smoothstep(0.0, 0.35, arrived) * (1.0 - 0.45 * hush)
	var slope := Vector2(toward.x, toward.y) / -toward.z
	for material in _floors:
		material.set_shader_parameter("sun_slope", slope)
		material.set_shader_parameter("morning", Vector2(warmth * (1.0 - 0.6 * hush), strength))
		material.set_shader_parameter("curtains", curtains)
		material.set_shader_parameter("lustres", lustres)
	_sky.set_shader_parameter("toward_sun", toward)
	_sky.set_shader_parameter("hour", warmth)
	_velvet.set_shader_parameter("open", curtains)
	_velvet.set_shader_parameter("behind", strength * lerpf(0.55, 1.0, warmth))
	_velvet.set_shader_parameter("hour", warmth * (1.0 - 0.6 * hush))
	_velvet.set_shader_parameter("lamps", (lustres.x + lustres.y + lustres.z) / 3.0)
	var haze := Color("4a3a63").lerp(Color("c98a78"), arrived * 0.5).lerp(Color("ffc79a"), warmth)
	_bay.set_shader_parameter("toward_sun", toward)
	_bay.set_shader_parameter("hour", warmth)
	_bay.set_shader_parameter("haze", haze)
	if city:
		city.set_shader_parameter("toward_sun", toward)
		city.set_shader_parameter("hour", warmth)
		city.set_shader_parameter("haze", haze)
	if lustre_paint:
		lustre_paint.set_shader_parameter("lit", lustres)
	var lamps := (lustres.x + lustres.y + lustres.z) / 3.0
	var day := clampf(warmth * (0.80 + 0.20 * curtains) * (1.0 - 0.6 * hush), 0.0, 1.0)
	if _env:
		_env.ambient_light_energy = _ambient * (0.48 + 0.34 * day + 0.24 * lamps)
		_env.ambient_light_color = Color("8fa0dc").lerp(_ambient_color, clampf(0.15 + 0.75 * day + 0.2 * lamps, 0.0, 1.0))
	if _sun:
		_sun.look_at_from_position(Vector3.ZERO, -(toward + Vector3(0, 0.12, 0)))
		_sun.light_energy = _sun_energy * strength * lerpf(1.5, 1.35, warmth)
		_sun.light_color = Color("ff8a52").lerp(Color("fff0d2"), warmth)
	for i in _fills.size():
		var chandelier := lustres.x if _fills[i].position.z < 0.0 else lustres.z
		_fills[i].light_energy = _fill_energy[i] * (0.30 + 0.16 * day + 0.72 * chandelier)
		_fills[i].light_color = Color("7f93e0").lerp(_fill_color[i], clampf(0.10 + 0.55 * day + 0.60 * chandelier, 0.0, 1.0))
