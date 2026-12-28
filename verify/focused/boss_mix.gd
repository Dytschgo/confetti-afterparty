extends SceneTree
## Records the Proprietor's warnings and everything that covers them on two
## separate buses in short scenes of the real fight. Real time, silent:
##   <godot> --headless --audio-driver Dummy --path . --script res://verify/focused/boss_mix.gd -- --out=<dir>
## scripts/audio/boss_mix_report.py turns the recordings into levels.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const SCENES := ["claw", "claw_struck", "ring", "gunfire", "dry", "reload", "last_chime"]
var b: BossScene
var out := ""
var tape: Array[AudioEffectRecord] = []
var log_file := {}
var began := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out.is_empty():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	for label: String in ["Warn", "Rest"]:
		AudioServer.add_bus()
		var at := AudioServer.bus_count - 1
		AudioServer.set_bus_name(at, label)
		AudioServer.set_bus_send(at, &"Master")
		var recorder := AudioEffectRecord.new()
		recorder.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(at, recorder)
		tape.append(recorder)
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if is_instance_valid(b) and b._audio != null:
		for v: Node in b._audio._every_voice():
			v.bus = &"Warn" if v.get_meta(&"warning", false) else &"Rest"
		for v in b._weapon_voices:
			v.bus = &"Rest"
	return false


func _note(what: String) -> void:
	log_file[what] = (Time.get_ticks_msec() - began) / 1000.0


func _run() -> void:
	for label: String in SCENES:
		b = BossScene.new()
		b.configure(1000000000, true, true)
		b.set_audio_settings(0.75, 0.0, 0.0)
		b.ai_enabled = false
		root.add_child(b)
		b.skip_intro()
		b._audio.stop_all()
		b._player.position = Vector3(0, 0, 2.6 if label != "gunfire" else 7.0)
		await create_timer(0.7).timeout
		log_file = {}
		b.attacks().cue.connect(func(cue: StringName, _at: Vector3) -> void: _note(str(cue)))
		for recorder in tape: recorder.set_recording_active(true)
		began = Time.get_ticks_msec()
		await create_timer(0.3).timeout
		match label:
			"claw":
				b.force_attack(&"claw")
			"claw_struck":
				b.press_action(&"light")
				await create_timer(0.24).timeout
				b.force_attack(&"claw")
			"ring":
				b._phase = 2
				b._iframes = 9.0
				b.force_attack(&"overhead")
			"last_chime":
				b._phase = 2
				b._iframes = 9.0
				b._gun_form = true
				b._trigger_held = true
				await create_timer(0.48).timeout
				b.force_attack(&"overhead", {"hold":0.44, "chime":true})
			"gunfire":
				b._gun_form = true
				b._trigger_held = true
				await create_timer(1.0).timeout
				b.force_attack(&"thrust")
			"reload":
				# The empty reload's beats run right over the start of a warning.
				b._gun_form = true
				b._magazine = 1
				b._trigger_held = true
				await create_timer(0.32).timeout
				b._trigger_held = false
				b.force_attack(&"thrust")
			"dry":
				b._gun_form = true
				b._magazine = 2
				b._spare = 0
				b._trigger_held = true
		await create_timer(3.2 if label == "ring" else 1.6).timeout
		for i in 2:
			tape[i].set_recording_active(false)
			var wav := tape[i].get_recording()
			if wav != null:
				wav.save_to_wav(out.path_join("%s_%s.wav" % [label, ["warn", "rest"][i]]))
		var file := FileAccess.open(out.path_join(label + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(log_file))
		file.close()
		b.queue_free()
		await process_frame
		await process_frame
	print("BOSS MIX recorded %d scenes" % SCENES.size())
	quit()
