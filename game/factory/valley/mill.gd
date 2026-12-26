extends Node3D

const Layout = preload("res://game/factory/valley/layout.gd")
const Shop = preload("res://game/factory/valley/workshop.gd")
const Lock = preload("res://game/factory/valley/lock.gd")
const Stream = preload("res://game/factory/valley/paper_stream.gd")
const CREST = preload("res://game/factory/valley/assets/sun_clock_emblem.glb")
const TRUNK_MODEL = preload("res://game/factory/valley/assets/dynamite_trunk.glb")
const PRESS = preload("res://game/factory/valley/assets/mill_roller_press.glb")
const HALL = preload("res://game/factory/valley/assets/valley_mill_hall.glb")
const CLOCK = preload("res://game/factory/valley/assets/valley_clocktower.glb")
const PACK = preload("res://game/factory/valley/assets/valley_pack_works.glb")
const STACKS = preload("res://game/factory/valley/assets/valley_smokestack.glb")
const WHEEL = preload("res://game/factory/valley/assets/valley_waterwheel.glb")
const OUTFALL = preload("res://assets/props/rebuild/valley_outfall.glb")
const PEDESTAL = preload("res://assets/props/rebuild/valley_core_pedestal.glb")
const DEBRIS = preload("res://game/factory/valley/assets/valley_debris.glb")
const TITLES := ["Waterwheel Paper Mill", "Sun Clocktower Works", "Ribbon Roller Press", "Sky Packaging Works"]
const PAINT := [Color("007d83"), Color("ba2842"), Color("e94b99"), Color("168cc8")]
const PAPER := [Color("ff398f"), Color("ffbd16"), Color("19ddeb"), Color("aa51fa")]
const GOLD := Shop.GOLD
const INK := Shop.INK
const FLAG = preload("res://game/factory/valley/assets/valley_flag.glb")
const FLAG_SHADER = preload("res://game/factory/valley/flag.gdshader")
## Seconds until a finished workshop has gone quiet and its canal runs clear.
const QUIET_TIME := 6.0
## Every workshop is laid out differently: where its trunk and core stand, how
## the trunk is turned, and which side the roller press fills.
const TRUNKS := [Vector3(-5, 0, 2), Vector3(5, 0, 2), Vector3(1, 0, -5.5), Vector3(-6, 0, -4.5)]
const TURNS := [0.43, -0.43, 0.0, 0.43]
const CORES := [Vector3(5, 0, -4), Vector3(-5, 0, -4), Vector3(-5, 0, 2.6), Vector3(5.5, 0, 2.6)]
const PRESSES := [Vector3(-7, 0, -3), Vector3(7, 0, -3), Vector3(-7, 0, -3), Vector3(7, 0, -3)]
const PRESS_HALF := Vector2(3.8, 1.55)
const TRUNK_HALF := Vector3(1.80, 0, 1.18)
## Where the flag poles stand on each roof.
const FLAG_FEET := [Vector3(10.6, 10.2, 7.6), Vector3(10.6, 10.2, 7.6), Vector3(10.6, 10.2, 7.6), Vector3(10.6, 10.2, 7.6)]
const DOOR := Vector3(0, 0, 11)
const WIDTH := 12.0
const DEPTH := Layout.GATE_Z
var _rolls: Array[Node3D] = []
var _crest: Node3D
var _flash: OmniLight3D
var _shafts: ShaderMaterial
var _pool: ShaderMaterial
var index: int
var trunk_at: Vector3
var trunk_turn: float
var core_at: Vector3
var press_at: Vector3
var low: bool
var reduced: bool
var meshes: Array[Mesh]
var trunk: Shop
var core: Shop
var star: Shop
var ring: Shop
var shell: Shop
var ruins: Shop
var plume: Stream
var armed := false
var taken := false
var pointer: Shop
var pins: Array[Shop] = []
var destroyed := false
## Seconds since the armed workshop stopped, or 0 while it still runs.
var quiet := 0.0
## How hard its lock drives the machines right now. 1 is as always.
var effort := 1.0
var _work := 1.0
var _cloths: Array[Node3D] = []
var _bunting := ShaderMaterial.new()
var age := 0.0
var _flying: Array[Shop] = []
var _spin: Array[Shop] = []
var _streams: Array[Stream] = []
var _smoke: Array[Stream] = []
var _burst_layers: Array[Stream] = []
var _origins: Array[Transform3D] = []


