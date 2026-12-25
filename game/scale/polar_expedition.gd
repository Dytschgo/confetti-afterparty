extends Node3D
## A separate walkable shelf. Its temporary charge never changes the checkpoint schema.
const ORIGIN := Vector3(384,0,0)
const ENTRY := Vector2(3.71,10.2)
const HOME := Vector2(0,26.5)
const WEATHER := Vector2(8,-18)
const RANGE := 2.4
const BOOST := 60.0
const BEACON := preload("res://assets/props/polar-beacon.glb")
const SIGN := preload("res://assets/props/aurora-passage-sign.glb")
var outside := false
var charged := false
var seconds := 0.0
var shelf: Node3D
var entry_label: Label3D
var station_label: Label3D
var wind: MeshInstance3D
var rotor: Node3D
var _far := 0.0

var _low := false

func setup(low: bool) -> void:
	_low = low
	name = "PolarExpedition"
	entry_label = _beacon(self,ENTRY,"ARCTIC PASSAGE",PI)

func _beacon(place: Node3D, site: Vector2, title: String, yaw: float, mounted := true) -> Label3D:
	var arch := BEACON.instantiate() as Node3D
	place.add_child(arch)
	arch.position = Vector3(site.x,0,site.y)
	arch.rotation.y = yaw
	var sign := Label3D.new()
	arch.add_child(sign)
	sign.text = title
	sign.position = Vector3(0,2.1,0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.font_size = 64
	sign.pixel_size = 0.003
	sign.outline_size = 12
	sign.outline_modulate = Color("0b1934")
	sign.modulate = Color("fff3b1")
	if mounted:
		_name_board(sign)
	return sign

## Doorway names hang on a brass crossbar clamped to both lanterns, readable
## from either side. The back face is a child of the returned label. The board
## itself stays when the lettering gives way to the E prompt.
func _name_board(sign: Label3D) -> void:
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sign.double_sided = false
	sign.outline_size = 0
	sign.pixel_size = 0.0028
	sign.position = Vector3(0,2.915,0.070)
	var back := sign.duplicate() as Label3D
	back.position = Vector3(0,0,-0.140)
	back.rotation.y = PI
	sign.add_child(back)
	sign.get_parent().add_child(SIGN.instantiate())

# Only the combined ShelfHall mesh gets the ice treatment. In particular,
# leave the independent cup rotor, gauge, path lights and sky alone.
func _ice_finish(terrain: Node3D) -> void:
	var hall := terrain.find_child("ShelfHall",true,false) as MeshInstance3D
	if not hall or not hall.mesh:
		return
	for i in hall.mesh.get_surface_count():
		var original := hall.mesh.surface_get_material(i)
		if not original:
			continue
		var kind := 0
		var tint := 0.0
		match original.resource_name:
			"Blue floe light": tint = 0.024
			"Blue floe shade": tint = -0.032
			"Blue floe": pass
			"Midnight sea": kind = 1
			"Glacial core": kind = 2
			"Lee": kind = 3
			"Distant ridges": kind = 4
			_: continue
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://game/scale/shelf_ice.gdshader")
		finish.set_shader_parameter("kind",kind)
		finish.set_shader_parameter("facet",tint)
		finish.set_shader_parameter("origin",ORIGIN)
		finish.set_shader_parameter("home",HOME)
		finish.set_shader_parameter("station",WEATHER)
		finish.set_shader_parameter("fine",not _low)
		hall.set_surface_override_material(i,finish)

func _build() -> void:
	shelf = Node3D.new()
	shelf.name = "Arctic"
	add_child(shelf)
	shelf.position = ORIGIN
	var art := load("res://assets/props/polar-shelf.glb") as PackedScene
	var terrain := art.instantiate() as Node3D
	shelf.add_child(terrain)
	_ice_finish(terrain)
	rotor = terrain.find_child("WindRotor",true,false) as Node3D
	var sky := terrain.find_child("PolarSky",true,false) as MeshInstance3D
	if sky:
		var polar_sky := ShaderMaterial.new()
		polar_sky.shader = preload("res://game/scale/horizon.gdshader")
		polar_sky.set_shader_parameter("horizon",Color("ac81bb"))
		polar_sky.set_shader_parameter("zenith",Color("091944"))
		polar_sky.set_shader_parameter("polar",true)
		polar_sky.set_shader_parameter("animated",not _low)
		sky.material_override = polar_sky
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-21,-39,0)
	rim.light_color = Color("99e6ff")
	rim.light_energy = 0.6
	shelf.add_child(rim)
	_beacon(shelf,HOME,"AURORA HALL",PI)
	station_label = _beacon(shelf,WEATHER,"WIND STATION",0.0,false)
	station_label.position = Vector3(0,4.4,0.55)
	station_label.pixel_size = 0.0055
	wind = MeshInstance3D.new()
	wind.name = "WindCharge"
	var band := CylinderMesh.new()
	band.top_radius = 0.57
	band.bottom_radius = 1.07
	band.height = 3.2
	band.cap_top = false
	band.cap_bottom = false
	band.radial_segments = 36
	wind.mesh = band
	wind.position = Vector3(WEATHER.x,1.7,WEATHER.y)
	wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/scale/wind_charge.gdshader")
	wind.material_override = material
	shelf.add_child(wind)
	wind.hide()
	var glow := OmniLight3D.new()
	shelf.add_child(glow)
	glow.position = Vector3(WEATHER.x,2.6,WEATHER.y)
	glow.light_color = Color("ffbe67")
	glow.omni_range = 8.0
	glow.light_energy = 2.1

