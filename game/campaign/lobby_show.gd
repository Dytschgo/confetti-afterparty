extends Node3D
## The Lobby on the morning after. It is dressed for a party that is over, and
## it comes back to itself as the floor clears: wall lamps, desk, pendants,
## chandelier, sunrise. The torn end of the banner stays: the players like it.
## Two small finds pay the first tips.
##
## Everything here is read from the paper that is left, so a saved room opens in
## the right light and a tip can never be paid twice: Main pays in the same save
## that takes the last scrap off a find.
const Access = preload("res://game/campaign/hotel_access.gd")
const Kit = preload("res://ui/ui_theme.gd")
const MODELS := preload("res://assets/props/rebuild/hotel_lobby_morning.glb")
const FITTINGS := preload("res://game/campaign/lobby_fittings.gdshader")
const Mirrors = preload("res://game/campaign/lobby_mirrors.gd")
const MACHINE := preload("res://assets/props/lobby-vac.glb")
const BELL_SOUND := preload("res://assets/audio/forge/gold_key.wav")
const HANDCART_SOUND := preload("res://assets/audio/express/station_bell.wav")
const TAG_SOUND := preload("res://assets/audio/sweep/brass_clear.ogg")
const STEP_SOUNDS := [preload("res://assets/audio/sweep/brass_ready.ogg"), preload("res://assets/audio/sweep/brass_flow.ogg"),
	preload("res://assets/audio/sweep/glass_flow.ogg"), preload("res://assets/audio/sweep/glass_clear.ogg"),
	preload("res://assets/audio/valley/paper_rain.wav")]

const TIP := 27
const CART := &"cart"
const TAG := &"tag"
const FINDS: Array[StringName] = [CART, TAG]
const SPOTS := {CART: Access.BELL_CART, TAG: Vector2(-2.7, 1.0)}
const PIECES := 14
const LEAVE := 2
const GOALS := {CART: "Clean round the bell cart: $%d tip", TAG: "Clean off the brass tag: $%d tip"}
const THANKS := {CART: "The bell cart is free  ·  +$%d tip", TAG: "Key tag 101 is back on its hook  ·  +$%d tip"}
## Cleaned share of the floor that turns on each circuit.
const STEPS := [0.14, 0.34, 0.58, 0.80, 1.0]
## Wall lamps, back pendants, front pendants, chandelier, sunrise.
const RESTING := [0.16, 0.30, 0.44, 0.0, 0.0]
const CHANDELIER := Vector3(0, 5.275, -2.2)
const RIGHT_WALL := 8.835
const HOOK := Vector3(8.72, 2.892, -3.26)
const DESK_BELL := Vector3(-5.87, 1.50, -8.374)
const BELL_REACH := 2.7
const FLIGHT := 1.5

var step := 0
var level: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var done := {}
var _ids := {}
var _venue: Node3D
var _field
var _world: Environment
var _low := false
var _still := false
var _parts := {}
var _brass: Array[ShaderMaterial] = []
var _wall_brass := _finish()
var _crown_brass := _finish()
var _cart_brass := _finish()
var _paper_party := _finish()
var _mirrors: Mirrors
var _crown_light: OmniLight3D
## Opal lenses and the sky: material, circuit, own energy, share off, share on.
var _lenses: Array = []
var _tag: MeshInstance3D
var _tag_time := -1.0
var _cart_bell: Node3D
var _swing := 0.0
var _answer := -1.0
var _torn: Node3D
var _halo := {}
var _balloons: Array[Node3D] = []
var _hands: Array = []
## What the lent vacuum has earned: not the player's first sale yet.
var lent := 0
var _machine: Node3D
var _clock := 0.0
var _minute := -1
var _ink_dirty := true


func setup(venue: Node3D, field, environment: Environment, low: bool, still: bool) -> void:
	name = "LobbyShow"
	_venue = venue
	_field = field
	_world = environment
	_low = low
	_still = still
	_brass = [_wall_brass, _crown_brass, _cart_brass, _paper_party]
	_mirrors = Mirrors.new()
	_mirrors.name = "Mirrors"
	add_child(_mirrors)
	_mirrors.setup(environment, low)
	for id: StringName in FINDS:
		_ids[id] = _nearest(SPOTS[id])
	var models := MODELS.instantiate()
	for mesh: MeshInstance3D in models.find_children("*", "MeshInstance3D", true, false):
		_parts[String(mesh.name)] = mesh.mesh
	models.free()
	_dress_walls()
	_dress_party()
	_dress_finds()
	restore()


