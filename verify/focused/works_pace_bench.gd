extends "res://verify/focused/works_help.gd"
## Minutes in the Works, played through the real scene without a window:
## a person walks (or drives), needs a moment at each prompt, and works the
## locks by what the dial shows. Prints one PACE line per way of playing.
##   --headless --audio-driver Dummy --script res://verify/focused/works_pace_bench.gd -- --save-dir=<new> --style=rush|sweep|gather
const Hand = preload("res://verify/focused/lock_hand.gd")
const REACT := 0.28
var clock := 0.0
var log := []
var sales := 0


func _run() -> void:
	var j := _aurora_done()
	if not j:
		t.finish(self)
		return
	# Five motors and nine bag levels beyond the Aurora fixture.
	j.kit.cash = 400_000_000
	if not Staged.equipment(j, {"motor": 7, "speed": 2, "wide": 1, "pull": 2, "bag": 10}):
		quit(1)
		return
	j.kit.cash = 60_000_000
	set_meta("factory_launch", {"mode": "valley", "save_dir": save, "confetti": 0, "journey": j, "campaign_return": true})
	host = Host.instantiate()
	root.add_child(host)
	current_scene = host
	v = host._active
	v.set_physics_process(false)
	var style := Tests.arg("style", "rush")
	if style == "gather":
		_gather(int(Tests.arg("pieces", "150000000")))
	while v.armed < 4 and clock < 900.0:
		var from := clock
		var site: Valley.Mill = v._nearest()
		_walk_to(site.position + site.trunk_at + Vector3(1.6, 0, 1.6), style != "rush", site)
		if v._nearest() != site:
			continue # The goal moved to a nearer workshop, and the player with it.
		_wait(REACT)
		_tap(KEY_E)
		_walk_to(site.position + site.core_at + Vector3(0, 0, 2.4), style != "rush")
		_wait(REACT)
		_tap(KEY_E)
		var lock := clock
		_lock(site)
		log.append("%s %.0f s (lock %.1f)" % [Valley.Mill.TITLES[site.index], clock - from, clock - lock])
	_walk_to(Valley.Layout.SQUARE + Vector3(0, 0, 2.6), style != "rush")
	_wait(REACT)
	print("PACE style=%s seconds=%.0f minutes=%.1f armed=%d pieces=%d shots=%d sales=%d | %s" % [style, clock, clock / 60.0, v.armed, v.collected_confetti, v.collected_confetti / 500000, sales, "; ".join(log)])
	quit()


func _tick() -> void:
	v._physics_process(DT)
	clock += DT


func _wait(seconds: float) -> void:
	for i in ceili(seconds / DT):
		_tick()


## Follows the arrow's own route until close, then the straight line.
func _walk_to(goal: Vector3, sweep: bool, bound: Valley.Mill = null) -> void:
	var stuck := 0.0
	var side := 0.0
	var until := clock + 120.0
	v._suction = sweep
	v._keys[KEY_W] = true
	while clock < until:
		if v.carrying < 0 and bound and v._nearest() != bound:
			break
		var flat := Vector2(goal.x - v.player_pos.x, goal.z - v.player_pos.z)
		if flat.length() < 0.7:
			break
		var aim := goal
		if flat.length() > 9.0 or v._waypoint(v._nearest()).distance_to(goal) > 14.0:
			aim = v._waypoint(v._nearest())
			if v.hud.destination in ["Smiling Sun Trunk", "Core Pedestal"]:
				aim = goal
		var to := aim - v.player_pos
		if Vector2(to.x, to.z).length() < 0.6:
			aim = goal
			to = aim - v.player_pos
		var want := atan2(-to.x, -to.z) + side
		v._yaw = rotate_toward(v._yaw, want, 5.0 * DT)
		v._pitch = -0.42 if sweep else -0.08
		if v.hud.destination == "station" and v._at_station():
			_tap(KEY_E)
			_wait(REACT)
			while v._unloading():
				_tick()
			sales += 1
			v._suction = sweep
			v._keys[KEY_W] = true
		var before := v.player_pos
		_tick()
		if before.distance_to(v.player_pos) < 0.03:
			stuck += DT
			if stuck > 0.25:
				side = 1.15 if side <= 0.0 else -1.15
				stuck = 0.0
				until = minf(until, clock + 40.0)
		elif side != 0.0 and randf() < 0.03:
			side = 0.0
	v._suction = false
	v._keys.clear()
	if clock >= until:
		log.append("LOST at %s for %s" % [v.player_pos, goal])


## Clears the piles beside the avenue until that much paper is in.
func _gather(pieces: int) -> void:
	while v.collected_confetti < pieces and clock < 600.0:
		var near: Array[Vector3] = v.banks.crests(v.player_pos, v.player_pos, 60.0, 1)
		if near.is_empty():
			break
		var pile := near[0]
		var to := pile - v.player_pos
		v._yaw = rotate_toward(v._yaw, atan2(-to.x, -to.z), 4.0 * DT)
		v._pitch = clampf(atan2(pile.y - v.EYE, maxf(0.5, Vector2(to.x, to.z).length())), -1.2, 0.3)
		v._keys[KEY_W] = Vector2(to.x, to.z).length() > 3.0
		v._suction = true
		_tick()
	v._suction = false
	v._keys.clear()
	log.append("gathered %d in %.0f s" % [v.collected_confetti, clock])


func _lock(_site: Valley.Mill) -> void:
	var hand := Hand.new()
	var down := false
	_wait(0.9) # Reads the prompt and the dial.
	while v._dial >= 0 and clock < 900.0:
		var want := hand.wants(v._lock, DT)
		if want != down:
			_key(KEY_E, want)
			down = want
		_tick()
	_key(KEY_E, false)


func _key(code: Key, on: bool) -> void:
	var key := InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = on
	v._input(key)
