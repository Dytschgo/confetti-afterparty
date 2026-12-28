extends Node3D

const Pour = preload("res://game/scale/maps/pour.gd")
const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Layout = preload("res://game/factory/valley/layout.gd")
const Waterways = preload("res://game/factory/valley/canals.gd")
const Finale = preload("res://game/factory/valley/citadel.gd")
const Shop = preload("res://game/factory/valley/workshop.gd")
const Mill = preload("res://game/factory/valley/mill.gd")
const Stream = preload("res://game/factory/valley/paper_stream.gd")
const BoostArt = preload("res://game/scale/boost_art.gd")
const Tool = preload("res://game/tool_animation.gd")
const HAND = preload("res://assets/props/crew-pickup.glb")
const LOBBY_VAC = preload("res://assets/props/lobby-vac-equipped.glb")
const VACUUM_GRIP = preload("res://assets/props/vacuum-grip.glb")
const PLUNGER = preload("res://game/factory/valley/assets/valley_detonator.glb")
## The cleanup station, its sign and its sack are the ones of every hall.
const Station = preload("res://game/scale/service_station.gd")
const Marquee = preload("res://game/station_marquee.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const DECK = preload("res://game/scale/deck.gdshader")
## The halls' polished stone, in the plum and brass of the last ones.
const FLOOR := Color("4c3d5c")
const RIM := Color("ffd080")
const TOP := 0.06
## The visit begins with the sun already going down, as late as in the halls.
const DUSK := 0.55
const COLLECTOR = preload("res://game/factory/valley/assets/rail_collector.glb")
const BASIN = preload("res://game/factory/valley/assets/valley_basin.glb")
const RIDGE = preload("res://game/factory/valley/assets/valley_mountains.glb")
const TERRACE = preload("res://game/factory/valley/assets/valley_cliff_terrace.glb")
const AQUEDUCT = preload("res://game/factory/valley/assets/valley_aqueduct.glb")
const FALLS = preload("res://game/factory/valley/assets/valley_waterfall.glb")
const CURB = preload("res://game/factory/valley/assets/valley_curb.glb")
const SKIP = preload("res://game/factory/valley/assets/valley_cableway.glb")
const PYLON = preload("res://game/factory/valley/assets/valley_pylon.glb")
const TRAIN = preload("res://game/factory/valley/assets/valley_train.glb")
const LAMP = preload("res://game/factory/valley/assets/valley_lamp.glb")
const STAND = preload("res://game/factory/valley/assets/valley_tonic_stand.glb")
const REGISTER = preload("res://game/factory/valley/assets/valley_fight_register.glb")
const Skills = preload("res://game/campaign/skill_registry.gd")
## Towards the sun: low over the left shoulder on arrival, so every front is
## warm and every shadow runs long across the paving.
const SUN := Vector3(-0.7587, 0.3794, 0.5296)
const PARAPET = preload("res://assets/props/rebuild/valley_parapet.glb")
const HEDGE = preload("res://assets/props/rebuild/valley_hedge.glb")
const FLOW = preload("res://game/factory/valley/water_cascade.gdshader")
const GOLD := Shop.GOLD
const INK := Shop.INK
const STONE := Color("877778")
const BRIDGES := Layout.BRIDGES
const SITES := Layout.SITES
var factories: Array[Mill] = []
var library: Array[Mesh] = []
var collector: Shop
var nozzle: Node3D
var vacuum_intake: Node3D
var vacuum_upgrades: BoostArt
var tool: Tool
var brush: Node3D
var sun := Finale.new()
var canals := Waterways.new()
var plunger: Node3D
var circuits: Array[StandardMaterial3D] = []
var _piers: Array[Vector3] = []
## What still stands on the tonic stand.
var offers: Dictionary = {}
var _register: Node3D
var _badges: Array[Sprite3D] = []
var _low: bool
var _calm: bool
var _env := Environment.new()
var _sky := ShaderMaterial.new()
var _light := DirectionalLight3D.new()
var _rim := DirectionalLight3D.new()
var _train: Array[Shop] = []
var _steam: Stream
var _buckets: Array[Shop] = []
## Floor materials of the yard and of the terrace, for the paper to shade.
var decks: Array = [[], []]
var station := Node3D.new()
var sack := Station.Sack.new()
var _water := ShaderMaterial.new()
var _river := ShaderMaterial.new()
var _meadow := ShaderMaterial.new()


func group(label: String, p := Vector3.ZERO) -> Shop:
	var g := Shop.new()
	add_child(g)
	g.name = label
	g.position = p
	return g


func build(low: bool, reduced: bool) -> void:
	_low = low
	_calm = reduced
	for kind in Shop.GILT + 1:
		library.append(Shop.make_mesh(kind, low))
	_daylight()
	_landscape()
	for i in SITES.size():
		var site := Mill.new()
		site.position = SITES[i]
		add_child(site)
		site.setup(i, library, low, reduced)
		factories.append(site)
	_roads()
	_viaduct()
	_cableway()
	add_child(canals)
	canals.build(library, low, reduced)
	_square()
	_vehicle()
	add_child(sun)
	sun.build(library, low, reduced)
	Pour.over(self)


func mount_vacuum(camera: Camera3D) -> void:
	nozzle = Node3D.new()
	nozzle.name = "HandVacuum"
	camera.add_child(nozzle)
	nozzle.scale = Vector3.ONE * 0.23
	var anchor := Node3D.new()
	nozzle.add_child(anchor)
	var hand := HAND.instantiate() as Node3D
	nozzle.add_child(hand)
	hand.hide()
	var vac := LOBBY_VAC.instantiate() as Node3D
	anchor.add_child(vac)
	vac.position = Vector3(0.45, -0.64, -1.04)
	vac.rotation = Vector3(-0.13, 0.35, -0.10)
	vac.scale = Vector3.ONE * 0.74
	vac.add_child(VACUUM_GRIP.instantiate())
	var head := vac.get_node("Nozzle") as Node3D
	tool = Tool.new(hand, anchor, vac.transform * head.position, vac)
	vacuum_intake = tool.intake
	for part in nozzle.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vacuum_upgrades = BoostArt.new()
	add_child(vacuum_upgrades)
	vacuum_upgrades.setup(vac)


func _square() -> void:
	var square := group("Dispatch")
	var master := _place(square, PLUNGER, Layout.SQUARE + Vector3.UP * 0.05, 0.0, Vector3.ONE, true)
	plunger = master.find_child("Plunger", true, false) as Node3D
	for i in 4:
		var lens := master.find_child("Circuit%d" % i, true, false) as MeshInstance3D
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Mill.PAPER[i].darkened(0.6)
		mat.emission = Mill.PAPER[i]
		mat.emission_enabled = true
		mat.emission_energy_multiplier = 0.12
		lens.material_override = mat
		circuits.append(mat)
	_station()
	_tonic_stand(square)
	# A painted board on two posts names the detonator, to both sides.
	var board := Layout.SQUARE + Vector3(0, 3.2, -2.5)
	for side: int in [-1, 1]:
		square.block(board + Vector3(side * 1.86, -1.35, 0), Vector3(0.13, 3.6, 0.13), Shop.TEAL)
		square.drum(board + Vector3(side * 1.86, -3.05, 0), 0.17, 0.2, GOLD)
		square.lamp(board + Vector3(side * 1.86, 0.62, 0), Vector3.ONE * 0.3, Shop.CREAM)
	_board(square, "MASTER DETONATOR", board, 3.5, 0.0049, true)
	for i in 48:
		var angle := TAU*i/48
		var v := Vector3(sin(angle),0,cos(angle))
		square.block(Layout.SQUARE + v*2.05 + Vector3.UP*0.052,
				Vector3(0.242,0.012,0.23 if i%4 == 0 else 0.09), GOLD, Vector3(0,angle,0))
	square.bake(library)


func _tonic_stand(square: Shop) -> void:
	var stand := _place(square, STAND, Layout.STAND + Vector3.UP * 0.05)
	for item: Array in [["Bottle", -0.82], ["Medal", 0.82]]:
		var offer := stand.find_child(item[0], true, false) as Node3D
		offer.position = Vector3(item[1], 1.32, 0.22)
		offers[item[0]] = offer
	_board(square, "BEFORE THE FIGHT", Layout.STAND + Vector3(0, 3.17, 1.22), 2.6, 0.0037, false)
	_register = _place(square, REGISTER, Layout.STAND + Vector3(0, 1.305, 0.45))
	for i in 3:
		var badge := Sprite3D.new()
		badge.position = Vector3((i - 1) * 0.219, 0.221 if i == 1 else 0.192, 0.145)
		badge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_register.add_child(badge)
		_badges.append(badge)


func show_kit(belt: RefCounted) -> void:
	_register.visible = belt != null
	if not belt:
		return
	for i in _badges.size():
		var id: String = belt.equipped_id(i)
		var badge := _badges[i]
		badge.texture = Skills.icon_texture(id) if belt.skill_level(id) > 0 else null
		if badge.texture:
			badge.pixel_size = 0.206 / badge.texture.get_width()


## Gold letters on ink in a brass frame, like the signs of the halls.
func _board(parent: Shop, words: String, at: Vector3, width: float, size: float, both: bool) -> void:
	var face := Vector2(width, size * 150.0)
	for side: float in [-1.0, 1.0]:
		parent.block(at + Vector3(0, side * face.y * 0.5, 0), Vector3(face.x + 0.1, 0.07, 0.13), GOLD)
		parent.block(at + Vector3(side * face.x * 0.5, 0, 0), Vector3(0.07, face.y, 0.13), GOLD)
	var ink := StandardMaterial3D.new()
	# Painted dark: the low sun would wash a lit panel out to grey.
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("152b38")
	var panel := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(face.x, face.y, 0.06)
	panel.mesh = box
	panel.material_override = ink
	panel.position = at
	parent.add_child(panel)
	for back: bool in ([false, true] if both else [false]):
		var front := -1.0 if back else 1.0
		for side: float in [-1.0, 1.0]:
			parent.block(at + Vector3(0, side * face.y * 0.36, front * 0.035), Vector3(face.x * 0.86, 0.018, 0.012), GOLD)
		var words_on := Label3D.new()
		words_on.text = words
		words_on.font_size = 64
		words_on.pixel_size = size
		words_on.outline_size = 0
		words_on.double_sided = false
		words_on.modulate = Color("f2d595")
		words_on.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		words_on.position = at + Vector3(0, 0, front * 0.05)
		words_on.rotation.y = PI if back else 0.0
		parent.add_child(words_on)


func _station() -> void:
	station.name = "CleanupStation"
	add_child(station)
	station.position = Layout.SERVICE + Vector3.UP * TOP
	station.rotation.y = PI # Its counter faces the avenue.
	var cabinet := Station.CABINET.instantiate() as Node3D
	station.add_child(cabinet)
	cabinet.scale = Vector3.ONE * Plan.DESK_SCALE
	var shown := Station.VAC.instantiate() as Node3D
	cabinet.add_child(shown)
	shown.position = Vector3(-0.59, 1.467, 0.28)
	shown.rotation.y = 0.34
	shown.scale = Vector3.ONE * 0.82
	station.add_child(sack)
	sack.setup(cabinet)
	Marquee.mount(station, Vector3.ZERO, false)


func _daylight() -> void:
	var world := WorldEnvironment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_sky.shader = preload("res://game/factory/valley/alpine.gdshader")
	_env.sky.sky_material = _sky
	# The alpine sky is a shader, so apply its energy at the environment level.
	_env.background_energy_multiplier = 1.1
	_sky.set_shader_parameter("sun", SUN)
	Vfx.configure_venue(_env, _low)
	# Grading comes from the halls. The frame time goes to the paper and the shadows.
	_env.set_meta(Vfx.WITHOUT, [&"ssr_enabled", &"ssil_enabled"])
	Vfx.set_venue_quality(_env, _low)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 0.50
	_env.fog_enabled = not _low
	_env.fog_density = 0.00095
	_env.fog_sky_affect = 0.0
	world.environment = _env
	add_child(world)
	add_child(_light)
	_light.basis = Basis.looking_at(-SUN)
	_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_light.shadow_enabled = not _low
	_light.directional_shadow_max_distance = 92
	# Two layers instead of four: the same picture for 320 fewer draws.
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_light.directional_shadow_split_1 = 0.25
	_light.light_angular_distance = 0.0
	add_child(_rim)
	_rim.rotation_degrees = Vector3(-14, 151, 0)
	_rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_rim.light_color = Color("ffb34c")
	sunset(0)


func sunset(way: float) -> void:
	var t := lerpf(DUSK, 1.0, way)
	_sky.set_shader_parameter("dusk", t)
	_rim.light_energy = t * 2.1
	_rim.light_color = Color("ffb652").lerp(Color("ff823e"), t)
	_env.fog_light_color = Color("e8c4a0").lerp(Color("c275a0"), t)
	_env.ambient_light_color = Color("c3c4ee").lerp(Color("cea5f0"), t)
	_light.light_color = Color("ffcb8c").lerp(Color("ff934d"), t)
	_light.light_energy = lerpf(2.25, 0.95, t)


static func elevation(z: float) -> float:
	return Layout.elevation(z)


func passable(p: Vector3, radius: float) -> bool:
	if not Layout.walkable(p, radius):
		return false
	if canals.blocked(p, radius):
		return false
	if Vector2(p.x-Layout.SQUARE.x,p.z-Layout.SQUARE.z).length() < 1.12+radius:
		return false
	if absf(absf(p.x-Layout.SQUARE.x)-1.86) < 0.18+radius and absf(p.z-Layout.SQUARE.z+2.5) < 0.18+radius:
		return false
	if absf(p.x-Layout.SERVICE.x) < 1.0+radius and absf(p.z-Layout.SERVICE.z) < 0.62+radius:
		return false
	if absf(p.x-Layout.STAND.x) < 1.74+radius and absf(p.z-Layout.STAND.z) < 0.88+radius:
		return false
	for pier in _piers:
		if absf(p.x - pier.x) < 1.9 + radius and absf(p.z - pier.z) < 1.58 + radius:
			return false
	for site in factories:
		if site.destroyed:
			continue
		var q := site.transform.affine_inverse() * p
		var x := absf(q.x)
		if x > Mill.WIDTH + 0.5 + radius or absf(q.z) > Mill.DEPTH + 0.5 + radius:
			continue
		if x > Mill.WIDTH - 0.5 - radius or q.z < -Mill.DEPTH + 0.5 + radius:
			return false
		if q.z > Mill.DEPTH - 0.5 - radius and x > 3.7 - radius:
			return false
		if absf(q.x - site.press_at.x) < Mill.PRESS_HALF.x + radius and absf(q.z - site.press_at.z) < Mill.PRESS_HALF.y + radius:
			return false
		var flat := Vector3(q.x,0,q.z)
		if flat.distance_to(site.core_at) < 1.31+radius:
			return false
		# The trunk is as large as it looks, and stands at an angle.
		var chest := (flat-site.trunk_at).rotated(Vector3.UP,-site.trunk_turn).abs()-Mill.TRUNK_HALF
		if Vector2(maxf(chest.x,0.0),maxf(chest.z,0.0)).length() < radius:
			return false
	return true


func _place(parent: Node3D, model: PackedScene, p: Vector3, yaw := 0.0,
		size := Vector3.ONE, shadow := false) -> Node3D:
	var prop := model.instantiate() as Node3D
	parent.add_child(prop)
	prop.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), p)
	for item in prop.find_children("*", "MeshInstance3D", true, false):
		(item as MeshInstance3D).cast_shadow = _shadow(shadow)
	return prop