func threshold() -> Vector3:
	return transform * (Vector3.BACK * DEPTH)


func outward() -> Vector3:
	return basis.z.normalized()


func _group(title: String, p: Vector3, loose := false) -> Shop:
	var g := Shop.new()
	g.name = title
	g.position = p
	add_child(g)
	if loose:
		_flying.append(g)
	return g


func _stream(mode: int, p: Vector3, color: Color, count: int, height: float) -> Stream:
	var s := Stream.new()
	add_child(s)
	s.position = p
	s.setup(mode, color, maxi(6, floori(count / 3.0)) if low else count, height, reduced)
	return s


func setup(id: int, library: Array[Mesh], cheap: bool, calm: bool) -> void:
	index = id
	trunk_at = TRUNKS[id]
	trunk_turn = TURNS[id]
	core_at = CORES[id]
	press_at = PRESSES[id]
	name = TITLES[id].replace(" ", "")
	low = cheap
	reduced = calm
	meshes = library
	shell = _group("MillHall", Vector3.ZERO)
	_buildings()
	_hall()
	_roof()
	_machinery(PAPER[id])
	_treasure()
	_flags()
	for child in get_children():
		if child is Shop:
			child.bake(meshes, not low and child == shell)


# Extract a named moving part, keeping its authored pivot but discarding layout offsets.
static func _part(source: Node3D, label: String) -> MeshInstance3D:
	var item := source.find_child(label, true, false) as MeshInstance3D
	item.owner = null
	item.get_parent().remove_child(item)
	item.position = Vector3.ZERO
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item


static func stack_model(tall: bool) -> MeshInstance3D:
	var pair := STACKS.instantiate() as Node3D
	var vent := _part(pair, "TallStack" if tall else "ShortStack")
	pair.free()
	return vent


func _enamel(piece: MeshInstance3D) -> void:
	# Only the lacquer varies across sites. Never recolour the shared metalwork or glass.
	for i in piece.mesh.get_surface_count():
		var mat := piece.mesh.surface_get_material(i) as StandardMaterial3D
		if mat and mat.resource_name.contains("enamel"):
			var local := mat.duplicate() as StandardMaterial3D
			local.albedo_color = PAINT[index]
			piece.set_surface_override_material(i, local)


## The trunk and the lock wear the workshop's colour too. The brass, the gold
## ticks and the face stay the same at all four.
func _dye(piece: MeshInstance3D, coats: Dictionary) -> MeshInstance3D:
	for i in piece.mesh.get_surface_count():
		var mat := piece.mesh.surface_get_material(i) as StandardMaterial3D
		if mat and mat.resource_name in coats:
			var local := mat.duplicate() as StandardMaterial3D
			local.albedo_color = coats[mat.resource_name]
			piece.set_surface_override_material(i, local)
	return piece


func _buildings() -> void:
	var hall := HALL.instantiate() as Node3D
	var facade := _part(hall, "MillFacade")
	shell.add_child(facade)
	_enamel(facade)
	if not low:
		facade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var wings := _part(hall, "SideCupolas")
	shell.add_child(wings)
	_enamel(wings)
	var tower := _group("Crown", Vector3.UP * 10.5, true)
	if index == 1:
		tower.add_child(CLOCK.instantiate())
		_mount_crest(tower, Vector3(0, 17.5, 5.9), 4.3)
	elif index == 3:
		tower.add_child(PACK.instantiate())
	else:
		var roof := _part(hall, "MillRoof")
		tower.add_child(roof)
		_enamel(roof)
		_mount_crest(tower, Vector3(0, 3.1, 5.3), 2.35)
	if index == 2:
		var roll := _part(hall, "ExteriorRoll")
		for i in 2:
			var roller := _group("PaperRoll%d" % i, Vector3(7, 3.2 + i * 3.1, 11), true)
			roller.add_child(roll if i == 0 else roll.duplicate())
			_spin.append(roller)
	hall.free()


