extends Node3D

const HotelDoors = preload("res://game/campaign/hotel_doors.gd")
const HotelAccess = preload("res://game/campaign/hotel_access.gd")
const RoomSurface = preload("res://game/campaign/room_surface.gd")
const INK := Color("#17363c")
const TEAL := Color("#296467")
const CREAM := Color("#e2c29b")
const BRASS := Color("#ad7a3a")
const CORAL := Color("#b64f42")
const CYAN := Color("#68efe7")
const PINK := Color("#ff639e")
const SURFACE_LIGHT = preload("res://game/venue_surface.gdshader")
const DARK := Color("#172730")
const ROOM_SIZES := [Vector2(18.0, 20.0), Vector2(25.0, 22.0)]
const CEILING_Y := 5.4
const CEILING_THICKNESS := 0.25
const CEILING_SOFFIT_Y := CEILING_Y - CEILING_THICKNESS / 2.0
const FIXTURE_X := 5.0
const FIXTURE_ROW := 5.2
const PENDANT_Y := 4.95
const PENDANT_LIGHT_Y := PENDANT_Y - 0.36
const NEON_Y := 5.18
const NEON_LIGHT_Y := NEON_Y - 0.19
const LOBBY_FLOOR = preload("res://assets/floors/lobby-floor.glb")
const DANCE_FLOOR = preload("res://assets/floors/dance-floor.glb")
const LOBBY_WALLS = preload("res://assets/architecture/lobby-walls.glb")
const DANCE_WALLS = preload("res://assets/architecture/dance-walls.glb")
const STAGE_FAN = preload("res://assets/props/stage-fan.glb")
const Marquee = preload("res://game/station_marquee.gd")
const CLEANUP_STATION = preload("res://assets/props/cleanup-station.glb")
const LOBBY_VAC = preload("res://assets/props/lobby-vac.glb")
const DISCO_SKATE = preload("res://assets/props/disco-skate.glb")
const STAGE_REMOTE = preload("res://assets/props/stage-remote.glb")
const HOTEL_RECEPTION = preload("res://assets/props/hotel-reception.glb")
const GUEST_FRAME = preload("res://assets/props/room101-frame.glb")
const GUEST_PORTRAIT = preload("res://assets/art/guest-101.png")
const BOOTH_FURNITURE = preload("res://assets/props/booth-furniture.glb")
const Station = preload("res://game/scale/service_station.gd")
const POTTED_PALM = preload("res://assets/props/potted-palm.glb")
const PAPER_CUP = preload("res://assets/props/paper-cup.glb")
const PARTY_DEBRIS = preload("res://assets/props/party-debris.glb")
const ROOM_GATE = preload("res://assets/props/room-gate.glb")
const LOBBY_PENDANT = preload("res://assets/props/lobby-pendant.glb")
const NEON_FIXTURE = preload("res://assets/props/neon-fixture.glb")
const NEON_CEILING_MOUNT = preload("res://assets/props/neon-ceiling-mount.glb")
const DANCE_STAGE = preload("res://assets/props/dance-stage.glb")
const STAGE_SPEAKER = preload("res://assets/props/stage-speaker.glb")
const MIRROR_BALL = preload("res://assets/props/mirror-ball.glb")
const MIRROR_BALL_CEILING_MOUNT = preload("res://assets/props/mirror-ball-ceiling-mount.glb")

var room := 0
var paper_layout := 0
var fan_rotor: Node3D
var relic_display: Node3D
var remote_display: Node3D
var doors: HotelDoors
var gate_sign: Label3D
var reception_heading: Label3D
var station_light: MeshInstance3D
var sack := preload("res://game/unload_sack.gd").new()
var lane_lights: Node3D
var gate_panel: MeshInstance3D
var stage_status: Label3D
var disco: Node3D
var accent_lights: Node3D
## The baked-light materials and pendant lights that the room's progress turns up.
var surfaces: Array[ShaderMaterial] = []
var pools: Array[Light3D] = []
var contact_quad: QuadMesh
var cup_contact: QuadMesh
## World-space XZ footprints of solid equipment. Low floor pads and party debris are walkable.
var furniture: Array[Rect2] = []

