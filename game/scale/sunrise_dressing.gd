extends Node3D
## City, chandeliers and gallery fittings of the Sunrise Ballroom, modelled in
## scripts/blender/polish_hotel.py. Every repeated model is one MultiMesh.

const CITY := preload("res://assets/props/rebuild/hotel_skyline.glb")
const LIGHTS := preload("res://assets/props/rebuild/hotel_chandelier.glb")
const WALL := preload("res://assets/props/rebuild/hotel_gallery_wall.glb")
const FITTINGS := preload("res://game/scale/drive_fittings.gdshader")
const SKYLINE := preload("res://game/scale/skyline.gdshader")
const BAYS := [-6.55, 0.0, 6.55]
## Unit height of each tower type, in metres.
const TOWERS := {"Spire": 15.0, "Crown": 16.0, "Slab": 12.5, "Dome": 11.8, "Pyramid": 12.6, "Terrace": 5.2}
const SHORE := -1.25
const LUSTRE := preload("res://game/scale/lustre.gdshader")
const Morning := preload("res://game/scale/sunrise_morning.gd")
var morning: Morning
var _city_paint := ShaderMaterial.new()


func _ready() -> void:
	name = "Dressing"
	_city()
	var gilt := ShaderMaterial.new()
	gilt.shader = FITTINGS
	var ballroom: Array[Transform3D] = []
	var gallery: Array[Transform3D] = []
	var bays: Array[Transform3D] = []
	var sconces: Array[Transform3D] = []
	var inward := Basis(Vector3.UP, -PI / 2)
	for z: float in [-7.33, 0.0, 7.33]:
		ballroom.append(Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))
	for z: float in BAYS:
		gallery.append(Transform3D(Basis.IDENTITY, Vector3(16.25, 0, z)))
		bays.append(Transform3D(inward, Vector3(19.50, 0, z)))
		for side in [-1.0, 1.0]:
			sconces.append(Transform3D(inward, Vector3(19.31, 2.10, z + side * 2.589)))
	# Both faces of the two cross walls.
	for z in [-3.275, 3.275]:
		for side in [-1.0, 1.0]:
			for face in [-1.0, 1.0]:
				sconces.append(Transform3D(Basis(Vector3.UP, 0.0 if face > 0 else PI),
						Vector3(16.25 + side * 2.39, 1.875, z + face * 0.205)))
	var lustre := ShaderMaterial.new()
	lustre.shader = LUSTRE
	_repeat(LIGHTS, "Ballroom", ballroom, lustre)
	_repeat(LIGHTS, "Gallery", gallery, gilt)
	_repeat(WALL, "Bay", bays, gilt)
	_repeat(WALL, "Sconce", sconces, gilt)
	morning = Morning.new()
	morning.gilt = gilt
	morning.lustre_paint = lustre
	morning.city = _city_paint
	add_child(morning)


func _repeat(source: PackedScene, part: String, places: Array[Transform3D], material: Material, haze: Array[float] = []) -> void:
	var model := source.instantiate()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = not haze.is_empty()
	many.mesh = (model.find_child(part, true, false) as MeshInstance3D).mesh
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		if many.use_custom_data:
			many.set_instance_custom_data(i, Color(haze[i], 0, 0))
	model.free()
	var view := MultiMeshInstance3D.new()
	view.name = part
	view.multimesh = many
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


## Two rows on each shore: full colour in front, taller and hazier behind.
func _city() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1931
	var places := {"Quay": [] as Array[Transform3D]}
	var haze := {"Quay": [] as Array[float]}
	for type: String in TOWERS:
		places[type] = [] as Array[Transform3D]
		haze[type] = [] as Array[float]
	var place := func(type: String, turn: Basis, x: float, z: float, tall: float, broad: float, mist: float) -> void:
		var up: float = tall / TOWERS[type]
		var form := turn * Basis.from_scale(Vector3(up * broad, up, up * broad))
		places[type].append(Transform3D(form, turn * Vector3(x, 0, z) + Vector3.UP * SHORE))
		haze[type].append(mist)
	var near := ["Slab", "Terrace", "Dome", "Pyramid", "Terrace", "Crown", "Slab", "Pyramid", "Terrace", "Spire", "Dome"]
	var far := ["Crown", "Slab", "Pyramid", "Spire", "Slab", "Dome"]
	var pick := 0
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2)
		places["Quay"].append(Transform3D(turn, turn * Vector3(0, SHORE, -35.2)))
		haze["Quay"].append(0.06)
		for i in 15:
			var x := (i - 7) * 4.0 + rng.randf_range(-0.35, 0.35)
			var type: String = near[pick % near.size()]
			pick += 1
			# The sun and its two flanking spires own the north view.
			if side == 0 and (absf(x) < 5.5 or absf(absf(x) - 11.7) < 2.6):
				type = "Terrace"
			var tall := rng.randf_range(2.6, 3.4) if type == "Terrace" else rng.randf_range(4.6, 8.4)
			place.call(type, turn, x, -rng.randf_range(32.6, 33.8), tall, 1.12, 0.03)
		for i in 19:
			var x := (i - 9) * 4.05 + rng.randf_range(-0.5, 0.5)
			if side == 0 and absf(x) < 6.5:
				continue
			place.call(far[(i * 5 + side) % far.size()], turn, x, -rng.randf_range(37.6, 38.6), rng.randf_range(6.2, 9.4), 1.0, 0.34)
	for x in [-11.7, 11.7]:
		place.call("Spire", Basis.IDENTITY, x, -29.0, 15.2, 1.0, 0.0)
	_city_paint.shader = SKYLINE
	for type: String in places:
		_repeat(CITY, type, places[type], _city_paint, haze[type])