func _hall() -> void:
	shell.block(Vector3(0, -0.04, 0), Vector3(24, 0.12, 18), Color("352522"))
	for z: int in [-8, -3, 2, 7]:
		for side: int in [-1, 1]:
			var p := Vector3(side * 4.8, 6.85 + 0.22 * cos(z), z)
			shell.drum(p + Vector3.UP * 1.35, 0.046, 2.7, Shop.BRASS)
			shell.part(Shop.FLARE, p, Vector3(1.28, 0.48, 1.28), Shop.BRASS)
			shell.drum(p + Vector3.DOWN * 0.21, 0.67, 0.075, GOLD)
			shell.lamp(p + Vector3.DOWN * 0.42, Vector3.ONE * 0.77, Shop.CREAM)
			if not low and z == 2:
				var glow := OmniLight3D.new()
				glow.position = p + Vector3.DOWN * 0.68
				glow.light_color = Color("ffb961")
				glow.light_energy = 2.6
				glow.omni_range = 9.5
				shell.add_child(glow)
	for z: int in [-6, 0, 6]:
		if not low or z == 0:
			_sunbeam(Vector3(11.68, 6.7, z))
	var parts := DEBRIS.instantiate() as Node3D
	var gear := _part(parts, "Gear")
	parts.free()
	for j in 2:
		var cog := _group("BrassGear%d" % j, Vector3(signf(press_at.x) * (7 - 5.54 * j), 5, -7.5), true)
		cog.add_child(gear if j == 0 else gear.duplicate())
		cog.rotation.z = j * PI / 24
		_spin.append(cog)


func _sunbeam(p: Vector3) -> void:
	# Integrate the length of each view ray through a stretched sphere. This
	# keeps the light soft from every angle in the Compatibility renderer.
	if not _shafts:
		_shafts = ShaderMaterial.new()
		_shafts.shader = preload("res://game/factory/valley/shaft.gdshader")
		_pool = ShaderMaterial.new()
		_pool.shader = _shafts.shader
		_pool.set_shader_parameter("floor_pool", true)
	var globe := SphereMesh.new()
	globe.radial_segments = 16
	globe.rings = 8
	globe.radius = 1
	globe.height = 2
	for j in range(-1, 2):
		var shaft := MeshInstance3D.new()
		shaft.mesh = globe
		shaft.position = p + Vector3(-5.64, -3.02 + 0.2 * j, 1.26 * j - 0.48)
		shaft.rotation = Vector3(0, -0.085, 0.503)
		shaft.scale = Vector3(8.29, 1.62 if j == 0 else 1.12, 0.76)
		shaft.material_override = _shafts
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(shaft)
	var pool := MeshInstance3D.new()
	var patch := PlaneMesh.new()
	patch.size = Vector2(7.8, 4.77)
	pool.mesh = patch
	pool.position = Vector3(-0.42, 0.063, p.z - 1)
	pool.rotation.y = -0.085
	pool.material_override = _pool
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(pool)


func _roof() -> void:
	for side: int in [-1, 1]:
		for j in (2 if index == 1 else 1):
			var base := Vector3((9 - 3.5 * j) * side, 10.5, -6.45)
			var stack := _group("Chimney%d_%d" % [side + 1, j], base)
			var tall := index == 1
			var vent := stack_model(tall)
			stack.add_child(vent)
			var h := 15.4 + 3.8 * j if tall else 8.6 + index * 1.07
			vent.scale.y = h / (18.0 if tall else 10.0)
			_streams.append(_stream(Stream.SMOKE, base + Vector3.UP * (h + 0.24),
					Color("f9ddca"), 14, 8))
			stack.owner = null
			stack.reparent(shell, false)


func _mount_crest(tower: Shop, p: Vector3, radius: float) -> void:
	_crest = CREST.instantiate() as Node3D
	tower.add_child(_crest)
	_crest.position = p
	_crest.scale = Vector3.ONE * radius


