extends SceneTree
## Staged funds and full hotel masks, real purchases, pickup, scene return and restart.
const Paper = preload("res://game/paper_view.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("hotel-machine")
var completed := false

func _initialize() -> void:
	var path := Fixture.arg("save-dir")
	if OS.get_cmdline_user_args()!=PackedStringArray(["--save-dir="+path]) or not path.is_absolute_path() \
			or DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path) \
			or DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	await _route()
	t.check(completed,"completed whole machine route")
	_hold(false)
	if current_scene:
		current_scene.queue_free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)

func _press(container: Node, id: String) -> bool:
	var b := container.find_child(id,true,false) as Button
	if not t.check(b and not b.disabled and b.is_visible_in_tree(),"enabled "+id):
		return false
	b.pressed.emit()
	return true

func _key(code: Key) -> void:
	var edge := InputEventKey.new()
	edge.keycode = code
	edge.pressed = true
	current_scene._input(edge)

func _hold(down: bool) -> void:
	var edge := InputEventMouseButton.new()
	edge.button_index = MOUSE_BUTTON_LEFT
	edge.pressed = down
	Input.parse_input_event(edge)
	Input.flush_buffered_events()

func _step(h, steps: int) -> void:
	for n in steps:
		h._physics_process(1.0/60.0)
		h._process(1.0/60.0)
		h.sound._process(1.0/60.0)

func _quiet(h) -> bool:
	var fx = h.hotel_cast
	var synth = fx.synth
	return not fx.held and not fx.ring.visible and not synth.core.playing and not synth.lift.playing \
			and not synth.ability.playing and not h.sound._held

func _fitted(h) -> bool:
	var fx = h.hotel_cast
	return h.journey.kit.level("motor")==11 and fx.upgrades and fx.upgrades._level==8 \
			and is_instance_valid(fx.upgrades._crosshead) and h.sound._machine==8 \
			and fx.synth.enabled and fx.ring.active and fx.ring.get_parent()==h.camera

func _clear(h, target: int) -> void:
	var ledger = h.ledger
	var field = ledger.fields[ledger.room]
	if ledger.room==1:
		ledger.remote = true
		ledger.relic = true
		ledger.fan_on()
		ledger.ending = true
	var cleared := PackedByteArray()
	cleared.resize(field.points.size())
	field.restore(cleared)
	ledger.reward_clear()
	h.update_signs()
	h._open_passage(target)

func _sill(h) -> void:
	var l = h.ledger
	var original: bool = l.settings.low_graphics
	for low in [false,true]:
		l.settings.low_graphics = low
		for center in [-6.0,-2.0,2.0,6.0]:
			l.position = Vector3(-8.32,0,center)
			l.yaw = PI*0.5
			l.pitch = -0.33
			h.update_pose()
			var view: Transform3D = h.camera.global_transform
			for n in 16:
				h._process(1.0/60.0)
			t.check(not h.vacuum.visible and h._tool_lowering==1.0 and view.is_equal_approx(h.camera.global_transform),
					"the sill clears without turning the camera at z=%s Low=%s"%[center,low])
			l.yaw = -PI*0.5
			h.update_pose()
			for n in 16:
				h._process(1.0/60.0)
			t.check(h.vacuum.visible and h._tool_lowering==0.0,"facing the room brings the machine back")
		l.yaw = PI*0.5
		l.pitch = -1.09
		h.update_pose()
		t.check(not h._inspecting_fixture(),"aim at the nearby floor still shows the equipped machine")
		l.pitch = -0.33
		h.update_pose()
		l.position = Vector3(-8.50,0,2.0)
		h.update_pose()
		_hold(true)
		for n in 16:
			h._process(1.0/60.0)
		t.check(h.vacuum.visible and h._tool_lowering==0.0,"held suction takes precedence over inspecting glass")
		var near_socket: Vector3 = h.tool_animation.intake.global_position
		var visible_mouth: Vector3 = h.camera.to_local(near_socket)
		var virtual_mouth: Vector3 = h.tool_mount.to_local(near_socket)
		t.check(near_socket.y>1.31 and near_socket.x> -8.91 and visible_mouth.z < -h.camera.near
				and visible_mouth.normalized().is_equal_approx(virtual_mouth.normalized()),
				"at the west travel limit the held mouth clears the sill without changing aim")
		t.check(visible_mouth.length()<0.30 and virtual_mouth.length()>0.80,"vacuum stays close to the eye")
		_hold(false)
	l.settings.low_graphics = original


