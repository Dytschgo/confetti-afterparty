extends "res://verify/focused/arena_show.gd"
## Reuse the marquee route with sound enabled through Dummy only.
const Chime = preload("res://game/scale/arena_chime.gd")

func _initialize() -> void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	t = Fixture.new("arena-chime")
	_chime_run.call_deferred()

func _open_arena(path: String) -> Game:
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	return g

func _chime_run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("arena-chime")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path)!=OK:
		quit(2)
		return
	set_meta("tour_settings",{"volume":0.75,"low_graphics":true})
	var starter := Tour.new()
	starter.stage = 3
	starter.rank = 3
	starter.skills = [2,1,0]
	starter.medals = 7
	starter.elite = [2,0,0]
	starter.root = path
	if not t.check(starter.save({}),"fresh arena checkpoint"):
		quit(1)
		return
	var g := _open_arena(path)
	var cue: Chime = g.arena_chime
	t.check(cue.bus==&"Music" and cue.max_polyphony==1,"one musical voice")
	t.check(cue.stream==Chime.ENCORE and Chime.ENCORE.stereo and Chime.ENCORE.mix_rate==32000,"authored stereo response")
	t.check(Chime.ENCORE.loop_mode==AudioStreamWAV.LOOP_DISABLED and absf(cue.stream.get_length()-1.20)<0.003,"short one-shot")
	for i in 24:
		var n := _pulse(g,i)
		t.check(n>0 and cue.playing==(i==23),"cue only at 24, pull %d" % (i+1))
	t.check(is_equal_approx(cue.volume_linear,0.75*0.38),"scaled by player volume")
	t.check(not cue.celebrate(),"duplicate cannot retrigger")
	cue.tick(0.1,true)
	t.check(is_equal_approx(cue.volume_linear,0.75*0.38*0.24),"dialogue takes priority")
	cue.tick(0.35,false)
	t.check(is_equal_approx(cue.volume_linear,0.75*0.38),"recovery respects gain cap")
	g._menu()
	t.check(not cue.playing,"opening menu stops the chime")
	g.free()
	g = _open_arena(path)
	t.check(g.arena_show.discovered and not g.arena_chime.playing and not g.arena_chime.celebrate(),"saved encore stays silent on reload")
	g.arena_chime.configure(0.0,false)
	t.check(not g.arena_chime.celebrate() and not g.arena_chime.playing,"mute prevents playback")
	g.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