func _shadow(on: bool) -> GeometryInstance3D.ShadowCastingSetting:
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on and not _low else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _repeat_mesh(parent: Node3D, model: PackedScene, part: String, poses: Array[Transform3D], shadow := false) -> void:
	# Batch the repeating arcade and curb sections, preserving the Blender materials.
	var source := model.instantiate() as Node3D
	var piece := source as MeshInstance3D
	if not piece:
		piece = source.find_child(part, true, false) as MeshInstance3D
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = piece.mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i] * piece.transform)
	source.free()
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.cast_shadow = _shadow(shadow)
	parent.add_child(view)


func _landscape() -> void:
	var g := group("AlpineBasin")
	_water.shader = FLOW
	_river.shader = FLOW
	_river.set_shader_parameter("river", true)
	_meadow.shader = preload("res://game/factory/valley/meadow.gdshader")
	var floor_mesh := _place(g, BASIN, Vector3.ZERO)
	(floor_mesh.find_child("WildflowerMeadow", true, false) as MeshInstance3D).material_override = _meadow
	(floor_mesh.find_child("MillRace", true, false) as MeshInstance3D).material_override = _river
	for side in 4:
		var yaw := side * PI * 0.5
		var front := Vector3.FORWARD.rotated(Vector3.UP, yaw)
		var across := Vector3.RIGHT.rotated(Vector3.UP, yaw)
		_place(g, RIDGE, front * 143, yaw, Vector3(1, 1.0 - 0.048 * side, 1))
		for k: int in [-1, 1]:
			var h := 1.05 + 0.11 * sin(side * 3.1 + k * 1.2)
			_place(g, TERRACE, front * 87 + across * k * 53, yaw, Vector3(1, h, 1))
	# Broad cataracts behind the mills, narrower outlets feeding the river on either side.
	_cascade(g, Vector3(-72, 9, -79.7), 0.07, Vector3(1.18, 1.07, 1))
	_cascade(g, Vector3(-24, 9, -80), -0.08, Vector3(1.53, 1.29, 1.12))
	_cascade(g, Vector3(22, 9, -79.7), 0.09, Vector3(0.96, 0.94, 0.86))
	_cascade(g, Vector3(76, 9, -82), -0.1, Vector3(0.83, 1.38, 1.08))
	for sign_x: int in [-1, 1]:
		_cascade(g, Vector3(80 * sign_x, -3.5, 27), -sign_x * PI / 2, Vector3(0.83, 1.23, 1))
		_cascade(g, Vector3(80 * sign_x, 0, -25), -sign_x * PI / 2, Vector3(1.65, 1.44, 1))
	_mill_race_banks(g)
	_terraces(g)
	g.bake(library)
	_groves(g)


