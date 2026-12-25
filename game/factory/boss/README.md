# THE PROPRIETOR: final boss

A third-person Souls-like fight against The Proprietor. Nick the Cleaner carries Curtain Call in his right hand; an over-the-shoulder camera frames him lower-left with the 12 m boss and the floor hazards. Blender 5.3 exports the boss, cranes, industrial ruins and hazard meshes into `assets/` via `scripts/blender/proprietor.py`, his legs, elbows, sword and the far mountains via `scripts/blender/polish_boss.py`, and Nick (`assets/cleaner_avatar.glb`) via `scripts/blender/cleaner_avatar.py`. The game animates them and generates the floor, sky, effects, HUD and audio cues at runtime.

## Files

| File | Role |
| --- | --- |
| `boss_scene.gd` / `boss_scene.tscn` | Arena controller: state machine, third-person camera and lock-on, Nick's Souls moveset, boss glide and combo AI, damage, menus, signals |
| `cleaner_rig.gd` | Nick the Cleaner: mounts `cleaner_avatar.glb` (primitive fallback on the same pivots), seats Curtain Call on `WeaponMount`, animates locomotion, the eight-way dodge roll, the jump and every action pose (including the four-beat reload), live hose, tank glow and splash |
| `boss_arena.gd` | Wet cobblestone plaza, compass inlay, ruins, chimneys, clockwheel, peaks, storm sky, eclipse, lightning, collision |
| `proprietor_rig.gd` | The 12 m articulated Proprietor of the valley citadel |
| `proprietor_duelist.gd` | The 5.5 m Proprietor you fight: legs that plant each step, two-bone arms, the minute-hand sword, and the keyed `MOVES` table (tell, hit, chain, end, damage, poses) |
| `boss_projectiles.gd` | Attack director: carries him through a move and sweeps his real blade through the air it crosses; the spells (cranes, tidal, gust), jumpable ground waves, and the player confetti |
| `boss_hud.gd` | Medallion, health/stamina/tonic bars, boss bar with golden poise meter, caption lane, riposte prompt, lock reticle with hit-marker X and CLEARED flash, reserve pill, magazine and control tray, banners, menus |
| `boss_audio.gd` | Cue bank on `World`, score on `Music`, Cleaner / Narrator commentary on `Voice` with per-speaker gains |
| `boss_ending.gd` | After the last blow: the paper rain, the fallen mask in its heap of paper, and the way the last picture looks |
| `boss_book.gd` | The Proprietor's page in the campaign save: losses and the best win, read safely, and the words for the Crown's plaque |
| `boss_score.gd` | Offline stereo score with eight-bar arrangements at 144 and 160 BPM |
| `boss_meshes.gd` | Shared mesh and material builders |

## Host API

```gdscript
const BossScene = preload("res://game/factory/boss/boss_scene.gd")
var boss := BossScene.new()          # or preload("res://game/factory/boss/boss_scene.tscn").instantiate()
boss.configure(confetti_ammo, low_graphics, reduced_motion)   # ammo <= 0 means 1,000,000,000
boss.set_effects_volume(0.8)         # One level for all boss audio
# Alternatively, boss.set_audio_settings(0.8, 0.6, 0.9) for effects, music and speech,
# or boss.set_audio_preferences(volume, cleaner_gain, narrator_gain, subtitles_enabled)
boss.boss_defeated.connect(_on_win)  # summary: Dictionary
boss.exit_to_lobby.connect(_on_quit)
add_child(boss)
```

The scene emits exactly one of these signals, then stops simulating. The host should free it.

- `boss_defeated(summary)` fires when the player leaves the victory screen. It also fires if the player wins, picks Fight Again, and later quits.
- `exit_to_lobby()` fires when the player quits from pause or defeat without ever winning.

The summary contains `victory`, `time_seconds`, `attempts`, `deaths`, `victories`, `flasks_used`, `damage_taken`, `damage_dealt`, `bursts`, `finales`, `ripostes`, `dodges`, `staggers`, `confetti_start`, `confetti_spent`, `reserve_remaining`, `player_hp`, `boss_hp_ratio`, `tries` (losses before this win, plus one), `half` (begun at the second half) and `second_try` (the bought second try was used).

Set these before `add_child()`; all are optional:

- `losses`: how often Nick was swept away before. From three on, the defeat and pause menus also offer "Start at the second half". `fight_lost()` fires at every loss; the host counts it in `journey.proprietor`.
- `help`: what the Works sold, `boss_help` in the campaign's kit: `{"tonic": bool, "second_try": bool}`. Both come back with every new attempt, as they were paid for once. The tonic is one more in the bottle, also after the refill. A second try puts Nick back on his feet once per fight with 50 HP.
- `crown_waits`: the win card announces the Crown.

`victory_reached(summary)` fires at the last blow, so the host can save the win before the ending plays. A win from the second half counts, and the card and the Crown's plaque say so. A whole win replaces it, whatever its time.

The scene provides its own `WorldEnvironment`, `DirectionalLight3D` and current `Camera3D`. It captures the mouse during play and releases it in menus and in `_exit_tree`. Do not keep another `WorldEnvironment` active while it runs.

## Test hooks

- `get_state()` returns `boss_hp`, `boss_max_hp`, `phase`, `player_hp`, `player_max_hp`, `stamina`, `magazine`, `reserve_ammo`, `state`, `dodging` (the whole 0.46 s roll including end-lag), `rolling` (travel only), `dodge_kind` (always `roll` while dodging), `jump_height`, `airborne`, `jumps`, `vaults` (ground waves jumped clean), `reload_beat` (0–4), `invulnerable`, `hit_stun`, `flasks`, `attack`, `attack_stage`, `staggered`, `poise`, `open`, `riposte_ready`, `riposting`, `combo`, `sprinting`, `locked_on`, `position`, `facing`, `boss_position`, `camera_distance`, `menu` and others.
- `apply_test_damage_boss(amount)` uses the normal damage path, including the phase-one floor at 1500 HP. The boss only takes damage in the `fight` state (never during the intro, transition or after he shatters).
- `apply_test_damage_player(amount)` respects dodge i-frames but ignores the post-hit grace period.
- `press_action(name)` accepts `light` (alias `burst`), `heavy` (alias `finale`), `riposte`, `reload`, `dodge`, `jump`, `flask`, `lock` or `pause`. Keyboard and mouse input use the same path. Use `riposte` within 16 m of the kneeling Proprietor.
- `menu_action(name)` accepts `resume`, `restart`, `retry`, `fight_again`, `half`, `lobby` or `continue`.
- `step(delta)` advances the whole fight. Call `set_process(false)` to step it manually.
- Also available: `ai_enabled`, `force_attack(kind, options)`, `skip_intro()`, `set_test_move(Vector2, sprint)`, `cleaner()`, `camera()`, `curtain_call()`, `hud()`, and `Hud.hint_text()`.

Curtain Call is driven from `step()` (its own `_process` is disabled) and lives under Nick's `WeaponMount`, not under the camera. Pausing freezes its animation, markers, music, effects and dialogue.

## Controls and sound

WASD moves relative to the camera. **Space jumps**: a 1.09 m, 0.56 s arc with full air control, available from idle, running, strafing, sprinting, firing and a roll's end-lag (a press mid-roll or mid-stun is buffered for 0.2 s). It costs up to 8 stamina but never needs any. **Shift** tapped is a Souls dodge roll in any of eight directions; held, it carries into a sprint (18 stamina/s). Ctrl and Alt also roll. Locked on, Nick keeps facing the boss and turns his body into the roll; back rolls tumble backwards. Hold LMB to fire Curtain Call every 0.20 s. Held fire waits through the intro and wing reveal until hits can land. Hold RMB to aim, press Q for Rift Tear and R to reload. Press E to riposte when prompted and F to drink a Sun Tonic when hurt. Tab or middle mouse toggles lock-on. The fight starts locked, from the entrance on. The boss plate says "Locked on" in teal, or shows the key and "Lock on" in amber; with the camera free and him out of the picture, an arrow at the edge points to his side. C cycles the six GIGA ULTRAS and X fires the selected attack when charged.

Read his body: the wind-up of each move names it, and strings share their first blows. Roll into a cut as it falls (about a quarter of a second fits), or step out of its reach. During the fight the screen gives no answers away; the defeat card does (`boss_advice.gd`): the last blow, its sign, its answer, the slip that let it land, and the blow that landed most. `boss_lessons.gd` plays every advised answer against the real blow. Ground waves (Tidal Rush, and in phase two his overhead and leap) stand at most 0.6 m tall: jump them at 0.45 m or higher, or roll through.