# Turn directly into the post while holding the mouse. Idle inspection
# hides the tool at the west window and would miss the defect.
func _uprights(h) -> void:
	var l = h.ledger
	var camera: Camera3D = h.camera
	var tool = h.tool_animation
	var old_low: bool = l.settings.low_graphics
	var cash: int = l.cash
	var count: int = h.journey.kit.count
	var live: int = l.fields[0].left
	var nozzle: MeshInstance3D = tool.nozzle_head
	var body: MeshInstance3D = h.vacuum.get_child(0).get_node("Canister")
	var posts: Array[Vector3] = []
	for x in [-8.50, 8.50]:
		for z in [-8.0, -4.0, 0.0, 4.0, 8.0]:
			posts.append(Vector3(x,0,z))
	for z in [-9.4,9.4]:
		# Use the authored centres independently of the gameplay constants.
		for x in ([-8.28,-2.1,2.1,5.72,8.28] if z<0 else [-8.28,-4.3,0.0,4.3,8.28]):
			posts.append(Vector3(x,0,z))
	_hold(true)
	for low in [false,true]:
		l.settings.low_graphics = low
		for p in posts:
			var side := absf(p.x)>8.4
			var normal := Vector3(signf(p.x),0,0) if side else Vector3(0,0,signf(p.z))
			var edge := 8.598 if side else 9.598
			l.position = p
			l.yaw = atan2(-normal.x,-normal.z)
			l.pitch = -0.19 if side else -0.63
			h.update_pose()
			var view := camera.global_transform
			tool.reset(l.yaw)
			tool.set_suction_active(true)
			var valid := true
			var original_gap := INF
			var projected := true
			for i in 36:
				h._process(1.0/60.0)
				if i not in [0, 3, 7, 14, 35]:
					continue
				var scale: float = h.tool_mount.scale.x
				var aperture: Vector3 = tool.intake.global_position
				var socket := Paper.flight_socket(tool.intake.global_transform,camera.global_position,scale)
				var ray := camera.to_local(aperture)
				var original := camera.global_position + (aperture-camera.global_position)*(0.14/scale)
				original_gap = minf(original_gap,edge-normal.dot(original))
				var full_size := camera.to_local(socket.origin)
				valid = valid and h.vacuum.visible and camera.global_transform.is_equal_approx(view) and \
						normal.dot(aperture)<edge and ray.z < -camera.near and scale>=0.04999 and scale<0.12
				projected = projected and full_size.distance_to(h.tool_mount.to_local(aperture))<0.00010 and \
						(ray.normalized()-full_size.normalized()).length()<0.00004
				for mesh: MeshInstance3D in [body, nozzle]:
					var box: AABB = mesh.global_transform*mesh.get_aabb()
					valid = valid and normal.dot(box.get_support(normal))<edge
			if side:
				t.check(original_gap < -0.05,"control mouth would cross the side post at %s"%p)
			t.check(valid,"upright clears body and moving nozzle at %s, Low=%s"%[p,low])
			t.check(projected,"Virtual intake follows same ray at %s, Low=%s"%[p,low])
		tool.reset(l.yaw)
		for p in [Vector3(-8.5,0,2),Vector3(8.5,0,6),Vector3(1.2,0,9.4),Vector3.ZERO]:
			l.position = p
			h.update_pose()
			h._process(1.0/60.0)
			t.check(is_equal_approx(h.tool_mount.scale.x,0.14),"unchanged away from uprights at %s"%p)
	_hold(false)
	tool.reset(l.yaw)
	l.settings.low_graphics = old_low
	t.check(l.cash==cash and h.journey.kit.count==count and l.fields[0].left==live,"display proof leaves pay and paper unchanged")

