extends Node3D
## Brass service totem beside the entry aisle. All measurements are local
## metres. The boarding key and destination share one pinstriped enamel casting.
const Kit := preload("res://ui/ui_theme.gd")
const Plan := preload("res://game/campaign/hall_plan.gd")
const BRASS := Color("c38847")
const EDGE := Color("ffe3a5")
const BLACK := Color("171528")
const IVORY := Color("fff3d9")
const DONE := Color("70ffe1")
const Controls := preload("res://game/controls.gd")
var _key := 0
var _key_letter: Label3D
var _metal: SurfaceTool
var _type: Font
var _accent: Color
var _destination: Label3D
var _check: Label3D
var _stand := Node3D.new()
var _turns := false

func setup(stage: int, title: String, low: bool, key := "G") -> void:
	name = "ServiceBeacon"
	add_child(_stand)
	var foot := Plan.service(stage)
	_stand.position = Vector3(foot.x,2.025,foot.y)
	# Face the counter, where the player reads it.
	_stand.rotation.y = atan2(-0.5-foot.x,8.3-foot.y) if stage==Plan.EXPRESS else 0.62
	_turns = stage==Plan.EXPRESS
	_type = Kit.font(680)
	_accent = {4:Color("93e6ff"),7:Color("78ffe4"),8:Color("ffcf83")}[stage]
	var enamel: Color = {4:Color("20294c"),7:Color("083749"),8:Color("4c1d35")}[stage]
	_metal = SurfaceTool.new()
	_metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A sign with a body: the enamel is only its face.
	_slab(0,-1.0,0.030,2.0,-0.030,-0.001,BLACK)
	_slab(0,-1.985,0.168,0.080,-0.080,0.018,BLACK)
	_slab(0,0,0.910,0.240,-0.030,0.021,BLACK)
	# Turned posts, foot collars and stepped shoulders. A single batch
	# keeps all ornament off the draw-call budget of the train.
	_trim(0,-1.0,0.025,2.0,BLACK,0.0)
	_trim(0,-1.0,0.014,2.0,BRASS,0.014)
	for side: int in [-1,1]:
		_trim(0.004*side,-1.0,0.0024,1.95,EDGE,0.016)
		_trim(0.080*side,-0.171,0.016,0.206,BRASS,0.008,-side*0.91)
	_trim(0,-1.985,0.168,0.080,BLACK,0.019)
	for y in [-1.945,-1.89,-0.258,-0.235]:
		_trim(0,y,0.066,0.015,EDGE,0.020)
	_plate(0,0,0.946,0.276,0.042,BLACK,0.022)
	_plate(0,0,0.931,0.261,0.040,BRASS,0.026)
	_plate(0,0,0.915,0.246,0.036,EDGE,0.029)
	_plate(0,0,0.907,0.238,0.034,enamel,0.032)
	_plate(-0.34,0,0.163,0.163,0.037,_accent,0.035)
	_plate(-0.34,0,0.143,0.143,0.031,BLACK,0.038)
	for side: int in [-1,1]:
		_trim(0.09,side*0.085,0.595,0.004,BRASS,0.036)
		if not low:
			for x in [-0.433,0.432]:
				_plate(x,side*0.067,0.014,0.014,0.004,EDGE,0.038)
	# The small crest repeats the destination's architecture.
	match stage:
		4:
			for tilt in [-0.46,0.46]:
				for i in 18:
					var a := TAU*i/18
					var b := TAU*(i+1)/18
					var p := Vector2(0.103*cos(a),0.030*sin(a)).rotated(tilt)
					var q := Vector2(0.103*cos(b),0.030*sin(b)).rotated(tilt)
					_line(p,q,0.008,_accent,0.043)
			_plate(0,0.15,0.043,0.043,0.013,EDGE,0.048)
		7:
			for i in range(-4,5):
				var angle := float(i)*0.27
				var tip := Vector2(sin(angle),cos(angle))*(0.103-absf(angle)*0.026)
				_line(Vector2(0,-0.036),tip-Vector2(0,0.036),0.013,_accent if i%2 else EDGE,0.044)
			_plate(0,0.123,0.045,0.045,0.014,IVORY,0.049)
		8:
			for i in 3:
				_trim(0,0.133+i*0.018,0.31-i*0.068,0.012,EDGE,0.042)
			_plate(0,0.15,0.082,0.082,0.023,BLACK,0.045)
			_plate(0,0.15,0.066,0.066,0.020,_accent,0.048)
			_line(Vector2.ZERO,Vector2(0,0.024),0.005,BLACK,0.052)
			_line(Vector2.ZERO,Vector2(0.018,-0.009),0.005,BLACK,0.053)
	if stage==Plan.EXPRESS:
		# A ticket hung under the sign says what the ride is worth.
		for side: int in [-1,1]:
			_trim(side*0.27,-0.012,0.010,0.05,BRASS,0.030)
		_plate(0,-0.225,0.74,0.150,0.022,BLACK,0.030)
		_plate(0,-0.225,0.725,0.135,0.020,_accent,0.034)
		_plate(0,-0.225,0.705,0.115,0.016,BLACK,0.038)
	var ink := StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo = true
	ink.vertex_color_is_srgb = true
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := MeshInstance3D.new()
	body.mesh = _metal.commit()
	body.material_override = ink
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stand.add_child(body)
	_metal = null
	_key = key.unicode_at(0)
	_key_letter = _letter(Controls.label(_key),Vector3(-0.34,0,0.044),0.106,_accent)
	add_to_group(Controls.PROMPTS)
	_destination = _letter(title.trim_prefix("The "),Vector3(0.083,0,0.042),0.079,IVORY)
	if stage==Plan.EXPRESS:
		_letter("+50% SUCTION HERE",Vector3(0,-0.225,0.044),0.064,_accent)
	_check = _letter("✓",Vector3(0.386,0,0.043),0.048,DONE)
	set_claimed(false)

