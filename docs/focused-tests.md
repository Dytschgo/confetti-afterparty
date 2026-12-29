# Focused tests

## Everyday edits

Run from the [project root after setup](../README.md#run-and-test-from-source-on-windows). Pick a group for a small edit or run the [smart full test](#smart-full-test) for a campaign check. Add `--list` to preview a selection without launching Godot. Use `--import` on a fresh checkout or after asset changes.

```powershell
python -B scripts/check.py --list
python -B scripts/check.py quick
python -B scripts/check.py settings
python -B scripts/check.py settings-load
python -B scripts/check.py shop controls
python -B scripts/check.py changed --list
python -B scripts/check.py changed --base HEAD~3
python -B scripts/check_all.py --only options --no-retry
```

- **Settings** runs `options` and `campaign_menus`. Use `settings-load` for defaults, loading or recovery. It adds all three `damaged_settings` parts. Use `saves` for profile storage, migration and recovery.
- **Feature groups** can be combined. Try `rooms` for interrupted loads, `boss` for combat, or `audio` for sound. Both `sp` and `cash` run the paired economy checks and build the report. Use `--logs` with a new folder to keep it.
- **Passives** `python -B scripts/check.py passives` checks all six triggers, HUD names and sounds during cleaning and combat. The Works check runs in `beta_journey`.
- **Shutdown** checks an early close during Foundry loading, the live mix, speech across rooms and audio cleanup at the Works entrance. For `room_audio.gd`, `changed` runs `shutdown` plus `music`. For `quit_loading.gd` alone it runs only `quit_loading_8_100`.
- **Changed** picks a small set of checks for files you edited. It reports unmapped paths and exits 2 if nothing matches. Pick a group or an exact `--only` case for gaps. The broader PowerShell `-Changed` below can select every focused case.
- **Smoke** samples menus, cleaning, sales, shopping, saves, activities, combat and music.
- **Quick** combines smoke with both strict economy checks and their report. It needs no campaign walk. Overlapping groups run each case once.

Both `changed` and `full` look at staged, unstaged and untracked files, including both sides of renames. Add `--base REV` to include commits since the merge base with `REV`. All `check.py` commands run without automatic retries.

## Smart full test

```powershell
python -B scripts/check.py full --list
python -B scripts/check.py full --logs evidence/full-01
python -B scripts/check.py full --base HEAD~3 --list
python -B scripts/check.py failed evidence/full-01/summary.json
```

`full` runs `check_all.py --full`. A clean checkout and a source archive without Git get the same baseline. Only a Git checkout accepts `--base`. Each run uses fresh outputs and isolated saves. Within a run, cases can reuse identical immutable geometry and private copies of the same starting save, but never test results. The runner never skips a test because it passed before.

- One `whole_game` walk starts a new game, visits all 11 rooms and 18 arcade cabinets, reaches the Works, wins and reloads the save. Separate checks play the games. The paired economy checks reconcile skill points and cash.
- The baseline checks old saves and damaged settings. Shorter Works and boss tests play out wins and losses, then check recovery when a save fails.
- The hotel, hall, Works and fight pause menus each get one Quit check. Some exit directly and others go through the title screen.
- Three room card tests cover closing the window, changing input and focus during loading, and quitting as the room opens. Each restarts the game to check the save.

Edits can only add checks. Depending on what changed, `full` adds the second walk without arcade visits (`whole_game_direct`) or more combinations of routes, Quit timings, save failures and combat scenarios. New, unclassified cases run by default. An unmapped code change selects every case.

Use `full --list` to see the changed paths and why each case runs or is deferred. For every variant regardless of edits, run `python -B scripts/check_all.py --all --no-retry`.

The clean baseline targets **under 10 minutes** on the reference PC. The timer covers planning, an optional `--import`, tests and the economy report. [Beta builds](releases.md) handle import, export and packaging outside that timer. `OVERRUN` is advisory. The runner finishes all selected cases and reports failures as usual.

Use `--logs` with a **new** folder to keep `coverage.json` (selection, reasons and elapsed time), `summary.json` (case results and warnings) and the case logs. When both economy checks pass, open `economy/report.html` in that folder. Use `failed` with the Python runner's `summary.json` to rerun just the failures. A clean summary launches nothing.

### CPU and workers

Outside Windows, `check.py` defaults to one worker for every command. On Windows, `full`, `--full` and beta builds default to **three workers**. For groups and `changed`, `check.py` uses up to three concurrent workers by default. `failed`, other Python checks and fresh `economy.py` captures default to one. The command, Godot and all children share one **15% CPU hard cap**. Use `--jobs N` to change concurrency and `--cpu-percent N` (1–100) to change the shared cap. Headless Godot uses Dummy audio and skips normal rendering. There is no GPU hard cap. Check rendered frames separately with the [optional Windows captures](#optional-windows-captures).

The [Windows job](https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-jobobject_cpu_rate_control_information) applies to one invocation. Existing host limits can reduce the available CPU further. If Windows cannot enforce the cap, the command stops before launching Godot. Other platforms limit worker count only. Help, listings and `economy.py --reuse` skip CPU setup. Run `python -B scripts/test_check_budget.py` to check job inheritance on Windows without starting Godot.

## Short gates and exhaustive checks

Run from the project root with Python 3.12 and the Godot 4.6.3 Windows console editor. Set `CONFETTI_GODOT` if the editor is outside the build tools folder. Use `--import` after a fresh checkout or asset changes. Each command below can run separately.

```powershell
python -B -m unittest discover -s scripts -p 'test*.py'
pwsh -NoProfile -File scripts/test-focused-selection.ps1
pwsh -NoProfile -File scripts/run_gates.ps1
python scripts/check_all.py --gates --list
python scripts/check_all.py --only journey,skill_cleaning,lobby_first_shift --no-retry
python scripts/check_all.py --only boss_melee --real-time --jobs 2 --no-retry
python scripts/check_all.py --part 1/40
python scripts/check_all.py --long --list
python scripts/check_all.py --all --list
python scripts/check_all.py --all --no-retry --import --logs evidence/exhaustive-01
```

- The first two commands run offline. Python checks the catalog, full test selection, runner, economy reports, train measurements, Windows package and beta rules. PowerShell tests changed-file selection. Neither starts Godot or publishes a release.
- `--gates` runs a fixed set of real-time checks without retries, including old saves and the prepared model cache. The PowerShell wrapper imports first and accepts `-Godot`, `-Project`, `-Jobs`, `-CpuPercent` and `-SkipImport`. Its Python catalog lives in [check_cases.py](../scripts/check_cases.py).
- Without a selector, `check_all.py` runs ordinary cases. `--long` selects only `connected_tour`, `ember_route`, `wallet_cycles`, `whole_game` and `whole_game_direct`. `--all` selects both groups. `--only` accepts exact case names, including long cases. `--part N/M` splits work using known timings. Use `--full` on its own, without other selectors or partitions. Invalid or empty selections exit 2.
- Each case starts with fresh `APPDATA` and `LOCALAPPDATA`. Campaign fixtures receive a new absolute `--save-dir` that does not yet exist. A deliberate second start marked `THEN` shares only that case's save.
- Outside `--full` and `--gates`, `check_all.py` retries a failed case once in a fresh profile unless you pass `--no-retry`. Any first failure exits 1, even if the retry passes and the case is reported as `UNSTEADY`.
- Use a **new** directory for `--logs`. The runner keeps the combined console output in `<case>/log.txt`, the Godot log in `<case>/log.godot.log` and the results in `summary.json`. Retries go under `again/`. Without `--logs`, the runner removes the temporary directory only if every case passed without ObjectDB warnings. A case must exit successfully, have the expected final summary and log no failures or engine errors.

The `boss_melee` alias runs all 119 checks in three separate processes. Both `--gates` and `--all` require all three. To isolate a failure, use `--only boss_melee_mechanics` (90 checks), `--only boss_melee_duels` (five careful and five careless fights, 17 checks) or `--only boss_melee_gunners` (six retreating gunners, 12 checks). Each process must report its own section and exact check count. Running [boss_melee.gd](../verify/focused/boss_melee.gd) directly without `--section` still runs the entire test in order.

Set `$env:CONFETTI_TEST_VERBOSE = '1'` in PowerShell before running the Python suite, short gate, named focused checks or release to pass `--verbose` to Godot test processes. Use `Remove-Item Env:CONFETTI_TEST_VERBOSE` to turn it off. In either mode, check the terminal and each case's `warnings` in `summary.json` for ObjectDB warnings. The Python runner points to both logs for the affected start. Look in the verbose console log for leaked instance IDs.

## Economy changes

After changing awards, prices, room order or unlocks, run `python -B scripts/economy.py` to refresh the [progression analysis](progression-economy.md) in `evidence/economy/`. Use `--reuse evidence/economy` for comparisons on the same inputs. If the inputs have changed, run again without `--reuse`.

The analysis measures fresh saves. It warns when a balance experiment departs from the expected targets and still rejects inconsistent receipts. It cannot establish whether existing profiles will reload or earn the same rewards. Check old saves and migrations separately before shipping a reward change. The Python regression suite, release and PowerShell checks keep the strict targets.

For a quick regression check, run either of the first two commands. The third selects the checks affected by your branch and working tree.

```powershell
python -B scripts/check_all.py --only economy_sp,economy_cash --no-retry --logs evidence/economy-check-01
pwsh -NoProfile -File scripts/verify-focused.ps1 -Case economy
pwsh -NoProfile -File scripts/verify-focused.ps1 -Changed
```

- `economy_sp` (`economy-sp` in PowerShell) checks skill point receipts and training costs along different routes. `economy_cash` (`economy-cash`) reconciles paper sales, foil, equipment purchases and the Luck and Tip Jar grid. Both are mandatory ordinary cases. The runners require the fixture summary and validate `save/economy_sp.json` or `save/economy_cash.json` in that case's fresh directory. Missing files, unsupported schemas or inconsistent totals fail the run.
- When both cases pass in the same Python run, the runner builds the report once from those receipts. Conflicting assumptions or a failed chart mark both cases as broken without restarting Godot. With `--logs`, open `<logs>/economy/report.html`. In the project, that directory gets a `.gdignore` so Godot skips its CSV files.
- `-Changed` selects both checks for shared campaign, arcade reward, foil, Works and analysis changes. Skill ring edits select the SP check. Equipment prices select the cash check. Delivery changes select `deliveries` and `deliveries-live`, with `neon-encore` covering spotlight pay.
- To check the opening in the actual scenes, run `pwsh -NoProfile -File scripts/verify-focused.ps1 -Case connected-route,connected-route-collection`. The two cases play from New Game to the Ballroom door at a fixed 60 FPS. Only the Collection case passes `--collection-06`. Each requires its own success line. The Python names are `connected_route` and `connected_route_collection`.
- For the full route without optional games or guest keys, run `python -B scripts/check_all.py --only whole_game_direct --no-retry`. This long case checks earned, spent and available SP through the Works, victory and a cold reload. The original `whole_game` walk still exercises the hall games.

## Named focused checks

`scripts/verify-focused.ps1` runs short checks from staged saves and small fixtures. `scripts/verify.ps1` runs the entire focused suite, stages a Windows export, and checks its packaged startup headlessly. Its `-Visual` mode adds the full exported route and screenshots.

For the campaign start, use `./scripts/verify-focused.ps1 -Case campaign-title,tour-entry,ui,foley`. This covers fresh and returning focus, a settings-only profile, the real hotel door, an interrupted silent crossing, held paper, two confirmed restarts, cancellation and earlier slot hashes. The menu test also covers the older split save paths.

## Silent automated runs (the default)

Each case is **headless**. It opens no window and uses Godot's dummy audio driver, so nothing plays. It does not touch the cursor or take focus. You can keep working while it runs.

```powershell
# Every case, one at a time
pwsh -NoProfile -File ./scripts/verify-focused.ps1

# Named cases or aliases
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case piles,fan
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case beta-migration,beta-journey,boss-replay,beta-ui
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case boss-melee -Jobs 2
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case audio

# Loadouts, Works saves and retries, finale awards and prompts at a fixed 60 FPS
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case pace-loadouts,works-reentry,works-reserve,finale-saves,one-instruction-rules

# Only the cases your branch and uncommitted work can affect
# (compared with main, master, origin/main or origin/master, whichever exists first)
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Changed
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Changed -Base HEAD~3

# List the cases
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -List
```

Windows PowerShell 5.1 (`powershell -ExecutionPolicy Bypass -File ...`) runs the same script. It finds Godot the same way as `verify.ps1`: `-Godot <console exe>`, `CONFETTI_GODOT`, the local build-tools folder, or `PATH`.

| Case | Covers | Typical time |
| --- | --- | --- |
| `first-prestige` | Walk the ballroom from a fresh save, sell four loads, buy eight upgrades and choose Turbine. Reload in Winter Garden. | 5 s |
| `garden-pass` | Check both arch guides, walk to the north stop, ride, preserve the bag, save the discovery, reload and prevent repeat charges. | 4 s |
| `ocean-route` | Earn two promotions, send a full bag at the port, buy Shockwave II and reload. | 10 s |
| `vortex-aim` | Verify sightline priority, fallback, unique scrap flights and release in both presets. | 2 s |
| `aurora-sound` | Check the charged pickup cue and reject duplicate or dry hits. | 60 s |
| `arena-chime` | Check 24th hit activation, mute, dialogue gain, repeat suppression and reload. | 2 s |
| `express-profile` | Verify exact pickup spans and 91,370 flight poses over 93 Low pulses. Headless CPU timings exclude GPU work. | 90 s |
| `ember-route` | Compare both earned Ember layouts with stationary and moving Night Key casts, 40M sales and Tidal transfers. | 240 s |
| `tidal-exit` | Check the Tidal Observatory sign and gate controls under the Foundry HUD. | 90 s |
| `seal-aim` | Compare first and third seal geometry, ink contrast against the paper palette and the shader's aim guard in Normal and Low. Headless checks do not measure rendered pixels. | 60 s |
| `bay-checks` | Exercise shutter collision, sealed rows, Q reach, partial restores, nozzle arcs and preset parity. | 120 s |
| `ember-motion` | Verify Bellows paths, increasing Flow and release. | 180 s |
| `tidal-motion` | Check trough and crest paths, per-piece identity and release. | 180 s |
| `late-drive` | Test late steering, Tidal brush upgrades and Piston boost consumption. | 180 s |
| `service-routes` | Walk the star labs, glass tunnels and train aisles, reload a half-cleaned site, claim each upgrade and return with the contract ledger unchanged. | 120 s |
| `piston-strike` | Check charged RMB, crank travel, rail light, pooled strike sound, pause, release, cooldown, misses, Shockwave and full bag on both presets. | 120 s |
| `harvest-route` | Earn the Orbital clock, clear the Pavilion, take the fifth prestige and reload Aurora. | 180 s |
| `harvest-motion` | Follow both Harvest arcs to the nozzle, switch modes and drain all flights in both presets. | 180 s |
| `aurora-motion` | Follow the Aurora streamers to the nozzle, switch modes and drain all flights in both presets. | 180 s |
| `harvest-drive` | Check right-button aim, idle cruise, braking, reversing, strafing and release. | 180 s |
| `aurora-drive` | Check charged radius, cooldown, right-button aim, idle cruise, braking, reversing, strafing and release. | 180 s |
| `vortex-route` | Earn three promotions, sell at Neon, fund Shockwave IV, then enter Orbital and reload. | 20 s |
| `arena-route` | Compare Crosswind on a four-second walk, fund Shockwave III with the fourth sale, earn the third promotion, and reopen 30M Neon Arena. | 14 s |
| `ocean-power` | Fork the same mail sale to compare two levels of Shockwave on identical Ocean columns. | 10 s |
| `winter-route` | Fork the same earned clear into two saves. Compare the 375k split, sell the full bag, buy Easy Empty II, reopen and ride back. Assisted aim and immediate menu choices make this a regression check. | 7 s |
| `piles` | 1,380 and 50,000 pieces fit the fixed 25 × 22 m floor with an exact index and surface cache. Vacuum passes peel only the top layers under the nozzle and leave the rest of the room unchanged. A hand pick takes one piece. A partly swept drift saves and reopens to the same layers and surface. | 1 s |
| `fan` | For each seed, the fan moves only the pile, keeps every ID and lays it flat in the lane. The ledger requires the remote, runs the fan once and persists it. The **real game scene** then loads a staged save at the fan, sweeps the runway, starts the fan with the normal interaction, checks that the music ducks, unloads at the station, sweeps the lane and reaches the ending. | 4 s |
| `packed-paper` | The opt-in `BANK` and `FLOOR` packed paper sizes upload the same IDs, positions, shapes, palette entries, folds, cover and pickup flight poses as the staged default at 100k (recipe 4, before and after the fan) and 50k (recipe 2, before and after a cut), in Normal and Low. Only the drawn scale changes. The shader must compile. | 7 s |
| `drift` | Natural mound, directional suction, local slides, walkable passage, live ID accounting and restoration with displaced pieces. | 6 s |
| `dense-pilot` | The experimental dense FLOOR-paper bank at the current pitch and at 8 ×, 12.5 × and 15.6 × slot density: repeatable seeds, one-to-one addresses, FLOOR size steps per shape in Normal and Low, a cut that removes exactly the passage IDs, opens a walkable passage and keeps the rest blocking, a spent mask that restores the cut bank, and a MultiMesh upload of exactly the live IDs. Not loaded by the game. | 1 s |
| `packed-campaign` | Opt-in campaign from a pre-gate save through Lobby Vac purchase, a modeled 1 × 3 m cut, intake, fractional unload and reopen, the relic and remote, the fan ending and the full-clear gate. | 4 s |
| `music` | Room tracks loop and fade in. The crossfade takes 1.2 s. Ducking falls fast and recovers gently. Volume scales the music, and pause and resume work. In the game scene, dialogue ducks the music and the door switches tracks. | 3 s |
| `foley` | Procedural WAV decode and loop flags, menu inputs and shop transactions, hand and vacuum pickups, unload payout, motor fade and stop, gate and room tone events, paper interval and voice caps. | 2 s |
| `voice` | Existing `verify/voice_checks.gd`: local MP3s, pause and resume, barks, and event priority. | 1 s |
| `narrator` | Tutorial narrator script and paths, fresh triggers, zero-overlap priority with Nick, reload/stage guards, pause/resume, skip, and mute. | 2 s |
| `ui` | Every menu, shop and card fits its frame: nothing overlaps, sticks out or loses text (`verify/focused/ui_fit.gd`). | 4 s |
| `core` | Existing `verify/checks.gd`, the full suite's deterministic ledger and save phase. | 1 s |

The `boss-melee` alias runs `boss-melee-mechanics`, `boss-melee-duels` and `boss-melee-gunners`. Changes under `game/factory/boss/` or to the melee test select all three. The `audio` alias runs `voice`, `narrator`, `music` and `foley`. The `all` alias runs every case.

All specific rules that match a changed file contribute cases. Each selected case runs once. For example, changing `game/scale/field.gd` includes the Express and pulse checks alongside the general motion test. Changing `ui/campaign_shop.gd` also runs the Impeller preview and large-price checks. Any unmatched file under `game/` triggers the full suite, as do changes to `main.tscn`, `project.godot` or the verification runner. Check the selection rules without launching the game with `pwsh -NoProfile -File scripts/test-focused-selection.ps1`.

### Parallel jobs, isolation, logs

- Headless runs of `verify-focused.ps1`, `verify.ps1` and `run_gates.ps1` default to one worker and a shared 15% Windows CPU cap. Use `-CpuPercent N` (1–100) to change the budget. Set concurrency with `-Jobs N` for focused checks or gates and `-FocusedJobs N` for `verify.ps1`.
- Each case gets its own folder under `evidence/focused-<time>-<id>/<case>/`, with private application data, a fresh save path, an `out/` directory and a `godot.log` engine log. Concurrent runs and cases never share a save.
- Every case has its own time limit, which `-TimeoutSeconds` overrides. `-TotalTimeoutSeconds` sets the overall deadline, 600 s by default. A timed-out case's whole process tree is ended. Cases still queued at the deadline are reported as skipped.
- Status lines stream as cases start and finish, with a heartbeat every 15 s. A failure prints its first `FAIL` lines and the log path.
- `summary.json` records the revision, the dirty flag and each case's status, time, check count and log. The exit code is 0 only when every selected case passes.
- A case passes only when it exits with 0, prints its pass line and logs no script, parse, resource or runtime errors. The UI check requires its own summary with a positive check count and zero failures.
- The run starts with a headless import using the dummy audio driver. Use `-SkipImport` when nothing under `assets/` or `ui/art/` has changed since the last import. Tracked `.import` files use the LF line endings Godot writes on every platform.

## Optional Windows captures

These checks use a private desktop and Dummy audio. [Beta builds](releases.md) run `--full` by default, or `--all --no-retry` with `--exhaustive`. Both still check New Game and Continue headlessly on the export.

After importing the project, check controller guides with large captions in Orbital Pavilion (6) and Midnight Express (10). Run from the project root in PowerShell.

```powershell
$roaming, $local, $editor = $env:APPDATA, $env:LOCALAPPDATA, $env:CONFETTI_GODOT
try {
    if (-not $editor) { $env:CONFETTI_GODOT = "$local\ConfettiBuildTools\Godot_v4.6.3-stable_win64_console.exe" }
    foreach ($room in 6, 10) {
        $run = (Join-Path $PWD "evidence/guides-$room-$([guid]::NewGuid())").Replace('\','/')
        $env:APPDATA = [IO.Directory]::CreateDirectory("$run/roaming").FullName
        $env:LOCALAPPDATA = [IO.Directory]::CreateDirectory("$run/local").FullName
        python -B scripts/gpu_run.py -- --windowed --resolution 1280x720 `
            --script res://verify/focused/menu_gallery.gd -- "--save-dir=$run/save" "--out=$run/shots" `
            --part=games "--room=$room" '--sizes=1280x720,3440x1440' --text=1.3 --pad
        if ($LASTEXITCODE) { throw "Gallery failed for room $room" }
    }
} finally {
    $env:APPDATA, $env:LOCALAPPDATA, $env:CONFETTI_GODOT = $roaming, $local, $editor
}
```

Expect `MENU GALLERY games: 24 captures, 0 faults` and `GPU_RUN EXIT=0` per room. In `evidence/guides-*/shots/`, check that captions stay above the guide and remain fully readable at both sizes.

For a staged Windows executable, supply an output directory that does not exist. The Vulkan run saves eight 1280×720 PNGs, both phase logs and the executable digest. Expect `PASS Windows game, fresh and resumed`.

```powershell
python -B scripts/verify_windows_game.py "<staged exe>" --rendered-out "<fresh directory>"
```

## Watch mode (opt-in, visible)

```powershell
# Visible and silent
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Watch

