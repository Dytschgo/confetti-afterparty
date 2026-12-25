extends "res://verify/focused/room_gallery.gd"
## The Winter Garden as the player sees it, HUD and vacuum included, at each
## stage of the thaw. Needs the real renderer, same launch as room_gallery.gd
## without --room; --low and --still for the quiet versions.
const Works = preload("res://game/scale/maps/winter/works.gd")
const Layout = preload("res://game/scale/maps/winter/layout.gd")
const Tests = preload("res://verify/focused/fixture.gd")
var works: Works

func _prepare():
	var j = super()
	if Tests.flag("still"):
		j.hotel.settings["reduce_motion"] = true
	return j

func _initialize() -> void:
	super()
	room = 3

func _look_from(p: Vector2, at: Vector3) -> void:
	game.eye.position = Vector3(p.x,1.64+game.field.footing(p),p.y)
	game.eye.look_at(at)

# A pull of the size asked for, with everything the game does after one.
func _sweep(p: Vector2, radius: float) -> void:
	for n in 400:
		var got: int = game.field._take_disc(Vector3(p.x,1.6,p.y),Vector3(p.x,0,p.y),200000,radius,false)
		if not got:
			break
		game.tour.collect(got)
		journey.commit_main_pickup()
	game.field.pulse += 2
	game.view.apply_pull()
	game.link.refresh()

func _channel(i: int) -> void:
	for p in works._ways[i]:
		_sweep(p,0.5)

func _run() -> void:
	journey = _prepare()
	set_meta("journey_session",journey)
	game = load("res://game/scale/grand_tour.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _wait(1.5)
	_unpause()
	await _wait(0.5)
	works = game.press.works
	_look_from(Vector2(0.6,8.3),Vector3(-0.6,1.1,0))
	await _wait(1.0)
	await _shot("1_start")
	_sweep(Vector2(0.4,5.2),1.05)
	_unpause()
	_look_from(Vector2(1.0,7.4),Vector3(-0.3,0.2,3.8))
	await _wait(0.8)
	await _shot("2_half")
	_sweep(Layout.SPRINGS[0],1.7)
	_unpause()
	_look_from(Vector2(1.4,7.0),Vector3(-1.4,0.4,2.4))
	await _wait(1.6)
	await _shot("3_dammed")
	_channel(0)
	_unpause()
	await _wait(0.55)
	await _shot("4_sap")
	await _wait(2.2)
	for i in 4:
		if i:
			_sweep(Layout.SPRINGS[i],1.7)
			_channel(i)
			for k in 300:
				if works.ready_jar() == i:
					break
				_unpause()
				await _wait(0.05)
		_unpause()
		_look_from(Vector2(-2.7,2.1),Vector3(-3.1,1.25,0))
		await _wait(0.3)
		await _shot("5_press%da" % i)
		for k in 80:
			game.link.interact()
			if i == Works.ROSE:
				works.work += 0.05
			await _wait(0.1)
			if works.pressing >= 0 and works.work > 0.45 and works.work < 0.75 and not get_meta("half%d" % i,false):
				set_meta("half%d" % i,true)
				await _shot("5_press%db" % i)
			if works.pressed & (1 << i):
				break
		if i == 0 and Tests.flag("glass"):
			await _wait(1.0)
			await _around()
			return
		await _wait(1.5)
		_unpause()
		_look_from(Vector2(1.0,7.4),Vector3(-1.4,2.6,-3.0))
		await _wait(1.5)
		await _shot("6_juice%d" % i)
	for x in range(-23,24,2):
		for z in range(-17,11,2):
			if game.field.live_count > game.field.total*0.2 and not (x > 6 and z > 2):
				_sweep(Vector2(x,z),2.0)
	_unpause()
	_look_from(Vector2(2.2,5.2),Vector3(-2.0,2.6,-5.3))
	await _wait(3.0)
	_unpause()
	await _shot("7_blooming")
	await _wait(5.0)
	_unpause()
	await _shot("8_bloom")
	quit()

# The glass on the vacuum from four sides.
func _around() -> void:
	game.process_mode = Node.PROCESS_MODE_DISABLED
	for layer in game.find_children("*","CanvasLayer",true,false):
		layer.visible = false
	var own: Node3D = works._glass
	var middle := own.global_position
	var camera := Camera3D.new()
	camera.near = 0.01
	camera.fov = 40
	root.add_child(camera)
	camera.make_current()
	var size := own.global_basis.x.length()
	for k in 4:
		var way: Vector3 = own.global_basis.orthonormalized()*Vector3(sin(k*TAU/4+0.4),0.35,cos(k*TAU/4+0.4))
		camera.look_at_from_position(middle+way*size*1.2,middle)
		for i in 5:
			await process_frame
		await _shot("glass%d" % k)
	quit()
