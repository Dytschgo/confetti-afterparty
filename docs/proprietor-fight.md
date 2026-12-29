# The Proprietor’s last chime

Nick can finish the fight with Curtain Call and an empty belt. Bringing an upgraded belt, a stock of paper and the Works supplies gives him a shorter fight and more chances to recover. The Proprietor always starts a full fight at **9,000 HP**. His health, damage, aim and decision weights never depend on Nick’s purchases.

## Reading the clock

The two hands above the core meet as the swing begins. The dial turns ivory when the Proprietor plants his feet. A line on the cobblestones shows which way he committed. Moving out of that line can make him miss. The moving blade, forearm, glove and boot have separate contact tests. Passing a shoulder before the plant can force a miss. A late dodge can pass through the edge.

| Cue | What to do |
| --- | --- |
| One gold tick | Wait for the hands to meet. Step away from the point or roll through the sweep. Use his recovery to attack, drink or reload. |
| Two gold ticks | A follow-up is possible. Save stamina and pass his shoulder. A landed hit, a lost target or the rim stops an ordinary string. A held windup can outlast an early roll. |
| Violet diamond and two bells | The Last Chime is a held overhead. Wait through the bells, roll sideways as the hands meet and watch the floor before going back in. |
| Three rose diamonds | The Thirteenth Hour. Roll under the banking wing, read the return, then move across the planted plunge and jump the expanding ring. He can turn through a blind escape on the middle cut. |
| Violet blade and shrinking circle | Jump when the outward ring approaches your boots. The early wake requires a retreat and two missed pursuits. |
| Folded cranes above the mask | Shoot or slash the birds, or dodge the volley. Each bird flies straight once thrown. |
| Two waves of paper | Walk through the gaps or jump each crest. The second set of gaps shifts. |
| Full gold stagger bar and exposed core | Get in front and use a close attack or the riposte key. The bar fills as you damage his poise and drains during the 3.4-second opening. |

The [defeat card](../game/factory/boss/boss_advice.gd) names the last hit and its counter. It can point out a premature roll, an unsafe drink, an empty stamina bar or another attack that kept landing. A loss grants up to 30 more shots for the next try. After three losses, the optional second-half start remains available.

## Reading the new attacks

The Proprietor has 22 physical moves and three ranged patterns. The nine original physical moves are the cleave, backhand, overhead, thrust, spin, leap, claw, retreat and dash. The [additional moves](../game/factory/boss/proprietor_forms.gd) use those same damage families. Each row gives one response tested with the moving hitbox.

| Attack | What to watch for | One answer |
| --- | --- | --- |
| Quick cut | Wrist turns at the hip. He wants to catch another swing. | Roll in and watch for a return. |
| Short stab | Guard tucks into the ribs in close quarters. | Roll right as the elbow straightens. |
| Rising cut | The point drops to the paving under the guard. | Roll in as it rises. |
| Brass heel | He leans back and lifts a knee. | Roll back before the kick extends. |
| Iron grip | The glove opens over Nick for a grab that pulls him close. | Roll back as the fingers close. Breaking the glove takes this move away. |
| Guard counter | The sword crosses his chest as he steps aside. Blade contact can deflect one light attack. | Hold your swing and roll in after the step. A heavy can pass his guard. |
| False Hour | Starts like an overhead. The glove lets go and the edge turns flat. | Wait for the turn and roll into the horizontal cut. |
| Broken Step | The front foot checks a false lunge. | Wait for the second step and roll right. |
| Stop-thrust | The point springs up when Nick exposes himself to drink or charge. | Roll right before it levels. Drink during recovery. |
| Reverse sweep | He coils the opposite way to catch a repeated sideways escape. | Roll out and stay clear of the returning edge. |
| Running point | He brushes the stones with his glove before rushing a retreat. | Break left after the point plants. |
| Wing cut | With wings open he banks below one shoulder to reach a moving target. | Roll beneath the wing and watch for the next draw. |
| Bell drop | He hangs above a downward point before diving. | Roll left, jump the violet ring and strike on the way down. |

## How pressure changes

A full fight begins at 9,000. Above 4,500 HP he fights on foot. At or below 4,500 the second phase begins. Every point of the triggering strike carries through, including both parts of a riposte and a released Ultra's outstanding hits. The two-second reveal waits for a riposte to finish. It clears hostile hazards and refills Nick’s Sun Tonics. The boss never heals. A killing blow ends the encounter immediately.

| Remaining health | Shortest ordinary draw | Base rest after recovery | Base reaction chance |
| --- | ---: | ---: | ---: |
| Above 65% | 0.40 s | 0.15–0.34 s | 44% |
| Above 30% through 65% | 0.37 s | 0.11–0.28 s | 53% |
| At or below 30% | 0.34 s | 0.08–0.23 s | 61% |

