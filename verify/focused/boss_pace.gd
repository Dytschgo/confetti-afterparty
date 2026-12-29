extends SceneTree
## How long the Proprietor fight lasts and how often it is won, played by a
## stand-in for a good player: he misses some rolls, needs a moment to see an
## opening, lets about half of them pass (`greed`), and uses the Ultras. Simulated time, no window:
##   <godot> --headless --audio-driver Dummy --path . --script res://verify/focused/boss_pace.gd --
##     --kit=bare|partial|master|full [--first=0] [--fights=4] [--miss=0.08] [--late=0.35] [--greed=0.5] [--half] [--learn] [--shots=0]
## Bare has no skills. Partial and master compare the same three Ultras
## without assists. Full also buys the tonic and the extra life.
## --shots is the paper he brings; 0 is the full supply of an old save. He fires it from afar.
## --learn plays one newcomer per fight, attempt after attempt until he wins (at
## most eight). After a defeat he halves his mistakes against the two blows its
## card names, and only those. He never takes the start at the second half.
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
const Attacks = preload("res://game/factory/boss/boss_projectiles.gd")
const Melee = preload("res://game/factory/boss/boss_melee.gd")
const Rig = preload("res://game/factory/boss/proprietor_duelist.gd")
const Book = preload("res://game/factory/boss/boss_book.gd")
const Belt = preload("res://game/campaign/ability_belt.gd")
const ACTIVE_SLOTS := ["solar_guillotine", "chrono_singularity", "phantom_express"]
const PASSIVE_SLOTS := ["overdrive", "supernova"]
const DT := 1.0 / 60.0
const LIMIT := 600.0
## Matched drivers for progression, plus a slower first timer and a veteran.
## Delay measures seconds from seeing an opening to spending it. The
## dodge aims at the release cue, with a recognition delay and timing error.
## --profile=under|average|full|casual|expert [--fights=5] [--attempts=3]
## --profile=casual_under|casual_full keeps the slower timing and changes gear.
## --passives=overdrive,supernova selects a different pair to test.
## The original --kit and --learn modes still exercise classic belts.
const STANDARD := {"miss":0.18, "late":0.40, "greed":0.72}
const NEWCOMER := {"miss":0.28, "late":0.62, "greed":0.62}
const VETERAN := {"miss":0.05, "late":0.20, "greed":0.94}
const PROFILES := {
	"under":        {"kit":"bare",    "shots":24,  "driver":STANDARD},
	"average":      {"kit":"partial", "shots":80,  "driver":STANDARD},
	"full":         {"kit":"full",    "shots":180, "driver":STANDARD},
	"casual_under": {"kit":"bare",    "shots":24,  "driver":NEWCOMER},
	"casual":       {"kit":"partial", "shots":80,  "driver":NEWCOMER},
	"casual_full":  {"kit":"full",    "shots":180, "driver":NEWCOMER},
	"expert":       {"kit":"master",  "shots":180, "driver":VETERAN},
}


func _arg(id: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + id + "="):
			return a.trim_prefix("--" + id + "=")
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var kit := _arg("kit", "bare")
	var first := int(_arg("first", "0"))
	var profile := _arg("profile","")
	if not profile.is_empty():
		if not PROFILES.has(profile):
			printerr("Unknown profile ", profile)
			quit(1)
			return
		var passives := Array(_arg("passives", ",".join(PASSIVE_SLOTS)).split(","))
		if make_belt("full", passives) == null:
			printerr("Invalid passive loadout ", passives)
			quit(1)
			return
		for i in int(_arg("fights", "5")):
			_profile(profile, first+i, int(_arg("attempts","1")), passives)
		quit()
		return
	if "--learn" in OS.get_cmdline_user_args():
		for i in int(_arg("fights", "1")):
			_learn(kit, first + i)
		quit()
		return
	for i in int(_arg("fights", "4")):
		print("PACE ", JSON.stringify(fight(self, kit, first + i, float(_arg("miss", "0.08")), float(_arg("late", "0.35")), float(_arg("greed", "0.5")), "--half" in OS.get_cmdline_user_args(), {}, int(_arg("shots", "0")))))
	quit()


