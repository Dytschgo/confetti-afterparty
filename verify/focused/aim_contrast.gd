extends SceneTree
## Native screenshots still required for shader coverage, edge contrast and aliasing.
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
var t := Fixture.new("aim-contrast")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("aim-contrast")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	for low in [false,true]:
		var folder := path.path_join("low" if low else "normal")
		if DirAccess.make_dir_recursive_absolute(folder)!=OK:
			quit(2)
			return
		set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
		var g := Game.new()
		g.automated = true
		g.origin_path = folder
		root.add_child(g)
		await process_frame
		_check(g)
		for player in g.find_children("*","AudioStreamPlayer",true,false):
			player.stop()
		g.free()
		await process_frame
	await create_timer(0.3).timeout
	t.finish(self)

func _ink(mat: ShaderMaterial, id: String) -> Color:
	var value: Variant = mat.get_shader_parameter(id)
	if value is Color:
		return value
	# Without a renderer the default can only be read from the source.
	var found := RegEx.create_from_string("uniform vec4 "+id+"[^=]*= vec4\\(([^)]*)\\)").search(mat.shader.code)
	if not t.check(found != null,"the ring has a colour "+id):
		return Color.BLACK
	var n := found.get_string(1).split_floats(",")
	return Color(n[0],n[1],n[2])

func _check(g: Game) -> void:
	var marker := g.aim_indicator
	var mat := marker.material_override as ShaderMaterial
	var pip := g.hud.get_node_or_null("AimSocket/AimPip") as ColorRect
	if not t.check(mat!=null and pip!=null and marker.mesh is PlaneMesh,"aim parts wired"):
		return
	var socket := pip.get_parent() as ColorRect
	t.check(socket.size==Vector2(10,10) and pip.size==Vector2(6,6) and pip.get_global_rect().get_center().is_equal_approx(g.hud.get_global_rect().get_center()),"original centred pip with two pixel surround")
	t.check(socket.mouse_filter==Control.MOUSE_FILTER_IGNORE and pip.mouse_filter==Control.MOUSE_FILTER_IGNORE,"both ignore input")
	t.check(mat.render_priority==4 and mat.shader.code.contains("depth_test_disabled") and mat.shader.code.contains("depth_draw_never"),"on top of paper and brass markers")
	# A material without its own value uses the default written in the shader.
	var ink: Color = _ink(mat,"graphite")
	var core: Color = _ink(mat,"enamel")
	t.check((core.srgb_to_linear().get_luminance()+0.05)/(ink.srgb_to_linear().get_luminance()+0.05)>10.0,"nominal edge contrast exceeds ten to one")
	var f := 360.0/tan(deg_to_rad(g.eye.fov)*0.5)
	t.check(0.043*f<20.0 and 0.027*f>12.0,"720p footprint clears seal and central pip")
	g.eye.rotation.x = -1.05
	var hit := g.field.aim(g.eye.position,-g.eye.basis.z,g._brush_reach(false))
	var radius := g._brush_radius(false)
	var before := g.field.live_count
	g._show_target(false,false)
	t.check(hit.is_finite() and marker.visible and marker.position.is_equal_approx(hit) and is_equal_approx(g.last_brush.z,radius) and before==g.field.live_count,"real ray, no radius or ID changes")
	if not t.check(g._sweep(false)>0,"real pickup"):
		return
	var actual := g.field.last_hit
	g.eye.rotation.y += 0.32
	g._show_target(true,false)
	t.check(marker.visible and marker.position.is_equal_approx(actual) and is_equal_approx(g.last_brush.z,g.pull_radius),"active pulse follows actual hit off axis")
	t.check(marker.basis.y.normalized().dot(actual.direction_to(g.eye.position))>0.999,"plane faces the player's eye")
	g.ride.mounted = true
	g._show_target(true,false)
	t.check(not marker.visible and pip.visible and g.last_brush==Vector4.ZERO,"roller mode is pip only")
	t.check(g.view.ground_material.get_shader_parameter("brush")==Vector4.ZERO,"no hover at the last on-foot position")
	for deck in g.encore.paving:
		t.check(deck.get_shader_parameter("brush")==Vector4.ZERO,"no stale paving highlight")
	g.ride.mounted = false
	g.tour.bin = g.tour.capacity()
	g._show_target(false,false)
	t.check(not marker.visible and g.last_brush==Vector4.ZERO,"full bag clears projection")
