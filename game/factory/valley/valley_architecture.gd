extends Node3D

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
const SERVICE = preload("res://game/factory/valley/assets/valley_service.glb")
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
var _low: bool
var _calm: bool
var _env := Environment.new()
var _sky := ShaderMaterial.new()
var _light := DirectionalLight3D.new()
var _rim := DirectionalLight3D.new()
var _rng := RandomNumberGenerator.new()
var _train: Array[Shop] = []
var _steam: Stream
var _buckets: Array[Shop] = []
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
	_rng.seed = 6026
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
	_place(square, SERVICE, Layout.SERVICE + Vector3.UP * 0.05)
	_tonic_stand(square)
	for booth in [true, false]:
		var signboard := Label3D.new()
		signboard.position = Layout.SERVICE + Vector3(0, 3.62, 0.32) if booth else Layout.SQUARE + Vector3.UP * 2.56
		signboard.text = "CLEANUP SERVICE" if booth else "MASTER DETONATOR"
		signboard.font_size = 64
		signboard.pixel_size = 0.0043 if booth else 0.0051
		signboard.modulate = Shop.CREAM
		signboard.outline_size = 12
		signboard.outline_modulate = Shop.INK
		signboard.double_sided = true
		square.add_child(signboard)
		if not booth:
			signboard.billboard = BaseMaterial3D.BILLBOARD_ENABLED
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
	var words := Label3D.new()
	words.text = "BEFORE THE FIGHT"
	words.position = Layout.STAND + Vector3(0, 3.17, 1.272)
	words.font_size = 64
	words.pixel_size = 0.0044
	words.modulate = Shop.CREAM
	words.outline_size = 10
	words.outline_modulate = Shop.INK
	square.add_child(words)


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
	# Nothing here is a mirror. The frame time goes to the paper and the shadows.
	_env.adjustment_saturation = 1.24
	_env.adjustment_contrast = 1.12
	_env.ssr_enabled = false
	_env.ssil_enabled = false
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
	_light.light_angular_distance = 0.0
	add_child(_rim)
	_rim.rotation_degrees = Vector3(-14, 151, 0)
	_rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_rim.light_color = Color("ffb34c")
	sunset(0)


func sunset(t: float) -> void:
	_sky.set_shader_parameter("dusk", t)
	_rim.visible = t > 0
	_rim.light_energy = t * 2.1
	_rim.light_color = Color("ffb652").lerp(Color("ff823e"), t)
	_env.fog_light_color = Color("e8c4a0").lerp(Color("c275a0"), t)
	_env.ambient_light_color = Color("c3c4ee").lerp(Color("cea5f0"), t)
	_light.light_color = Color("ffcb8c").lerp(Color("ff934d"), t)
	_light.light_energy = lerpf(2.25, 0.95, t)


static func elevation(z: float) -> float:
	return Layout.elevation(z)


static func bridge_x(x: float) -> float:
	return clampf(roundf(x / 44.0), -1, 1) * 44.0


func passable(p: Vector3, radius: float) -> bool:
	if absf(p.x) > 79 or absf(p.z) > 79:
		return false
	if p.z > 22 - radius and p.z < 32 + radius and absf(p.x - bridge_x(p.x)) > 5.6 - radius:
		return false
	if canals.blocked(p, radius):
		return false
	if Vector2(p.x-Layout.SQUARE.x,p.z-Layout.SQUARE.z).length() < 1.12+radius:
		return false
	if absf(p.x-Layout.SERVICE.x) < 2.25+radius and absf(p.z-Layout.SERVICE.z) < 1.12+radius:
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
		if absf(q.x + 7) < 3.8 + radius and absf(q.z + 3) < 1.55 + radius:
			return false
		var flat := Vector3(q.x,0,q.z)
		if flat.distance_to(Mill.CORE) < 1.31+radius or flat.distance_to(Mill.TRUNK) < 0.94+radius:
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


