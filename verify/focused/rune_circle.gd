extends SceneTree
## State, pause, reuse and anchoring only. Native frames cover the drawing.
const Iris := preload("res://game/scale/pulse_iris.gd")
const Fixture := preload("res://verify/focused/fixture.gd")
var t := Fixture.new("rune-circle")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var eye := Camera3D.new()
	var fx := Iris.new()
	root.add_child(eye)
	root.add_child(fx)
	eye.position = Vector3(1,1.64,4)
	eye.rotation = Vector3(-0.52,0.35,0)
	var aim := eye.global_position - eye.global_basis.z*2.5
	var quad := fx.mesh
	var material := fx.mat
	var expected := [0.55,0.66,0.76,0.86,0.96]
	t.check(not fx.visible and fx.get_child_count()==0,"no idle drawing or emitters")
	for low in [false,true]:
		for level in 5:
			var label := "level %d low %s" % [level,low]
			fx.fire(eye,aim,low,false,level)
			t.check(fx.visible and fx.age==0.0 and fx.duration==expected[level],label+" starts")
			t.check(material.get_shader_parameter("tier")==level and material.get_shader_parameter("reduced")==low,label+" shader selection")
			t.check(is_equal_approx(material.get_shader_parameter("duration"),expected[level]),label+" shader lifetime")
			t.check(fx.global_position.is_equal_approx(aim.lerp(eye.global_position,0.18)) and fx.global_basis.x.normalized().is_equal_approx(eye.global_basis.x),label+" anchored to aim")
			t.check(fx.global_position.y-0.5*absf(fx.global_basis.y.y)>=0.034 and fx.global_basis.determinant()>0.0,label+" full inscription above deck")
			var pose := fx.global_transform
			for beat: float in [0.056,0.193,0.300]:
				fx.tick(beat-fx.age)
				t.check(fx.visible and is_equal_approx(material.get_shader_parameter("age"),beat),label+" strike %.3f" % beat)
			fx.tick(0.0)
			t.check(fx.global_transform==pose and is_equal_approx(fx.age,0.300),label+" zero step holds pose")
			fx.tick(fx.duration-fx.age-0.001)
			t.check(fx.visible,label+" still live immediately before cutoff")
			fx.tick(0.002)
			t.check(not fx.visible and fx.mesh==quad and fx.mat==material,label+" retires without replacing resources")
	fx.fire(eye,eye.global_position-eye.global_basis.z*0.9,false,false,4)
	t.check(fx.global_basis.orthonormalized().is_equal_approx(eye.global_basis),"high seal stays face-on")
	fx.fire(eye,aim,false,false,999)
	t.check(material.get_shader_parameter("tier")==4,"out-of-range high selects final seal")
	fx.tick(0.6)
	fx.fire(eye,aim,true,true,4)
	t.check(material.get_shader_parameter("tier")==0 and material.get_shader_parameter("polar") and fx.duration==0.55 and fx.age==0.0,"Arctic ability overrides seal and clears long tail")
	fx.fire(eye,aim,false)
	t.check(material.get_shader_parameter("tier")==0 and not material.get_shader_parameter("polar") and fx.duration==0.55,"base Q clears Arctic mode")
	fx.tick(0.55)
	t.check(not fx.visible,"base cutoff")
	for low in [false,true]:
		for level in [0,4]:
			fx.fire(eye, Vector3(10,0,-4),low,false,level,true)
			var local := eye.global_transform.affine_inverse()*fx.global_transform
			t.check(fx.visible and bool(material.get_shader_parameter("windshield")) and local.origin.is_equal_approx(Vector3.FORWARD*Iris.GLASS_DEPTH),"roller hit projects on glass")
			var radius := local.basis.x.length()*0.5*720/(2.0*Iris.GLASS_DEPTH*tan(deg_to_rad(eye.fov*0.5)))
			t.check(radius*0.18>=20.0 and radius<142.0,"windshield protects 40px centre and clears dash at 720p")
			eye.position += Vector3(1.0,0.23,0.4)
			eye.rotate_y(-0.33)
			fx.tick(0.30)
			t.check((eye.global_transform.affine_inverse()*fx.global_transform).is_equal_approx(local),"pressure seal follows vehicle and steering")
			fx.tick(fx.duration)
			t.check(not fx.visible,"windshield retires on the same audio clock")
	fx.fire(eye,aim,false,false,4)
	t.check(not material.get_shader_parameter("windshield"),"pedestrian cast resets the glass shader")
	fx.free()
	eye.free()
	t.finish(self)
