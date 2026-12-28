extends "res://verify/focused/tour_contracts.gd"
## At 60 Hz, an untouched room may stay open indefinitely. A dirty room
## has at most 900 active ticks before the first scheduled save.
const FRAME := 1.0/60.0

func _initialize() -> void:
	var base := Fixture.arg("save-dir")
	folder = base.path_join("sweep-save")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or base.is_empty() or DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	t = Fixture.new("sweep-save")
	_check.call_deferred()

func _advance(g: Game,frames: int) -> void:
	g.automated = false
	for frame in frames:
		g._physics_process(FRAME)
	g.automated = true

func _pull(g: Game) -> void:
	var before := g.tour.bin
	g.cooldown = 0
	g.tap_button = MOUSE_BUTTON_LEFT
	_advance(g,1)
	t.check(g.tour.bin > before,"real physics tick took paper")

func _check() -> void:
	for mounted in [false,true]:
		var run := Tour.new()
		run.root = folder.path_join("collector" if mounted else "walking")
		run.stage = Tour.LAST
		run.rank = 5
		run.motor = 4
		run.skills = [2,2,1]
		run.medals = 255
		if not t.check(run.save({}),"fresh Express with a manual bin"):
			break
		var g := _room(run.root)
		g.set_physics_process(false)
		if mounted:
			# Get on beside the bay. From the station the machine would come
			# to the player instead, onto a floor with paper.
			var bay := Game.Plan.park(Tour.LAST)
			g.eye.position = Vector3(bay.x-1.3,g.eye.position.y,bay.y)
			_key(g,KEY_V)
			t.check(g.ride.mounted,"collector ready")
			# The bay is now kept completely bare. Prove a parked tap is free,
			# then roll the inlets off the apron and brake before starting the timer.
			g.tap_button = MOUSE_BUTTON_LEFT
			_advance(g,1)
			t.check(not g.dirty and g.tour.bin==0 and g.autosave==0.0,"empty parking pad never generates a pickup")
			for i in 29:
				g._drive_step(FRAME,1,0,false)
			for i in 24:
				g._drive_step(FRAME,0,0,true)
			t.check(is_zero_approx(g.ride.speed) and g.field.height(g.ride.brush_center())>0,"braked on the first bank")
		else:
			g.eye.rotation.x = -0.7
		var seq := g.tour.generation
		_advance(g,1116)
		t.check(g.tour.generation==seq and not g.dirty and g.autosave==0.0,"18.6 s idle cannot bank time toward the first pickup")
		_pull(g)
		t.check(g.dirty and g.tour.generation==seq and is_equal_approx(g.autosave,FRAME),"first collection starts its own interval")
		_advance(g,299)
		_pull(g)
		_advance(g,598)
		t.check(g.tour.generation==seq and g.dirty and g.autosave>14.98,"later pickups cannot postpone the checkpoint at tick 899")
		_advance(g,1)
		t.check(g.tour.generation==seq+1 and not g.dirty and g.autosave==0.0,"tick 900 writes exactly once")
		var disk := Tour.new()
		t.check(disk.restore(run.root) and disk.bin==g.tour.bin and disk.removed==g.tour.removed and disk.generation==seq+1,"scheduled checkpoint has both confirmed pickups")
		var restored := Field.new()
		t.check(restored.setup(disk.total(),disk.seed_value(),disk.saved_field,true,true) and restored.remaining==g.field.remaining,"checkpoint restores exactly the live pile")
		# Leave the cleared patch for fresh paper before the next clock starts.
		if mounted:
			for i in 44:
				g._drive_step(FRAME,1,0,false)
			for i in 30:
				g._drive_step(FRAME,0,0,true)
		else:
			g.eye.rotation.y += 1.12
		_advance(g,931)
		t.check(g.tour.generation==seq+1 and g.autosave==0,"staying idle after a save does not bank time")
		_pull(g)
		if mounted:
			# Stage the depot return. The ride-game route covers actual driving.
			g.ride.pos = Vector2(1.16,8.078)
		_advance(g,898)
		t.check(g.dirty and g.tour.generation==seq+1,"one tick before expiry")
		if mounted:
			t.check(g._near_station(),"collector ready to unload")
			var due := g.tour.pending_cash()
			_key(g,KEY_E)
			t.check(due>0 and not g.tour.bin and g.tour.cash==due,"E deposits before the timer fires")
			_key(g,KEY_E)
		else:
			g.automated = false
			g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			g.automated = true
			t.check(not g.playing,"focus loss still pauses immediately")
			g._resume()
		_advance(g,1)
		t.check(g.tour.generation==seq+2 and not g.dirty and g.autosave==0,"forced checkpoint cancels the due timer")
		var final := Tour.new()
		t.check(final.restore(run.root) and final.cash==g.tour.cash and final.bin==g.tour.bin and final.removed==g.tour.removed,"reload preserves forced checkpoint")
		if not mounted:
			# Turn toward the next visible slope, clear of the reserved parking bay.
			g.eye.rotation.y = -1.49
			t.check(g.field.aim(g.eye.position,-g.eye.basis.z,g._brush_reach(false)).is_finite(),"paper visible past the bay")
			_pull(g)
			t.check(g.dirty and is_equal_approx(g.autosave,FRAME),"new pickup after a forced save has its own full interval")
			_advance(g,899)
			t.check(g.tour.generation==seq+3 and not g.dirty,"resumed play still saves on schedule")
		g.free()
		await process_frame
	_ice_return()
	await process_frame
	_late_transfer()
	await process_frame
	_failed_expiry()
	await process_frame
	await Fixture.drain_audio(self, 0.25)
	t.finish(self)

