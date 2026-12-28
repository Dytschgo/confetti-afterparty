extends "res://game/scale/activities/tidal/stage.gd"
## The Sunken Grand. The baked cutaway uses the simulation's cell centres,
## with plank tops at Y = 0. All animation stays in this stage's local space.

const WRECK = preload("res://assets/props/minigames/tidal_wreck.glb")
const Model = preload("res://game/scale/activities/tidal/sunken_grand.gd")
const Aquarium = preload("res://game/scale/maps/tidal/aquarium.gd")
const Batch = preload("res://game/scale/maps/tidal/brasswork.gd")

const SUB_Y := 1.68
const SWIVEL := Vector3(0.0, -0.376, -0.225)
const HEAD_Y := 1.18
const GRIP_HEIGHT := 0.434
const PLINTH_Y := 0.385
const WRECK_LAYER := 1 << 18

var _sub: MeshInstance3D
var _prop: Node3D
var _ram: Node3D
var _head: Node3D
var _port: Node3D
var _starboard: Node3D
var _hurt: StandardMaterial3D
var _bell: Node3D
var _bell_home := Vector3.ZERO
var _halo: MeshInstance3D
var _haul := 0.0
var _landing := 0.0
var _release := Vector3.ZERO
var _grille: Node3D
var _unlocked: StandardMaterial3D
var _locks: Array[MeshInstance3D] = []
var _lids: Array[Node3D] = []
var _trays: Array[Node3D] = []
var _posts: Array[Node3D] = []
var _keys: Array[Node3D] = []
var _markers: Array[Label3D] = []
var _collected: Array[float] = []
var _jellies: Array[Node3D] = []
var _jelly_tails: Array[Node3D] = []
var _jelly_skins: Array[ShaderMaterial] = []
var _dock_mat: StandardMaterial3D
var _fish: Array[Node3D] = []
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO
var _cam_ready := false


func fog_density() -> float:
	return 0.036


func dome_colours() -> Array[Color]:
	return [Color("2b989d"), Color("050d24")]


func _environment() -> Environment:
	var env := super._environment()
	env.ambient_light_energy = 0.52
	env.fog_light_color = Color("09364c")
	return env