func _profile(label: String, seed_value: int, attempts: int, passives: Array) -> void:
	var p: Dictionary = PROFILES[label]
	var driver: Dictionary = p.driver
	var shots: int = p.shots
	var known := {}
	for n in attempts:
		var report := fight(self, p.kit, seed_value + n * 10000, driver.miss, driver.late,
				driver.greed, false, known, shots, label, passives)
		report.merge({"profile":label,"seed":seed_value,"attempt":n+1,"shots":shots})
		print("PROFILE ",JSON.stringify(report))
		if report.won:
			return
		# Practice only the two threats identified on the loss card.
		var most: StringName = report.last
		for kind in report.hits:
			if report.hits[kind] > report.hits.get(most,0):
				most = kind
		for kind: StringName in ([most] if most == report.last else [most,report.last]):
			known[kind] = float(known.get(kind,1.0))*0.5
		shots = Book.after_loss(shots*Book.SHOT)/Book.SHOT


func _learn(kit: String, seed_value: int) -> void:
	var known := {}
	var total := 0
	var paper := int(_arg("shots", "0")) * BossScene.TICKET_PIECES
	for attempt in 8:
		var got := fight(self, kit, seed_value * 100 + attempt, float(_arg("miss", "0.2")), float(_arg("late", "0.45")), float(_arg("greed", "0.5")), false, known, paper / BossScene.TICKET_PIECES)
		var had := paper / BossScene.TICKET_PIECES
		paper = Book.after_loss(paper)
		total += int(got.time)
		var most: StringName = got.last
		for id: StringName in got.hits:
			if int(got.hits[id]) > int(got.hits.get(most, 0)):
				most = id
		for id: StringName in ([got.last] if most == got.last else [got.last, most]):
			known[id] = float(known.get(id, 1.0)) * 0.5
		print("LEARN ", JSON.stringify({"player": seed_value, "shots": had, "fired": got.fired, "attempt": attempt + 1, "won": got.won, "time": got.time, "boss": got.boss, "last": got.last, "most": most, "total": total}))
		if got.won:
			return


static func make_belt(kit: String, passives := PASSIVE_SLOTS) -> Belt:
	var belt := Belt.new()
	var ranks := {"find":1}
	if kit == "bare":
		return belt if belt.set_build(ranks, ["","",""], ["",""]) else null
	for id in Belt.Ring.ACTIVES:
		ranks[id] = 3 if kit == "partial" else 6
	if kit != "partial":
		for id in Belt.Ring.PASSIVES:
			ranks[id] = 3
	return belt if belt.set_build(ranks, ACTIVE_SLOTS, passives) else null