## Pines, boulders and flowers on the meadow round the road, where nobody walks.
func _groves(g: Node3D) -> void:
	var chance := RandomNumberGenerator.new()
	chance.seed = 47
	var pines: Array[Transform3D] = []
	var stones: Array[Transform3D] = []
	var blooms: Array[Transform3D] = []
	var hues: Array[Color] = []
	for grove: Vector2 in [Vector2(-24, 45), Vector2(-33, 58), Vector2(-52, 47), Vector2(-61, 66), Vector2(-15, 66),
			Vector2(25, 47), Vector2(31, 62), Vector2(49, 45), Vector2(64, 57), Vector2(14, 69), Vector2(0, 76),
			Vector2(-66, 16), Vector2(66, 15), Vector2(-46, 76), Vector2(47, 77)]:
		for i in 6:
			var at := grove + Vector2.from_angle(chance.randf() * TAU) * (1.2 + 5.8 * sqrt(chance.randf()))
			var tall := chance.randf_range(3.4, 7.6)
			if _open_meadow(at, 2.6):
				pines.append(Transform3D(Basis(Vector3.UP, chance.randf() * TAU).scaled(Vector3(tall * 0.92, tall, tall * 0.92)), Vector3(at.x, -0.08, at.y)))
		for i in 4:
			var at := grove + Vector2.from_angle(chance.randf() * TAU) * chance.randf_range(3.0, 8.0)
			var wide := chance.randf_range(0.35, 1.5)
			if _open_meadow(at, 1.8):
				stones.append(Transform3D(Basis(Vector3.UP, chance.randf() * TAU).scaled(Vector3(wide, wide * 0.72, wide)), Vector3(at.x, -0.12, at.y)))
		var hue := [Color("e8708d"), Color("f2c55c"), Color("8f7fd6"), Color("f4ead2")][chance.randi() % 4] as Color
		for i in 22 if _low else 60:
			var at := grove + Vector2(chance.randfn(0.0, 4.2), chance.randfn(0.0, 3.0))
			if _open_meadow(at, 0.8):
				blooms.append(Transform3D(Basis(Vector3.UP, chance.randf() * TAU).scaled(Vector3.ONE * chance.randf_range(0.7, 1.35)), Vector3(at.x, 0, at.y)))
				hues.append(hue.lightened(chance.randf() * 0.25))
	_scatter(g, _pine(), pines, [], true)
	var rocks := preload("res://assets/props/rebuild/ocean_shore_rocks.glb").instantiate()
	var granite := StandardMaterial3D.new()
	granite.albedo_color = Color("7d6a70")
	granite.roughness = 0.92
	for kind in 2:
		var some: Array[Transform3D] = []
		for i in range(kind, stones.size(), 2):
			some.append(stones[i])
		_scatter(g, (rocks.get_node(["BoulderA", "BoulderB"][kind]) as MeshInstance3D).mesh, some, [], true).material_override = granite
	rocks.free()
	_scatter(g, _bloom(), blooms, hues, false)


