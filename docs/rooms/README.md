# Room plans: from 7.1 to 9

Decided by Dylan on 24 December 2026. Background and scores: [the review](../game-review-2026-12-24.md).
Each place has one owner. The coordinator merges, re-measures and re-scores after each round. The work goes on until the overall score is 9.

## What is decided

- The eleven halls together last about **45 minutes**. The six late halls (Neon, Foundry, Orbital, Tidal, Express, Aurora) each last **4 to 5 minutes** and get new confetti part way through.
- Skills are weaker. They rest 60 to 90 seconds at first and never less than **30**. Do not work around this in a room.
- Prices are spread so that every hall offers new upgrades. Skills unlock one after another from After Hours to Neon.
- The last 1% of a floor flies to the vacuum while the button is held. No room should make the player hunt for scraps.
- Do not bring back the prestige system. The two voices do not talk over each other. The Proprietor fight keeps its soulslike handling.

## Rules for every owner

1. **Your files.** Work in the files your plan names. In shared files (`grand_tour.gd`, `main.gd`, `journey.gd`, `field.gd`, `view.gd`, `room_props.gd`, `venue_*.gd`, `tour_*.gd`) make only small changes that apply to your room alone. Leave `ui/` to the interface owner, `upgrade_trials.gd`, `skill_registry.gd` and `bag_ladder.gd` to the coordinator, and `director.gd`, `recipe.gd`, `show.gd` in `deliveries/` unchanged. If you need a shared change, make the smallest one, put it in its own commit and name it in your report.
2. **Saves.** Every old save opens and every piece of confetti is counted once. The total of a hall never changes. You may move solids and reshape piles: an older save spreads its pieces over the new layout by itself (`field.gd`, `_adopt`). Keep the size of the floor grid. After any such change run `check_all.py --only old_saves,layout_change`. Never read or write the real save in `%APPDATA%/Confetti Afterparty`. Every test gets its own new `--save-dir`.
   Deliveries name the goal and point the arrow: give your show `goal() -> String` and `waypoint() -> Vector2` (see `express_show.gd`).
3. **Fit.** No solid stands in confetti the player must reach, none blocks a door, station or game. Nothing clips, floats or cuts through a sign. Text fits its board. Look at close-ups from three sides before you call a thing finished.
4. **Look.** Keep the art direction of the room: art deco, brass, real materials. New models come from Blender 5.3 headless with the script kept in `scripts/blender/`, never from primitive boxes left in view.
5. **Speed.** No hall gets slower: 95% of frames at or below the number in the review at 3440×1440. No new hitch above 100 ms. Free what you create.
6. **Sound.** Reuse the recorded sounds in the game. Do not synthesise new ones in code. If one is really missing, describe it in the report.
7. **Words.** A goal line says one action and what it gives, in at most about 45 characters. One goal at a time. A hint goes away once used.
   Never write a fixed key letter: `game/controls.gd` gives the player's own key or controller button. `verify/focused/goals.gd` checks every goal line.
8. **Comfort.** Reduced motion and Low graphics keep working. Nothing flashes more than three times a second.

## How to check

- Godot: `%LOCALAPPDATA%/ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe`. First copy `.godot` from the main checkout, then run `--headless --path . --import` once and `git checkout default_bus_layout.tres` afterwards.
- The whole game: `python scripts/check_all.py --part 1/20` and so on, `--only name,name` for some. It also runs one test correctly, with the options it needs. New tests are found by themselves.
- One focused test: `--headless --audio-driver Dummy --path . --script res://verify/focused/<name>.gd -- --save-dir=<new empty path>`. Run at most **three** at once: other owners share this computer.
- Pictures and frame times only through `python scripts/gpu_run.py --seconds 60 -- ...` (add `--exclusive` for frame times). `verify/focused/room_audit.gd` measures one room, `room_gallery.gd` takes its views. Both take `--room=`. Two windows run at once on the whole computer, so expect to wait. Never start Godot with a window in any other way.
- `deliveries.gd` and `deliveries_live.gd` must pass for the late halls.
- No test may fail. If one does, it is new.
- Start only files that begin with `extends SceneTree`. `fixture.gd` is a helper: running it opens an error window on Dylan's screen.
- Every command should finish in about a minute. Split long ones.

- Before your report, merge `overnight/one-game` into your branch and test again. A hall now opens in small steps behind a moving card: no step of yours may take longer than 100 ms. After adding models or sounds run `python scripts/room_assets.py`.

## Room numbers

Lobby 0, After Hours 1, Sunrise 2, Winter 3, Ocean 4, Neon 5, Orbital 6, Aurora 7, Foundry 8, Tidal 9, Express 10. Order of play: 0 1 2 3 4 5 8 6 9 10 7, then the Works, then the Proprietor. In the Grand Tour `stage` is the room number minus 2.

## Report

Commit in your own checkout, do not merge or push. Report in plain words: what a player now sees, hears and does that is new, minutes in the hall before and after with how you worked it out, frame time before and after, tests with numbers, before and after pictures (absolute paths), shared files touched, and what is still short of 9. Score your place honestly on the 20 measures of the review with one line of evidence for each score. A 9 needs proof.
