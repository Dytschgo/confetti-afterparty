extends SceneTree
const Fixture = preload("res://verify/focused/fixture.gd")
const Game = preload("res://game/scale/grand_tour.gd")
const Tour = preload("res://game/scale/tour.gd")
var t := Fixture.new("arena-show")

func _initialize() -> void:
	if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
		quit(2)
		return
	_run.call_deferred()

func _game(path: String, low: bool) -> Game:
	set_meta("tour_settings", {"low_graphics":low, "volume":0.0})
	var g := Game.new()
	g.automated = true
	g.origin_path = path
	root.add_child(g)
	return g

func _pulse(g: Game, i: int) -> int:
	var sec := float(i)/10.0
	var p := Vector2(sin(sec*1.2)*4.6,5.4-sec*1.8)
	g.eye.position = Vector3(p.x,1.64+g.field.footing(p),p.y)
	g.eye.rotation = Vector3(-1.04,0.12*cos(sec),0)
	return g._sweep(false)

func _case(path: String, low: bool) -> int:
	var tour := Tour.new()
	tour.stage = 3
	tour.root = path
	tour.rank = 3
	tour.skills = [2,1,0]
	# Quick draw doubles the chain, never the number of actual pulls.
	tour.medals = 7
	tour.elite = [2,0,0]
	tour.cash = 14
	t.check(tour.save({}),"write pre-show contract without a discovery bit")
	var g := _game(path,low)
	if not t.check(g.playing and g.arena_show != null,"arena available"):
		g.free()
		return -1
	var show = g.arena_show
	var n := _pulse(g,0)
	t.check(n > 0 and show.hits == 1 and g.chain == 2,"one successful pickup, even with Quick draw")
	g.eye.rotation.x = 1.5
	t.check(g._sweep(false) == 0 and show.hits == 1,"empty air cannot charge the sign")
	g.automated = false
	for i in 76:
		g._physics_process(1.0/60.0)
	g.automated = true
	t.check(show.hits == 0 and not show.discovered,"idle breaks an incomplete streak")
	for i in range(1,25):
		var count := _pulse(g,i)
		n += count
		t.check(count > 0 and show.hits == i and show.discovered == (i == 24),"successful pull %d" % i)
		t.check(show.local_wave.visible == (i == 24),"local display triggers only at 24, pull %d" % i)
	t.check(show.wave < 1.0,"show starts before settling")
	var strike: Transform3D = show.local_wave.global_transform
	var hit := g.field.last_hit
	var toward_eye := hit.direction_to(g.eye.global_position)
	var offset := strike.origin-hit
	t.check(offset.length() <= 0.281 and offset.normalized().dot(toward_eye) > 0.999,
		"equalizer sits over the actual pickup")
	t.check(strike.basis.x.length() <= 0.541*strike.origin.distance_to(g.eye.global_position)
		and show.local_wave.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"bounded projection and no dynamic shadows")
	t.check(strike.origin.y-absf(strike.basis.y.y)>=0.034,"the lower rim clears the deck")
	t.check(show.local_ink.get_shader_parameter("low") == low,"low keeps a stationary ring")
	show.tick(0.48)
	var phase := float(show.local_ink.get_shader_parameter("progress"))
	t.check(show.local_wave.visible and is_equal_approx(phase,0.48/show.LOCAL_SECONDS),"wave begins at gameplay speed")
	var first := Tour.new()
	t.check(first.restore(path) and first.removed == n and first.saved_field.get("arena_show",false),"show persisted before opening menu")
	g._menu()
	var wave: float = show.wave
	g.automated = false
	g._physics_process(0.25)
	g.automated = true
	t.check(show.wave == wave and show.local_ink.get_shader_parameter("progress") == phase,"pause freezes both waves")
	g._resume()
	g.eye.rotation.y += 0.4
	show.tick(0.16)
	t.check(show.local_wave.global_transform.is_equal_approx(strike),"turning leaves the display at the pickup")
	show.tick(1.10)
	t.check(not show.local_wave.visible and show.wave < 1.0,"local display yields to the travelling house lights")
	t.check(not show.collect(hit) and not show.local_wave.visible,"later hits cannot restart the visual")
	for i in 200:
		show.tick(1.0/60.0)
	t.check(is_equal_approx(show.wave,1.0),"settled lighting")
	t.check(show.ribbons.size() == (0 if low else 2) and show.fills.size() == (0 if low else 4),"active ribbon and fill counts match preset")
	t.check(show.digits.text == "24 / 24" and show.caption.text == "ENCORE","marquee credits the streak")
	for material in show.ribbons:
		t.check(material.get_shader_parameter("wave") == 1.0,"wall ribbon completes")
	for i in show.fills.size():
		t.check(show.fills[i].light_color != show.original_colors[i],"existing hall fill changes tint")
	var before := g.field.snapshot()
	t.check(g.tour.cash == 14 and g.tour.bin == n and g.field.live_count+n == tour.total(),"no bonus money or missing IDs")
	g.free()
	var restored := _game(path,not low)
	t.check(restored.arena_show.discovered and restored.arena_show.wave == 1.0,"restore final lights without replay")
	t.check(not restored.arena_show.local_wave.visible,"no pickup display when reloading an earned encore")
	t.check(restored.field.snapshot() == before and restored.tour.cash == 14 and restored.tour.bin == n,"restore identical bag, paper and cash")
	restored.eye.position = Vector3(0,1.64,8.6)
	restored._unload()
	restored._unload()
	var saved := Tour.new()
	t.check(saved.restore(path) and saved.cash == 14+int(n/1000.0) and saved.bin == 0 and saved.saved_field.get("arena_show",false),"single normal payout and persistent lights")
	restored.free()
	return n

func _run() -> void:
	var base := Fixture.arg("save-dir")
	var path := base.path_join("arena-show")
	if base.is_empty() or DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		quit(2)
		return
	var a := _case(path.path_join("normal"),false)
	await process_frame
	var b := _case(path.path_join("low"),true)
	t.check(a > 0 and a == b,"both presets sweep exactly %d" % a)
	var g := _game(path.path_join("sunrise"),false)
	t.check(g.arena_show == null,"no lights outside the arena")
	g.free()
	await Fixture.drain_audio(self, 0.45)
	t.finish(self)