static func _open_meadow(at: Vector2, room: float) -> bool:
	return absf(at.y - 27.0) > 7.8 + room and absf(at.x) < 78.0 and at.y < 82.0 \
			and not Rect2(-16.0, 34.0, 32.0, 18.5).grow(room).has_point(at) \
			and not Rect2(-56.0, 6.0, 112.0, 13.5).grow(room).has_point(at) \
			and not (absf(absf(at.x) - 44.0) < 7.0 + room and at.y < 39.0 + room)


func _scatter(g: Node3D, mesh: Mesh, poses: Array[Transform3D], hues: Array[Color], shadow: bool) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = not hues.is_empty()
	batch.mesh = mesh
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
		if batch.use_colors:
			batch.set_instance_color(i, hues[i])
	var view := MultiMeshInstance3D.new()
	view.multimesh = batch
	view.cast_shadow = _shadow(shadow)
	g.add_child(view)
	return view


## One metre tall: a trunk and five ragged skirts, darker underneath.
func _pine() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var ring := func(low: float, high: float, wide: float, narrow: float, points: int, turn: float, ragged: float, dark: Color, light: Color) -> void:
		for i in points:
			var foot: Array[Vector3] = []
			var top: Array[Vector3] = []
			for k in 2:
				var angle := turn + TAU * (i + k) / points
				var odd := float((i + k) % 2)
				foot.append(Vector3(cos(angle), 0, sin(angle)) * wide * (1.0 - ragged * odd) + Vector3.UP * (low + 0.028 * odd * ragged * 4.0))
				top.append(Vector3(cos(angle), 0, sin(angle)) * narrow + Vector3.UP * high)
			for corner in [[foot[0], dark], [top[0], light], [foot[1], dark], [foot[1], dark], [top[0], light], [top[1], light]]:
				tool.set_color(corner[1])
				tool.add_vertex(corner[0])
	ring.call(0.0, 0.2, 0.038, 0.03, 6, 0.0, 0.0, Color("4b3230"), Color("6b4638"))
	for tier in 5:
		var up := 0.12 + tier * 0.158
		var wide := 0.235 - tier * 0.037
		ring.call(up, up + (0.27 if tier < 4 else 0.248), wide, 0.026 if tier < 4 else 0.0, 12, tier * 0.7, 0.24,
				Color("1f4a42"), Color("3f7a58").lightened(tier * 0.03))
	tool.generate_normals()
	var needles := StandardMaterial3D.new()
	needles.vertex_color_use_as_albedo = true
	needles.vertex_color_is_srgb = true
	needles.roughness = 0.9
	needles.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(needles)
	return tool.commit()