func _at(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


func build() -> void:
	if mapped:
		camera.environment = _environment()
		_build_dome_and_light()
	var wreck := WRECK.instantiate() as Node3D
	add_child(wreck)
	# On the outer key runs the chase camera sees past the modelled sand.
	# Continue below it into the same blue water as the horizon.
	var bed := PlaneMesh.new()
	bed.size = Vector2(184,184)
	var sand := _dome_mat.duplicate() as ShaderMaterial
	sand.set_shader_parameter("seabed", true)
	sand.set_shader_parameter("eye_height", 9.0)
	_water_passes.append(sand)
	solid(self, bed, Vector3(0, -2, 0), sand)
	_sub = wreck.get_node("Bathysphere") as MeshInstance3D
	_prop = _sub.get_node("Screw") as Node3D
	_ram = wreck.get_node("GrappleRam") as Node3D
	_head = wreck.get_node("Crosshead") as Node3D
	_port = _head.get_node("PortPincer") as Node3D
	_starboard = _head.get_node("StarboardPincer") as Node3D
	_bell = wreck.get_node("HotelBell") as Node3D
	_bell_home = _at(game.bell_spot(), PLINTH_Y)
	_halo = ball(_bell, 0.34, Vector3.UP * 0.15, glow(Color("ffd98a"), 0.14), 14)
	# Project the same moving lattice across adjacent surfaces without
	# replacing the deck's baked inlays or the sub's damage flash.
	var light := _reef_light(1.34, 0.17 if not low else 0.10)
	for title in ["TeakDeck", "SandRidges", "CoralGardens", "SaloonInlay", "GrandSalon", "LinerBulkheads"]:
		var part := wreck.get_node(title) as MeshInstance3D
		part.material_overlay = light
	_shafts([Vector3(-10, -2, -10), Vector3(1, -2, -13), Vector3(12, -2, -7),
		Vector3(-7, -2, 0), Vector3(4, -2, 1), Vector3(11, -2, 6),
		Vector3(-1, -2, 10), Vector3(3, -2, 14)], 14.0, 2.75, 0.13)
	_build_sub()
	_build_keys(wreck.get_node("RelicTrunk") as Node3D)
	_grille = wreck.get_node("DeskGrille")
	# Keep the rim readable against the blue ambient light, even from the
	# unlit side of the desk. The blue enamel and keyholes stay dark.
	var inlay := ShaderMaterial.new()
	inlay.shader = Shader.new()
	inlay.shader.code = """
shader_type spatial;
void fragment() {
	float brass = smoothstep(0.08,0.46,COLOR.r);
	float edge = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	ALBEDO = COLOR.rgb;
	METALLIC = 0.55*brass;
	ROUGHNESS = mix(0.55,0.26,brass);
	EMISSION = COLOR.rgb*(0.07+brass*(0.28+0.34*edge));
}
"""
	(_grille as MeshInstance3D).material_override = inlay
	_unlocked = paint(Color("ffd98a"), 0.0, 0.3, true)
	for i in 3:
		_locks.append(_grille.get_node("Lock%d" % i) as MeshInstance3D)
	_build_lights_and_signs()
	_build_jellies()
	_build_fish()
	if not quiet:
		bubbles(self, Vector3(0, 1.2, 0), Vector3(16, 1, 16), 40)
	for item in wreck.find_children("*", "MeshInstance3D", true, false):
		(item as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if mapped:
		# The hall's roaming whales cross this part of the shelf. Isolate only
		# this camera's draw list, leaving the live room and its lights alone.
		camera.cull_mask = WRECK_LAYER
		for item in find_children("*", "GeometryInstance3D", true, false):
			(item as GeometryInstance3D).layers = WRECK_LAYER
		for item in find_children("*", "Light3D", true, false):
			(item as Light3D).light_cull_mask = WRECK_LAYER


func _build_sub() -> void:
	_hurt = glow(Color("ff4125"), 0.0)
	_sub.material_overlay = _hurt
	var lens := _sub.get_node("SearchlightLens") as Node3D
	var lamp := SpotLight3D.new()
	lamp.light_color = Color("ffda94")
	lamp.light_energy = 3.6
	lamp.spot_range = 9.0 * scale.x
	lamp.spot_angle = 29.0
	lamp.position = Vector3.FORWARD * 0.029
	lamp.rotation.x = -0.36
	lens.add_child(lamp)
	# Keep the glow inside the contact disc. Only the spotlight reaches the deck.
	ball(lens, 0.092, Vector3.BACK * 0.028, glow(Color("fff1c8"), 0.18), 12)


func _build_keys(template: Node3D) -> void:
	# Duplicate the unmodified hierarchy before adding per-trunk artwork.
	var trunks: Array[Node3D] = [template]
	for i in range(1, game.keys.size()):
		var copy := template.duplicate() as Node3D
		template.get_parent().add_child(copy)
		trunks.append(copy)
	for i in trunks.size():
		var trunk := trunks[i]
		trunk.position = _at(game.key_spot(i))
		var tray := trunk.get_node("VelvetTray") as Node3D
		_lids.append(trunk.get_node("BarrelLid") as Node3D)
		_trays.append(tray)
		_keys.append(tray.get_node("RoomKey") as Node3D)
		_posts.append(cyl(trunk, 0.042, 0.068, 1.0, Vector3.ZERO, brass(), 10))
		var label := tag(trunk, str(i + 1), Vector3.UP * 1.12, 0.32, Color("ffe29b"))
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_markers.append(label)
		_collected.append(0.0)


func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	if low and energy < 0.9:
		return
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach * scale.x
	lamp.position = at
	add_child(lamp)


func _build_lights_and_signs() -> void:
	# Six local pools plus the searchlight fit the Compatibility light budget.
	for col in [4, 10]:
		_lamp(_at(Model.cell_centre(col, 7), 2.2), Color("ffb35e"), 1.65, 7.8)
	for i in 3:
		_lamp(_at(game.key_spot(i), 1.9), Color("64f3ed"), 0.88, 5.6)
	_lamp(_bell_home + Vector3.UP * 1.6, Color("ffbf60"), 1.56, 5.8)
	_dock_mat = glow(Color("7fffd4"), 0.4)
	hoop(self, 1.16, 0.055, _at(game.dock_spot(), 0.04), _dock_mat, 40)
	var rooms := ["GRAND STAIR", "BALLROOM", "GUEST WING", "FRONT DESK", "DOCK"]
	var cells := [Vector2i(2, 5), Vector2i(7, 5), Vector2i(12, 5), game.gate_cell(), Vector2i(7, 12)]
	for i in rooms.size():
		var cell: Vector2i = cells[i]
		var pos := _at(Model.cell_centre(cell.x, cell.y), 2.48)
		var label := tag(self, rooms[i], pos, 0.28, BRASS if i != 4 else Color("9fffe0"))
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.x -= 1.5 if i == 4 else 0.0


func _build_jellies() -> void:
	# The hall's moon jelly, its rim scaled to the exact sting radius. Every
	# bell shares two meshes; the ribbons hang on a pivot of their own.
	var shader := Shader.new()
	shader.code = Aquarium.BELL_SHADER
	var bell := Batch.new()
	Aquarium.bell(low, bell)
	var ribbons := Batch.new()
	Aquarium.ribbons(low, ribbons)
	var meshes: Array[Mesh] = []
	for i in game.jelly_count():
		var root := Node3D.new()
		add_child(root)
		var body := Node3D.new()
		body.scale = Vector3.ONE * (Model.JELLY_R / 0.81)
		root.add_child(body)
		var tails := Node3D.new()
		body.add_child(tails)
		var skin := ShaderMaterial.new()
		skin.shader = shader
		if i == 0:
			meshes = [
				bell.install(body, "MoonBell", skin).mesh,
				ribbons.install(tails, "Ribbons", skin).mesh]
		else:
			solid(body, meshes[0], Vector3.ZERO, skin)
			solid(tails, meshes[1], Vector3.ZERO, skin)
		for part in body.find_children("*", "MeshInstance3D", true, false):
			(part as MeshInstance3D).extra_cull_margin = 0.4
		_jellies.append(root)
		_jelly_tails.append(tails)
		_jelly_skins.append(skin)


func _build_fish() -> void:
	for k in (3 if low else 7):
		_fish.append(fish(self, 0.34, k % 3))


func _animate_keys(p: Vector2, delta: float) -> void:
	for i in _keys.size():
		var found: bool = game.keys[i]
		var distance := p.distance_to(game.key_spot(i))
		# First clear the full swing of the lid, then raise the velvet tray.
		# Backing away reverses the sequence, even at a low frame rate.
		var opened := 1.0 if found else 1.0 - smoothstep(2.3, 3.4, distance)
		var raised := 1.0 if found else 1.0 - smoothstep(1.45, 2.3, distance)
		_lids[i].rotation.x = -1.78 * opened
		var tray_y := lerpf(0.104, 0.46, raised)
		_trays[i].position.y = tray_y
		var post_height := tray_y - 0.086
		_posts[i].scale.y = post_height
		_posts[i].position.y = 0.066 + post_height * 0.5
		_markers[i].visible = not found
		if not found:
			_collected[i] = 0.0
		else:
			_collected[i] = 1.0 if quiet else minf(1.0, _collected[i] + delta * 3.6)
		var lift := smoothstep(0.0, 1.0, _collected[i])
		_keys[i].position.y = lift * 0.39
		_keys[i].scale = Vector3.ONE * maxf(0.01, 1.0 - lift)
		_keys[i].visible = lift < 1.0


func _animate_gate(p: Vector2) -> void:
	var lift: float = game.gate_lift
	if game.gate_open:
		# The model unlocks immediately. Never leave a visual bar in an
		# open doorway if the view is restored halfway through the lift.
		var gate := Vector2(_grille.position.x, _grille.position.z)
		lift = maxf(lift, 1.0 - smoothstep(1.55, 2.45, p.distance_to(gate)))
	_grille.position.y = lift * 2.3
	_grille.scale.y = 1.0 - lift * 0.96
	_grille.visible = lift < 1.0
	var found: int = game.keys_found()
	for i in _locks.size():
		_locks[i].material_override = _unlocked if i < found else null


func _animate_grapple(delta: float) -> void:
	# Yaw carries the suspended load. Pitch and roll only move the swivel.
	# 0.225 bow offset + 0.219 bell rim < the model's 0.50 contact radius.
	var start := _sub.transform * SWIVEL
	var stowed := _sub.position + _at(game.forward() * 0.225)
	stowed.y = HEAD_Y
	var head := stowed
	var yaw := _sub.rotation.y
	var grip := Vector3.UP * GRIP_HEIGHT
	var spread := 0.74
	var snap: float = game.claw
	if game.carrying:
		# One haul per pickup. Pressing Space while laden cannot release or
		# teleport the bell back to the plinth.
		_haul = 1.0 if quiet else minf(1.0, _haul + delta * 2.5)
		# Finish stowing before rounding the office doorway at high speed.
		var north_limit := _bell_home.z - Model.CELL * 0.5 + Model.SUB_R
		if _sub.position.z < north_limit:
			_haul = maxf(_haul, smoothstep(0.0, 0.04, north_limit - _sub.position.z))
		var reach := smoothstep(0.0, 0.28, _haul)
		var lower := smoothstep(0.28, 0.43, _haul)
		var close := smoothstep(0.43, 0.53, _haul)
		var hoist := smoothstep(0.53, 0.74, _haul)
		var retract := smoothstep(0.68, 1.0, _haul)
		var extension := reach * (1.0 - retract)
		head = stowed.lerp(_bell_home + grip, extension)
		# Keep the ram behind the crosshead even on an oblique approach.
		var toward := _bell_home - start
		yaw = lerp_angle(yaw, atan2(-toward.x, -toward.z), extension)
		head.y = lerpf(HEAD_Y, PLINTH_Y + GRIP_HEIGHT, lower * (1.0 - hoist))
		spread *= 1.0 - close
		_bell.position = head - grip if _haul >= 0.53 else _bell_home
		_release = _bell.position
	elif game.won:
		_landing = 1.0 if quiet else minf(1.0, _landing + delta * 2.0)
		spread *= smoothstep(0.0, 0.24, _landing)
		var drop := smoothstep(0.24, 1.0, _landing)
		_bell.position = _release.lerp(_at(game.dock_spot()), drop)
	else:
		_haul = 0.0
		_landing = 0.0
		_bell.position = _bell_home
		_release = stowed - grip
		spread *= 1.0 - sin(PI * snap)
	_halo.visible = game.gate_open and not game.carrying and not game.won
	_head.position = head
	_head.rotation.y = yaw
	_port.rotation.z = -spread
	_starboard.rotation.z = spread
	var axis := head - start
	var ram_basis := Basis(Quaternion(Vector3.DOWN, axis.normalized()))
	ram_basis.y *= axis.length()
	_ram.transform = Transform3D(ram_basis, start)


func _animate_life(t: float) -> void:
	for i in _jellies.size():
		var pulse := 0.0 if quiet else sin(t * 2.4 + i)
		var jelly := _jellies[i]
		jelly.position = _at(game.jelly_pos(i), SUB_Y + 0.23 + pulse * 0.08)
		_jelly_skins[i].set_shader_parameter("beat", 0.0 if quiet else t * 2.4 + i)
		_jelly_tails[i].rotation = Vector3(pulse * 0.15, 0.0, -pulse * 0.1)
	for i in _fish.size():
		# Swim over the colonnade instead of through pillars and bulkheads.
		var phase := i * 1.9
		var w := t * 0.3 + phase
		var z := -2.4 + cos(w) * 2.0 + (phase - 5.0) * 0.4
		_fish[i].position = Vector3(sin(w) * 9.0, 3.06 + sin(w * 2.3) * 0.17, z)
		_fish[i].rotation.y = -atan2(-sin(w) * 2.0, cos(w) * 9.0)


func animate(delta: float) -> void:
	var p: Vector2 = game.sub
	var heading: float = game.heading
	var bob := 0.0 if quiet else sin(clock * 1.6) * 0.035
	# After a result idle() coasts without collision resolution. Keep the last
	# legal pose instead of following the model through the stern or a wall.
	if not _cam_ready or not (game.won or game.failed):
		_sub.position = _at(p, SUB_Y + bob)
	var drift: float = game.vel.dot(Vector2(cos(heading), sin(heading)))
	var bank := 0.0 if quiet else clampf(-drift * 0.045, -0.14, 0.14)
	var pitch := 0.0 if quiet else float(game.throttle) * -0.045
	_sub.rotation = Vector3(pitch, -heading, bank)
	if not quiet:
		var spin := 4.0 + float(game.throttle) * 18.0
		_prop.rotation.z = fmod(_prop.rotation.z + delta * spin, TAU)
	_hurt.albedo_color.a = float(game.flash) * (0.25 if quiet else 0.9)
	_animate_keys(p, delta)
	_animate_gate(p)
	_animate_grapple(delta)
	_animate_life(clock)
	var shine := 0.0 if quiet else sin(clock * 3.0) * 0.2
	_dock_mat.albedo_color.a = 0.65 + shine if game.carrying or game.won else 0.18
	var forward := _at(game.forward())
	var want_pos := _sub.position - forward * 4.4 + Vector3.UP * 6.6
	var want_look := _sub.position + forward * 2.0 - Vector3.UP * 0.65
	if not _cam_ready or quiet or (delta <= 0.0 and _cam_pos.distance_to(want_pos) > 2.0):
		_cam_pos = want_pos
		_cam_look = want_look
		_cam_ready = true
	else:
		_cam_pos = _cam_pos.lerp(want_pos, 1.0 - exp(-delta * 4.4))
		_cam_look = _cam_look.lerp(want_look, 1.0 - exp(-delta * 5.0))
	camera.fov = 56.0
	aim(_cam_pos, _cam_look)