## A new shift lays new paper: the finds lie under that, not under the old floor.
func bind(field) -> void:
	_field = field
	for id: StringName in FINDS:
		_ids[id] = _nearest(SPOTS[id])
		_fit_halo(id)
	restore()


func set_quality(low: bool, still: bool) -> void:
	_low = low
	_still = still
	_mirrors.set_quality(low)
	for id in _halo:
		_halo[id].visible = not done[id]


## Reads the light and the finds from the paper, at once and without a payoff.
func restore() -> void:
	for id: StringName in FINDS:
		done[id] = _left(id) <= LEAVE
		_halo[id].visible = not done[id]
	step = _reached()
	for i in level.size():
		level[i] = 1.0 if i < step else RESTING[i]
	_machine.visible = not done[CART]
	_tag_time = FLIGHT if done[TAG] else -1.0
	_place_tag()
	_cart_brass.set_shader_parameter(&"polish", 1.0 if done[CART] else 0.0)
	_apply()


## After every pickup. Returns the finds this pickup has just cleared.
func swept() -> Array[StringName]:
	var fresh: Array[StringName] = []
	for id: StringName in FINDS:
		if not done[id] and _left(id) <= LEAVE:
			done[id] = true
			_halo[id].hide()
			if id == TAG:
				_tag_time = 0.0
			fresh.append(id)
	step = maxi(step, _reached())
	return fresh


func tip(_id: StringName) -> int:
	return TIP


## The most the finds and the lent vacuum can have paid. Cash up to this much
## is not a sale yet.
func tips() -> int:
	return TIP * done.values().count(true) + lent


## The demo machine leaves its place beside the cart for the player's hand.
func lend() -> void:
	_machine.hide()


## For Supplies: the tip that is still waiting, in words.
func waiting_tip() -> String:
	for id: StringName in FINDS:
		if not done[id]:
			return "%s: $%d tip" % [{CART: "bell cart", TAG: "brass tag"}[id], TIP]
	return ""


## Without a vacuum, the cart's own is the better half of the offer.
func goal(by_hand := false) -> String:
	for id: StringName in FINDS:
		if not done[id]:
			if by_hand and id == CART:
				return "Clear the bell cart: $%d and a vacuum to try" % TIP
			return GOALS[id] % TIP
	return ""


func waypoint() -> Vector2:
	for id: StringName in FINDS:
		if not done[id]:
			return SPOTS[id]
	return Vector2.INF


## The find is Main's to pay; this is what it looks and sounds like.
func celebrate(id: StringName, sound: Node) -> String:
	if id == CART:
		_swing = 1.0
		sound._play_world(&"cart_bell", HANDCART_SOUND, 0.36, 1.38)
	else:
		sound._play_world(&"tag", TAG_SOUND, 0.8)
	return THANKS[id] % TIP


## The cart with the vacuum to try, seen from anywhere near it.
func cart_in_view(camera: Camera3D) -> bool:
	var spot: Vector2 = SPOTS[CART]
	var to := Vector3(spot.x, 0.6, spot.y) - camera.global_position
	return not done[CART] and to.length() < 7.0 and to.normalized().dot(-camera.global_basis.z) > 0.94


func bell_in_reach(camera: Camera3D) -> bool:
	var to := DESK_BELL - camera.global_position
	return to.length() < BELL_REACH and to.normalized().dot(-camera.global_basis.z) > 0.93


func ring(sound: Node) -> void:
	sound._play_world(&"desk_bell", BELL_SOUND, 0.32, 1.15)
	_answer = 0.62


