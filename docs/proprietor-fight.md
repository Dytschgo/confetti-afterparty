# The Proprietor’s last chime

Nick can finish the fight with Curtain Call and an empty belt. Bringing an upgraded belt, a stock of paper and the Works supplies gives him a shorter fight and more chances to recover. The Proprietor always starts a full fight at **2,800 HP**. His health, damage, aim and decision weights never depend on Nick’s purchases.

## Reading the clock

The two hands above the core meet as the swing begins. The dial turns ivory when the Proprietor plants his feet. A line on the cobblestones shows which way he committed. Moving out of that line can make him miss. Only the moving weapon and arm can hit Nick during a cut.

| Cue | What to do |
| --- | --- |
| One gold tick | Wait for the hands to meet. Step away from the point or roll through the sweep. Use his recovery to attack, drink or reload. |
| Two gold ticks | He might return for a second strike. Keep enough stamina for a second roll, or move behind him. He gives up the follow-up if the first hit lands, you leave his lane or you reach the rim. |
| Violet diamond and two bells | The Last Chime is a held overhead. Wait through the bells, roll sideways as the hands meet and watch the floor before going back in. |
| Violet blade and shrinking circle | Jump when the outward ring approaches your boots. The longer, early version only appears after two missed lunges against a retreating player. |
| Folded cranes above the mask | Shoot or slash the birds, or dodge the volley. Each bird flies straight once thrown. |
| Two waves of paper | Walk through the gaps or jump each crest. The second set of gaps shifts. |
| Full gold stagger bar and exposed core | Get in front and use a close attack or the riposte key. The bar fills as you damage his poise and drains during the 3.4-second opening. |

The [defeat card](../game/factory/boss/boss_advice.gd) names the last hit and its counter. It can point out a premature roll, an unsafe drink, an empty stamina bar or another attack that kept landing. A loss grants up to 30 more shots for the next try. After three losses, the optional second-half start remains available.

## How pressure changes

| Remaining health | What changes | Minimum windup | Rest after the animation |
| --- | --- | --- | --- |
| Above 65% | Single attacks. He can pursue and reposition. No reactions or predictive aim. | 0.95 s | 0.80–1.02 s |
| 65% down to 30% | Occasional reactions, one possible follow-up and room to bait a miss. | 0.84 s | 0.63–0.86 s |
| 30% or less | More movement, a hotter mask and the Last Chime at most once per 20 s. | 0.78 s | 0.52–0.76 s |

The windup figures are minimums. Each move keeps its authored striking speed. A heavy attack or completed pair adds 0.30 s of rest. A hit adds another 0.24 s. Nick has 0.90 s of protection after a hit. Crossing either pressure threshold leaves the current animation alone. The existing wing reveal at 1,500 HP is a separate, protected intermission and refills Sun Tonics.

The [director](../game/factory/boss/proprietor_director.gd) sees positions, travel and actions that have already started. It gets one chance on a visible drink, reload, charge, third quick swing, fourth rapid shot or second retreating roll. A response requires range, sight, a free action and room to move. The chance is 18% in the duel and 22% in the finale. A pending answer takes 0.40–0.70 s and can be baited by breaking sight or leaving range. Starting a response triggers a shared 6–10 s cooldown. He must make an ordinary attack before reacting again. His sidestep gives him no invulnerability.

After at least 0.42 s of steady visible travel, an eligible leap, thrust or charge has a 25% chance to lead by up to 1.1 m. He samples the lead once. His body can still turn at its normal rate until he plants. Reversing direction or stepping past him defeats the guess. He cannot combine a reaction and a lead.

A long retreat can trigger a slower violet leap before the wings open. It requires two missed leaps or thrusts, a visible retreat of over 1.1 s, a gap of at least 7 m and space away from the wall. The ground warns for 0.66 s after a miss. A direct hit or a successful roll through the blade spends the strike. This version has its own 14 s cooldown. The 21 m limit on the boss’s feet leaves an outer lane of 4.2 m for Nick.

## Build and test notes

[Campaign builds](../game/campaign/boss_build.gd) supply three active and two passive slots. A vacant belt stays vacant. A full meter still needs a safe cast and at least 30 s between releases. The fight uses 68% of the Ultra’s authored damage with the earned tier and signature, and gains charge 12% faster than the previous tuning. Chrono Singularity slows the Proprietor’s feet, blade, cues and hazards together while Nick, his shots and his controls keep their speed.

The [pace test](../verify/focused/boss_pace.gd) uses real game movement, contact, stamina, shots, ripostes, belt validation and skill effects. It advances the encounter at 60 simulation steps per second. A driver can see the attack clock and attempts a roll near release, with a delay and timing error. It knows how to use a tonic and jump a wave. These are scripted outcomes, not a forecast of human win rates.

- **Under-equipped** brings Find, an empty belt and 24 shots.
- **Partial** brings tier 3 active skills, first-rank passives and 80 shots.
- **Full** brings tier 6 active skills, rank 3 passives, 180 shots, an extra tonic and the Works second try.
- **Expert** brings the same skill ranks and ammunition as Full, skips the two aids and uses more heavy attacks.