# These are real mesh vertices on the exposed steel side, rather than
# the centre of the socket or the low lighting strip.
func _club_posts(h) -> void:
	var l = h.ledger
	var camera: Camera3D = h.camera
	var tool = h.tool_animation
	var nozzle: MeshInstance3D = tool.nozzle_head
	var metal: PackedVector3Array = nozzle.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var old_low: bool = l.settings.low_graphics
	var profile: Dictionary = h.journey.kit.snapshot().duplicate(true)
	var live: int = l.fields[1].left
	_hold(true)
	for low in [false,true]:
		l.settings.low_graphics = low
		for sign_x: float in [-1.0,1.0]:
			for z in [-8,-4,0,4,8]:
				l.position = Vector3(11.82*sign_x,0,z)
				l.yaw = -sign_x*PI*0.5+0.20
				var valid := true
				var control := false
				var gap := INF
				for pitch: float in [-0.55,0.0,0.32]:
					l.pitch = pitch
					h.update_pose()
					var view := camera.global_transform
					tool.reset(l.yaw)
					tool.set_suction_active(true)
					for i in 26:
						h._process(1.0/60.0)
					var scale: float = h.tool_mount.scale.x
					var eye := camera.global_position
					var mouth: Vector3 = tool.intake.global_position
					var socket := Paper.flight_socket(tool.intake.global_transform,eye,scale)
					valid = valid and h.vacuum.visible and absf(scale-0.113)<0.00005 and \
							camera.global_transform.is_equal_approx(view) and \
							camera.to_local(mouth).z < -camera.near and \
							camera.to_local(socket.origin).distance_to(h.tool_mount.to_local(mouth)) < 0.0001
					var xf := nozzle.global_transform
					for v in metal:
						var world: Vector3 = xf*v
						gap = minf(gap,12.046-world.x*sign_x)
						var old_point: Vector3 = eye + (world-eye)*(0.14/scale)
						if absf(old_point.z-z)<0.16 and old_point.y>1.197 and old_point.x*sign_x>12.046:
							control = true
				t.check(valid and gap>0.0,"steel post x=%d z=%d Low=%s minimum gap %.5f"%[sign_x,z,low,gap])
				if not low:
					t.check(control,"uniform depth would cross the post at %s"%l.position)
			for z: float in [6.0,10.18,-10.18]:
				l.position = Vector3(11.82*sign_x,0,z)
				h.update_pose()
				h._process(1.0/60.0)
				t.check(is_equal_approx(h.tool_mount.scale.x,0.14),"no depth change between posts or on end walls")
	_hold(false)
	tool.reset(l.yaw)
	l.settings.low_graphics = old_low
	t.check(h.journey.kit.snapshot()==profile and l.fields[1].left==live,"club poses preserve kit and paper")

