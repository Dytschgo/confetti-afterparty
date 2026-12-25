extends SceneTree
## Project real Label3D text at the guest key. No player profile or GPU.
const Fixture = preload("res://verify/focused/fixture.gd")
const KeyModel = preload("res://game/scale/lost_key.gd")
const Field = preload("res://game/scale/field.gd")
var t := Fixture.new("key-safe")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _run() -> void:
	for pixels: Vector2i in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(3440,1440)]:
		await _case(pixels)
	t.finish(self)

func _case(pixels: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = pixels
	root.add_child(viewport)
	var eye := Camera3D.new()
	eye.fov = 77
	viewport.add_child(eye)
	eye.current = true
	await process_frame
	var marker := Node2D.new()
	viewport.add_child(marker)
	marker.hide()
	var field := Field.new()
	field.remaining.resize(Field.CELLS)
	field.rise = 0.01
	var key := KeyModel.new()
	viewport.add_child(key)
	key.setup(1,field,{"slot":Vector3.ZERO},25)
	eye.position = Vector3(key.site.x,1.64,key.site.y+2.5)
	key.advance(0,field,eye.position)
	var at := key.hint.global_position
	var original := key.global_position
	var unit := pixels.y/720.0
	var center := Vector2(pixels)*0.5
	# Solve the pinhole camera for the specified image coordinates.
	var focal := 360.0/tan(deg_to_rad(eye.fov)*0.5)
	var prefix := str(pixels)+" "
	for test in [
			[193,334,"full"], # Winter Garden, caption centre at 290/501 of 1920x1080
			[78,334,"short"],[24,334,""],[-110,547,""], # Express crop
			[center.x/unit,150,""],[center.x/unit,360,""],[center.x/unit,395,""],
			[center.x/unit+260,435,""],[193,578,""],[center.x/unit,263,"full"],
			[pixels.x/unit-75,334,"short"]]:
		var p := Vector2(test[0],test[1])*unit
		var ray := (p-center)/(focal*unit)
		var z := 1.45
		eye.position = at+Vector3(-ray.x*z,ray.y*z,z)
		key.sync_hint(eye,field,marker,false)
		var expected := str(test[2])
		var label := prefix+str(p)+" "+expected
		t.check(eye.unproject_position(at).distance_to(p)<0.3 and key.global_position==original and key.hint.global_position==at,label+" anchor stays put")
		t.check(key.hint.visible==(expected!=""),label+" caption visibility")
		if key.hint.visible:
			t.check(key.hint.text==("ROOM 102   ·   WALK TO CLAIM" if expected=="full" else "KEY 102"),label+" complete wording")
			var h := key.hint
			var dims := h.font.get_string_size(h.text,HORIZONTAL_ALIGNMENT_CENTER,-1,h.font_size)+Vector2.ONE*h.outline_size*2
			var size := dims*h.scale.x*h.pixel_size*focal*unit/z
			t.check(Rect2(Vector2.ZERO,Vector2(pixels)).grow(-16*unit).encloses(Rect2(p-size/2,size)),label+" outline inside frame")
	eye.position = Vector3(key.site.x,1.64,key.site.y+2.5)
	eye.look_at(original)
	key.sync_hint(eye,field,marker,false)
	t.check(key.hint.visible,prefix+" exposed key")
	marker.position = eye.unproject_position(at)
	marker.show()
	key.sync_hint(eye,field,marker,false)
	t.check(not key.hint.visible,prefix+" locator wins")
	marker.hide()
	key.sync_hint(eye,field,marker,true)
	t.check(not key.hint.visible,prefix+" hide in cockpit")
	var blocker := Field.cell_at(key.site.x,key.site.y+1.0)
	field.remaining[blocker] = 230
	field.live_count = 230
	key.sync_hint(eye,field,marker,false)
	t.check(not key.hint.visible,prefix+" real covering column blocks caption")
	field.remaining[blocker] = 0
	field.live_count = 0
	key.sync_hint(eye,field,marker,false)
	t.check(key.hint.visible,prefix+" clearance restores hint")
	eye.rotate_y(PI)
	key.sync_hint(eye,field,marker,false)
	t.check(not key.hint.visible,prefix+" behind eye")
	eye.rotate_y(-PI)
	t.check(key.advance(0,field,original),prefix+" walk over still claims")
	key.sync_hint(eye,field,marker,false)
	t.check(not key.hint.visible and key.global_position==key.shelf,prefix+" no shelf fragment")
	viewport.free()
