extends Node3D
## Each Blender venue batches the static architecture and only keeps a
## separate assembly for landmarks that move in real time.

const Vfx = preload("res://game/campaign/skills/volumetric_vfx.gd")
const Plan = preload("res://game/campaign/hall_plan.gd")
const HALLS := Plan.Identity.HALLS
const LANDMARK := preload("res://game/scale/encore_landmark.gdshader")
const MOTION := ["Flywheel","Shoal","NightTrain"]
const Marine = preload("res://game/scale/marine_life.gd")
const Pelagic = preload("res://game/scale/pelagic.gd")
const Dressing = preload("res://game/scale/sunrise_dressing.gd")
var runners: Pelagic
var reef: Marine
var moving: Node3D
var platform_decks: Array[ShaderMaterial] = []
var _elapsed := 0.0
var _venue := 0
var floor_area: Plan.Surface
var map_view: Node3D
var _animate_map := false

## Player-centre bounds. The two returns pass through the outermost east bays.
## Keep the middle sightlines open above the balustrade, never through it.
func contains_player(p: Vector2) -> bool:
	return Plan.contains_player(_venue,p,floor_area)

const DECK := preload("res://game/scale/deck.gdshader")
const SKY := preload("res://game/scale/horizon.gdshader")
const PALM := preload("res://assets/props/potted-palm.glb")
const SPEAKER := preload("res://assets/props/stage-speaker.glb")
# Horizon, zenith, diffuse ambient, work light, left and right accents.
const LIGHT := [
	["ffbd88", "8268a5", "ffe3d7", "fff1cf", "ffb67e", "ff937a"],
	["deeffb", "6099bc", "d8f6ff", "f4fff3", "7cf5dc", "ffe4a8"],
	["ffd2a4", "5094c4", "d3e6ff", "fcf7df", "ff9160", "7ae1ff"],
	["77336d", "171438", "e5d7ff", "f7ecff", "ff438a", "44daff"],
	["252957", "07091c", "d6e0ff", "d5ebff", "79dbff", "ff9554"],
	["513c76", "0f1334", "d8dcff", "e8f3ff", "43ffd4", "ff84d4"],
	["ff9a54", "441e39", "ffe0b7", "ffdcab", "ff5c28", "ffb642"],
	["1375a3", "06204c", "a5ecff", "aeefff", "22ffe7", "d25aff"],
	["8c759c", "101836", "e7dcff", "ffecd0", "ffd680", "fc6a59"],
]

func _process(delta: float) -> void:
	if reef and reef.orbit_paused:
		return
	advance_landmark(delta)

# Scripted replays drive this same clock explicitly, independent of image writes.
func advance_landmark(delta: float) -> void:
	_elapsed += delta
	if _animate_map:
		map_view.call("advance",_elapsed)
	if moving == null:
		return
	match _venue:
		6:
			moving.rotation.z = -0.44 * _elapsed
		7:
			reef.advance(_elapsed)
			runners.advance(_elapsed)
			# The shoal circles the outside of the tunnel on a 21 m radius.
			var bearing := _elapsed * 0.074
			moving.position = Vector3(21.0 * sin(bearing), 0.0, -21.0 * cos(bearing))
			moving.rotation.y = -bearing
			moving.position.y = 0.35 * sin(_elapsed * 0.68)
			moving.rotation.z = 0.04 * sin(_elapsed * 0.54)
		8:
			# The five flush carriages loop on one carriage pitch.
			moving.position.x = -fposmod(_elapsed * 3.7,10.3)
			for deck in platform_decks:
				deck.set_shader_parameter("carriage_x",moving.position.x)