# Visible with sound (separate opt-in)
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Watch -WatchAudio

# Headless cases first, then the visible scene
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case fan -Watch
```

This opens a 960 × 540 window and plays the staged stage-fan sequence at human pace. The cleaner sweeps the last runway confetti and fires the fan. The pile gusts into the lane, the bag is unloaded at the station, the lane is swept, and the shift ends. It runs the same checks as the `fan` case and saves a 640 × 360 still at each milestone (`watch-01-runway.png` … `watch-05-ending.png`). It writes `watch-result.json`, holds on the ending for 3 s and closes itself after about 30–40 s. If it fails to close, the runner ends it after 150 s.

Your desktop stays usable:

- The cursor is never captured or confined. The demo enters play without the menu's mouse capture, and a guard switches it back to visible if anything changes it.
- Godot starts with `display/window/size/no_focus`, so the window should not take keyboard focus or come forward. The runner writes `override.cfg` into the project folder and deletes it once the window exists, or after 20 s, or when it exits. If an `override.cfg` already exists, it leaves that file alone and warns that the window may take focus.
- Live keys and clicks do not reach the game: the demo switches off its input and physics handlers. Closing the window ends the scene early, and the runner reports that.
- Without `-WatchAudio`, Godot uses the dummy audio driver. Room music, the fan and the cleaner's lines play only with `-WatchAudio`, at the staged volume of 0.75.

## Files

- `scripts/verify-focused.ps1`: the case table, `-Changed` map, job scheduler and watch launcher.
- `verify/focused/fixture.gd`: check counting, arguments, index and surface helpers, and the staged fan save.
- `verify/focused/piles.gd`, `fan.gd`, `music.gd`, `foley.gd`: headless case scripts.
- `verify/focused/fan_demo.gd`: the staged fan sequence that drives `main.tscn`. The `fan` case and watch mode share it.
- `verify/focused/watch.tscn`, `watch.gd`: the visible scene, its stills and its result.

To add an ordinary case, put a `SceneTree` script directly under `verify/focused/`. Accept `--save-dir=`, use the file stem as the fixture name (hyphens may replace underscores), and call `Fixture.finish` after checking at least one assertion. The Python runner follows inherited scripts and discovers new cases automatically. Register extra arguments or variants in `check_cases.py`. Explicitly list helpers and graphical tools in `NOT_TESTS`. To expose the case in the named PowerShell runner too, add it to `$Cases` and its paths to `$ChangeMap`.