These are separate from the move's active and recovery frames. The reactive stop-thrust can draw in 0.34 s. Committed attacks and strings of three or more add 0.30 s of rest. A landed hit adds 0.23 s and a miss with Nick behind adds 0.35 s. A successful hit grants Nick 0.90 s of protection. At low health the held Last Chime overhead has a 20 s cooldown.

The [director](../game/factory/boss/proprietor_director.gd) uses distance, footwork, angle, past hits and misses, cooldowns, limb condition and [visible habits](../game/factory/boss/proprietor_memory.gd). A draw can become a step out and a fast return before the feet plant. A planted thrust cannot turn to chase you. The edge clears before he chooses whether to continue, hesitate, back away or stop. Reaching safety can still break a planned follow-up. He can chain up to three physical moves on foot and four with wings.

A drink, reload, charge, third quick swing, fourth rapid shot or repeated roll gets one chance at a counter. Reactions require sight, space and a free action within 0.38 s. They take 0.20–0.38 s to start. Wings add eight percentage points and drinking adds twelve, capped at 84%. He must wait 2.6–5.3 s and make an ordinary decision before reacting again. The guard can catch a light swing only where the two blades meet. Sidestepping conveys no invulnerability.

Dodge habits fade and reversing direction weakens the previous guess. After the opening pressure band, at least 0.42 s of steady travel gives an eligible pursuit a 25% chance to lead by up to 1.1 m. Changing course can bait a miss. He cannot combine this lead with a reactive attack.

The Thirteenth Hour can appear from four seconds into the winged fight with a 30 s cooldown. His return depends on your escape. He can sweep behind himself but a blind plunge keeps its original heading. Breaking poise can interrupt the sequence. Surviving it buys the extended recovery of the Bell Drop.

## Attempt records

Set `BossScene.maximum_health` before adding the scene or change the default `BOSS_MAX_HP` in [boss_scene.gd](../game/factory/boss/boss_scene.gd). The threshold, second-half start and health display all follow it. Changing the budget during an attempt has no effect.

Read `attempt_stats()` live or listen for `attempt_finished(stats)`. The scene retains snapshots in `attempt_reports` and prints one `PROPRIETOR_ATTEMPT` JSON line per completed, lost, abandoned or restarted fight. Use a dedicated Godot `--log-file` for a playtest session. Saving the campaign does not write these records to the player profile.

- `time_seconds` includes hit-stop, normal downtime and the wing reveal. Pauses, intro and results are excluded. `phase_1_seconds` and `phase_2_seconds` divide that clock at half HP. `transition_seconds` is part of phase two.
- `damage_dealt` omits overkill. `effective_dps` uses the full attempt clock. `successful_attacks` counts a multi-hit Ultra or a two-part riposte once. `ultra_casts` counts releases. `staggers` and `ripostes` are separate.
- `punish_opportunities` counts distinct open recoveries and staggers. `successful_punishes` counts openings converted by a hit. `average_punish_interval` averages seconds between first hits in consecutive converted openings and remains null until two are converted.
- `boss_hp_remaining` is recorded on every attempt. `boss_hp_at_death` is populated on defeat. A purchased second try continues the same clock. A fresh attempt resets the counters and preserves prior reports.

## Build and test notes

[Campaign builds](../game/campaign/boss_build.gd) supply three active and two passive slots. A vacant belt stays vacant. A full meter still needs a safe cast and at least 30 s between releases. The fight uses 68% of the Ultra’s authored damage with the earned tier and signature, and gains charge 12% faster than the previous tuning. Chrono Singularity slows the Proprietor’s feet, blade, cues and hazards together while Nick, his shots and his controls keep their speed.

The [pace test](../verify/focused/boss_pace.gd) uses real game movement, contact, stamina, shots, ripostes, belt validation and skill effects. It advances the encounter at 60 simulation steps per second. A driver can see the attack clock and attempts a roll near release, with a delay and timing error. It knows how to use a tonic and jump a wave. These are scripted outcomes, not a forecast of human win rates.

- **Under-equipped** brings Find, an empty belt and 24 shots.
- **Partial** brings tier 3 active skills, first-rank passives and 80 shots.
- **Full** brings tier 6 active skills, rank 3 passives, 180 shots, an extra tonic and the Works second try.
- **Expert** brings the same skill ranks and ammunition as Full, skips the two aids and uses more heavy attacks.

Equipped drivers take Solar Guillotine, Chrono Singularity and Phantom Express, select Solar Guillotine and use Overdrive and Supernova. The [build tests](../verify/focused/boss_build.gd) exercise the individual Ultras. The [passive tests](../verify/focused/skill_passives.gd) check all six passive triggers. The standard driver waits 0.40 s and misses 18% of dodge attempts. The slower driver waits 0.62 s and misses 28%. The expert waits 0.20 s and misses 5%. Timing errors can still cause a hit after a dodge attempt. On a retry the driver halves its error against the last and most frequent threats, takes the paper award and starts from the beginning.

