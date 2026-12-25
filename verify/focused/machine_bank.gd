extends SceneTree
const Sounds = preload("res://game/sounds.gd")
const Bank = preload("res://game/campaign/machine_bank.gd")
const Fixture = preload("res://verify/focused/fixture.gd")
var t := Fixture.new("machine-bank")
var cues: Array[StringName] = []


func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()


func _run() -> void:
	var s := Sounds.new()
	root.add_child(s)
	s.set_process(false)
	s.cue_dispatched.connect(func(id: StringName): cues.append(id))
	s.set_level(1.0)
	var voices: Dictionary = s.machine_bank.voices
	s.machine_cue(&"motor",0)
	s.machine_cue(&"motor",12)
	s.machine_cue(&"shock",2)
	s.machine_cue(&"magnet",2)
	t.check(cues.is_empty() and voices.is_empty(),"no invalid voices or gameplay during menus")
	var seen: Array[PackedByteArray] = []
	var initial := s.get_child_count()
	for slot in [&"motor",&"overdrive",&"magnet"]:
		if slot == &"overdrive":
			s.set_active(true)
		var expected: StringName = &"shop_upgrade" if slot == &"motor" else slot
		var bus: StringName = &"UI" if slot == &"motor" else &"World"
		for index in Bank.BANK[slot].size():
			cues.clear()
			s.machine_cue(slot,index+1)
			if not t.check(cues == [expected] and voices.has(slot),"dispatch %s %d"%[slot,index+1]):
				await _finish(s)
				return
			var voice: AudioStreamPlayer = voices[slot]
			t.check(voice.playing and voice.max_polyphony==1 and voice.bus==bus
					and voice.stream==Bank.BANK[slot][index] and is_equal_approx(voice.volume_linear,Bank.GAIN[slot]),
					"slot, stream and mix %s %d"%[slot,index+1])
			var wav := voice.stream as AudioStreamWAV
			var data := wav.data
			t.check(wav.format==AudioStreamWAV.FORMAT_16_BITS and not wav.stereo and wav.mix_rate==32000
					and wav.loop_mode==AudioStreamWAV.LOOP_DISABLED and wav.get_length()>=0.2
					and wav.get_length()<0.46 and data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0
					and not seen.has(data),"distinct bounded PCM and clean ends")
			seen.append(data)
	var motor: AudioStreamPlayer = voices[&"motor"]
	var c: AudioStreamPlayer = voices[&"overdrive"]
	var x: AudioStreamPlayer = voices[&"magnet"]
	var x_playback := x.get_stream_playback()
	s.machine_cue(&"overdrive",2)
	s.play_ui(&"ui_back")
	t.check(seen.size()==19 and s.get_child_count()==initial+3 and s._world.size()==6
			and c.playing and x.playing and x.get_stream_playback()==x_playback and motor.playing
			and s._ui.playing,"independent fixed slots, unaffected by UI navigation")
	s.set_level(0.5)
	s.set_voice_active(true)
	t.check(is_equal_approx(c.volume_linear,0.5*float(Bank.GAIN[&"overdrive"])),"speech leaves the opening of a boost alone")
	s._process(0.09)
	t.check(is_equal_approx(c.volume_linear,0.5*float(Bank.GAIN[&"overdrive"])),"and still at 90 ms")
	s._process(0.06)
	for slot in voices:
		var player: AudioStreamPlayer = voices[slot]
		t.check(is_equal_approx(player.volume_linear,0.5*float(Bank.SPEECH[slot])*float(Bank.GAIN[slot])),"speech and master "+String(slot))
	s._process(0.1)
	s.set_voice_active(false)
	s._process(0.18)
	t.check(c.volume_linear>0.5*0.5*0.53 and c.volume_linear<0.5*0.53,"smooth release after speech")
	s.set_active(false)
	t.check(not c.playing and not x.playing and motor.playing,"shop survives gameplay pause, boosts stop")
	s.set_active(true)
	t.check(not c.playing and not x.playing,"no replay on resume")
	s.machine_cue(&"magnet",4)
	s.set_level(0.0)
	cues.clear()
	s.machine_cue(&"motor",2)
	s.machine_cue(&"overdrive",4)
	s.set_level(1.0)
	t.check(cues.is_empty() and not c.playing and not x.playing and not motor.playing,"mute stops and discards")
	s.machine_cue(&"magnet",4)
	s.machine_cue(&"motor",3)
	s.stop_all()
	t.check(not motor.playing and not c.playing and not x.playing,"full cleanup")
	_check_motor_focus(s,motor)
	await _finish(s)


func _check_motor_focus(s: Sounds, motor: AudioStreamPlayer) -> void:
	# Same tick, both orders. A rejected purchase must not eat a real Tab.
	cues.clear()
	s.play_ui(&"ui_focus")
	var click := s._ui.get_stream_playback()
	s.machine_cue(&"motor",12)
	t.check(cues == [&"ui_focus"] and s._ui.playing and s._ui.get_stream_playback() == click
			and not motor.playing,"invalid motor leaves the live focus tick alone")
	s.machine_cue(&"motor",3)
	t.check(cues == [&"ui_focus",&"shop_upgrade"] and not s._ui.playing
			and motor.playing and motor.stream == Bank.MOTOR[2],"paid III clears a pending focus tick")
	var receipt := motor.get_stream_playback()
	cues.clear()
	for i in 5:
		s.play_ui(&"ui_focus")
	t.check(cues.is_empty() and not s._ui.playing and motor.playing
			and motor.get_stream_playback() == receipt,"navigation never masks or restarts III")
	s.play_ui(&"ui_back")
	t.check(cues == [&"ui_back"] and s._ui.playing and s._ui.stream == Sounds.FOLEY[&"ui_back"]
			and motor.get_stream_playback() == receipt,"Back remains immediate during a motor receipt")
	s.play_ui(&"shop_denied")
	var denied := s._ui.get_stream_playback()
	s.machine_cue(&"motor",4)
	t.check(cues == [&"ui_back",&"shop_denied",&"shop_upgrade"] and s._ui.playing
			and s._ui.get_stream_playback() == denied and motor.stream == Bank.MOTOR[3],
			"new motor never cancels a denial")
	motor.stop()
	s.set_active(true)
	s.machine_cue(&"magnet",2)
	cues.clear()
	s.play_ui(&"ui_focus")
	t.check(cues == [&"ui_focus"] and s._ui.playing and s._ui.stream == Sounds.FOLEY[&"ui_focus"],
			"focus returns with a stopped motor even while a boost plays")
	s.stop_all()


func _finish(s: Sounds) -> void:
	s.queue_free()
	# Allow the Dummy mixer to release queued one-shots before quit.
	await process_frame
	await create_timer(0.40).timeout
	t.finish(self)
