# The Proprietor

Nick the Cleaner faces the 5.5 m clockwork host in the wet cobblestone plaza. Curtain Call folds between a blade and a gun. The minute hand, glove and wings signal what is coming. Read the [encounter guide](../../../docs/proprietor-fight.md) for the three pressure bands, the campaign build tests and the tuning controls.

Blender exports the boss, cranes, industrial ruins and hazards via `scripts/blender/proprietor.py`, his legs, elbows, sword and the far mountains via `scripts/blender/polish_boss.py`, and Nick via `scripts/blender/cleaner_avatar.py`. Godot animates the rigs and draws the plaza, sky, warnings, effects and HUD.

## Files

| File | Role |
| --- | --- |
| `boss_scene.gd` / `boss_scene.tscn` | Encounter state, campaign loadout, camera and lock, Nick's moves, damage, menus and signals |
| `proprietor_director.gd` | Positioning, weighted openers, live follow-ups, feints, signature and recovery windows |
| `proprietor_memory.gd` | Delayed recognition of visible actions, fading habits and dodge direction |
| `proprietor_forms.gd` | Authored poses, contact frames and footwork for the 13 additional moves |
| `boss_attempt.gd` | Phase clocks, landed attacks, casts and conversions of punish opportunities |
| `cleaner_rig.gd` | Nick the Cleaner: mounts `cleaner_avatar.glb` (primitive fallback on the same pivots), seats Curtain Call on `WeaponMount`, animates locomotion, the eight-way dodge roll, the jump and every action pose (including the four-beat reload), live hose, tank glow and splash |
| `boss_arena.gd` | Wet cobblestone plaza, compass inlay, ruins, chimneys, clockwheel, peaks, storm sky, eclipse, lightning, collision |
| `proprietor_rig.gd` | The 12 m articulated Proprietor of the valley citadel |
| `proprietor_duelist.gd` | The 5.5 m Proprietor you fight: legs that plant each step, two-bone arms, the minute-hand sword, and the keyed `MOVES` table (tell, hit, chain, end, damage, poses) |
| `boss_projectiles.gd` | Attack playback, planted aim, swept contact, clock markings, cranes, waves, gusts and player confetti |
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
boss.maximum_health = 9000.0        # Optional. The threshold follows at 50%.
boss.configure(confetti_ammo, low_graphics, reduced_motion)   # ammo <= 0 means 1,000,000,000
boss.set_effects_volume(0.8)         # One level for all boss audio
# Alternatively, boss.set_audio_settings(0.8, 0.6, 0.9) for effects, music and speech,
# or boss.set_audio_preferences(volume, cleaner_gain, narrator_gain, subtitles_enabled)
boss.boss_defeated.connect(_on_win)  # summary: Dictionary
boss.exit_to_lobby.connect(_on_quit)
boss.attempt_finished.connect(_on_attempt)
add_child(boss)
```

The scene emits one of these two exit signals, then stops simulating. The host should free it.

- `boss_defeated(summary)` fires when the player leaves the victory screen. It also fires if the player wins, picks Fight Again, and later quits.
- `exit_to_lobby()` fires when the player quits from pause or defeat without ever winning.

`attempt_finished(stats)` reports each played attempt once on a win, loss, restart or exit. A purchased second try continues the same attempt. Read `attempt_stats()` for the live values or `attempt_reports` for finished attempts in this scene. The log prints each result as a single `PROPRIETOR_ATTEMPT` JSON record. The [encounter guide](../../../docs/proprietor-fight.md#attempt-records) defines the measurements.

For a campaign entrance, set `staged = true` before adding the scene. Keep the Works portrait or loading card opaque while calling `prepare_next()` once per frame until `prepared()`. Call `start_encounter()` on uncover. The reader loads resources while the arena and duelist assemble. The HUD rehearses below the portrait and each equipped cast gets its own render pass. Leaving during setup joins the reader and frees the temporary meshes. No score, input or fight timer starts during these frames.

The summary contains `victory`, `time_seconds`, `attempts`, `deaths`, `victories`, `flasks_used`, `damage_taken`, `damage_dealt`, `bursts`, `finales`, `ripostes`, `dodges`, `staggers`, `confetti_start`, `confetti_spent`, `reserve_remaining`, `player_hp`, `boss_hp_ratio`, `tries` (losses before this win, plus one), `half` (begun at the second half) and `second_try` (the bought second try was used).

Set these before `add_child()`; all are optional:

- `losses`: how often Nick was swept away before. From three on, the defeat and pause menus also offer "Start at the second half". `fight_lost()` fires at every loss; the host counts it in `journey.proprietor`.
- `help`: what the Works sold, `boss_help` in the campaign's kit: `{"tonic": bool, "second_try": bool}`. Both come back with every new attempt, as they were paid for once. The tonic is one more in the bottle, also after the refill. A second try puts Nick back on his feet once per fight with 50 HP.
- `crown_waits`: the win card announces the Crown.

`victory_reached(summary)` fires at the last blow, so the host can save the win before the ending plays. A win from the second half counts, and the card and the Crown's plaque say so. A whole win replaces it, whatever its time.

The scene provides its own `WorldEnvironment`, `DirectionalLight3D` and current `Camera3D`. It captures the mouse during play and releases it in menus and in `_exit_tree`. Do not keep another `WorldEnvironment` active while it runs.

## Test hooks

- `get_state()` exposes health, equipment, camera, poise, movement, attack and menu state. `phase` changes at half HP even during a riposte. `pressure` reports opening (0), duel (1) or last chime (2), and `follow_up` indicates a queued strike.
- `apply_test_damage_boss(amount)` carries the entire hit through half HP, stopping at zero. `apply_test_damage_player(amount)` respects dodge invincibility but bypasses post-hit grace.
- `press_action(name)` accepts `light` for the current weapon, `strong` for a heavy swing, `burst` for a shot, `heavy` or `finale` for Rift Tear, plus `switch`, `ultra`, `riposte`, `reload`, `dodge`, `jump`, `flask`, `lock` and `pause`. The keyboard and mouse call the same action handlers.
- `menu_action(name)` accepts `resume`, `restart`, `retry`, `fight_again`, `half`, `lobby` or `continue`.
- `step(delta)` advances the whole fight. Call `set_process(false)` to step it manually.
- Also available: `ai_enabled`, `force_attack(kind, options)`, `skip_intro()`, `set_test_move(Vector2, sprint)`, `cleaner()`, `camera()`, `curtain_call()`, `hud()`, and `Hud.hint_text()`.

Curtain Call is driven from `step()` (its own `_process` is disabled) and lives under Nick's `WeaponMount`, not under the camera. Pausing freezes its animation, markers, music, effects and dialogue.

## Controls and sound

WASD moves relative to the camera. Tap Shift, Ctrl or Alt with a direction to roll. With no direction Nick backsteps. Hold Shift to sprint. Space jumps and clears a paper wave if the boots are at least 0.45 m above the floor. The game buffers a jump for 0.2 s.

V switches Curtain Call. Use LMB to swing the blade or shoot the gun. Hold RMB to aim, Q for Rift Tear and R to reload. E or a close strike can riposte a kneeling Proprietor. F drinks a Sun Tonic. C cycles equipped Ultras and X spends a full charge. Tab or middle mouse toggles the lock. With the camera free, an edge arrow points towards an offscreen boss. F8 toggles the collision and timing overlay.

The gold arcs above the core meet when the weapon starts moving. Two marks signal a possible continuation. A violet diamond and two bells signal a longer overhead. Three rose diamonds warn of the Thirteenth Hour. Read each cut separately and jump the ring after the drop. The wounds on the defeat card include a cue and an answer from `boss_advice.gd`. The tests in `boss_lessons.gd` try those answers against the real attacks.

## Warnings and the mix

`boss_audio.gd` sends attack cues to World, the score to Music and dialogue to Voice. The speaker folders are `narrator`, `night_shift` and `proprietor`. The script uses `LINES` and `combat_dialogue.json`. Missing takes can still show timed subtitles. The two bells reuse the hotel's station bell at different pitches.

The weapon mix dips by 9 dB during the onset of a warning. `verify/focused/boss_mix.gd` records the warnings and other effects on separate buses, including the final overhead during sustained fire. Run `python scripts/audio/boss_mix_report.py DIR` on its output.

## Balance

| Quantity | Value |
| --- | --- |
| Boss HP | 9,000 by default. Crossing 4,500 starts phase two. The two-second wing reveal preserves damage from the crossing hit, riposte and released Ultra. |
| Pressure | Branches of up to three attacks, rising pressure at 65%, aerial and four-strike branches at half HP and final clock strikes at 30%. |
| Paper | The Works supplies 20 to 200 shots. A loss adds 30 up to 200. The blade, ripostes and Ultras consume no paper. |
| Player HP | 100 with 0.90 s hit grace and 0.40 s hit stun. Overhead, leap and dash knock Nick down for 1.15 s with protection while down. |
| Sun Tonics | Five, plus one with the Works upgrade. Each heals 45. The wing reveal refills them. |
| Stamina | 100, regenerating at 36/s after 0.5 s. Debt can reach −8. Sprint drains 18/s. |
| Directional roll | 20 stamina, 0.44 s travel, 0.16 s recovery, 3.57 m, 0.40 s invincibility and 0.15 s input buffer. |
| Neutral backstep | 12 stamina, 0.30 s travel, 0.46 s total, 0.18 s invincibility. |
| Jump | Up to 10 stamina. The 7.8 m/s takeoff and 28 m/s² gravity give 1.09 m of height. |
| Light Blast | 1 ticket, 7 stamina and 5 damage (7 at the core) before distance falloff. |
| Rift Tear | 4 tickets, 30 stamina and 30 damage (40 at the core) before falloff. Releases after 0.52 s. |
| Poise | 100. Recovers 3 points/s after 5 s without stagger damage. A break gives 3.4 s at ×1.2 ordinary damage, then 1.6 s of resistance. |
| Riposte | Within 3.2 m and 1.3 radians either side of the front. Nick aligns for 0.26 s, then the stab and tear deal 210 base damage together. |
| Tickets | 18 loaded and 18 spare. A light hit returns 1, a heavy hit 3 and a riposte 8. Manual reload takes 1.15 s, empty reload 0.80 s. |
| Ultra | 25 stamina, full meter, 1.05 s cast, release at 0.62 s. An interruption before release preserves charge. The minimum interval is 30 s. The fight uses 68% of the ability's hit values before its power and signature modifiers. |

Each shot consumes its paper on release. The magazine can only reload shots covered by the reserve. A retry restores the starting paper plus any award for the loss, resets combat statistics and reads the selected loadout again.