## Three small heads on leaves.
func _bloom() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	for i in 3:
		var angle := TAU * i / 3.0
		var out := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3.UP.cross(out)
		var head := out * 0.1 + Vector3.UP * (0.24 + 0.07 * i)
		for k in 5:
			var a := TAU * k / 5.0
			var b := TAU * (k + 1) / 5.0
			for p: Vector3 in [head + Vector3.UP * 0.035, head + Vector3(cos(a), 0, sin(a)) * 0.075, head + Vector3(cos(b), 0, sin(b)) * 0.075]:
				tool.set_color(Color.WHITE)
				tool.add_vertex(p)
		for p: Vector3 in [side * -0.05, head, side * 0.05]:
			tool.set_color(Color(0.16, 0.42, 0.2))
			tool.add_vertex(p)
	tool.generate_normals()
	var petals := StandardMaterial3D.new()
	petals.vertex_color_use_as_albedo = true
	petals.vertex_color_is_srgb = true
	petals.roughness = 0.85
	petals.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(petals)
	return tool.commit()


func _mill_race_banks(g: Shop) -> void:
	# Break the running bond where the road decks and their parapets meet the banks.
	var start := -92.0
	for bridge: float in BRIDGES:
		_bank_span(g, start, bridge - 6.31)
		start = bridge + 6.31
	_bank_span(g, start, 92.0)


func _bank_span(g: Shop, start: float, end: float) -> void:
	var stones := ceili((end - start) / (2.05 if _low else 1.65))
	var span := (end - start) / stones
	var palette := [Color("6f6462"), Color("837372"), Color("94847f"), Color("746b73")]
	for side: float in [-1.0, 1.0]:
		var bank := 27.0 + 5.0 * side
		# A submerged toe and staggered, tapered courses dress the exported cutting.
		g.block(Vector3((start + end) * 0.5, -3.64, bank - 0.29 * side),
				Vector3(end - start, 0.65, 0.78), palette[0])
		for course in 6:
			var stagger := 0.0 if course % 2 == 0 else span * 0.5
			for i in stones + 1:
				var left := maxf(start, start + i * span - stagger)
				var right := minf(end, start + (i + 1) * span - stagger)
				if right - left < 0.08:
					continue
				var y := -3.2 + 0.59 * course
				var z := bank - side * (0.37 - 0.035 * course)
				var stone: Color = palette[(i + 3 * course + int(side + 1)) % palette.size()]
				g.block(Vector3((left + right) * 0.5, y, z),
						Vector3(right - left - 0.025, 0.565, 0.72), stone)
		for i in stones:
			var x := start + (i + 0.5) * span
			g.block(Vector3(x, -0.055, bank), Vector3(span - 0.022, 0.27, 0.91),
					Color("b09a87").lightened(0.035 * (i % 4)))
			if i % 4 == 1 or i in [0, stones - 1]:
				g.block(Vector3(x, 0.092, bank - 0.15 * side),
						Vector3(0.20, 0.065, 0.58), Shop.BRASS.lerp(GOLD, 0.32))