func tick(delta: float, sound: Node) -> void:
	_clock += delta
	for i in level.size():
		var want: float = 1.0 if i < step else RESTING[i]
		if level[i] == want:
			continue
		if level[i] == RESTING[i] and want > level[i]:
			sound._play_world(&"lobby_light", STEP_SOUNDS[i], 0.8 if i == 4 else 0.62)
		level[i] = move_toward(level[i], want, delta / (2.6 if i == 4 else 1.3))
		_ink_dirty = true
	if _ink_dirty:
		_apply()
	if _answer >= 0.0:
		_answer -= delta
		if _answer < 0.0:
			_swing = 1.0
			sound._play_world(&"cart_bell", HANDCART_SOUND, 0.31, 1.38)
	if _swing > 0.0:
		_swing = maxf(0.0, _swing - delta / 2.4)
		_cart_bell.rotation.z = 0.0 if _still else 0.75 * _swing * _swing * sin(_swing * 26.0)
	if _tag_time >= 0.0 and _tag_time < FLIGHT:
		_tag_time = minf(FLIGHT, _tag_time + delta * (4.0 if _still else 1.0))
		_place_tag()
	if done[CART]:
		var shown: float = _cart_brass.get_shader_parameter(&"polish")
		if shown < 1.0:
			_cart_brass.set_shader_parameter(&"polish", minf(1.0, shown + delta / 1.2))
	if not _still and not _low:
		# The three loose letters flutter once as the last light comes up.
		var gust := sin(PI * level[4])
		_torn.rotation = Vector3(0.05 * sin(_clock * 0.9), 0.22 * sin(_clock * 0.55) + 0.30 * gust * sin(_clock * 5.0),
				0.06 * sin(_clock * 0.7 + 1.0) + 0.10 * gust * sin(_clock * 6.3))
		for i in _balloons.size():
			var b := _balloons[i]
			b.rotation.x = 0.05 * sin(_clock * 0.6 + i * 1.7)
			b.rotation.z = 0.05 * sin(_clock * 0.5 + i * 2.3)
	_tell_time()


# --- Light ---------------------------------------------------------------------

func _reached() -> int:
	var share: float = 1.0 - float(_field.left) / _field.points.size()
	var reached := 0
	for at: float in STEPS:
		reached += int(share >= at)
	return reached


func _apply() -> void:
	_ink_dirty = false
	var lamps := Vector4(level[0], level[1], level[2], level[3])
	for finish: ShaderMaterial in _venue.surfaces:
		finish.set_shader_parameter(&"lamps", lamps)
		finish.set_shader_parameter(&"gala", level[4])
	for pool: Light3D in _venue.pools:
		pool.light_energy = 1.05 * (level[1] if pool.position.z < 0.0 else level[2]) + 0.12 * level[4]
	for key in _venue.accent_lights.get_children():
		if key is SpotLight3D:
			key.light_energy = float(key.get_meta(&"full")) * lerpf(0.45, 1.0, level[1])
	for lens: Array in _lenses:
		lens[0].emission_energy_multiplier = lens[2] * lerpf(lens[3], lens[4], level[lens[1]])
	_crown_light.light_energy = 1.25 * level[3] + 0.35 * level[4]
	_wall_brass.set_shader_parameter(&"lamp", level[0])
	_wall_brass.set_shader_parameter(&"polish", level[0])
	_wall_brass.set_shader_parameter(&"hook", 1.0 if done[TAG] else 0.35)
	_crown_brass.set_shader_parameter(&"lamp", level[3])
	_crown_brass.set_shader_parameter(&"polish", 0.35 + 0.65 * level[3])
	var whole := 0.12 * (level[0] + level[1] + level[2] + level[3]) + 0.42 + 0.14 * level[4]
	_mirrors.set_light(whole)
	# Dawn is blue. The house is warm. Never so dark that the paper hides.
	var warm := (level[0] + level[1] + level[2] + level[3] + level[4]) / 5.0
	_world.ambient_light_color = Color("d6dbe8").lerp(Color("ffe6c6"), warm)
	_world.ambient_light_energy = lerpf(0.47, 0.66, warm)


static func _finish() -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = FITTINGS
	return finish


# --- Finds -----------------------------------------------------------------------

func _nearest(spot: Vector2) -> PackedInt32Array:
	var order: Array[Vector2] = []
	for id in _field.points.size():
		order.append(Vector2(spot.distance_squared_to(_field.points[id]), id))
	order.sort()
	var ids := PackedInt32Array()
	for i in mini(PIECES, order.size()):
		ids.append(int(order[i].y))
	return ids