func build(index: int, low: bool, area: Plan.Surface = null, reduced := false) -> void:
	assert(index >= 0 and index < HALLS.size())
	floor_area = area
	var rebuilt := area!=null and area.hall==index
	var palette: Array = LIGHT[index]
	# Pale blue paving under the orbital work lights needs a broader highlight
	# so that the white pickup count remains visible against cleared tile.
	var orbital: bool = HALLS[index] == "orbit"
	# The saved paper recipe also owns the visible floor. Never put a
	# historic rectangle into new architecture, or a wall across a bridge.
	var hall: Node3D
	if not rebuilt or index>=6:
		hall = (load("res://assets/scale/%s.glb" % HALLS[index]) as PackedScene).instantiate() as Node3D
	else:
		hall = Node3D.new()
	# Set the final visibility masks before Godot indexes the Blender meshes.
	# Changing a paired mesh to layer 0 later can strand it on a venue light
	# when leaving the room. Keep the live landmark and all its children.
	if index >= 6:
		moving = hall.find_child(MOTION[index-6],true,false) as Node3D
	# Both replacement meshes still use the animated Blender pivot.
	if index == 7 or (index == Plan.EXPRESS and rebuilt):
		(moving as MeshInstance3D).layers = 0
	if rebuilt:
		for part in hall.find_children("*", "MeshInstance3D", true, false):
			if part!=moving and part.name!="ReefGarden" and (not moving or not moving.is_ancestor_of(part)):
				(part as MeshInstance3D).layers = 0
	add_child(hall)
	if rebuilt:
		map_view = Plan.Maps.furnish(self,index,low,reduced)
		_animate_map = map_view.has_method("advance")
	if not rebuilt and index in [0, 1, 2]:
		# Finished bays sit outside the playable rectangle. Lamps baked into
		# the props keep their silhouettes legible without new dynamic lights.
		var bay := load("res://assets/scale/%s-story.glb" % HALLS[index]) as PackedScene
		var display := bay.instantiate() as Node3D
		display.name = "NorthGallery"
		# Seat the cabinet plinths on the finished tile.
		display.position.y = -0.01
		add_child(display)
		for mesh in display.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not rebuilt and index == Plan.SUNRISE:
		add_child(Dressing.new())
	_venue = index
	if index == 7:
		# Keep the Blender landmark and its orbit. Only its old proxy
		# geometry is excluded from the camera's visibility layers.
		runners = Pelagic.new()
		moving.add_child(runners)
		runners.setup(low)
		reef = Marine.new()
		add_child(reef)
		reef.setup(low,false,-0.90 if rebuilt else -0.025)
	set_process(_animate_map or (moving != null and (not low or index >= 7)))
	var sky := ShaderMaterial.new()
	sky.shader = SKY
	sky.set_shader_parameter("horizon", Color(palette[0]))
	sky.set_shader_parameter("zenith", Color(palette[1]))
	sky.set_shader_parameter("polar", index == 5)
	sky.set_shader_parameter("submerged", index == 7)
	sky.set_shader_parameter("animated", not low)
	for part in hall.find_children("*", "MeshInstance3D", true, false):
		var model := part as MeshInstance3D
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if model.layers == 0 and model != moving:
			continue
		if index==7 and model.name=="ReefGarden":
			var garden := ShaderMaterial.new()
			garden.shader = preload("res://game/scale/reef_garden.gdshader")
			garden.set_shader_parameter("animated",not low)
			model.material_override = garden
			continue
		for i in model.mesh.get_surface_count():
			var surface := model.mesh.surface_get_material(i)
			if surface.resource_name.begins_with("Satin paving") and not low:
				var deck := ShaderMaterial.new()
				deck.shader = DECK
				if index == 8:
					platform_decks.append(deck)
				deck.set_shader_parameter("venue", index)
				deck.set_shader_parameter("stone", (surface as StandardMaterial3D).albedo_color)
				deck.set_shader_parameter("rim", Color(palette[4]))
				deck.set_shader_parameter("polished", index >= 3)
				if orbital:
					deck.set_shader_parameter("base_roughness", 0.46)
					deck.set_shader_parameter("base_metallic", 0.15)
				elif index >= 3:
					deck.set_shader_parameter("base_roughness", 0.29)
					deck.set_shader_parameter("base_metallic", 0.31)
				model.set_surface_override_material(i, deck)
			elif surface.resource_name in ["Smelter", "Depth", "Carriage"]:
				var effect := ShaderMaterial.new()
				effect.shader = LANDMARK
				effect.set_shader_parameter("mode", index - 6)
				effect.set_shader_parameter("animated", not low)
				model.set_surface_override_material(i, effect)
			elif surface.resource_name == "Horizon":
				model.set_surface_override_material(i, sky)

	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(palette[1])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(palette[2])
	env.ambient_light_energy = 0.52 if index < 3 else 0.46
	# Reserve contrast for the side lights. Keep the Express carriage and
	# reflected windows under their calibrated rig, and Low under its flat fill.
	var sculpt := not low and index != 8
	if sculpt:
		env.ambient_light_energy *= 0.85
	Vfx.configure_venue(env, low, Color(palette[0]), Color(palette[1]))
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, 157, 0)
	sun.light_energy = 0.48 if index < 3 else 0.32
	sun.light_color = Color(palette[3])
	if sculpt:
		# Rake the gilding across one face of each moulding and the opposite
		# jamb. The paired lights below pick out the reverse edge.
		sun.rotation_degrees = Vector3(-42, 137, 0)
		sun.light_energy *= 1.19
	if orbital:
		sun.light_specular = 0.46
	add_child(sun)
	for side in [-1.0, 1.0]:
		for z in [-5.0, 5.0]:
			var fill := OmniLight3D.new()
			fill.position = Vector3(side * 6.25, 5.36, z)
			fill.omni_range = 12.0
			fill.omni_attenuation = 0.76
			fill.light_color = Color(palette[3])
			fill.light_energy = 0.96
			if sculpt:
				# Near the north facade, graze the joinery from just inside
				# each bay. The south pair stays broad and almost neutral.
				var north: bool = z < 0.0
				var tint := Color(palette[4 if side < 0 else 5])
				fill.light_color = fill.light_color.lerp(tint, 0.48 if north else 0.15)
				if north:
					fill.position = Vector3(side * 5.65, 4.4, -7.65)
					fill.omni_range = 10.25
					fill.light_energy = 1.55
					fill.light_specular = 0.65
			if orbital:
				fill.light_specular = 0.34
			add_child(fill)
		# The old halls' north wall is gone in Aurora: there the pair shone pink
		# through the glacier arch and green on the hotel.
		if not low and not (rebuilt and index == 5):
			var accent := SpotLight3D.new()
			accent.position = Vector3(side * 9.0, 6.8, -6.6)
			var target := Vector3(side * 8.0, 0, -9.6)
			if index < 3:
				target = Vector3(side * 3.71, 1.65, -10.35)
			accent.look_at_from_position(accent.position, target)
			accent.spot_range = 11.4
			accent.spot_angle = 39.0
			accent.light_color = Color(palette[4 if side < 0 else 5])
			accent.light_energy = 3.8
			if orbital:
				accent.light_specular = 0.42
			add_child(accent)
		# Recess dressing stays beyond the 24 x 20 m sweep rectangle.
		# The west recess in Winter Garden is the station arch.
		if not rebuilt and index in [0, 1, 3, 5] and not (index == 1 and side < 0):
			var dressing := (PALM if index < 2 else SPEAKER).instantiate() as Node3D
			dressing.position = Vector3(side * 7.46, 0, -10.42)
			dressing.scale = Vector3.ONE * (0.55 if index < 2 else 0.94)
			add_child(dressing)
	if sculpt and not rebuilt:
		_ground_north_bays(index)