func _cascade(parent: Node3D, p: Vector3, yaw: float, size: Vector3) -> void:
	var fall := _place(parent, FALLS, p, yaw, size)
	(fall.find_child("Whitewater", true, false) as MeshInstance3D).material_override = _water


func _terraces(g: Shop) -> void:
	var spans: Array[Transform3D] = []
	for i in range(-5, 6):
		spans.append(Transform3D(Basis.from_scale(Vector3(Layout.BAY/12.0,1,1)), Vector3(i * Layout.BAY, 9, -84)))
	_repeat_mesh(g, AQUEDUCT, "Arcade", spans)
	_repeat_mesh(g, AQUEDUCT, "Parapet", spans)
	for i in 2:
		var vent := Mill.stack_model(i == 1)
		g.add_child(vent)
		vent.position = Vector3(-8 + i * 16, 18, -84)
		vent.scale = Vector3(1.23, 1.52 if i == 0 else 1.04, 1.23)


## One slab of the halls' polished floor. `tilt` lifts its north end.
func _deck(parent: Node3D, middle: Vector3, size: Vector2, terrace: bool, tilt := 0.0) -> void:
	var slab := BoxMesh.new()
	slab.size = Vector3(size.x, 0.3, size.y)
	var stone := _stone(terrace)
	slab.material = stone
	var view := MeshInstance3D.new()
	view.mesh = slab
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	view.basis = Basis(Vector3.RIGHT, tilt)
	view.position = middle + view.basis.y * (TOP - 0.15)


func _stone(terrace: bool) -> ShaderMaterial:
	var kind: Array = decks[int(terrace)]
	if kind.is_empty():
		var stone := ShaderMaterial.new()
		stone.shader = DECK
		stone.set_shader_parameter("venue", 8)
		stone.set_shader_parameter("quiet_light", _low)
		stone.set_shader_parameter("stone", FLOOR)
		stone.set_shader_parameter("rim", RIM)
		stone.set_shader_parameter("polished", true)
		stone.set_shader_parameter("base_roughness", 0.29)
		stone.set_shader_parameter("base_metallic", 0.31)
		# No carriage passes on this floor.
		stone.set_shader_parameter("carriage_span", Vector2(2000, 2001))
		kind.append(stone)
	return kind[0]


## A brass line let into the floor.
func _inlay(parent: Shop, a: Vector2, b: Vector2, width := 0.055, y := 0.0) -> void:
	var middle := (a + b) * 0.5
	var size := (b - a).abs()
	parent.part(Shop.GILT, Vector3(middle.x, y + TOP + 0.002, middle.y), Vector3(maxf(size.x, width), 0.006, maxf(size.y, width)), GOLD)


## Teal posts, a brass handrail and a kick rail: the balustrade of the quays.
func _rail(parent: Shop, a: Vector2, b: Vector2, y := 0.0) -> void:
	var run := a.distance_to(b)
	if run < 0.4:
		return
	var bays := maxi(1, roundi(run / 2.2))
	var along := Vector3((b - a).x, 0, (b - a).y)
	var middle := Vector3((a.x + b.x) * 0.5, y, (a.y + b.y) * 0.5)
	var size := along.abs()
	parent.block(middle + Vector3.UP * 0.12, size + Vector3(0.22, 0.24, 0.22), Color("2b2438"))
	parent.part(Shop.GILT, middle + Vector3.UP * 1.0, size + Vector3(0.09, 0.075, 0.09), GOLD)
	parent.block(middle + Vector3.UP * 0.62, size + Vector3(0.035, 0.035, 0.035), Shop.TEAL)
	parent.block(middle + Vector3.UP * 0.38, size + Vector3(0.035, 0.035, 0.035), Shop.TEAL)
	for i in bays + 1:
		var foot := Vector3(a.x, y, a.y) + along * (float(i) / bays)
		parent.drum(foot + Vector3.UP * 0.53, 0.055, 1.06, Shop.TEAL)
		parent.ball(foot + Vector3.UP * 1.1, Vector3.ONE * 0.16, GOLD)