func register_footprint(at: Vector3, size: Vector2) -> void:
	furniture.append(Rect2(Vector2(at.x, at.z) - size * 0.5, size))

func furniture_at(point: Vector2, radius: float) -> bool:
	return RoomSurface.touches_box(furniture,point,radius)

func slide_axis(from: Vector2, to: Vector2, axis: int, radius: float) -> Vector2:
	return RoomSurface.slide_boxes(furniture,from,to,axis,radius)

func station() -> Vector2:
	return HotelAccess.station_at(room,paper_layout)

func station_approach(distance := 1.35) -> Vector2:
	return station() + HotelAccess.station_front(room,paper_layout)*distance

func door() -> Vector2:
	if doors:
		return Vector2(doors.forward.position.x, doors.forward.position.z)
	return Vector2(0, -9.1) if room == 0 else Vector2(0, 8.7)

func build(index: int, connected := false, low := false, layout := 0) -> void:
	room = index
	paper_layout = layout
	var dance := index == 1
	var dimensions: Vector2 = ROOM_SIZES[index]
	var width := dimensions.x
	var depth := dimensions.y
	var floor_kit := place_prop(DANCE_FLOOR if dance else LOBBY_FLOOR, Vector3.ZERO)
	var ceiling := box(Vector3(0, CEILING_Y, 0), Vector3(width, CEILING_THICKNESS, depth), INK if dance else CREAM)
	var walls := place_prop(DANCE_WALLS if dance else LOBBY_WALLS, Vector3.ZERO)
	if connected:
		# Both kits ship the original freestanding frame as a separate mesh.
		var surround := walls.find_child("DanceGateSurround" if dance else "LobbyGateSurround", true, false)
		surround.free()
	# Keep the skyline, emissive lenses, and wall metal trim on their original materials.
	ceiling.material_override = surface_light(ceiling.material_override, 2)
	for kit in [floor_kit, walls]:
		for mesh: MeshInstance3D in kit.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var finish := mesh.get_active_material(surface) as StandardMaterial3D
				if finish and not finish.emission_enabled and (kit == floor_kit or finish.metallic < 0.5) and not mesh.name.begins_with("City"):
					mesh.set_surface_override_material(surface, surface_light(finish, 0 if kit == floor_kit else 1))
	for sign_value in [-1, 1]:
		var side: float = sign_value
		if dance:
			for z in [-8, -4, 0, 4, 8]:
				var sconce := neon_at(Vector3(side * (width / 2 - 0.53), 2.92, z), PINK)
				sconce.rotation.z = -side * PI / 2.0
				sconce.scale.x = 0.15
		for x in [-FIXTURE_X, FIXTURE_X]:
			var c := Vector3(x, 0, side * FIXTURE_ROW)
			ceiling_fixture(c, dance)
		box(Vector3(0, 4.7, side * (depth / 2 - 0.24)), Vector3(width - 0.5, 0.12, 0.1), PINK if dance else BRASS, dance)
	setup_station()
	if connected:
		doors = HotelDoors.new()
		add_child(doors)
		doors.setup(index, low, furniture)
	else:
		setup_gate(dance)
	accent_lights = Node3D.new()
	accent_lights.name = "AccentLights"
	add_child(accent_lights)
	if dance:
		setup_dance()
	else:
		setup_lobby()

func surface_light(finish: StandardMaterial3D, surface: int) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SURFACE_LIGHT
	result.set_shader_parameter("surface", surface)
	result.set_shader_parameter("club", room == 1)
	if surface != 1:
		# Lens centre and opal mid-face from blender/venue_fixtures.py.
		var lens_y := NEON_Y - 0.107 if room == 1 else PENDANT_Y - 0.27
		result.set_shader_parameter("fixture",Vector3(FIXTURE_X,lens_y,FIXTURE_ROW))
	result.set_shader_parameter("tint", finish.albedo_color)
	if finish.albedo_texture:
		result.set_shader_parameter("grain", finish.albedo_texture)
	result.set_shader_parameter("matte", finish.roughness)
	result.set_shader_parameter("metal", finish.metallic)
	surfaces.append(result)
	return result