func _left(id: StringName) -> int:
	var count := 0
	for piece: int in _ids[id]:
		count += _field.alive[piece]
	return count


func _place_tag() -> void:
	var spot: Vector2 = SPOTS[TAG]
	var floor_pose := Transform3D(Basis(Vector3.RIGHT, -PI / 2).rotated(Vector3.UP, 0.42), Vector3(spot.x, 0.022, spot.y)).scaled_local(Vector3.ONE * 1.4)
	var hook_pose := Transform3D(Basis(Vector3.UP, -PI / 2) * Basis.from_scale(Vector3.ONE * 0.46), HOOK)
	if _tag_time < 0.0:
		_tag.transform = floor_pose
		return
	var t := smoothstep(0.0, 1.0, _tag_time / FLIGHT)
	var pose := floor_pose.interpolate_with(hook_pose, t)
	pose.origin.y += 1.2 * sin(PI * t)
	if t < 1.0 and not _still:
		pose.basis = pose.basis * Basis(Vector3.UP, TAU * 2.0 * t)
	_tag.transform = pose
	if t >= 1.0:
		_ink_dirty = true


# --- Dressing ----------------------------------------------------------------------

func _part(kind: String, at: Vector3, yaw := 0.0, finish: Material = _wall_brass, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = kind
	node.mesh = _parts[kind]
	node.material_override = finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node, true)
	return node


func _mirror(at: Vector3, yaw: float) -> void:
	_part("MirrorFrame", at, yaw)
	_mirrors.hang(_part("MirrorGlass", at, yaw, null))


func _words(text: String, at: Vector3, yaw: float, tall: float, wide: float, ink: Color) -> void:
	var label := Label3D.new()
	label.font = Kit.font(700, true, 2)
	label.font_size = 64
	label.outline_size = 0
	label.double_sided = false
	label.modulate = ink
	label.text = text
	var size := label.font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size)
	label.pixel_size = minf(tall / label.font_size, wide / maxf(1.0, size.x))
	label.position = at
	label.rotation.y = yaw
	add_child(label)


func _dress_walls() -> void:
	var crown := _part("LobbyChandelier", CHANDELIER, 0.0, _crown_brass)
	crown.name = "Chandelier"
	_crown_light = OmniLight3D.new()
	_crown_light.light_color = Color("ffd9a2")
	_crown_light.omni_range = 9.5
	_crown_light.light_specular = 0.3
	_crown_light.omni_attenuation = 0.8
	add_child(_crown_light)
	_crown_light.position = CHANDELIER + Vector3(0, -1.35, 0)
	for key in _venue.accent_lights.get_children():
		if key is SpotLight3D:
			key.set_meta(&"full", key.light_energy)
	_lens_circuits()
	_part("Runner", Vector3.ZERO, 0.0, _paper_party)
	var inward := -PI / 2
	_mirror(Vector3(RIGHT_WALL, 2.86, -6.0), inward)
	_part("KeyCabinet", Vector3(RIGHT_WALL, 2.56, -2.0), inward)
	_mirror(Vector3(RIGHT_WALL, 2.86, 2.0), inward)
	for i in 3:
		_time_zone(Vector3(RIGHT_WALL, 3.28 + (0.20 if i == 1 else 0.0), 6.0 + (i - 1) * 1.14), inward,
				["PARIS", "NEW YORK", "TOKYO"][i], [6, 0, 14][i])
	_mirror(Vector3(-6.3, 2.86, 9.835), PI)
	_mirror(Vector3(6.3, 2.86, 9.835), PI)
	_part("Directory", Vector3(-2.15, 2.60, 9.835), PI)
	_words("THIS WAY TO THE PARTY", Vector3(-2.15, 3.44, 9.775), PI, 0.13, 1.16, Color("ffe1a0"))
	# Every hall, in the order the tour goes, with the numbers of the room plates.
	var rows := ["AFTER HOURS", "BALLROOM", "WINTER GARDEN", "OCEAN TERMINAL", "NEON ARENA", "EMBER FOUNDRY",
		"ORBITAL PAVILION", "TIDAL OBSERVATORY", "MIDNIGHT EXPRESS", "GRAND FINALE"]
	for i in rows.size():
		var y := 3.11 - i * 0.158
		_words(str(i + 2), Vector3(-1.56, y, 9.785), PI, 0.112, 0.2, Color("ffb9a4"))
		_words(rows[i], Vector3(-2.26, y, 9.785), PI, 0.112, 1.04, Color("f6e6c6"))