func _roads() -> void:
	var road := group("Paving")
	var lamps: Array[Transform3D] = []
	var curbs: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var spans: Array[Transform3D] = []
	var half := Layout.ROAD_HALF
	_deck(road, Vector3(0,0,13), Vector2(109,11), false)
	_deck(road, Vector3(0,0,44.2), Vector2(29.6,12.4), false)
	for x: float in BRIDGES:
		_deck(road, Vector3(x,0,28.25), Vector2(12,19.5), false)
	for site in factories:
		var door := site.threshold()
		var up := door.y > 0.0
		# The workshop has the same floor. It goes when the workshop goes.
		_deck(site.shell, Vector3.ZERO, Vector2(23.4,17.4), up)
		assert(is_equal_approx(elevation(door.z),door.y))
		assert(is_zero_approx(door.x - snappedf(door.x,Layout.BAY)))
		var north := Layout.RAMP_FOOT if up else door.z - 0.3
		_deck(road, Vector3(door.x,0,(7.5+north)*0.5), Vector2(2*half,7.5-north), false)
		for side: int in [-1,1]:
			var x := door.x+side*(half+0.12)
			_inlay(road, Vector2(door.x+side*(half-0.32),7.4), Vector2(door.x+side*(half-0.32),north+0.4))
			# The rail stops where the first canal runs beside the road.
			_rail(road, Vector2(x,7.6), Vector2(x,north+(0.2 if up else 0.9)))
			lamps.append(Transform3D(Basis(Vector3.UP,PI if side>0 else 0.0),Vector3(door.x+side*(half+0.45),0,6.6)))
		if up:
			var rise := (Layout.RAMP_FOOT-Layout.RAMP_HEAD)
			_deck(road, Vector3(door.x,4.5,(Layout.RAMP_FOOT+Layout.RAMP_HEAD)*0.5), Vector2(2*half,sqrt(rise*rise+81.0)), true, atan(9.0/rise))
			_deck(road, Vector3(door.x,9,(Layout.RAMP_HEAD+door.z)*0.5), Vector2(2*half,Layout.RAMP_HEAD-door.z+0.3), true)
			for side: int in [-1,1]:
				_rail(road, Vector2(door.x+side*(half+0.12),Layout.RAMP_HEAD), Vector2(door.x+side*(half+0.12),door.z+0.9), 9.0)
				for j in 18:
					var z := -36.5-j
					var edge := Vector3(door.x+side*(half+0.29),elevation(z),z)
					var angle := Vector3(atan(0.5),0,0)
					road.block(edge,Vector3(0.56,0.46,1.115),STONE,angle)
					road.block(edge+Vector3.UP*0.27,Vector3(0.57,0.09,1.115),GOLD,angle)
					if j%5 == 1:
						lamps.append(Transform3D(Basis(Vector3.UP,PI if side>0 else 0.0),edge))
	# Balustrades close the square and the forecourt. Nobody meets an unseen wall.
	var west := -54.4
	var gaps := [-48.0,-16.0,16.0,48.0]
	for x: float in gaps:
		_rail(road, Vector2(west,7.6), Vector2(x-half-0.12,7.6))
		west = x+half+0.12
	_rail(road, Vector2(west,7.6), Vector2(54.4,7.6))
	for side: int in [-1,1]:
		_rail(road, Vector2(side*54.4,7.6), Vector2(side*54.4,18.4))
		_rail(road, Vector2(side*5.95,18.4), Vector2(side*54.4,18.4))
		_rail(road, Vector2(side*5.95,18.4), Vector2(side*5.95,21.4))
		_rail(road, Vector2(side*5.95,33.0), Vector2(side*5.95,37.8))
		_rail(road, Vector2(side*5.95,37.8), Vector2(side*14.8,37.8))
		_rail(road, Vector2(side*14.8,37.8), Vector2(side*14.8,50.4))
		_rail(road, Vector2(0,50.4), Vector2(side*14.8,50.4))
		_inlay(road, Vector2(side*1.15,49.8), Vector2(side*1.15,17.2))
		_inlay(road, Vector2(side*5.1,37.6), Vector2(side*5.1,18.6))
		_inlay(road, Vector2(side*3.4,17.6), Vector2(side*53.8,17.6))
		_inlay(road, Vector2(side*3.4,8.4), Vector2(side*53.8,8.4))
		_inlay(road, Vector2(side*14.0,49.6), Vector2(side*14.0,38.6))
		for z in [20.0,36.0]:
			lamps.append(Transform3D(Basis(Vector3.UP,PI if side>0 else 0.0),Vector3(side*5.8,0,z)))
		for x: float in [12.0,32.0]:
			lamps.append(Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(side*x,0,18.1)))
		lamps.append(Transform3D(Basis(Vector3.UP,-PI*0.5),Vector3(side*11,0,50.0)))
		for spot: Vector3 in [Vector3(5,3.6,20),Vector3(12,3.6,17.2),Vector3(32,3.6,17.2),Vector3(11,3.6,48.8)]:
			_glow(Vector3(side*spot.x,spot.y,spot.z))
	for x: float in BRIDGES:
		for side: int in [-1,1]:
			var sx := x+side*5.8
			for z: int in [21,27,33]:
				curbs.append(Transform3D(Basis.IDENTITY,Vector3(x+side*6.24,0,z)))
			for z in range(22,33,2):
				posts.append(Transform3D(Basis.IDENTITY,Vector3(sx,0.02,z)))
				if z < 32:
					spans.append(Transform3D(Basis.IDENTITY,Vector3(sx,0.02,z+1)))
	_repeat_mesh(road,CURB,"Coping",curbs)
	_repeat_mesh(road,LAMP,"Gaslight",lamps,true)
	_repeat_mesh(road,PARAPET,"Post",posts)
	_repeat_mesh(road,PARAPET,"Span",spans,true)
	for kind in 3:
		var hedges: Array[Transform3D] = []
		for i in 14:
			if i % 3 == kind:
				# Turning every other section doubles the variety of the three models.
				hedges.append(Transform3D(Basis(Vector3.UP,PI*0.5+PI*(i%2)),Vector3(-14.3+2.2*i,0,51.8)))
		_repeat_mesh(road,HEDGE,"Hedge"+"ABC"[kind],hedges)
	road.bake(library)