func box(at: Vector3, size: Vector3, color: Color, glow := false, parent: Node3D = self) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = material(color, glow)
	parent.add_child(node)
	node.position = at
	return node

func place_prop(scene: PackedScene, at: Vector3, yaw := 0.0) -> Node3D:
	var prop := scene.instantiate() as Node3D
	add_child(prop)
	prop.position = at
	prop.rotation.y = yaw
	return prop

func material(color: Color, glow := false) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.84
	if glow:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = 0.50
	return result

func sign_text(value: String, at: Vector3, color: Color, size: float, turn := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = value
	label.pixel_size = size
	label.font_size = 64
	label.outline_size = 6
	label.outline_modulate = Color("#152529")
	label.modulate = color
	label.no_depth_test = false
	add_child(label)
	label.position = at
	label.rotation.y = turn
	return label

func ceiling_fixture(at: Vector3, dance: bool) -> void:
	if dance:
		neon_at(at + Vector3(0, NEON_Y, 0), CYAN if at.x < 0 else PINK)
		place_prop(NEON_CEILING_MOUNT, at + Vector3(0, CEILING_SOFFIT_Y, 0))
		# Pale work lights keep the center and station usable in both presets.
		var fill := OmniLight3D.new()
		fill.light_color = Color("#f4f3ee")
		fill.light_energy = 1.02
		fill.light_specular = 0.23
		fill.omni_range = 11.0
		add_child(fill)
		fill.position = at + Vector3(0, 4.15, 0)
		pools.append(fill)
	else:
		place_prop(LOBBY_PENDANT, at + Vector3(0, PENDANT_Y, 0))
		# Begin just below the opal diffuser so the floor pool lines up with the lamp.
		var pool := wash_light(self, at + Vector3(0, PENDANT_LIGHT_Y, 0), Color("#ffdfaf"), 1.05, 8.8, 57.0)
		pool.rotation.x = -PI / 2.0
		pools.append(pool)

func neon_at(at: Vector3, color: Color) -> Node3D:
	var fixture := place_prop(NEON_FIXTURE, at)
	var lens := fixture.get_node("LightLens") as MeshInstance3D
	lens.material_override = material(color, true)
	return fixture

func setup_station() -> void:
	var p := station()
	var base := Vector3(p.x, 0, p.y)
	furniture.append(HotelAccess.cabinet_bounds(room,paper_layout))
	var mount: Node3D = self
	var west := room == 1 and paper_layout == HotelAccess.FRINGE
	contact_patch(base, Vector2(3.75, 2.72), -PI/2.0 if west else 0.0)
	if west:
		# The sack uses its parent's local -Z axis to enter the drawer.
		# Rotate every fitting together, including the two counter badges.
		mount = Node3D.new()
		mount.name = "WestCounter"
		add_child(mount)
		mount.position = base
		mount.rotation.y = -PI/2.0
		base = Vector3.ZERO
	var cabinet := CLEANUP_STATION.instantiate() as Node3D
	mount.add_child(cabinet)
	cabinet.position = base
	station_light = cabinet.get_node("UnloadLamp")
	mount.add_child(sack)
	sack.setup(cabinet)
	var display_vac := LOBBY_VAC.instantiate() as Node3D
	mount.add_child(display_vac)
	display_vac.position = base + Vector3(-0.59, 1.467, 0.28)
	display_vac.rotation.y = 0.34
	display_vac.scale = Vector3.ONE * 0.82
	Marquee.mount(mount,base,true)
	relic_display = Node3D.new()
	mount.add_child(relic_display)
	relic_display.position = base + Vector3(0.68, 1.47, 0.15)
	box(Vector3(0, 0.027, 0), Vector3(0.60, 0.11, 0.56), DARK, false, relic_display)
	var skate := DISCO_SKATE.instantiate() as Node3D
	relic_display.add_child(skate)
	skate.position = Vector3(0, 0.082, 0)
	skate.rotation.y = 0.51
	skate.scale = Vector3.ONE * 0.89
	relic_display.hide()

func setup_gate(dance: bool) -> void:
	var p := door()
	var back := 0.52 if dance else -0.52
	var surface := Vector3(p.x, 0, p.y + back)
	register_footprint(surface - Vector3(0, 0, signf(back) * 0.105), Vector2(3.34, 0.41))
	var rotation := PI if dance else 0.0
	place_prop(ROOM_GATE, surface, rotation)
	gate_panel = box(surface + Vector3(0, 1.5, 0.30 * signf(-back)), Vector3(0.06, 2.8, 0.03), CORAL, true)
	sign_text("HOTEL LOBBY" if dance else "THE AFTER HOURS", surface + Vector3(0, 3.33, 0.28 * signf(-back)), CREAM, 0.006, rotation)
	gate_sign = sign_text("RETURN" if dance else "DANCE FLOOR", surface + Vector3(0, 2.50, 0.36 * signf(-back)), CYAN, 0.0037, rotation)

# A quiet introduction to the guest whose one party popper becomes the
# Ballroom incident. The key and its luggage follow the player to Express.
func _guest_portrait() -> void:
	var frame := place_prop(GUEST_FRAME, Vector3(3.91,2.87,-9.84))
	var canvas := MeshInstance3D.new()
	canvas.name = "GuestPortrait"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.06,2.06)
	var oil := StandardMaterial3D.new()
	oil.albedo_texture = GUEST_PORTRAIT
	oil.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	oil.roughness = 0.87
	# The picture light is part of the casting. Keep the paint luminous in
	# Low without adding another light or a shadow pass.
	oil.emission_enabled = true
	oil.emission_texture = GUEST_PORTRAIT
	oil.emission = Color.WHITE
	oil.emission_energy_multiplier = 0.18
	quad.material = oil
	canvas.mesh = quad
	canvas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	canvas.position.z = 0.042
	frame.add_child(canvas)
	var plaque := Label3D.new()
	plaque.name = "Award"
	plaque.text = "QUIETEST GUEST"
	plaque.font_size = 48
	plaque.pixel_size = 0.00118
	plaque.modulate = Color("372322")
	plaque.outline_size = 0
	plaque.position = Vector3(0,-1.39,0.036)
	frame.add_child(plaque)