# One draw for the soft foot of the door, cabinet plinths and freestanding
# props. The quads stay on the scenery strip, beyond the last paper row.
func _ground_north_bays(index: int) -> void:
	# x centre, width, depth. All bases share z = -10.48 m.
	var bases: Array[Vector3] = [Vector3(0.0, 4.4, 0.94)]
	for side in [-1.0, 1.0]:
		if index < 3:
			bases.append(Vector3(side * 3.71, 3.54, 0.94))
		if index == 1 and side < 0:
			for foot in [-8.26, -6.60]:
				bases.append(Vector3(foot, 0.52, 0.6))
		elif index in [0, 1, 3, 5]:
			bases.append(Vector3(side * 7.46, 0.95 if index < 2 else 1.35, 0.92))
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.57, 1.0])
	fade.colors = PackedColorArray([Color(0,0,0,0.46), Color(0,0,0,0.32), Color.TRANSPARENT])
	var mask := GradientTexture2D.new()
	mask.width = 64
	mask.height = 64
	mask.gradient = fade
	mask.fill = GradientTexture2D.FILL_RADIAL
	mask.fill_from = Vector2(0.5, 0.5)
	mask.fill_to = Vector2(1.0, 0.5)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = mask
	var patch := QuadMesh.new()
	patch.size = Vector2.ONE
	patch.orientation = PlaneMesh.FACE_Y
	patch.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = patch
	batch.instance_count = bases.size()
	for i in bases.size():
		var base := bases[i]
		var shape := Basis.from_scale(Vector3(base.y, 1.0, base.z))
		batch.set_instance_transform(i, Transform3D(shape, Vector3(base.x, 0.004, -10.48)))
	var contacts := MultiMeshInstance3D.new()
	contacts.name = "NorthBayContact"
	contacts.multimesh = batch
	contacts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(contacts)