### Measured pacing on 29 December 2026

With Godot 4.6.3 the expert driver won each of seeds 0–11 on the first attempt. The median was **5 minutes 8 seconds** and **29.22 effective DPS**. All twelve finished in 297–345 seconds. Each saw three to five complete signature sequences. The median interval between converted openings was 3.92 seconds. The target is 240–360 seconds at 25–37.5 DPS. Human timing and build choices still need playtesting.

The [input harness](../scripts/play_boss.py) exercises real keyboard and mouse events. The first stagger teaches where to stand. Once Nick is in reach, the prompt offers primary attack or, while aiming, the dedicated riposte key. The core ring still marks later openings.

### Earlier loading measurements

On a GeForce RTX 5070 Ti at 1920 × 1080 with Vulkan, the first frame after revealing a full campaign belt took 43.3 ms before the HUD and loading changes. Three subsequent runs measured 11.5, 12.4 and 11.8 ms. The reveal call itself took 4.0–5.0 ms, measured separately. At 1280 × 720 on Low, an empty belt took 12.5 ms for the first frame. These are individual samples on one machine. The full belt took 1.88–2.07 seconds of preparation under the portrait, including individual Ultra setup frames up to 212 ms. The portrait can still stutter while those effects are built.

The loading test checks that all five icons are ready, the assembled model has its limbs, rehearsed effects are hidden, the score follows the entrance cue and playbacks are released. It also leaves during assembly to check cleanup.

### Reproduce the checks

Run from the repository root in PowerShell after the project has been imported.

```powershell
./scripts/verify-focused.ps1 -SkipImport -Case boss-decisions,boss-fairness,boss-entry,boss-build,skill-passives,proprietor-motion
python -B scripts/check_all.py --only boss_melee,boss_lessons,boss_window,boss_second_half,factory_boss --jobs 2 --no-retry
. ./scripts/common.ps1
$godot = Get-GameTool
python -B scripts/check_budget.py -- $godot --headless --audio-driver Dummy --path . --script res://verify/focused/boss_pace.gd -- --profile=expert --first=0 --fights=12 --attempts=1
```

Replace `expert` with `under`, `average`, `full`, `casual_under`, `casual_full` or `casual`. Each `PROFILE` line is one attempt in JSON. Compare wins per starting seed, counting each seed once. For a different belt, add e.g. `--passives=magnet,time_warp`.

The headless [decision tests](../verify/focused/boss_decisions.gd) and the release suite's `boss_tactics` run one equipped reference duel on seed 0. They check a win in four to six minutes across both phases, the signature and the attempt statistics. The full decision tests also check pressure bands, reactions, held swings, sidesteps, movement and time effects. [Fairness](../verify/focused/boss_fairness.gd) checks contact, dodges, stagger and armor. F8 shows the collision overlay. The [scene reference](../game/factory/boss/README.md) lists controls, sound buses, shot costs and the integration API.

### Recording and replaying inputs

Start the [input harness](../scripts/play_boss.py) in a fresh directory. Choose `under`, `average` or `full` for the campaign loadout, or omit the profile to practice. Omit `--seed` for a fresh random seed. Explicit seeds range from 0 to 4294967295.

```powershell
python scripts/play_boss.py start evidence/fight --profile=average --seed=0
```

Send commands from a second terminal. After quitting, replay into a different directory.

```powershell
python scripts/play_boss.py do evidence/fight "wait 3.35; hold rmb; wait 0.15; tap lmb; wait 0.3; release rmb" --shot
python scripts/play_boss.py do evidence/fight "hold rmb; tap lmb; wait 0.18; tap lmb; wait 0.18; tap lmb; wait 0.12; release rmb"
python scripts/play_boss.py quit evidence/fight
python scripts/play_boss.py replay evidence/fight evidence/repeat --headless
python scripts/play_boss.py replay evidence/fight evidence/control --headless --seed=4
python scripts/check_all.py --only boss_replay --jobs 1 --no-retry
```

Keep `session.json` with the numbered `in_*.json` files. Replay reads the recorded profile and seed unless you override them. For older inputs without that file, supply both options to establish a repeatable run. The original random decisions cannot be recovered from those inputs alone.

Each `out_*.json` reports the active director’s `attempt_seed`. A restart adds 10000 to the seed for the next attempt. This applies only to the harness. On the same game and Godot build, compare combat snapshots and timed events. Omit `--headless` to regenerate requested screenshots and contact sheets. The [replay test](../verify/focused/boss_replay.gd) checks the 4.00 s leap with seed 0, the running point with seed 4 and the next attempt after a restart.