func _finish_front_desk(root: Node3D) -> void:
	var desk := root as MeshInstance3D
	if desk == null:
		desk = root.find_child("HotelReception", true, false) as MeshInstance3D
	if desk == null:
		return
	for index in desk.mesh.get_surface_count():
		var base := desk.get_active_material(index) as StandardMaterial3D
		if not base or base.resource_name not in ["Warm walnut", "Polished walnut molding", "Satin hotel brass"]:
			continue
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://game/desk_finish.gdshader")
		finish.set_shader_parameter("tint", base.albedo_color)
		finish.set_shader_parameter("matte", base.roughness)
		finish.set_shader_parameter("metal", base.metallic)
		desk.set_surface_override_material(index, finish)


func setup_lobby() -> void:
	_guest_portrait()
	# Keep both reception signs in front of the walnut pilaster and its brass reeding.
	var reception_sign_z := -9.56
	if doors:
		reception_heading = sign_text("FRONT DESK", Vector3(-4.65,2.788,-9.561), CREAM, 0.004)
	else:
		reception_heading = sign_text("FRONT DESK", Vector3(-4.5, 3.55, reception_sign_z), CREAM, 0.008)
		sign_text("HOTEL  /  RECEPTION", Vector3(-4.5, 2.98, reception_sign_z), Color("#f4dfb5"), 0.0037)
	var reception := Vector3(-4.65, 0, -8.75)
	register_footprint(reception + Vector3(0, 0, -0.19), Vector2(4.12, 1.80))
	var front_desk := place_prop(HOTEL_RECEPTION, reception)
	_finish_front_desk(front_desk)
	contact_patch(reception + Vector3(0, 0, 0.44), Vector2(4.55, 1.08))
	# The back row adds a soft rake over the desk and gate trim.
	var desk_key := wash_light(accent_lights, Vector3(-5, PENDANT_LIGHT_Y, -FIXTURE_ROW),
		Color("#ffd3a0"), 1.65, 7.3, 26.0)
	desk_key.look_at_from_position(desk_key.position, reception + Vector3(0, 1.37, 0.35))
	var gate_key := wash_light(accent_lights, Vector3(5, PENDANT_LIGHT_Y, -FIXTURE_ROW),
		Color("#ffe3bc"), 2.15, 9.0, 24.0)
	gate_key.look_at_from_position(gate_key.position, Vector3(0.25, 1.60, -9.32))
	for z in [-6.2, 3.3]:
		booth(Vector3(7.1, 0, z), -1.25 if z < 0.0 else 0.0, z > 0.0)
		palm(Vector3(7.78, 0, z + 2.16), z)
	palm(Vector3(6.8, 0, -8.75), 0.68)
	_party_debris(Vector3(6.10, -0.005, 4.15), 0.72)
	var cart := HotelAccess.BELL_CART
	register_footprint(Vector3(cart.x, 0, cart.y), HotelAccess.BELL_CART_SIZE)
	contact_patch(Vector3(cart.x, 0, cart.y), HotelAccess.BELL_CART_SIZE + Vector2(0.5, 0.5))