func _lens_circuits() -> void:
	var own := {}
	for mesh: MeshInstance3D in _venue.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or mesh.material_override:
			continue
		for i in mesh.mesh.get_surface_count():
			var opal := mesh.get_active_material(i) as StandardMaterial3D
			if opal == null or opal.resource_name not in ["Ribbed warm opal", "Warm opal diffuser", "Predawn sky"]:
				continue
			var circuit := 0 if opal.resource_name == "Ribbed warm opal" else (1 if mesh.global_position.z < 0.0 else 2)
			var sky := opal.resource_name == "Predawn sky"
			if sky:
				circuit = 4
			if not own.has(circuit):
				own[circuit] = opal.duplicate()
				_lenses.append([own[circuit], circuit, opal.emission_energy_multiplier, 1.0 if sky else 0.12, 1.55 if sky else 1.0])
			mesh.set_surface_override_material(i, own[circuit])


func _time_zone(at: Vector3, yaw: float, city: String, ahead: int) -> void:
	_part("Clock", at, yaw)
	var turn := Basis(Vector3.UP, yaw)
	_words(city, at + turn * Vector3(0, -0.68, 0.045), yaw, 0.115, 0.70, Color("ffe1a0"))
	var hour := _part("HourHand", at + turn * Vector3(0, 0, 0.055), yaw, _paper_party)
	var minute := _part("MinuteHand", at + turn * Vector3(0, 0, 0.066), yaw, _paper_party)
	_hands.append([hour, minute, ahead, turn])


## Ten to seven in New York when the shift starts. The clocks run in real minutes.
func _tell_time() -> void:
	var now := 410 + int(_clock / 60.0)
	if now == _minute:
		return
	_minute = now
	for face in _hands:
		var minutes: float = now + face[2] * 60
		face[0].basis = face[3] * Basis(Vector3.BACK, -TAU * fmod(minutes, 720.0) / 720.0)
		face[1].basis = face[3] * Basis(Vector3.BACK, -TAU * fmod(minutes, 60.0) / 60.0)


func _dress_party() -> void:
	_part("Bunting", Vector3(0, 0, -5.9), 0.0, _paper_party)
	_torn = Node3D.new()
	add_child(_torn)
	_torn.position = Vector3(1.86, 4.38, -5.9)
	_part("Torn", Vector3.ZERO, 0.0, _paper_party, _torn)
	_part("Stub", Vector3(8.80, 4.75, -5.9), 0.0, _paper_party)
	# Left hanging: curls from the ceiling, balloons that still have some air.
	var curls := [Vector3(-3.4, 5.27, 1.6), Vector3(3.1, 5.27, 0.2), Vector3(-1.9, 5.27, -4.6), Vector3(5.9, 5.27, -1.7),
		Vector3(-6.3, 5.27, -1.0), Vector3(1.3, 5.27, 2.7), Vector3(-5.4, 5.27, 3.6)]
	for i in curls.size():
		_part("Curl" if i % 2 else "CurlTeal", curls[i], i * 1.3, _paper_party)
	var inks := [Color("cf5746"), Color("e8b34f"), Color("2f7674"), Color("f1dfbd")]
	var clusters := [Vector3(2.62, 1.92, 1.28), Vector3(3.22, 2.02, 1.52), Vector3(2.98, 2.20, 1.24),
		Vector3(-6.66, 1.98, -8.00), Vector3(-7.04, 2.26, -8.16), Vector3(-2.74, 1.96, -8.00), Vector3(-2.36, 2.24, -8.16),
		Vector3(6.4, 5.03, 1.0), Vector3(-2.72, 5.03, -1.32), Vector3(-3.2, 5.03, -1.08)]
	for i in clusters.size():
		# Those on the cart lean out from its knot, so their threads run straight.
		var up: Vector3 = (clusters[i] - CART_KNOT).normalized() if i < 3 else Vector3.UP
		var foot: Vector3 = clusters[i] - up * 0.86
		var lean := Node3D.new()
		add_child(lean)
		lean.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)), foot)
		var hung := Node3D.new()
		lean.add_child(hung)
		var balloon := _part("Balloon", Vector3(0, 0.86, 0), i * 0.7, _balloon_ink(inks[i % 4]), hung)
		balloon.scale = Vector3.ONE * (0.92 + 0.05 * (i % 3))
		# Its own thread ends 0.86 m below it, at the point it sways round.
		balloon.position.y = 0.86 * balloon.scale.y
		_balloons.append(hung)
		if i < 7:
			_tie(foot, CART_KNOT if i < 3 else Vector3(foot.x, 0.05, foot.z), inks[i % 4], i > 2)


