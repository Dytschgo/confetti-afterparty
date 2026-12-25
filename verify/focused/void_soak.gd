extends Node
# Standalone full-volume stress mix. Forced events deliberately overlap.
func _ready():
	if AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()!="headless":
		get_tree().quit(2)
		return
	Engine.max_fps=60
	go.call_deferred()

func go():
	var args=OS.get_cmdline_user_args()
	if args.size()!=1 or not FileAccess.file_exists(args[0].path_join("soak-request")):
		get_tree().quit(2)
		return
	var folder=args[0]
	var sound=preload("res://game/sounds.gd").new()
	var motor=preload("res://game/scale/void_synth.gd").new()
	var music=preload("res://game/room_music.gd").new()
	var score=preload("res://game/scale/sweep_sound.gd").new()
	var voice=preload("res://game/cleaner_voice.gd").new()
	for n in [sound,motor,music,score,voice]:
		add_child(n)
	sound.set_level(1.0)
	sound.set_room(0)
	sound.configure_tour_engine(8,4)
	music.set_level(1.0)
	music.set_room(0)
	music.set_active(true)
	sound.set_active(true)
	voice.set_active(true)
	voice.set_level(1.2)
	motor.configure(8,5,4,1.0)
	score.configure(8,1.0)
	var captures=[]
	for bus in ["Master","World","Music","Voice"]:
		var cap=AudioEffectCapture.new()
		cap.buffer_length=2.0
		var index=AudioServer.get_bus_index(bus)
		if index<0:
			print("Missing bus ",bus)
			get_tree().quit(3)
			return
		AudioServer.add_bus_effect(index,cap)
		captures.append([bus,cap,FileAccess.open(folder+"/"+bus+".f32",FileAccess.WRITE)])
	var events=[]
	var start=Time.get_ticks_usec()
	for i in 3600:
		var t=i%360
		var held=t>=10 and t<340
		var burst=t==145+(int(i/360)%5)*13
		var ready=t==120
		if i in [645,1580,2298,3185]:
			voice.queue_line(&"vacuum",0.0)
		voice.update(1.0/60.0)
		var talking=voice.speaker.playing
		sound.set_voice_active(talking)
		music.set_ducked(talking)
		score.tick(1.0/60.0,talking)
		sound.set_vacuum_intent(held)
		if held and (t%6==0 or burst):
			motor.collect(100,100)
			sound.vacuum_pickup(100,100,false,burst)
			score.collect(int(t/6),ready,i==3570)
		if burst:
			if sound.get_method_argument_count("shockwave")>0:
				sound.shockwave(motor.enabled)
			else:
				sound.shockwave()
			motor.blast()
		if t==315:
			sound.play_effect("money")
		motor.tick(1.0/60.0,held,talking)
		events.append([i,(Time.get_ticks_usec()-start)*0.000001,talking,ready,burst])
		await get_tree().process_frame
		if i%30==29:
			for entry in captures:
				var count=entry[1].get_frames_available()
				if count>0:
					entry[2].store_buffer(entry[1].get_buffer(count).to_byte_array())
	var ok=true
	for entry in captures:
		print(entry[0]," ",entry[2].get_position()," bytes, discarded ",entry[1].get_discarded_frames())
		ok=ok and entry[2].get_position()>0 and entry[1].get_discarded_frames()==0
		entry[2].close()
	FileAccess.open(folder+"/events.json",FileAccess.WRITE).store_string(JSON.stringify([AudioServer.get_mix_rate(),events]))
	for entry in captures:
		var bus=AudioServer.get_bus_index(entry[0])
		AudioServer.remove_bus_effect(bus,AudioServer.get_bus_effect_count(bus)-1)
	for n in [sound,motor,music,score,voice]:
		n.queue_free()
	await get_tree().create_timer(0.4).timeout
	get_tree().quit(0 if ok else 1)