func _route() -> void:
	var h = current_scene
	if not _press(h.ui,"StartButton"):
		return
	var k = h.journey.kit
	# This is a hardware fixture. Use the guest-key shortcut so each
	# paid motor can be inspected at the same hotel counter.
	for i in range(101,109):
		h.journey.earn("key%d"%i)
	k.cash = 400000
	var fx = h.hotel_cast
	var synth = fx.synth
	var model: Node3D = h.vacuum.get_child(0)
	var nozzle: Transform3D = model.get_node("Nozzle").transform
	_key(KEY_B)
	if not _press(h.pages.shop,"Buy_vacuum"):
		return
	t.check(k.cash==399892 and fx.upgrades==null and h.sound._machine==0
			and h.sound._speed==1.0 and h.sound._drive==h.sound.DRIVE[0] and not synth.enabled,
			"stock Lobby Vac uses its own pressure profile without a cartridge or Void synth")
	for motor in range(1,12):
		var cash: int = k.cash
		var price: int = k.price("motor")
		if not _press(h.pages.shop,"Buy_motor"):
			return
		var receipt = h.sound.machine_bank.voices.get(&"motor")
		t.check(receipt != null and receipt.playing and receipt.bus == &"UI"
				and receipt.stream == h.sound.machine_bank.MOTOR[motor - 1],
				"Motor %d uses its own shop confirmation" % motor)
		var index := maxi(motor-3,0)
		t.check(k.cash==cash-price and fx.upgrades._level==index and fx.upgrades._motor==mini(motor,4)
				and h.sound._machine==index and synth.enabled==(motor==11) and fx.ring.active==(motor==11)
				and model.get_node("Nozzle").transform.is_equal_approx(nozzle) and _quiet(h),
				"drive and engine agree with paid motor %d in shop"%motor)
	if not _press(h.pages.shop,"AbilitiesTab") or not _press(h.pages.shop,"Buy_shock"):
		return
	_key(KEY_B)
	_sill(h)
	_uprights(h)
	h.ledger.position = Vector3(-3,0,4.5)
	h.ledger.pitch = -0.82
	h.ledger.yaw = 0.0
	h.update_pose()
	var count: int = h.ledger.fields[0].left
	var crank: Vector3 = fx.upgrades._crosshead.position
	_hold(true)
	_step(h,4)
	t.check(k.count>0 and h.ledger.fields[0].left+k.count==count and synth.pressure>0.0
			and fx.upgrades._compression>0.0 and fx.upgrades._crosshead.position!=crank,
			"real pickup loads moving piston and conserves paper")
	t.check(synth.core.playing and synth.lift.playing and synth.ability.stream==synth.IGNITION
			and fx.ring.visible and fx.ring.global_position.distance_to(h.tool_animation.intake.global_position)<0.001,
			"held XI spins up once with intake at the moving socket")
	var volume: float = h.ledger.settings.volume
	t.check(db_to_linear(synth.core.volume_db)<=volume*synth.BODY_GAIN+0.0001
			and db_to_linear(synth.lift.volume_db)<=volume*synth.LIFT_GAIN+0.0001,
			"shared motor and lift remain inside authored channel ceilings")
	_key(KEY_ESCAPE)
	_step(h,10)
	t.check(_quiet(h) and not h.sound._idle.playing and not h.sound._loaded.playing,"pause silences both engines under held input")
	_hold(false)
	_key(KEY_ESCAPE)
	_step(h,2)
	t.check(_quiet(h) and fx.ring.power==0.0 and fx.upgrades._pressure==0.0 and fx.upgrades._compression==0.0,
			"no ghost start, compression or ring on resume")
	h._menu_action("low_graphics",true)
	h._menu_action("volume",0.0)
	_hold(true)
	_step(h,4)
	t.check(not synth.core.playing and not synth.ability.playing and fx.ring.visible
			and h.sound._idle.volume_db<=-79.9,"Low retains live socket effect at zero volume")
	h._menu_action("volume",0.31)
	_step(h,4)
	t.check(synth.core.playing and is_equal_approx(synth.level,0.31),"volume restored during held suction")
	_hold(false)
	_step(h,19)
	t.check(_quiet(h),"release settles both engines")
	_clear(h,1)
	if not _press(h.pages.menus,"TravelButton"):
		return
	t.check(h.ledger.room==1 and _fitted(h) and _quiet(h),"club keeps the same idle piston")
	_club_posts(h)
	k.belt.grant_shock()
	h.ledger.position = Vector3(0,0,6)
	h.ledger.pitch = -0.82
	h.update_pose()
	_key(KEY_Q)
	t.check(synth.ability.playing and synth.ability.stream==synth.SHOCKS[1] and fx.iris.visible,
			"club Q wins the shared accent channel")
	_clear(h,2)
	if not _press(h.pages.menus,"TravelButton"):
		return
	await scene_changed
	var hall = current_scene
	if not t.check(hall.journey.current==2,"Ballroom connector"):
		return
	_key(KEY_ESCAPE)
	if not _press(hall.pages.menus,"OtherRoomsButton") or not _press(hall.pages.menus,"Visit0"):
		return
	await scene_changed
	h = current_scene
	t.check(h.ledger.room==0 and _fitted(h) and _quiet(h),"real return rebuilds XI even with previous Tour stage zero")
	h.checkpoint()
	reload_current_scene()
	await scene_changed
	h = current_scene
	if not _press(h.ui,"ResumeButton"):
		return
	t.check(_fitted(h) and _quiet(h) and is_equal_approx(h.hotel_cast.synth.level,0.31),"cold save restores XI and volume silently")
	h.set_mode("title")
	if not _press(h.ui,"StartButton") or not _press(h.ui,"ConfirmButton"):
		return
	await scene_changed
	h = current_scene
	t.check(h.room_music.get_parent()==root and h.room_music._players.size()==2 and not h.room_music.is_queued_for_deletion(),
			"replacement scene owns a live score before same-frame teardown")
	completed = h.journey.kit.level("motor")==0 and h.hotel_cast.upgrades==null and not h.hotel_cast.synth.enabled and _quiet(h)