func _late_transfer() -> void:
	var g := _stage("automatic",2,[0,0,2],2,true,"capacity")
	g.set_physics_process(false)
	var target := g.field.nearest(Vector3(0,1.64,0))
	g.eye.position = target+Vector3(0,1.64,0.10)
	g.eye.look_at(target)
	var seq := g.tour.generation
	g.autosave = 899*FRAME
	g.dirty = true
	t.check(g._sweep(false)==1 and g.tour.bin==0,"last slot triggers automatic transfer")
	_advance(g,1)
	t.check(g.tour.generation==seq+1 and g.autosave==0 and not g.dirty,"Logistics supersedes the due timer")
	var disk := Tour.new()
	t.check(disk.restore(g.origin_path) and disk.bin==0 and disk.cash==500+int(g.tour.capacity()/1000.0),"automatic credit persisted once")
	g.free()

func _failed_expiry() -> void:
	var path := folder.path_join("retry")
	var g := _stage("retry",2,[0,0,0],2,true,"capacity")
	g.set_physics_process(false)
	var seq := g.tour.generation
	var bad_path := path.path_join("not-a-folder")
	var block := FileAccess.open(bad_path,FileAccess.WRITE)
	block.store_line("deliberately unavailable")
	block.close()
	g.tour.root = bad_path
	g.tour.cash += 1
	g.dirty = true
	g.autosave = 899*FRAME
	_advance(g,1)
	t.check(g.dirty and g.save_failed and g.tour.generation==seq and g.autosave==0,"failed scheduled write preserves dirty state and resets delay")
	g.tour.root = path
	_advance(g,899)
	t.check(g.dirty and g.tour.generation==seq,"no retry storm")
	_advance(g,1)
	var disk := Tour.new()
	t.check(not g.save_failed and not g.dirty and disk.restore(path) and disk.generation==seq+1 and disk.cash==501,"next interval retries exactly once")
	g.free()

func _ice_return() -> void:
	var run := Tour.new()
	run.stage = 5
	run.rank = 5
	run.skills = [2,2,1]
	run.root = folder.path_join("shelf")
	t.check(run.save({}),"fresh Aurora")
	var g := _room(run.root)
	g.set_physics_process(false)
	var seq := g.tour.generation
	g.eye.position = Vector3(1.0,1.64+g.field.footing(Vector2(1,3)),3)
	g.eye.rotation.x = -1.52
	_pull(g)
	g.eye.position = Vector3(3.71,1.64,8.9)
	_key(g,KEY_G)
	t.check(g.polar.outside and g.dirty,"walk outside with unsold paper")
	g.autosave = 899*FRAME
	g.eye.position = g.polar.ORIGIN + Vector3(0,1.64,g.polar.HOME.y)
	_advance(g,1)
	var disk := Tour.new()
	t.check(not g.polar.outside and not g.dirty and disk.restore(run.root) and disk.generation==seq+1 and disk.bin==g.tour.bin,"outdoor return still counts the due tick")
	g.free()