## Warm light under the lamps, as along the quays. Low graphics keep the lamps only.
func _glow(at: Vector3) -> void:
	if _low:
		return
	var glow := OmniLight3D.new()
	glow.position = at
	glow.light_color = Color("ffc36e")
	glow.light_energy = 2.1
	glow.omni_range = 9.0
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 55.0
	add_child(glow)


func _viaduct() -> void:
	var g := group("StoneViaduct")
	var arches: Array[Transform3D] = []
	var span := Basis.from_scale(Vector3(Layout.BAY/12,1,1))
	for i in range(-5,6):
		var center := Vector3(i*Layout.BAY,0,Layout.ARCADE_Z)
		arches.append(Transform3D(span,center))
		for side: int in [-1,1]:
			_piers.append(center+Vector3.RIGHT*side*Layout.BAY*0.5)
			g.block(center+Vector3(0,9.39,side*0.76),Vector3(Layout.BAY,0.14,0.16),GOLD)
	_repeat_mesh(g,AQUEDUCT,"Arcade",arches,true)
	_repeat_mesh(g,AQUEDUCT,"Parapet",arches)
	g.bake(library)
	var consist := TRAIN.instantiate() as Node3D
	for label: String in ["Locomotive", "Mango", "Raspberry", "Lagoon"]:
		var car := group(label)
		var body := consist.find_child(label, true, false) as MeshInstance3D
		body.owner = null
		body.reparent(car, false)
		body.position = Vector3.ZERO
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_train.append(car)
	consist.free()
	_steam = Stream.new()
	_train[0].add_child(_steam)
	_steam.position = Vector3(1.29, 3.35, 0)
	_steam.rotation.y = PI
	_steam.scale = Vector3(0.74, 0.58, 0.65)
	_steam.setup(Stream.SMOKE, Color("ffe3bf"), 6 if _low else 13, 6.0, _calm)


func _cableway() -> void:
	var g := group("HighWire")
	for side: int in [-1, 1]:
		g.beam(Vector3(-80, _cable_height(-80), 13 + side),
				Vector3(80, _cable_height(80), 13 + side), 0.12, INK)
		var x := 78.0 * side
		var tower := _place(g, PYLON, Vector3(x, 0, 13))
		tower.name = "WestPylon" if side < 0 else "EastPylon"
		var shaft := tower.find_child("PylonShaft", true, false) as Node3D
		var crown := tower.find_child("PylonCrown", true, false) as Node3D
		# Extend the truss to cable height while keeping the pulley circles and lantern intact.
		var crown_y := _cable_height(x) - 1.125
		shaft.scale.y = (crown_y - shaft.position.y) / (crown.position.y - shaft.position.y)
		crown.position.y = crown_y
	g.bake(library)
	for i in 14:
		var bucket := group("Bucket%d" % i)
		var skip := _place(bucket, SKIP, Vector3.ZERO)
		var body := skip as MeshInstance3D
		if not body:
			body = skip.find_child("CableSkip", true, false) as MeshInstance3D
		for surface in body.mesh.get_surface_count():
			var mat := body.mesh.surface_get_material(surface) as StandardMaterial3D
			if mat and mat.resource_name == "Cargo":
				var fill := mat.duplicate() as StandardMaterial3D
				fill.albedo_color = Stream.SPECTRUM[i % 7]
				body.set_surface_override_material(surface, fill)
		_buckets.append(bucket)


static func _cable_height(x: float) -> float:
	return 26.0 + x / 16.0


func _vehicle() -> void:
	collector = group("RailCollector", Layout.PARKING)
	var body := COLLECTOR.instantiate() as Node3D
	collector.add_child(body)
	body.scale = Vector3.ONE * 0.84
	body.position.y = 0.04
	brush = body.find_child("SweeperRoller", true, false) as Node3D


func advance(dt: float, clock: float) -> void:
	for mill in factories:
		mill.advance(dt, clock)
		if mill.quiet > 0.0 and mill.quiet < Mill.QUIET_TIME + 1.0:
			canals.clear(mill.index, smoothstep(0.0, Mill.QUIET_TIME, mill.quiet))
			sun.light_lock(mill.index, smoothstep(1.3, 2.3, mill.quiet))
	var flow_time := clock * (0.16 if _calm else 1.0)
	_water.set_shader_parameter("flow_time", flow_time)
	_river.set_shader_parameter("flow_time", flow_time)
	var t := clock * (0.28 if _calm else 1.0)
	_steam.advance(clock)
	for i in _train.size():
		var x := fposmod(t*7.2-i*4.5+68,176.0)-88
		_train[i].position = Vector3(x,9.45,Layout.ARCADE_Z)
	canals.advance(clock)
	for i in _buckets.size():
		var u := fposmod(t * 0.018 + i / 14.0, 2.0)
		var x := (1.0 - absf(u - 1.0)) * 160 - 80
		_buckets[i].position = Vector3(x, _cable_height(x), 12 if u < 1 else 14)