func _party_debris(at: Vector3, yaw: float) -> void:
	var props := place_prop(PARTY_DEBRIS, at, yaw)
	# The hat rests on the near lip of its brim. The crushed cup lies on its side.
	contact_patch(props.transform * Vector3(-0.164, 0, -0.015), Vector2(0.34, 0.26), yaw)
	contact_patch(props.transform * Vector3(0.325, 0, -0.135), Vector2(0.25, 0.17), yaw + 0.41)

func palm(at: Vector3, yaw: float) -> void:
	register_footprint(at, Vector2(0.65, 0.65))
	place_prop(POTTED_PALM, at, yaw)
	contact_patch(at, Vector2(0.95, 0.95))

func booth(at: Vector3, tray_yaw: float, tipped: bool, coat := [], balloons := false) -> void:
	register_footprint(at, Vector2(1.15, 2.70))
	register_footprint(at + Vector3(-1.27, 0, 0), Vector2(0.94, 0.94))
	Station.dye_booth(place_prop(BOOTH_FURNITURE, at), coat)
	contact_patch(at, Vector2(1.71, 3.45))
	contact_patch(at + Vector3(-1.27, 0, 0), Vector2(0.96, 0.96))
	# Rotate the pair about the cocktail table, independent of the banquette.
	# A quiet table keeps both drinks upright. Each contact patch follows its cup.
	var table := Transform3D(Basis(Vector3.UP, tray_yaw), at + Vector3(-1.27, 0, 0))
	_place_drink(table * Vector3(-0.14, 0, 0.09), tray_yaw + 0.37, false)
	if not balloons:
		_place_drink(table * Vector3(0.16, 0, -0.13), tray_yaw - 0.60, tipped)
		return
	# This party left early: one cup, and its balloons sank onto the bench.
	for spot: Array in [[Vector3(-0.12, 0.884, 0.56), "ff8a6b"], [Vector3(-0.05, 0.884, 1.0), "ffd27a"], [Vector3(-1.05, 0.155, 0.95), "5fd6c8"]]:
		var ball := SphereMesh.new()
		ball.radius = 0.165
		ball.height = 0.39
		ball.radial_segments = 20
		ball.rings = 12
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color = Color(spot[1])
		rubber.roughness = 0.24
		rubber.rim_enabled = true
		rubber.rim = 0.5
		ball.material = rubber
		var balloon := MeshInstance3D.new()
		balloon.name = "SunkenBalloon"
		balloon.mesh = ball
		balloon.position = at + spot[0]
		balloon.rotation = Vector3(1.25, spot[0].z * 2.0, 0.2)
		add_child(balloon)

