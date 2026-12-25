extends SceneTree
## Exercise the standalone prop in isolation with all audio output disabled.
const Fixture = preload("res://verify/focused/fixture.gd")
const Rig = preload("res://game/curtain_call/curtain_call.gd")
const Scene = preload("res://game/curtain_call/curtain_call.tscn")
var t := Fixture.new("curtain-call")
var paper: Array[bool] = []
var ends := 0
var seals := 0

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _on_paper(at: Transform3D, large: bool) -> void:
	t.check(at.is_finite(),"paper socket is finite at the sampled marker")
	paper.append(large)

func _ended() -> void:
	ends += 1

func _sealed() -> void:
	seals += 1

func _run() -> void:
	var rig := Scene.instantiate() as Rig
	rig.effects_volume = 0.0
	rig.paper_bloom.connect(_on_paper)
	rig.paper_sealed.connect(_sealed)
	rig.sequence_ended.connect(_ended)
	root.add_child(rig)
	if not t.check(not rig.busy(),"artwork has all six named animations and the release socket"):
		rig.free()
		t.finish(self)
		return
	rig.set_process(false)
	t.check(rig._voices.size()==Rig.MAX_VOICES,"bounded voice pool for overlapping tails")
	var burst_frames := [116,111,123]
	for i in Rig.BURSTS.size():
		t.check(absf(Rig.BURSTS[i].get_length()*60.0-float(burst_frames[i]))<0.05,
				"the burst echo outlasts the 30 frame action")
	var spans := {&"Charge":[60,60], &"Finale":[72,336], &"Recover":[36,124], &"Reload":[84,174]}
	for clip: StringName in [&"Charge",&"Finale",&"Recover",&"Reload"]:
		var stream: AudioStream = Rig.CUES[clip]
		t.check(absf(rig._player.get_animation(clip).length*60.0-float(spans[clip][0]))<0.05,
				str(clip)+" keeps its original input timing")
		t.check(absf(stream.get_length()*60.0-float(spans[clip][1]))<0.05,
				str(clip)+" has its full sound tail")
	var rest := rig.transform
	for i in 3:
		t.check(rig.play_burst() and not rig.play_burst() and not rig.play_finale(),"one burst at a time")
		rig._process(2.9/60.0)
		t.check(paper.size()==i,"hold the paper for three frames")
		rig._process(0.2/60.0)
		t.check(paper.size()==i+1 and not paper.back(),"three-frame release is a single small bloom")
		rig._process(0.6)
		t.check(not rig.busy() and ends==i+1 and rig.transform==rest,"burst returns to the same grip")
	t.check(rig._take==0,"three variants rotate once")
	rig.play_finale()
	rig._process(1.096)
	t.check(paper.size()==3 and rig._clip==&"Finale","no impact during the wind-up")
	rig._process(0.013)
	t.check(paper.size()==4 and paper.back(),"large bloom after charge plus six frames")
	rig._process(1.2)
	t.check(not rig.busy() and paper.size()==4,"finale settles directly back to idle")
	rig._process(0.7)
	t.check(not rig.busy() and ends==4,"finished full sequence")
	rig.play_finale()
	rig._process(0.5)
	rig.reset_to_idle()
	rig._process(4.0)
	t.check(not rig.busy() and paper.size()==4 and ends==4,"cancel during charge never leaks a release")
	rig.reduced_motion = true
	rig.play_finale()
	rig._process(4.0)
	rig._process(0.5)
	t.check(paper.size()==5 and ends==5 and rig._time==0.0,"long frames preserve one marker and a still idle")
	t.check(rig.play_reload() and not rig.play_reload() and not rig.play_burst() and not rig.play_finale(),
			"the refill cannot stack or trigger a different clip")
	rig._process(63.9/60.0)
	t.check(seals==0 and paper.size()==5,"curls do not trigger a seal or an outward bloom")
	rig._process(0.2/60.0)
	t.check(seals==1 and rig.busy() and ends==5,"the ring seals at frame 64")
	rig._process(20.1/60.0)
	t.check(not rig.busy() and seals==1 and ends==6 and paper.size()==5,"return to idle after 84 frames")
	rig.play_reload()
	rig._process(0.72)
	rig.reset_to_idle()
	rig._process(4.0)
	t.check(not rig.busy() and seals==1 and ends==6,"cancelling a pull prevents its closure beat")
	rig.play_reload()
	rig._process(2.0)
	t.check(seals==2 and ends==7 and not rig.busy(),"one seal across a slow frame")
	rig.paper_sealed.connect(rig.reset_to_idle,CONNECT_ONE_SHOT)
	rig.play_reload()
	rig._process(2.0)
	t.check(seals==3 and ends==7 and not rig.busy(),"cancellation inside the signal stops processing")
	rig.play_finale()
	rig._process(0.65)
	t.check(rig.cancel_charge() and not rig.cancel_charge(),"cancel chooses one branch from Charge")
	rig._process(0.45)
	t.check(rig._clip==&"Recover" and paper.size()==5,"cancel winds down without a finale")
	rig._process(0.55)
	t.check(not rig.busy() and ends==8 and not rig.cancel_charge(),"cancel arrives at neutral once")
	t.check(rig.play_burst(),"begin the first echo")
	rig._process(0.501)
	t.check(not rig.busy() and rig.play_reload(),"the echo does not hold the next action")
	rig.reset_to_idle()
	for voice in rig._voices:
		t.check(not voice.playing,"silent rig did not start audio")
	rig.free()
	t.finish(self)
