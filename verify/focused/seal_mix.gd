extends Node
## Private package probe for scripts/verify-seal-mix.py. No player input or audio device.
const Game = preload("res://game/scale/grand_tour.gd")
var folder: String
var results := []

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not OS.has_feature("template") or args.size()!=1:
		get_tree().quit(2)
		return
	folder = args[0]
	if not FileAccess.file_exists(folder.path_join("seal-request")):
		get_tree().quit(2)
		return
	Engine.max_fps = 60
	_run.call_deferred()

func _run() -> void:
	get_tree().set_meta("tour_settings",{"volume":1.0})
	for stage in [0,8]:
		for tier in [3,4]:
			if not await _sample(stage,tier):
				printerr("Invalid seal capture stage ",stage," tier ",tier)
				get_tree().quit(3)
				return
			await get_tree().create_timer(0.2).timeout
	FileAccess.open(folder.path_join("casts.json"),FileAccess.WRITE).store_string(JSON.stringify(results))
	get_tree().quit()

func _sample(stage: int, tier: int) -> bool:
	var label := "%d-%d" % [stage,tier]
	var starter := Game.Tour.new()
	starter.root = folder.path_join("isolated-"+label)
	starter.stage = stage
	starter.motor = 4
	starter.upgrades.shock = tier
	if stage == 8:
		starter.rank = 5
		starter.skills = [2,1,2]
		starter.medals = 255
	if DirAccess.dir_exists_absolute(starter.root) or not starter.save({}):
		return false
	var g := Game.new()
	g.automated = true
	g.origin_path = starter.root
	get_tree().root.add_child(g)
	g.set_physics_process(false)
	g.commentator.stop()
	g.cleaner.set_active(false)
	if not g.playing or g.tour.stage!=stage or g.void_synth.enabled!=(stage==8):
		return false
	g.eye.position = Vector3(6,1.64+g.field.footing(Vector2(6,-5)),-5)
	g.eye.rotation = Vector3(-1.12,PI,0)
	g.charge = g._charge_cost()
	var taps := {}
	var slots := {}
	for bus in ["Master","World"]:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			return false
		var capture := AudioEffectCapture.new()
		capture.buffer_length = 8.0
		slots[bus] = AudioServer.get_bus_effect_count(index)
		AudioServer.add_bus_effect(index,capture)
		taps[bus] = capture
	var offsets := {}
	# Hold the real motor loops under a staged continuous load. Only Q
	# removes actual paper. Never insert an isolated seal into the mix.
	for tick in 204:
		var held := tick < 180
		g.sound.set_vacuum_intent(held)
		if tick == 72:
			if not g.sound._loaded.playing or (stage == 8 and not g.void_synth.lift.playing):
				return false
			for bus in taps:
				offsets[bus] = taps[bus].get_frames_available()
			g._discharge()
			if g.charge!=0 or g.tour.removed<=0 or not g.void_synth.ability.playing:
				return false
			if g.void_synth.ability.stream.resource_path!="res://assets/audio/arcane/seal_%d.wav" % tier:
				return false
		elif held and tick%6==0:
			g.sound.vacuum_pickup(100,100,false,false)
			g.void_synth.collect(100,100)
		g.void_synth.tick(1.0/60.0,held,false)
		await get_tree().process_frame
	for bus in taps:
		var capture: AudioEffectCapture = taps[bus]
		var count := capture.get_frames_available()
		if count<=0 or capture.get_discarded_frames()!=0:
			return false
		var stream := FileAccess.open(folder.path_join(label+"-"+bus+".f32"),FileAccess.WRITE)
		stream.store_buffer(capture.get_buffer(count).to_byte_array())
		stream.close()
		AudioServer.remove_bus_effect(AudioServer.get_bus_index(bus),slots[bus])
	results.append({"stage":stage,"tier":tier,"offsets":offsets,"rate":AudioServer.get_mix_rate(),"removed":g.tour.removed})
	g.queue_free()
	return true