func _machinery(paper: Color) -> void:
	if index == 0:
		var wheel := _group("Waterwheel", Vector3(-11.34, 6.21, 11.3), true)
		var model := WHEEL.instantiate() as Node3D
		var mount := _part(model, "AxleMount")
		shell.add_child(mount)
		mount.position = wheel.position
		wheel.add_child(_part(model, "Runner"))
		model.free()
		_spin.append(wheel)
	var press := PRESS.instantiate() as Node3D
	shell.add_child(press)
	press.position = press_at + Vector3.UP * 0.06
	# Its ribbon runs to the middle of the hall from either side.
	press.scale.x = -signf(press_at.x)
	for piece in press.find_children("*", "MeshInstance3D", true, false):
		var detail := piece as MeshInstance3D
		detail.visibility_range_end = 37.0 if low else 86.0
		detail.visibility_range_end_margin = 4.0
		if low:
			detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 2:
		_rolls.append(press.find_child("Roll%d" % i, true, false) as Node3D)
	# Ballistic travel is exactly 4.0 metres from this lip to the bed centre.
	var landing := Layout.outfall(index) - position
	var lip := landing + Vector3(0, 10.6, -4)
	var chute := OUTFALL.instantiate() as Node3D
	var mouth := _part(chute, "Outfall")
	chute.free()
	shell.add_child(mouth)
	mouth.position = lip
	_enamel(mouth)
	if not low:
		mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var fall := _stream(Stream.CASCADE, lip, paper, 10800, lip.y + 0.4)
	_streams.append(fall)


func _treasure() -> void:
	trunk = _group("SmilingSunTrunk", trunk_at)
	var chest := TRUNK_MODEL.instantiate() as Node3D
	trunk.add_child(chest)
	var paint: Color = PAINT[index]
	_dye(chest.find_child("TreasureChest", true, false) as MeshInstance3D,
		{"Oxblood lacquer": paint.darkened(0.12), "Tufted velvet": paint.darkened(0.45)})
	chest.rotation.y = trunk_turn
	chest.scale = Vector3.ONE * 1.15
	chest.position.y = 0.06
	var pickup := chest.find_child("Pickup", true, false) as Node3D
	star = _group("Dynamite", trunk_at + chest.transform * pickup.position)
	# Keep its place. The mill may be built before it is in the tree.
	var place := trunk.transform * chest.transform * pickup.transform
	pickup.owner = null
	pickup.reparent(star, false)
	pickup.transform = star.transform.affine_inverse() * place
	core = _group("CorePedestal", core_at)
	var parts := PEDESTAL.instantiate() as Node3D
	core.add_child(_dye(_part(parts, "Pedestal"), {"Blue iron": paint.darkened(0.35), "Aged bronze": paint}))
	ring = _group("FuseRing", core_at)
	ring.add_child(_part(parts, "FuseCoil"))
	ring.visible = false
	# The gauge sits in the front of the pedestal at eye level. Its gold ticks
	# follow the real timing window, so they are placed here.
	var pivot := Vector3(0, 1.63, 1.25)
	core.add_child(_ticks(_part(parts, "Tick"), pivot + Vector3.BACK * 0.18))
	pointer = _group("Needle", core_at + pivot + Vector3.BACK * 0.23)
	pointer.add_child(_part(parts, "Needle"))
	pointer.hide()
	var tumbler := _part(parts, "Tumbler")
	for j in 3:
		var pin := _group("Tumbler%d" % j, core_at + pivot + Vector3((j - 1) * 0.24, -0.27, 0.19))
		pin.add_child(tumbler if j == 0 else tumbler.duplicate())
		pin.hide()
		pins.append(pin)
	parts.free()
	for prop: Shop in [star, core]:
		var glow := OmniLight3D.new()
		glow.light_color = Color("ff8829")
		glow.light_energy = 2.7
		glow.omni_range = 5
		prop.add_child(glow)
		if prop == core:
			glow.position.y = 2.2
			glow.visible = not low


## Whether a dial mark, measured from the top against the clock, is a gold one.
func gold_mark(angle: float) -> bool:
	return Lock.gold_mark(index, -angle / TAU, reduced)