The arena plays these cues through `boss_audio.gd`: `blast`, `rift`, `hit_confirm`, `crit`, `boss_hit`, `jump`, `roll`, `reload_latch`, `reload_eject`, `reload_slam`, `reload_rack`, `flask`, `hurt`, `lock`, `click`, `stagger`, `riposte`, `roar`, `slam`, `sweep`, `gust`, `crane` and `tidal`.

The score looks for `boss_phase1.ogg` and `boss_phase2.ogg` under `res://assets/audio/room_music/`. Each missing phase uses `boss.ogg` or its own synthesized loop.

The recording script is `LINES` in `boss_audio.gd`. Captions name the speakers `Narrator` and `Cleaner`. Put the Narrator's takes in `res://assets/audio/narrator/` and the Cleaner's in `res://assets/audio/night_shift/`. Both use `boss_intro.mp3`, `boss_hit.mp3`, `boss_phase2.mp3`, `boss_danger.mp3` and `boss_victory.mp3`. Each caption stays up through playback. Missing takes use a reading timer. Captions sit bottom-centre just above the boss bar and are hidden when subtitles are off.

## Warnings and the mix

A warning stands over everything: while one starts, everything the weapon makes (shots, swings, hits, the reload) dips by 9 dB for 180 ms; the warning itself is not louder (`boss_audio.gd`). `verify/focused/boss_mix.gd` records the warnings and what covers them on separate buses, and `scripts/audio/boss_mix_report.py` prints the levels.

## Balance

| Quantity | Value |
| --- | --- |
| Boss HP | 2800; phase two at 1500 after a 2 s invulnerable transition. The stand-in of `verify/focused/boss_pace.gd` wins in 4 to 5½ minutes; a newcomer who learns only from the defeat card (`--learn`) and arrives with 20 shots wins at his second to fourth try |
| Paper | What the Works gave: 20 to 200 shots (`fight_paper`; an old save has the full supply). A lost try adds 30, up to 200 (`Book.after_loss`), saved with the losses. A whole fight uses 50 to 80. The blade, ripostes and Ultras need none |
| Player HP | 100; 0.22 s hit grace, 0.40 s hit-stun; overhead, leap and dash knock him down for 1.15 s |
| Sun Tonics | 5, healing +45 each; all refilled when his wings open |
| Stamina | 100, regenerating at 36/s after 0.5 s (0.85 s from empty); actions may borrow down to -12, shown in red; sprint drains 18/s |
| Dodge roll | 22 stamina, 0.44 s travel + 0.16 s end-lag, about 3.4 m, 0.30 s i-frames. A blow rolled through is settled: its tail cannot catch him again (not the spin, which comes round). `boss_window.gd` checks that every blow has one whole window |
| Jump | 10 stamina; 7.8 m/s take-off, 28 m/s² gravity: 1.09 m, 0.56 s; clears ground waves above 0.45 m |
| Light Blast | 1 ticket (500,000 confetti), 7 stamina, a 0.20 s rhythm; 5 damage (7 core), falling to 30 % between 9 and 17 m |
| Rift Tear | 4 tickets (2,000,000 confetti), 30 stamina, releases 0.52 s after the press; 30 damage (40 core), with the same falloff |
| Riposte | Within 3.6 m and 110 degrees of his front: both square up in 0.26 s and the blade is aimed at his works |
| Poise | 100, refilling after 9 s without a hit; breaking it kneels him for 3.4 s (×1.2 damage) |
| Riposte | LMB or E within 3.6 m of a kneeling Proprietor; a stab and a tear for 210 |
| Openings | Whatever a move leaves him in (`open`): 0.6 to 1.5 s of recovery, no bonus damage |
| Tickets | 18 loaded and 18 spare. The sword wins them back: +1 a light hit, +3 a heavy one, +8 a riposte |
| Ultra | A full charge, 25 stamina and a 1.05 s cast (off at 0.62 s). A blow breaks the cast and leaves the charge. At least 30 s between two |
| Magazine | 18 tickets, loaded only from the spare ones; four-beat reload (latch 0.05 s, eject 0.28 s, slam 0.62 s refills, rack 0.88 s): 1.15 s manual, 0.80 s when empty (same beats, scaled) |

The sight line from Nick's bell resolves one hit per release. Every shot is charged to the reserve; the magazine can never hold more tickets than the reserve still covers, so an empty reserve cannot be reloaded. Each retry starts with the paper of the last one plus the thirty shots it brought, and resets the statistics.