func aim_point() -> Vector3:
	return _stand.global_position

func facing(eye: Camera3D) -> bool:
	# The unload slot is behind the player when reading this sign at the dock.
	var ray := eye.global_position.direction_to(aim_point())
	# E is for the counter and the machine beside it unless they look at the sign.
	return -eye.global_basis.z.dot(ray) >= 0.88

func controls_changed() -> void:
	_key_letter.text = Controls.label(_key)
	var wide := _type.get_string_size(_key_letter.text,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x
	_key_letter.pixel_size = minf(0.106/80.0,0.19/maxf(wide,1.0))

func set_claimed(value: bool) -> void:
	_check.visible = value
	_destination.modulate = DONE if value else IVORY

func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera:
		# Keep the plaque readable up close; only stow once crossing its plane.
		if _turns:
			# People come to this one from the counter, the platform and the hall.
			var way := camera.global_position-_stand.global_position
			var yaw := atan2(way.x,way.z)-global_rotation.y
			_stand.rotation.y = lerp_angle(_stand.rotation.y,yaw,1.0-exp(-4.0*_delta)) if _stand.visible else yaw
		var offset := _stand.to_local(camera.global_position)
		_stand.visible = offset.z>0.28 and offset.length_squared()<144.0

func _letter(copy: String, at: Vector3, height: float, colour: Color) -> Label3D:
	var text := Label3D.new()
	text.font = _type
	text.font_size = 80
	text.position = at
	text.modulate = colour
	text.text = copy
	var width := _type.get_string_size(copy,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x
	text.pixel_size = minf(height/80.0,0.536/maxf(width,1.0))
	text.outline_size = 2
	text.outline_modulate = BLACK
	text.double_sided = false
	_stand.add_child(text)
	return text

func _line(a: Vector2,b: Vector2,width: float,dye: Color,z: float) -> void:
	var mid := (a+b)*0.5
	_trim(mid.x,mid.y+0.15,a.distance_to(b)+0.001,width,dye,z,(b-a).angle())

func _trim(x: float,y: float,w: float,h: float,dye: Color,z: float,angle := 0.0) -> void:
	var u := Vector2.RIGHT.rotated(angle)*w*0.5
	var v := Vector2.DOWN.rotated(angle)*h*0.5
	_metal.set_color(dye)
	for p: Vector2 in [-u-v,u+v,u-v,-u-v,-u+v,u+v]:
		_metal.add_vertex(Vector3(x+p.x,y+p.y,z))

# Back and sides of a box from z0 to z1. The flat work above covers its front.
func _slab(x: float,y: float,w: float,h: float,z0: float,z1: float,dye: Color) -> void:
	_metal.set_color(dye)
	var a := Vector2(w,h)*0.5
	var loop: Array[Vector2] = [Vector2(-a.x,-a.y),Vector2(a.x,-a.y),Vector2(a.x,a.y),Vector2(-a.x,a.y)]
	for i in 4:
		var p := loop[i]
		var q := loop[(i+1)%4]
		for v: Vector3 in [Vector3(p.x,p.y,z0),Vector3(q.x,q.y,z0),Vector3(q.x,q.y,z1),Vector3(p.x,p.y,z0),Vector3(q.x,q.y,z1),Vector3(p.x,p.y,z1)]:
			_metal.add_vertex(v+Vector3(x,y,0))
	for v: Vector2 in [loop[0],loop[1],loop[2],loop[0],loop[2],loop[3]]:
		_metal.add_vertex(Vector3(x+v.x,y+v.y,z0))

func _plate(x: float,y: float,w: float,h: float,r: float,dye: Color,z: float) -> void:
	var a := w*0.5
	var b := h*0.5
	var loop: Array[Vector2] = [Vector2(a-r,b),Vector2(a,b-r),Vector2(a,-b+r),Vector2(a-r,-b),
		Vector2(-a+r,-b),Vector2(-a,-b+r),Vector2(-a,b-r),Vector2(-a+r,b)]
	_metal.set_color(dye)
	for i in 8:
		for p: Vector2 in [Vector2.ZERO,loop[i],loop[(i+1)%8]]:
			_metal.add_vertex(Vector3(x+p.x,y+p.y,z))