Equipped drivers take Solar Guillotine, Chrono Singularity and Phantom Express, select Solar Guillotine and use Overdrive and Supernova. The [build tests](../verify/focused/boss_build.gd) exercise the individual Ultras. The [passive tests](../verify/focused/skill_passives.gd) check all six passive triggers. The standard driver waits 0.40 s and misses 18% of dodge attempts. The slower driver waits 0.62 s and misses 28%. The expert waits 0.20 s and misses 5%. Timing errors can still cause a hit after a dodge attempt. On a retry the driver halves its error against the last and most frequent threats, takes the paper award and starts from the beginning.

### Results from 27 December 2026

Each row started with the same 80 seeds. The driver stopped on victory or after three attempts, for 560 starts and 653 fights. Wins are cumulative. Time is the median duration of **winning** first attempts. Hits is the median across **all** first attempts, including losses.

| Timing | Equipment | First win on try 1 | Won by try 2 | Won by try 3 | Time in seconds | Hits |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Slower | Under-equipped | 20 | 67 | 79 | 177 | 20 |
| Slower | Partial | 66 | 79 | 80 | 140.5 | 15 |
| Slower | Full | 78 | 79 | 80 | 135.5 | 14 |
| Standard | Under-equipped | 78 | 80 | 80 | 159.5 | 11 |
| Standard | Partial | 80 | 80 | 80 | 119.5 | 8 |
| Standard | Full | 80 | 80 | 80 | 110.5 | 7 |
| Expert | Full without the two aids | 80 | 80 | 80 | 92 | 3 |

The slower driver saw the biggest benefit from equipping a partial belt. One slower, under-equipped run still lost on its third attempt. Each retry uses a different attack seed, starts at full boss health and awards up to 30 more shots, capped at 200. The driver also practices the last and most common attacks that hit it. Those changes all contribute to the retry results.

The decision test offered 1,000 visible tonic uses per band. He responded to 0 in the opening, 182 in the duel and 207 in the finale. He led 245 of 1,000 eligible steady movements. A separate test at 30, 60 and 120 simulation steps per second checked the delayed floor ring and the jump that clears it. These drivers already know the controls and can read the attack clock. A first-time human player still needs to spot the cues, distinguish the two bells and learn when to heal.

### Playing through the encounter

The [input harness](../scripts/play_boss.py) also completed a first attempt with the partial build. The victory screen reported 1 minute 21 seconds, four Sun Tonics and two ripostes. The player used Chrono Singularity before the wing reveal, then Phantom Express for the finishing blow. The harness sends keyboard and mouse events at 60 steps per second and pauses between commands. This checks that the controls work together. It does not measure a person's reaction speed.

The first stagger teaches where to stand. Once Nick is in reach, the prompt offers primary attack or, while aiming, the dedicated riposte key. In the input run the aimed riposte connected twice for 250 damage in total and left the magazine at ten rounds. The prompt disappeared after the first successful riposte. The core ring still marks later openings.

### Loading measurements

On a GeForce RTX 5070 Ti at 1920 × 1080 with Vulkan, the first frame after revealing a full campaign belt took 43.3 ms before the HUD and loading changes. Three subsequent runs measured 11.5, 12.4 and 11.8 ms. The reveal call itself took 4.0–5.0 ms, measured separately. At 1280 × 720 on Low, an empty belt took 12.5 ms for the first frame. These are individual samples on one machine. The full belt took 1.88–2.07 seconds of preparation under the portrait, including individual Ultra setup frames up to 212 ms. The portrait can still stutter while those effects are built.

The loading test checks that all five icons are ready, the assembled model has its limbs, rehearsed effects are hidden, the score follows the entrance cue and playbacks are released. It also leaves during assembly to check cleanup.

### Reproduce the checks

Run from the repository root in PowerShell after the project has been imported.

```powershell
./scripts/verify-focused.ps1 -SkipImport -Case boss-decisions,boss-fairness,boss-entry,boss-build,skill-passives,proprietor-motion
python scripts/check_all.py --only boss_melee,boss_lessons,boss_window,boss_second_half,factory_boss --jobs 2 --limit 240
. ./scripts/common.ps1
$godot = Get-GameTool
& $godot --headless --audio-driver Dummy --path . --script res://verify/focused/boss_pace.gd -- --profile=casual --first=0 --fights=80 --attempts=3
```

Replace `casual` with `under`, `average`, `full`, `casual_under`, `casual_full` or `expert`. Each `PROFILE` line is one attempt in JSON. Compare wins per starting seed, counting each seed once. For a different belt, add e.g. `--passives=magnet,time_warp`.

Use [the decision tests](../verify/focused/boss_decisions.gd) for pressure bands, reactions, held swings, sidesteps, movement and time effects. [Fairness](../verify/focused/boss_fairness.gd) checks contact, dodges, stagger and armor. F8 shows the collision overlay. The [scene reference](../game/factory/boss/README.md) lists controls, sound buses, shot costs and the integration API.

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

Each `out_*.json` reports the active director’s `attempt_seed`. A restart adds 10000 to the seed for the next attempt. This applies only to the harness. On the same game and Godot build, compare combat snapshots and timed events. Omit `--headless` to regenerate requested screenshots and contact sheets. The [replay test](../verify/focused/boss_replay.gd) checks the 4.00 s thrust with seed 0, the leap with seed 4 and the next attempt after a restart.
