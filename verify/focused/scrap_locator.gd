extends SceneTree
## Last column projection and actual G/F/R routing in isolated Winter and Port saves.
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
const Field = preload("res://game/scale/field.gd")
const Locator = preload("res://game/scale/scrap_locator.gd")
var t := Fixture.new("scrap-locator")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("locator-cases")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	for low in [true,false]:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(1280,720) if low else Vector2i(1920,1080)
		root.add_child(viewport)
		var eye := Camera3D.new()
		eye.fov = 77
		viewport.add_child(eye)
		eye.current = true
		var pin := Locator.new()
		viewport.add_child(pin)
		await process_frame
		_probe(pin,eye,low)
		viewport.free()
		_controls(path.path_join("port" if low else "garden"),2 if low else 1,low)
		await process_frame
	await create_timer(.3).timeout
	t.finish(self)

func _probe(pin: Locator, eye: Camera3D, low: bool) -> void:
	var field := Field.new()
	if not t.check(field.setup(1000000,4819),"room seed"):
		return
	# Retain just three IDs on a real column with at least three layers.
	var c := Field.cell_at(0,0)
	while c < Field.CELLS and field.remaining[c] < 3:
		c += 1
	if not t.check(c < Field.CELLS,"occupied column"):
		return
	field.remaining.fill(0)
	field.remaining[c] = 3
	field.live_count = 3
	var p := field.centers[c]
	eye.position = Vector3(p.x,1.64,p.y+9.0)
	var target := field.nearest(eye.position)
	eye.look_at(target)
	var pose := eye.transform
	pin.focus(field,target,low)
	pin.advance(0.1,field,eye,4.5)
	t.check(pin.column==c and pin.visible and not pin._near and pin._low==low and pin.show_behind_parent,"distant paper marked behind HUD")
	t.check(pin.position.distance_to(eye.get_viewport().get_visible_rect().get_center())<0.1 and eye.transform==pose,"projection on F sightline, no steering")
	t.check(pin.parts==7 and (not low or pin._radius==32.0),"centred far ticket keeps both jaws and fold")
	eye.rotate_y(PI)
	pin.advance(0.1,field,eye,4.5)
	t.check(not pin.visible and pin.column==c,"no false arrow on tile behind viewer")
	eye.position.z = p.y+3.0
	eye.look_at(target)
	pin.advance(0.1,field,eye,4.5)
	t.check(pin.visible and pin._near and field.live_count==3 and field.pulse==0,"approach changes color without collecting")
	_shapes(pin,eye,field,target)
	pin.advance(Locator.DURATION-0.4,field,eye,4.5)
	t.check(pin.visible and pin.modulate.a<1.0,"gentle tail")
	pin.advance(0.2,field,eye,4.5)
	t.check(not pin.visible and pin.column<0,"bounded expiry")
	pin.focus(field,target,low)
	pin.advance(0.016,Field.new(),eye,4.5)
	t.check(pin.column<0,"room swap clears stale address")
	pin.focus(field,target,low)
	field.open_min_z = target.z+0.05
	pin.advance(0.016,field,eye,4.5)
	t.check(pin.column<0 and not field.nearest(eye.position).is_finite(),"no guidance beyond a shutter")
	pin.focus(field,target,low)
	t.check(pin.column<0,"cannot acquire a closed section")
	field.open_min_z = Field.MIN_Z
	pin.focus(field,target,low)
	t.check(field.pull(eye.position,-eye.basis.z,2,0.7,4.5)==2,"real partial pickup")
	pin.advance(0.016,field,eye,4.5)
	t.check(pin.visible and pin.column==c and pin.position.distance_to(eye.unproject_position(field.nearest(eye.position)))<0.1,"tracks last exposed scrap")
	eye.look_at(field.nearest(eye.position))
	t.check(field.pull(eye.position,-eye.basis.z,2,0.7,4.5)==1,"last real pickup")
	pin.advance(0.016,field,eye,4.5)
	t.check(not pin.visible and pin.column<0 and field.live_count==0,"depletion hides in same step")
	pin.focus(field,field.nearest(eye.position),low)
	t.check(pin.column<0,"nothing on perfect clear")