func _place_drink(at: Vector3, yaw: float, tipped: bool) -> void:
	if not tipped:
		place_prop(PAPER_CUP, at + Vector3.UP * 0.91, yaw)
		contact_patch(at, Vector2(0.22, 0.22), yaw, true)
		return
	# Both raised sleeve stripes touch the 910 mm tabletop.
	var cup := place_prop(PAPER_CUP, at + Vector3.UP * 0.9672, yaw)
	cup.rotation.z = atan2(0.058, 0.010)
	var centre := at + cup.basis.y * 0.077
	contact_patch(centre, Vector2(0.31, 0.185), yaw, true)

func setup_dance() -> void:
	var stage := Vector3(0, 0, -9.91)
	register_footprint(stage, Vector2(11.70, 1.75))
	place_prop(DANCE_STAGE, stage)
	contact_patch(stage + Vector3(0, 0, 0.76), Vector2(12.0, 0.75))
	# The enamel inset is 0.514 m high. Leave a margin above and below the caps.
	sign_text("THE AFTER HOURS", Vector3(0, 3.75, -10.54), Color("#ffedc5"), 0.0068)
	for x in [-6.38, 6.38]:
		register_footprint(Vector3(x, 0, -9.80), Vector2(0.96, 0.86))
		place_prop(STAGE_SPEAKER, Vector3(x, 0, -9.80), -signf(x) * 0.12)
	# Three tables, three parties: coral, violet and teal.
	booth(Vector3(10.63, 0, -5.7), 2.84, true)
	booth(Vector3(10.63, 0, 0.3), 1.10, false, ["7a4fb0", "2a1d4d", "f0b7e4"], true)
	booth(Vector3(10.63, 0, 5.0), -2.43, true, ["2f9c98", "16404a", "f4d58f"])
	_party_debris(Vector3(9.15, -0.005, 6.02), -0.98)
	disco = place_prop(MIRROR_BALL, Vector3(0, 4.65, -1.0))
	place_prop(MIRROR_BALL_CEILING_MOUNT, Vector3(disco.position.x, CEILING_SOFFIT_Y, disco.position.z))
	# Narrow, opposed colors light the stage edges and catch the satin tile at the apron.
	var teal_key := wash_light(accent_lights, Vector3(-5, NEON_LIGHT_Y, -FIXTURE_ROW),
		Color("#63d9cf"), 2.1, 8.2, 30.0)
	teal_key.look_at_from_position(teal_key.position, Vector3(-4.45, 1.43, -9.74))
	var rose_key := wash_light(accent_lights, Vector3(5, NEON_LIGHT_Y, -FIXTURE_ROW),
		Color("#f28eaa"), 2.1, 8.5, 30.0)
	rose_key.look_at_from_position(rose_key.position, Vector3(6.35, 1.30, -9.71))
	setup_mirror_flecks()
	setup_fan()
	remote_display = STAGE_REMOTE.instantiate() as Node3D
	add_child(remote_display)
	remote_display.position = Vector3(6.5, 0.04, -5.5)
	remote_display.rotation.y = -0.24
	remote_display.hide()