## The luggage under the cart's balloons.
const CART_KNOT := Vector3(2.93, 0.74, 1.4)

## The thread below a balloon, down to the luggage or to a small weight on the floor.
func _tie(from: Vector3, to: Vector3, tint: Color, weight: bool) -> void:
	var thread := CylinderMesh.new()
	thread.top_radius = 0.007
	thread.bottom_radius = 0.007
	thread.height = from.distance_to(to)
	thread.radial_segments = 6
	thread.rings = 1
	var cotton := StandardMaterial3D.new()
	cotton.albedo_color = tint
	thread.material = cotton
	var line := MeshInstance3D.new()
	line.mesh = thread
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	line.position = (from + to) * 0.5
	line.basis = Basis(Quaternion(Vector3.UP, (from - to).normalized()))
	if weight:
		_part("BalloonWeight", Vector3(to.x, 0.0, to.z), from.x * 3.0, _balloon_ink(tint))


static func _balloon_ink(tint: Color) -> StandardMaterial3D:
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = tint
	rubber.roughness = 0.24
	rubber.rim_enabled = true
	rubber.rim = 0.5
	rubber.emission_enabled = true
	rubber.emission = tint
	rubber.emission_energy_multiplier = 0.10
	return rubber


func _dress_finds() -> void:
	var at := Vector3(Access.BELL_CART.x, 0, Access.BELL_CART.y)
	_part("BellCart", at, 0.0, _cart_brass)
	_cart_bell = Node3D.new()
	add_child(_cart_bell)
	_cart_bell.position = at + Vector3(0.0, 1.292, 0.0)
	_part("CartBell", Vector3.ZERO, 0.0, _cart_brass, _cart_bell)
	_tag = _part("Tag101", Vector3.ZERO)
	_machine = MACHINE.instantiate()
	_machine.name = "DemoVac"
	add_child(_machine)
	_machine.position = Vector3(Access.DEMO_VAC.x, 0.0, Access.DEMO_VAC.y)
	_machine.rotation.y = 0.55
	# Its weight on the pale floor. It belongs to the machine and leaves with it.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.32), Color(0, 0, 0, 0)])
	var soft := GradientTexture2D.new()
	soft.gradient = fade
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture = soft
	var foot := QuadMesh.new()
	foot.orientation = PlaneMesh.FACE_Y
	foot.size = Vector2(1.0, 1.15)
	foot.material = shade
	var ground := MeshInstance3D.new()
	ground.name = "FloorContact"
	ground.mesh = foot
	ground.position.y = 0.008
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_machine.add_child(ground)
	for id: StringName in FINDS:
		var ring := TorusMesh.new()
		ring.rings = 72
		ring.ring_segments = 4
		var ink := StandardMaterial3D.new()
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.albedo_color = Color("ffcf74")
		ring.material = ink
		var halo := MeshInstance3D.new()
		halo.name = "Halo"
		halo.mesh = ring
		halo.scale.y = 0.12
		halo.position = Vector3(SPOTS[id].x, 0.014, SPOTS[id].y)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(halo)
		_halo[id] = halo
		_fit_halo(id)


func _fit_halo(id: StringName) -> void:
	var reach := 0.0
	for piece: int in _ids[id]:
		reach = maxf(reach, SPOTS[id].distance_to(_field.points[piece]))
	var ring: TorusMesh = _halo[id].mesh
	ring.outer_radius = reach + 0.135
	ring.inner_radius = reach + 0.10