func _shapes(pin: Locator,eye: Camera3D,field: Field,target: Vector3) -> void:
	# Zero delta lays out several projections at the same point in the fade.
	var viewport := eye.get_viewport()
	var centre := viewport.get_visible_rect().get_center()
	var unit := centre.y/360.0
	var ring := MeshInstance3D.new()
	var seal := MeshInstance3D.new()
	viewport.add_child(ring)
	viewport.add_child(seal)
	ring.global_position = target
	ring.scale = Vector3.ONE*target.distance_to(eye.position)
	pin.advance(0.0,field,eye,4.5,ring)
	t.check(pin.parts==7 and pin._radius==28.0,"settled near ticket clears ring on both sides")
	var popup := Label.new()
	viewport.add_child(popup)
	popup.text = "+1,450"
	popup.add_theme_constant_override("outline_size",6)
	popup.add_theme_font_size_override("font_size",roundi(18*unit))
	popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popup.size = Vector2(280,34)*unit
	popup.position = centre-popup.size*0.5+Vector2(0,6)*unit
	pin.advance(0.0,field,eye,4.5,ring,[],popup)
	t.check(pin.parts==Locator.FOLD and pin.column>=0,"pickup owns the jaws while the fold retains the same live scrap")
	popup.position.x += 90*unit
	pin.advance(0.0,field,eye,4.5,ring,[],popup)
	t.check(pin.parts==7,"a wide label only reserves the printed amount")
	popup.position.x -= 90*unit
	popup.modulate.a = 0.0
	pin.advance(0.0,field,eye,4.5,ring,[],popup)
	t.check(pin.parts==7,"a faded number returns all three ticket parts")
	popup.free()
	seal.global_position = target
	pin.advance(0.0,field,eye,4.5,ring,[seal])
	t.check(pin.parts==(Locator.LEFT|Locator.RIGHT),"foundry pin suppresses just the overlapping fold")
	seal.hide()
	for sign_x: int in [-1,1]:
		var aim := centre+Vector2(sign_x*32.0,0)*unit
		ring.global_position = eye.project_position(aim,3.0)
		ring.scale = Vector3.ONE*3.0
		pin.advance(0.0,field,eye,4.5,ring,[seal])
		var keep := Locator.LEFT if sign_x>0 else Locator.RIGHT
		t.check(pin.parts==(keep|Locator.FOLD),"only the jaw over an off-axis actual hit yields")
	ring.global_position = eye.project_position(centre-Vector2(0,43)*unit,3.0)
	pin.advance(0.0,field,eye,4.5,ring)
	t.check(pin.parts==3,"an elevated active ring owns the fold area")
	ring.hide()
	pin.advance(0.0,field,eye,4.5,ring)
	t.check(pin.parts==7,"a hidden assisted hit cannot reserve room")
	var rest := eye.transform
	eye.rotate_y(.07)
	pin.advance(0.0,field,eye,4.5)
	t.check(pin.parts in [5,6],"when the player pans, fixed centre wins even with no hit")
	eye.transform = rest
	seal.free()
	ring.free()

func _send(g: Game, code: Key, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.echo = echo
	g.automated = false
	g._input(e)
	g._physics_process(1.0/60.0)
	g.automated = true

func _controls(path: String,stage: int,low: bool) -> void:
	var tour := Tour.new()
	tour.stage = stage
	tour.root = path
	var f := Field.new()
	if not t.check(f.setup(tour.total(),tour.seed_value(),{},true,true),"build furnished recipe"):
		return
	var c := Field.cell_at(2.15,-0.85)
	if not t.check(f.remaining[c]>0,"last column is a real ID"):
		return
	f.remaining.fill(0)
	f.remaining[c] = 1
	f.live_count = 1
	tour.removed = tour.total()-1
	if not t.check(tour.save(f.snapshot()),"private one-ID checkpoint"):
		return
	set_meta("tour_settings",{"low_graphics":low,"volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	g.set_physics_process(false)
	if not t.check(g.playing and g.tour.stage==stage,"restore room"):
		g.free()
		return
	var pin := g.locator
	var prior := g.field.snapshot()
	_send(g,KEY_G)
	var guide := g.garden_pass.guide_side if stage==1 else g.port_dispatch.guide_side
	t.check(guide>=0 and pin.column<0,"G selects arch or chute")
	var facing := g.eye.transform
	_send(g,KEY_F,true)
	t.check(pin.column<0 and g.eye.transform.is_equal_approx(facing),"key echo does not change guidance")
	_send(g,KEY_F)
	guide = g.garden_pass.guide_side if stage==1 else g.port_dispatch.guide_side
	t.check(guide<0 and pin.column==c and pin.visible and pin.parts==7,"F replaces G with a centred ticket")
	t.check((-g.eye.basis.z).dot(g.eye.position.direction_to(g.field.nearest(g.eye.position)))>.99999,"F points down the original ray")
	_send(g,KEY_R)
	t.check(pin.column<0 and not pin.visible and (-g.eye.basis.z).dot(g.eye.position.direction_to(g.station.slot))>.99999,"station replaces ticket")
	_send(g,KEY_F)
	_send(g,KEY_G)
	guide = g.garden_pass.guide_side if stage==1 else g.port_dispatch.guide_side
	t.check(guide>=0 and pin.column<0,"G also supersedes a fresh ticket")
	_send(g,KEY_F)
	t.check(g.field.snapshot()==prior and g.tour.removed==tour.removed and g.tour.bin==0 and g.charge==0,"no collection or charge via guidance")
	g.tour.bin = g.tour.capacity()
	_send(g,KEY_F)
	t.check(not pin.visible and pin.column<0,"no ticket while full")
	for player in g.find_children("*","AudioStreamPlayer",true,false):
		player.stop()
	g.free()