func wash_light(parent: Node3D, from: Vector3, color: Color, energy: float, reach: float, angle: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_attenuation = 0.8
	light.spot_angle_attenuation = 0.8
	parent.add_child(light)
	light.position = from
	return light

func contact_patch(at: Vector3, size: Vector2, yaw := 0.0, tabletop := false) -> void:
	if contact_quad == null:
		contact_quad = QuadMesh.new()
		contact_quad.orientation = PlaneMesh.FACE_Y
		contact_quad.material = soft_patch_material(Color(0, 0, 0, 0.28))
		cup_contact = QuadMesh.new()
		cup_contact.orientation = PlaneMesh.FACE_Y
		cup_contact.material = soft_patch_material(Color(0, 0, 0, 0.88))
	var patch := MeshInstance3D.new()
	patch.name = "CupContact" if tabletop else "FloorContact"
	patch.mesh = cup_contact if tabletop else contact_quad
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.position = Vector3(at.x, 0.911 if tabletop else -0.002, at.z)
	patch.rotation.y = yaw
	patch.scale = Vector3(size.x, 1.0, size.y)
	add_child(patch, true)

func soft_patch_material(tint: Color) -> StandardMaterial3D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([tint, Color(tint, tint.a * 0.60), Color(tint, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var patch := StandardMaterial3D.new()
	patch.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	patch.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	patch.albedo_texture = texture
	return patch

func setup_mirror_flecks() -> void:
	# Small, fixed glints on the ceiling and the flat cornice above the back wall ribs.
	var ceiling := CEILING_Y - CEILING_THICKNESS / 2.0 - 0.006
	var cornice := -10.694
	var ceiling_glints := [Vector2(-3.58, -2.35), Vector2(-3.09, -3.00), Vector2(-2.76, -1.91),
		Vector2(-2.28, -0.78), Vector2(-1.57, -2.71), Vector2(-0.89, -3.38),
		Vector2(0.64, -3.11), Vector2(1.68, -2.48), Vector2(2.06, -1.92),
		Vector2(2.60, -2.83), Vector2(3.33, -1.03), Vector2(3.65, -2.20)]
	var cornice_glints := [Vector2(-7.04, 5.04), Vector2(-3.93, 5.12), Vector2(-2.61, 4.99),
		Vector2(2.54, 5.09), Vector2(3.89, 4.99), Vector2(7.08, 5.12)]
	var quad := QuadMesh.new()
	quad.material = soft_patch_material(Color(0.78, 0.88, 0.83, 0.14))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = ceiling_glints.size() + cornice_glints.size()
	var slot := 0
	for p: Vector2 in ceiling_glints:
		var size := 0.13 + float(slot % 3) * 0.055
		var basis := Basis(Vector3.RIGHT, PI / 2.0).scaled_local(Vector3(size, size * 0.72, 1))
		batch.set_instance_transform(slot, Transform3D(basis, Vector3(p.x, ceiling, p.y)))
		slot += 1
	for p: Vector2 in cornice_glints:
		var basis := Basis.from_scale(Vector3(0.14 + float(slot % 4) * 0.027, 0.09, 1))
		batch.set_instance_transform(slot, Transform3D(basis, Vector3(p.x, p.y, cornice)))
		slot += 1
	var glints := MultiMeshInstance3D.new()
	glints.name = "MirrorBallFlecks"
	glints.multimesh = batch
	glints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	accent_lights.add_child(glints)

func setup_fan() -> void:
	var at := Vector3(8.60, 1.35, -8.92)
	register_footprint(at, Vector2(2.31, 2.65))
	var housing := STAGE_FAN.instantiate() as Node3D
	add_child(housing)
	housing.position = at
	housing.rotation.y = -0.95
	contact_patch(at, Vector2(2.95, 1.45), housing.rotation.y)
	fan_rotor = housing.get_node("FanRotor")
	# An enamel plate on two rods, screwed to the top of the cage.
	var board := Node3D.new()
	add_child(board)
	board.position = at + Vector3(0, 1.60, 0)
	board.rotation.y = housing.rotation.y
	for x: float in [-0.62, 0.62]:
		box(Vector3(x, -0.29, 0.0), Vector3(0.035, 0.46, 0.035), BRASS, false, board)
	box(Vector3.ZERO, Vector3(2.36, 0.42, 0.05), BRASS, false, board)
	box(Vector3(0, 0, 0.012), Vector3(2.30, 0.36, 0.05), Color("1a1430"), false, board)
	stage_status = sign_text("STAGE FAN", Vector3.ZERO, CREAM, 0.0027)
	remove_child(stage_status)
	board.add_child(stage_status)
	stage_status.position = Vector3(0, 0, 0.052)
	lane_lights = Node3D.new()
	add_child(lane_lights)
	for x in [-1.22, 1.22]:
		for i in 14:
			box(Vector3(x, 0.015, -7.6 + i * 0.72), Vector3(0.055, 0.020, 0.38), CYAN, true, lane_lights)
	lane_lights.hide()