func _ticks(mark: MeshInstance3D, center: Vector3) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mark.mesh
	batch.instance_count = 40
	mark.free()
	for j in batch.instance_count:
		var a := j * TAU / batch.instance_count
		var target := gold_mark(a)
		var size := Vector3(0.036, 0.12, 0.034) if target else Vector3(0.026, 0.06, 0.034)
		batch.set_instance_transform(j, Transform3D(Basis(Vector3.BACK, a) * Basis.from_scale(size),
				center + Vector3(-sin(a), cos(a), 0) * 0.45))
		batch.set_instance_color(j, GOLD if target else Shop.TEAL)
	var view := MultiMeshInstance3D.new()
	view.name = "Ticks"
	view.multimesh = batch
	view.material_override = meshes[Shop.LAMP].surface_get_material(0)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func dial(progress: float, hits: int) -> void:
	pointer.show()
	pointer.rotation.z = (0.5 - progress) * TAU
	for j in pins.size():
		pins[j].visible = j < hits


## Two poles on the front corners, one on the clock workshop: its inner flag
## would hang across the great sun's face. They stand bare until the workshop is done.
func _flags() -> void:
	_bunting.shader = FLAG_SHADER
	_bunting.set_shader_parameter("dye", PAPER[index])
	var source := FLAG.instantiate() as Node3D
	var pole := _part(source, "Pole")
	var cloth := _part(source, "Cloth")
	source.free()
	for i in 1 if index == 1 else 2:
		var mast := _group("Mast%d" % i, FLAG_FEET[index] * Vector3(-1 if i == 0 else 1, 1, 1), true)
		mast.add_child(pole if i == 0 else pole.duplicate())
		var bunting: MeshInstance3D = cloth if i == 0 else cloth.duplicate()
		mast.add_child(bunting)
		bunting.material_override = _bunting
		bunting.custom_aabb = AABB(Vector3(-0.5, -6, -2), Vector3(9, 7, 4))
		bunting.hide()
		_cloths.append(bunting)


## The machines run down, the chimneys and the outfall dry up, the flags rise.
func settle(clock: float) -> void:
	if quiet > 0.0 or destroyed:
		return
	quiet = 0.001
	for s in _streams:
		s.run_dry(clock)


func _hoist(clock: float) -> void:
	var up := smoothstep(0.6, 3.0, quiet)
	_bunting.set_shader_parameter("clock", clock * (0.25 if reduced else 1.0))
	_bunting.set_shader_parameter("open", smoothstep(2.2, 4.0, quiet))
	for cloth in _cloths:
		cloth.visible = quiet > 0.0
		cloth.position.y = lerpf(5.2, 14.4, up)


func arm() -> void:
	armed = true
	pointer.hide()
	for pin in pins:
		pin.show()
	ring.visible = true
	star.visible = true
	star.position = core_at + Vector3.UP * 3.95


func _breakup() -> void:
	var pieces := DEBRIS.instantiate() as Node3D
	for i in 14:
		var brick := _group("Masonry%d" % i, Vector3(10*cos(i*2.4), 2+i%8, 8*sin(i*2.4)), true)
		brick.block(Vector3.ZERO, Vector3(1.4, 0.78, 0.89), Color("ad8c79") if i%2 else PAINT[index])
		brick.bake(meshes)
	for kind: String in ["Gear", "FlueShard", "SunShard", "Ribbon0", "Ribbon1", "Ribbon2"]:
		var piece := _part(pieces, kind)
		for side: int in [-1, 1]:
			var q := Vector3(side * 4, 5, 6)
			if kind == "FlueShard":
				q = Vector3(side * 9, 13, -4)
			elif kind == "SunShard":
				q = Vector3(side * 3, 10, 2)
			elif kind.begins_with("Ribbon"):
				q = Vector3(side * (3 + int(kind.right(1)) * 3), 2.4, 3)
			var fragment := _group(kind + ("Left" if side < 0 else "Right"), q, true)
			fragment.add_child(piece if side < 0 else piece.duplicate())
	pieces.free()


