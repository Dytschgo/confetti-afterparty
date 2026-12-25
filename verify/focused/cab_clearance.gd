extends "res://verify/focused/ride_game.gd"
## Geometry regression only. Project the real meshes through the Express
## camera. The 16:9 canvas_items HUD scales from 1280 x 720 at both sizes.
const CANVAS := Vector2(1280,720)
const DISPLAY := [Vector2(1280,720),Vector2(1920,1080)]

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	folder = base.path_join("cab-clearance")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or base.is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	t = Fixture.new("cab-clearance")
	_test_projection.call_deferred()

func _test_projection() -> void:
	for low in [false,true]:
		await _preset(low)
		await process_frame
	await create_timer(0.45).timeout
	t.finish(self)

func _preset(low: bool) -> void:
	var seed := Tour.new()
	seed.root = folder.path_join("low" if low else "normal")
	seed.stage = Tour.LAST
	seed.rank = 5
	seed.motor = 4
	seed.skills = [2,2,1]
	seed.medals = 255
	if not t.check(seed.save({}),"isolated Express with manual unloading"):
		return
	var g := _open_express(seed.root,low)
	g.hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
	g.hud.size = CANVAS
	_key(g,KEY_V)
	if not t.check(g.ride.mounted and g.cab!=null and g.cab.visible and g.eye.keep_aspect==Camera3D.KEEP_HEIGHT,"board under the actual vertical camera"):
		g.free()
		return
	# The widest stopped prompts are the charged and unload combinations.
	# Keep both rectangles for every bank, including transient brake dive.
	var panels: Array[Rect2] = []
	for unload in [false,true]:
		g.charge = g._charge_cost()
		g.tour.bin = 1 if unload else 0
		g.ride.pos = Vector2(0,8) if unload else Vector2(0,5)
		g._drive_step(0.0,0,0,false)
		g._update_hud()
		await process_frame
		await process_frame
		t.check(g.hud.size.is_equal_approx(CANVAS),"control layout uses 720p project canvas")
		var label := "Unload" if unload else "Blast"
		t.check(label in g.hud._prompt_text and g.hud.prompt_panel.visible,label+" layout is active")
		for panel: Control in [g.hud.bag_panel,g.hud.prompt_panel,g.hud.lane_panel,g.hud.relic_panel]:
			var area := panel.get_global_rect()
			t.check(area.has_area(),str(panel.name)+" has extent")
			panels.append(area)
	g.tour.bin = 0
	# Conservative shape independent of how short the current hint is.
	panels.append(Rect2(365,652,550,48))
	var hood := g.cab._rig.get_node("ExpressHood") as MeshInstance3D
	var post := PackedVector3Array()
	var envelope := AABB(Vector3(-0.307,-0.518,-0.917),Vector3(0.084,0.238,0.194))
	for vertex: Vector3 in hood.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if envelope.has_point(vertex):
			post.append(vertex)
	t.check(post.size()>100,"steering post remains batched in hood")
	var bounds := g.cab._wheel.mesh.get_aabb()
	var rear := g.cab._wheel.position.z + bounds.position.z*g.cab._wheel.scale.z
	# Along the steering column the rear face of the post must clear the
	# full rotating envelope, including the helical fins and gold collar.
	var drum: MeshInstance3D = g.cab._drums[0]
	var radius := 0.0
	for v: Vector3 in drum.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		radius = maxf(radius,Vector2(v.y,v.z).length())
	var clearance := INF
	var reaches_axle := false
	var reaches_dash := false
	for v in post:
		clearance = minf(clearance,v.z-drum.position.z-radius)
		reaches_axle = reaches_axle or (v.z>=rear and Vector2(v.x,v.y).distance_to(Vector2(g.cab._wheel.position.x,g.cab._wheel.position.y))<0.025)
		reaches_dash = reaches_dash or (v.y< -0.509 and v.z< -0.794)
	t.check(clearance>=0.0039,"steering column clears spinning flutes and collar by 4 mm")
	t.check(reaches_axle and reaches_dash,"steering post meets both hub and dash")
	var margins := [INF,INF]
	for braking in [false,true]:
		for steer in [-1.0,-0.5,0.0,0.5,1.0]:
			var speed := 0.0 if steer==0.0 and not braking else 5.0
			for frame in 60:
				g.cab.tick(STEP,speed,steer,braking,speed!=0.0)
			t.check(absf(g.cab._wheel.rotation.z+0.83*steer)<0.001 and g.cab._brake.visible==braking,"steering and brake state")
			for index in DISPLAY.size():
				margins[index] = minf(margins[index],_pose(g,DISPLAY[index],post,hood,panels))
	print("CAB_CLEARANCE low=",low," min_hud_margin_px=",margins," at 720p,1080p")
	g.free()

func _bounds_for(g: Game, pixels: Vector2, mesh: MeshInstance3D, vertices := PackedVector3Array()) -> Rect2:
	if vertices.is_empty():
		vertices = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var transform := g.eye.global_transform.affine_inverse()*mesh.global_transform
	var focal := pixels.y*0.5/tan(deg_to_rad(g.eye.fov)*0.5)
	var box := Rect2()
	for i in vertices.size():
		var p := transform * vertices[i]
		if -p.z<=g.eye.near:
			return Rect2()
		var xy := pixels*0.5+Vector2(p.x,-p.y)*focal/(-p.z)
		box = Rect2(xy,Vector2.ZERO) if i==0 else box.expand(xy)
	return box

func _pose(g: Game, pixels: Vector2, post: PackedVector3Array, hood: MeshInstance3D, panels: Array[Rect2]) -> float:
	var factor := pixels.y/CANVAS.y
	var wheel := _bounds_for(g,pixels,g.cab._wheel)
	var support := _bounds_for(g,pixels,hood,post)
	# Project both tell-tales even in their off states.
	var power := _bounds_for(g,pixels,g.cab._power)
	var brake := _bounds_for(g,pixels,g.cab._brake)
	var frame := Rect2(Vector2.ZERO,pixels)
	var smallest := INF
	for box: Rect2 in [wheel,support,power,brake]:
		if not box.has_area() or not frame.encloses(box):
			smallest = -INF
		for panel in panels:
			var edge := Rect2(panel.position*factor,panel.size*factor)
			var dx := maxf(edge.position.x-box.end.x,box.position.x-edge.end.x)
			var dy := maxf(edge.position.y-box.end.y,box.position.y-edge.end.y)
			smallest = minf(smallest,maxf(dx,dy))
	t.check(smallest>=5.0*factor,"wheel, support and signals clear HUD "+str(pixels)+" by "+str(snappedf(smallest,0.1))+" px")
	t.check(wheel.size.x>=128*factor and brake.size.x>=30*factor and wheel.end.x+6*factor<power.position.x,"readable wheel and brake, intake chevrons unobstructed")
	var left := _bounds_for(g,pixels,g.cab._drums[0])
	var right := _bounds_for(g,pixels,g.cab._drums[1])
	# Silhouette check, not a pixel-visibility test. Keep an open outer
	# strip of the left brush and the entire opposite brush clear of the rim.
	t.check(left.size.x>190*factor and right.size.x>190*factor and wheel.position.x-left.position.x>=72*factor and wheel.end.x<right.position.x,
		"both roller silhouettes stay legible outside steering rim")
	return smallest