func _pave(road: Shop, start: Vector3, normal: Vector3, length_m: int, width: float) -> void:
	# Each row ends at the surveyed grade break. Offset the bed along its normal
	# so the top faces meet exactly, including the ramp's two landings.
	var across := Vector3.UP.cross(normal)
	var columns := ceili(width / (1.3 if _low else 0.78))
	var stride := width / columns
	for j in length_m:
		var a := start + normal * j
		var b := a + normal
		a.y = elevation(a.z)
		b.y = elevation(b.z)
		var center := (a + b) * 0.5
		var slope := atan(a.y - b.y)
		var rotation3 := Vector3(slope, atan2(normal.x,normal.z), 0)
		var up := Basis.from_euler(rotation3).y
		var run := a.distance_to(b)
		# Lap the mortar at the two slope changes. The normal offset shifts
		# the upper lip by 9 mm horizontally at the 1:2 grade.
		var bed_run := run+0.04 if slope > 0.0 else run
		road.block(center - up*0.127, Vector3(width,0.294,bed_run), Color("383449"), rotation3)
		var stagger := 0.5 if j%2 else 0.0
		for k in range(-1 if stagger > 0 else 0,columns):
			var lo := maxf(0, k+stagger)*stride
			var hi := minf(columns,k+1+stagger)*stride
			var p := center + across*((lo+hi-width)*0.5)
			var tone := Color("474354").lightened(_rng.randf_range(0.025,0.216))
			road.block(p + up*0.015, Vector3(hi-lo-0.019,0.06,run-0.017),tone,rotation3)


func _roads() -> void:
	var road := group("Cobblestones")
	var lamps: Array[Transform3D] = []
	var curbs: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var spans: Array[Transform3D] = []
	for site in factories:
		var door := site.threshold()
		var normal := site.outward()
		var length_m := roundi((8.0 - door.z) / normal.z)
		assert(is_equal_approx(elevation(door.z),door.y))
		var crossing := door + normal*((Layout.ARCADE_Z-door.z)/normal.z)
		assert(is_zero_approx(crossing.x - snappedf(crossing.x,Layout.BAY)))
		_pave(road,door,normal,length_m,2*Layout.ROAD_HALF)
		if door.y > 0:
			for side: int in [-1,1]:
				for j in 18:
					var z := -36.5-j
					var edge := Vector3(door.x+side*(Layout.ROAD_HALF+0.29),elevation(z),z)
					var angle := Vector3(atan(0.5),0,0)
					road.block(edge,Vector3(0.56,0.46,1.115),STONE,angle)
					road.block(edge+Vector3.UP*0.27,Vector3(0.57,0.09,1.115),GOLD,angle)
					if j%5 == 1:
						lamps.append(Transform3D(Basis(Vector3.UP,PI if side>0 else 0.0),edge))
	_pave(road,Vector3(0,0,8),Vector3.BACK,10,108)
	for x: float in BRIDGES:
		_pave(road, Vector3(x,0,18),Vector3.BACK,20,12)
		_pave(road, Vector3(x,0,48),Vector3.BACK,27,12)
		for side: int in [-1,1]:
			var sx := x+side*5.8
			for z: int in [21,27,33,51,57,63,69]:
				curbs.append(Transform3D(Basis.IDENTITY,Vector3(x+side*6.24,0,z)))
			for z in range(22,33,2):
				posts.append(Transform3D(Basis.IDENTITY,Vector3(sx,0.02,z)))
				if z < 32:
					spans.append(Transform3D(Basis.IDENTITY,Vector3(sx,0.02,z+1)))
			for z: int in [20,35,55,66]:
				lamps.append(Transform3D(Basis(Vector3.UP, PI if side>0 else 0.0),Vector3(sx,0,z)))
	_pave(road,Vector3(0,0,38),Vector3.BACK,10,100)
	_repeat_mesh(road,CURB,"Coping",curbs)
	_repeat_mesh(road,LAMP,"Gaslight",lamps,true)
	_repeat_mesh(road,PARAPET,"Post",posts)
	_repeat_mesh(road,PARAPET,"Span",spans,true)
	for kind in 3:
		var hedges: Array[Transform3D] = []
		for i in 20:
			if i % 10 % 3 == kind:
				var side := -1 if i < 10 else 1
				# Turning every other section doubles the variety of the three models.
				hedges.append(Transform3D(Basis(Vector3.UP,PI*(i%2)),Vector3(side*9.24,0,51.8+2.2*(i%10))))
		_repeat_mesh(road,HEDGE,"Hedge"+"ABC"[kind],hedges)
	road.bake(library)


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
	collector = group("RailCollector", Vector3(-2.75, 0, 65.65))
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