static func fight(tree: SceneTree, kit: String, seed_value: int, miss: float, late: float, greed: float, half := false, known := {}, shots := 0, profile := "", passives := PASSIVE_SLOTS) -> Dictionary:
	var b := BossScene.new()
	b.configure(shots * BossScene.TICKET_PIECES, true, true)
	b.set_effects_volume(0.0)
	var belt := make_belt(kit, passives) if profile else Belt.new()
	assert(belt != null, "Invalid boss fixture")
	belt.collection = true
	if not profile and kit in ["partial", "master", "full"]:
		for id in ACTIVE_SLOTS:
			belt.set_skill_level(id, 3 if kit == "partial" else 6)
			belt.training[id] = 1 if kit == "partial" else 2
	b.bring_belt(belt)
	if kit == "full":
		b.help = {"tonic": true, "second_try": true}
	tree.root.add_child(b)
	b.set_process(false)
	if half:
		b.losses = 3
		b.menu_action(&"half")
	b.skip_intro()
	b._rng.seed = seed_value
	b._director.rng.seed = seed_value
	b._attacks._rng.seed = seed_value + 1000
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + 7000
	var clock := 0.0
	var answered := false
	var delay := 0.0
	var seen := 0.0
	var takes := true
	var casts: Array[float] = []
	var was_cast := false
	var half_at := 0.0
	var hurt := {}
	var hp := 100.0
	var read := 0.0
	var attack_seen: StringName = &""
	var attacks := {}
	var bands := [0, 0, 0]
	var replies := 0
	var answers_until := 0.0
	var pairs := 0
	var chimes := 0
	var leads := 0
	var signature_beats := [0, 0, 0]
	var longest_combo := 0
	var cancelled_draws := 0
	var was_winding := false
	var cast_at: Array[int] = []
	var passive_uses := {}
	var dodge_again := 0.0
	var jump_again := 0.0
	while clock < LIMIT and b._state in [BossScene.FIGHT, BossScene.TRANSITION]:
		var before := b._loadout.cooldowns.duplicate() if profile else {}
		b.step(DT)
		for id in b._loadout.cooldowns:
			if not before.has(id):
				passive_uses[id] = int(passive_uses.get(id, 0)) + 1
		clock += DT
		if b._phase == 2 and half_at == 0.0:
			half_at = clock
		if b._player_hp < hp:
			var source := str(b._last_blow.get("source", b.attacks().attack))
			hurt[source] = int(hurt.get(source, 0)) + 1
		hp = b._player_hp
		if b._ultras.active and not was_cast:
			casts.append(clock)
			cast_at.append(roundi(b._boss_hp))
		was_cast = b._ultras.active
		var a := b.attacks()
		if was_winding and not a.is_busy() and b._time < b._director.sidestep_until:
			cancelled_draws += 1
		was_winding = a.stage == &"telegraph"
		if b._director.notice_after > answers_until:
			replies += 1
			answers_until = b._director.notice_after
		var gap := b._riposte_distance()
		b.set_test_move(Vector2.ZERO)
		if a.attack != attack_seen:
			attack_seen = a.attack
			if not attack_seen.is_empty():
				attacks[attack_seen] = attacks.get(attack_seen,0)+1
				longest_combo = maxi(longest_combo, b._director.depth)
				if a.signature_beat > 0:
					signature_beats[a.signature_beat-1] += 1
				if profile:
					bands[b._director.band] += 1
					pairs += int(b._director.second_beat)
					chimes += int(a._chime)
					leads += int(not a.aim_offset.is_zero_approx())
					# Slower players notice the preparation later and mistime
					# the release more often. The roll is still a normal input.
					read = clock + maxf(0.0,rng.randfn(late,0.07))
					var timing := float(known.get(attack_seen,1.0))
					delay = clampf(rng.randfn(0.02 + 0.33*(late-0.2),late*0.24)*timing,-0.24,0.45)
					if profile == "expert" and a.attack in [&"kick", &"needle", &"flick"]:
						delay -= 0.11 if a.attack == &"kick" else 0.05
			answered = false
		var wave_ahead := false
		for w: Dictionary in a._shockwaves + a._waves:
			var d: float = b._player.position.distance_to(w.center) - float(w.r)
			if profile == "expert" and not w.hit and not w.cleared and d > -0.4 and d < 6.4:
				wave_ahead = true
			if not w.hit and not w.cleared and w.get("wait",0.0) < 0.17 and d > -0.2 and d < 4.3 and b._hop <= 0.0 and clock>=jump_again:
				if profile:
					jump_again = clock+0.45
					if rng.randf()<miss*float(known.get(&"shockwave",1.0)):
						continue
				b.press_action(&"jump")
		for c: Dictionary in a._cranes:
			if int(c.mode) == Attacks.FLYING and b._dodge_total <= 0.0 and (c.pos as Vector3).distance_to(b._player.position) < 2.6 and clock>=dodge_again:
				if profile:
					dodge_again = clock+0.40
				if rng.randf() > miss * float(known.get(&"crane", 1.0)):
					b.set_test_move(Vector2(1, 0))
					b.press_action(&"dodge")
		if a.attack == &"" or a.stage == &"recover":
			if answered:
				takes = rng.randf() < greed
			answered = false
			if not profile:
				delay = clampf(rng.randfn(0.08, 0.07), -0.15, 0.3)
		elif a.is_move() and not answered and clock>=read and a.rig.move_clock() > float(Rig.MOVES[a.attack].tell) + delay:
			answered = true
			if rng.randf() > miss * float(known.get(a.attack, 1.0)) and gap < 8.0:
				var back := a.attack in [&"spin", &"reap", &"kick", &"snatch"]
				b.set_test_move(Vector2.DOWN if back else Vector2(0.5, -0.8))
				b.press_action(&"dodge")
				b.set_test_move(Vector2.ZERO)
		# An opening is only used once it has been seen.
		seen = seen + DT if a.stage in [&"", &"recover"] else 0.0
		var safe := seen > late and takes and not a._chained
		b._ads = seen > late and gap > 4.6 and b._stagger <= 0.0 and b._stamina > 50.0 and (b._loadable() > 0 or b._reloading)
		if profile == "expert" and safe and b._hop > 0.46 and gap < 3.7 and not b._melee.busy() and not b._gun_form:
			b.press_action(&"light")
		elif wave_ahead:
			continue
		elif profile=="expert" and safe and b._stamina>65.0 and gap>4.6 and b._magazine>=4:
			b.press_action(&"heavy")
		elif b._ads:
			b.press_action(&"burst")
		elif b._stagger > 0.0 and gap < 3.6:
			b.press_action(&"light")
		elif b._mid_move():
			if b._melee.can_chain() and b._stamina > 40.0 and gap < 3.4 and safe and b._melee.move != Melee.BACKSLASH:
				b.press_action(&"light")
		elif b._player_hp < 50.0 and b._flasks > 0 and (gap > 4.0 or (a.stage == &"recover" and not a._chained)):
			b.press_action(&"flask")
		elif b._ultra_charge >= 100.0 and a.stage in [&"", &"recover"] and not a._chained and b._stamina > 40.0:
			b.press_action(&"ultra")
		elif not takes and gap < 4.6:
			# Not this time: out of reach, breathing.
			b.set_test_move(Vector2(0.5, 0.9))
		elif gap > (2.7 if takes else 6.0):
			b.set_test_move(Vector2(0, -1))
		elif safe and b._stamina > 40.0:
			b.press_action(&"strong" if profile=="expert" and b._stamina>68 and a.open() else &"light")
	var rests: Array = []
	for i in range(1, casts.size()):
		rests.append(roundi(casts[i] - casts[i - 1]))
	var out := {"kit": kit, "won": b._state == BossScene.VICTORY, "time": roundi(clock), "half_at": roundi(half_at), "boss": roundi(b._boss_hp),
		"tonics_left": b._flasks, "taken": roundi(b._damage_taken), "second_try": b._second_try_used, "ripostes": b._ripostes,
		"casts": casts.size(), "rests": rests, "swings": b._swings, "fired": b._bursts, "hurt": hurt, "last": b._last_blow.get("source", &""), "hits": b._hits}
	if profile:
		out.merge(b.attempt_stats())
		out.merge({"signature_beats":signature_beats, "signature_chains":signature_beats[2],
				"longest_combo":longest_combo, "cancelled_draws":cancelled_draws})
		out.merge({"attacks":attacks,"dodged":b._dodges,"tonics":b._flasks_used,"heavies":b._finales,"staggers":b._staggers})
		out.merge({"casts_at":cast_at, "ultra_damage":roundi(b._ultra_damage), "bands":bands,
				"replies":replies, "pairs":pairs, "chimes":chimes, "leads":leads,
				"passives":b._loadout.passives, "triggered":passive_uses})
	b.free()
	return out