func explode() -> void:
	destroyed = true
	if _crest:
		_crest.hide()
	_rolls.clear()
	for pin in pins:
		pin.queue_free()
	for item: Node3D in [shell, trunk, core, star, ring, pointer]:
		item.visible = false
		item.queue_free()
	for s in _streams:
		s.visible = false
		s.queue_free()
	_streams.clear()
	_breakup()
	_flash = OmniLight3D.new()
	_flash.position = Vector3(0, 7, 1)
	_flash.omni_range = 29
	_flash.light_color = Color("ff9b32")
	add_child(_flash)
	for part in _flying:
		_origins.append(part.transform)
	ruins = _group("SmokingRuins", Vector3.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42 + index
	for i in 70:
		var p := Vector3(rng.randf_range(-11, 11), -0.35, rng.randf_range(-8, 8))
		ruins.block(p, Vector3(2, rng.randf_range(0.6, 1.8), 1.2),
				PAINT[index].darkened(0.56) if i % 3 == 0 else Color("4a4250"),
				Vector3(0.17, rng.randf() * PI, 0.16))
	ruins.bake(meshes)
	plume = _stream(Stream.BURST, Vector3.UP * 3, GOLD, 2180, 0)
	_burst_layers.append(_stream(Stream.BILLOW, Vector3.ZERO, GOLD, 114, 0))
	_burst_layers.append(_stream(Stream.SPARKS, Vector3.UP * 3, GOLD, 1220, 0))
	for x: int in [-7, 0, 6]:
		_smoke.append(_stream(Stream.SMOKE, Vector3(x, 0.7, -3), Color("665865"), 24, 7))


func advance(dt: float, clock: float) -> void:
	if not destroyed:
		_work = move_toward(_work, effort, dt * 2.4)
		var run := _work
		if quiet > 0.0:
			quiet += dt
			run *= 1.0 - smoothstep(0.0, 3.4, quiet)
			_hoist(clock)
		for s in _streams:
			s.advance(clock)
		for i in _rolls.size():
			_rolls[i].rotation.x += (1 if i == 0 else -1) * dt * run * (0.09 if reduced else 0.51)
		for part in _spin:
			var speed := (0.12 if reduced else 0.72) * run
			if part.name.begins_with("PaperRoll"):
				part.rotation.x += speed * dt * (-1.0 if part.name == &"PaperRoll1" else 1.0)
			else:
				var direction := 1.0 if part.name == &"BrassGear1" else -1.0
				part.rotation.z += direction * speed * dt * (0.36 if part.name == &"Waterwheel" else 1.0)
		star.position.y = (3.95 if ring.visible else 1.86) + sin(clock * 3) * (0.02 if reduced else 0.15)
		ring.scale = Vector3.ONE * (1.0 + sin(clock * 15) * 0.07)
		return
	age += dt
	for s in _smoke:
		s.advance(age)
	if not is_instance_valid(plume):
		return
	plume.advance(age)
	for layer in _burst_layers:
		layer.advance(age)
	_flash.light_energy = (3.0 if reduced else 12.0) * (1.0 - smoothstep(0.15, 1.38, age))
	for i in _flying.size():
		var obj := _flying[i]
		var a := i * 2.4
		var impulse := Vector3(cos(a) * 10, 19 + i % 5, sin(a) * 9)
		var spin := 1.7 * cos(a)
		var side := signf(_origins[i].origin.x)
		if obj.name.begins_with("FlueShard"):
			impulse = Vector3(13 * side, 16 + 3 * side, 1)
			spin = -side * 0.94
		elif obj.name.begins_with("Gear"):
			impulse = Vector3(15 * side, 23 + 4 * side, 4)
			spin = 4 * side
		elif obj.name.begins_with("SunShard"):
			impulse = Vector3(8 * side, 16 - side * 3, 5)
			spin = -2.2 * side
		elif obj.name.begins_with("Ribbon"):
			impulse = Vector3(side * (9 + i % 3 * 6), 23 + i % 3 * 6, 3 + 4 * sin(a))
			spin = side * (1.8 + 0.62 * sin(a))
		elif obj.name == &"Crown":
			impulse = Vector3(-11, 11, -6)
			spin = 0.87
		obj.transform = _origins[i]
		obj.position += (impulse * age + Vector3.DOWN * age * age * 10) * (0.22 if reduced else 1.0)
		obj.rotate_z(spin * age * (0.12 if reduced else 1.0))
		obj.rotate_y(sin(a) * age * (0.05 if reduced else 0.68))
		obj.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.75, 1.85, age))
	if age >= 2.9:
		for obj in _flying:
			obj.queue_free()
		_flying.clear()
		_spin.clear()
		for layer in _burst_layers:
			layer.queue_free()
		_burst_layers.clear()
		_flash.queue_free()
		plume.queue_free()
		plume = null
