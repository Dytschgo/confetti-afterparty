extends SceneTree

const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/paper_field.gd")
const View = preload("res://game/paper_view.gd")
var t := Fixture.new("paper-light")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	for room in 2:
		for low in [false,true]:
			_finish(room,low)
	t.finish(self)

func _finish(room: int, low: bool) -> void:
	var f := Field.new()
	f.setup(room,731)
	# Keep eleven ordinary survivors, then cross the ten-piece threshold.
	var n := f.left
	f.remove(PackedInt32Array(range(11,n)),n)
	var view := View.new()
	view.setup(f,low)
	var materials := view.get_child_count()
	view.finish_light(0.1,true)
	view.finish_light(9.0,true)
	t.check(f.left==11 and not view._foil_active and view._foil_time==0.0,"unlit above ten")
	f.remove(PackedInt32Array([10]),1)
	view.hide_piece(10)
	var before := f.alive.duplicate()
	var points := f.points.duplicate()
	view.finish_light(0.1,true)
	view.finish_light(3.8,true)
	t.check(not view._foil_active,"crossing ten starts a fresh wait")
	view.finish_light(0.3,true)
	t.check(view._foil_active and is_equal_approx(_clock(view),0.1),"four seconds without picking up")
	var mat := view.quad.material as ShaderMaterial
	t.check(mat.get_shader_parameter("steady_foil")==low,"Low uses a stationary fold")
	view.low = not low
	t.check(mat.get_shader_parameter("steady_foil")!=low and is_equal_approx(_clock(view),0.1),
			"switch preset while lit without restarting the effect")
	view.low = low
	view.finish_light(2.6,true)
	t.check(is_equal_approx(_clock(view),2.7) and f.alive==before and f.points==points
			and f.left==10 and view.get_child_count()==materials,"same live paper, same bodies, running clock")
	view.finish_light(0.1,false)
	view.finish_light(22.0,false)
	t.check(not view._foil_active and _clock(view)<0.0 and view._foil_time==0.0,
			"Find, a full bag, pause or attempted unload resets the light")
	view.finish_light(4.5,true)
	t.check(view._foil_active,"rearming after a delay")
	var taken := f.remove(PackedInt32Array([1,3]),2)
	view.picked(taken,Vector2.ZERO,{},true)
	view.finish_light(0.1,true)
	t.check(f.left==8 and not view._foil_active and _clock(view)<0.0
			and view.intake_flights==2,"pickup resets the shader before intake")
	var reopen := View.new()
	reopen.setup(f,low)
	reopen.finish_light(0.1,true)
	reopen.finish_light(2.0,true)
	t.check(not reopen._foil_active and f.left==8,"reload inherits no old phase")
	reopen.finish_light(2.5,true)
	t.check(reopen._foil_active,"second wait")
	f.remove(PackedInt32Array(range(n)),n)
	reopen.finish_light(0.1,true)
	reopen.finish_light(12.0,true)
	t.check(f.left==0 and not reopen._foil_active and _clock(reopen)<0.0,"clear always unlit")
	view.free()
	reopen.free()

func _clock(view: View) -> float:
	return float((view.quad.material as ShaderMaterial).get_shader_parameter("foil_clock"))