func position_sign(eye: Camera3D) -> void:
	# Inside interaction range, the prompt replaces the overhead sign.
	var center := station_label.global_position
	if at_station(eye.position) or eye.is_position_behind(center):
		station_label.hide()
		return
	var size := eye.get_viewport().get_visible_rect().size
	var uv := eye.unproject_position(center) / size
	station_label.visible = uv.y > 0.27 and uv.y < 0.79 and absf(uv.x-0.5)<0.31

func point(eye: Vector3) -> Vector2:
	var p := eye - ORIGIN if outside else eye
	return Vector2(p.x,p.z)

func at_door(eye: Vector3) -> bool:
	return point(eye).distance_to(HOME if outside else ENTRY) <= RANGE

func at_station(eye: Vector3) -> bool:
	return outside and point(eye).distance_to(WEATHER) <= 2.5

func collect(eye: Vector3) -> bool:
	if charged or seconds > 0.0 or not at_station(eye):
		return false
	charged = true
	wind.show()
	station_label.text = "WIND STORED"
	return true

func enter(eye: Camera3D) -> void:
	if not shelf:
		_build()
	shelf.show()
	wind.visible = seconds > 0.0
	outside = true
	charged = false
	station_label.text = "WIND STATION" if seconds <= 0.0 else "WIND ACTIVE"
	_far = eye.far
	# The shelf is beyond the main room. Cull the hall including its paper buffers.
	eye.far = 220.0
	eye.position = ORIGIN+Vector3(0,1.64,24)
	eye.rotation = Vector3.ZERO

func leave(eye: Camera3D, floor_y: float) -> void:
	shelf.hide()
	outside = false
	eye.far = _far
	eye.position = Vector3(0,1.64+floor_y,8)
	eye.rotation = Vector3(-0.12,0,0)
	if charged:
		seconds = BOOST
	charged = false

func tick(delta: float) -> void:
	if outside and wind.visible and not _low:
		wind.rotate_y(-delta*2.45)
	if outside and rotor:
		rotor.rotate_y(delta*(4.5 if charged else 2.65))
	if not outside:
		seconds = maxf(0.0,seconds-delta)

func move(p: Vector2, step: Vector2) -> Vector2:
	var origin := Vector2(ORIGIN.x,ORIGIN.z)
	var pos := p-origin
	for shift in [Vector2(step.x,0),Vector2(0,step.y)]:
		var dest: Vector2 = (pos+shift).clamp(Vector2(-23.4,-27.4),Vector2(23.4,27.4))
		if _passable(dest,HOME) and _passable(dest,WEATHER) and dest.distance_squared_to(WEATHER) > 0.81*0.81:
			pos = dest
	return pos+origin

func _passable(p: Vector2, site: Vector2) -> bool:
	var q := (p-site).abs()
	return q.y >= 0.65 or q.x < 0.94 or q.x > 2.25

func crossed(eye: Vector3) -> bool:
	var p := point(eye)-HOME
	return outside and absf(p.x)<0.94 and p.y>=0.0

func guide(eye: Camera3D, home: bool) -> void:
	var site := (HOME if home else WEATHER) if outside else ENTRY
	var target := Vector3(site.x,1.8,site.y)
	if outside:
		target += ORIGIN
	if point(eye.position).distance_to(site)>0.1:
		eye.look_at(target)

func objective(eye: Vector3) -> String:
	var heading_home := charged or seconds > 0.0
	var site := HOME if heading_home else WEATHER
	return "%s   %d m" % ["Return to hall" if heading_home else "Wind station",roundi(point(eye).distance_to(site))]

func hint(eye: Vector3) -> String:
	if at_door(eye):
		return "G  Return to Aurora"
	if at_station(eye) and not charged and seconds <= 0.0:
		return "E  Store polar wind"
	return "R  Find return gate" if charged or seconds > 0.0 else "F  Wind station    R  Return"
