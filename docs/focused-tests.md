# Focused tests

`scripts/verify-focused.ps1` runs short checks from staged saves and small fixtures. `scripts/verify.ps1` runs the entire focused suite, stages a Windows export, and checks its packaged startup headlessly. Its `-Visual` mode adds the full exported route and screenshots.

For the campaign start, use `./scripts/verify-focused.ps1 -Case campaign-title,tour-entry,ui,foley`. This covers fresh and returning focus, a settings-only profile, the real hotel door, an interrupted silent crossing, held paper, two confirmed restarts, cancellation and earlier slot hashes. The menu test also covers the older split save paths.

## Silent automated runs (the default)

Each case is **headless**. It opens no window and uses Godot's dummy audio driver, so nothing plays. It does not touch the cursor or take focus. You can keep working while it runs.

```powershell
# Every case, four at a time
pwsh -NoProfile -File ./scripts/verify-focused.ps1

# Named cases or aliases
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case piles,fan
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case audio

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

The `audio` alias runs `voice`, `narrator`, `music` and `foley`. The `all` alias runs every case.

All specific rules that match a changed file contribute cases. Each selected case runs once. For example, changing `game/scale/field.gd` includes the Express and pulse checks alongside the general motion test. Changing `ui/campaign_shop.gd` also runs the Impeller preview and large-price checks. Any unmatched file under `game/` triggers the full suite, as do changes to `main.tscn`, `project.godot` or the verification runner. Check the selection rules without launching the game with `pwsh -NoProfile -File scripts/test-focused-selection.ps1`.

### Parallel jobs, isolation, logs

- `-Jobs N` sets the number of concurrent cases. The default is half the logical CPUs, at most 4.
- Each case gets its own folder under `evidence/focused-<time>-<id>/<case>/`, with its own `save/` and `out/` and a `godot.log` engine log. Concurrent runs and cases never share a save.
- Every case has its own time limit, which `-TimeoutSeconds` overrides. `-TotalTimeoutSeconds` sets the overall deadline, 600 s by default. A timed-out case's whole process tree is ended. Cases still queued at the deadline are reported as skipped.
- Status lines stream as cases start and finish, with a heartbeat every 15 s. A failure prints its first `FAIL` lines and the log path.
- `summary.json` records the revision, the dirty flag and each case's status, time, check count and log. The exit code is 0 only when every selected case passes.
- A case passes only when it exits with 0, prints its pass line and logs no `SCRIPT ERROR` or unexpected engine `ERROR`. The `ui` case allows one known dummy-renderer message from skipped screenshots.
- The run starts with a headless import using the dummy audio driver. Use `-SkipImport` when nothing under `assets/` or `ui/art/` has changed since the last import. Tracked `.import` files use the LF line endings Godot writes on every platform.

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

To add a case, write a `SceneTree` script that takes `--save-dir=` and prints a final pass line. Then add an entry to `$Cases` and its paths to `$ChangeMap`.
