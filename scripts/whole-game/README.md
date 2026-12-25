# Private Windows consolidation replay

Run after the clean release verifier and packaged Tour rehearsals in docs/consolidation-and-quality.md. Use a fresh batch name every time. Keep the original receipt and installed game. These commands render serially in isolated desktops with Dummy sound and record only the game mix. Stop on error, preserve logs and check each receipt before continuing.

```powershell
$batch = 'c05'
$package = 'evidence/<verification>/candidate/ConfettiAfterparty.exe'
$hash = (Get-Content (Join-Path (Split-Path (Split-Path $package)) 'verification.json') -Raw | ConvertFrom-Json).sha256
$hotel = "evidence/whole-game/$batch-hotel"
$extras = "evidence/whole-game/$batch-extras"
pwsh -NoProfile -File ./scripts/verify-drift-native.ps1 -Tour -Package $package
python -B scripts/private-hotel-run.py --package $package --sha256 $hash --out $hotel
python -B scripts/whole-game/hotel-ui.py --hotel $hotel --out "evidence/whole-game/$batch-hotel-ui" --package $package --sha256 $hash --video
python -B scripts/whole-game/handoff.py --hotel $hotel --package $package --sha256 $hash
python -B scripts/private-tour-run.py $package --sha256 $hash --encode
python -B scripts/private-tour-run.py $package --sha256 $hash --low --encode
python -B scripts/whole-game/run-extra.py --package $package --sha256 $hash --out $extras --preset both
python -B scripts/whole-game/tour-branches.py $package evidence/whole-game/<normal-tour-id> --sha256 $hash
```

Run `python -B scripts/whole-game/index.py` with the resulting MP4 paths to index each chapter and extract a still. Archive SHA-256, chapter timing, input limitations and the full evidence directory for each reviewer. The hotel route runs at 1×. The rear door loads a copy of that hotel's ending. The separate Tour scripts accelerate middle pulls, stage cameras and use menu callbacks. Optional route tests start at prepared states. The branch fork intentionally exits nonzero if a promotion is incorrectly offered. A clean result does not establish human campaign time, audible quality, video smoothness or performance on another GPU. Run train measurements separately without recording. Never let a single successful summary override a failed phase.

### Verify dialogue after a real-time capture

Run `python -B scripts/whole-game/voice_windows.py $hotel` from the project root with NumPy, SciPy and FFmpeg available. This compares the isolated fresh-phase stereo master with the original mono MP3s. The output lists the strongest placement in the opening or ending search region and the normalized correlation for each voiced quarter second. A diagnostic match uses 0.30. Random ambient lines require at least two strong windows at 0.65. Inspect contiguous windows and compare the same utterance across builds. A low score can also mean masking or silence. Neither high correlation nor a finished event certifies the mix by ear.

For builds with the Tour introduction flag, the handoff waits for the speaker's finished signal while Supplies is open. It fails if the stream is paused, the wait times out, or the introduction restarts on immediate reload. Older packages retain the original timed check. Read `speech_check` and `shop_intro_finished` in the receipt.

### C04 side routes

The existing `both` option selects the two original route reels. Also record these focused chapters in both graphics presets on the same candidate. Use a separate new evidence folder for each command.

```powershell
python -B scripts/whole-game/run-extra.py --package $package --sha256 $hash --out "evidence/whole-game/$batch-ride" --preset both --route collector
python -B scripts/whole-game/run-extra.py --package $package --sha256 $hash --out "evidence/whole-game/$batch-lane" --preset both --route current
python -B scripts/whole-game/stage-collector.py "evidence/whole-game/$batch-ride"
```

The collector route starts at the final station with a staged Motor IV machine, boards with V and steers by input. It requires at least 6.79 m/s on entry to the stop, a braking distance of at most 1.55 m, and a reverse turn with no additional pickups before stepping off and restoring the save. The lane route starts with an advanced Tidal profile, guides the camera to two pumps and crosses the grates both ways before the third. Both probes use the same input helpers and observer as the passage reel. Counts and timings describe scripted actions. The optional practice launcher requires both untouched starting generations to match and refuses to replace an existing profile.

## C04 routes and train replay

Use `run-extra.py --package <exe> --sha256 <hash> --out <new-directory> --preset both --route <route>` once per route. Use the approved private Windows desktop and Dummy driver. Serialize captures and timing runs. All initial Tour kits are staged. The scripts send in-engine controls and some turn the camera directly.

- `garden` checks first and repeat passage, north-side suction, a saved unpaid bag, and one transfer after reopening.
- `current` walks the second-pump shortcut in both directions.
- `shore` walks out to the east glass to observe the whales without a guided insert.
- `collector` circles the parked collector before driving, steering, braking and dismounting.
- `depot` starts with 50,000 free slots on a real partially collected field. It checks the final pickup, manual transfer from the seat and the paid save.
- `claim` checks Room 101, a paid dispatch and the conductor card across room changes. The intermediate clears are accelerated.
- `props` records close views and turnarounds using directed cameras. This reel includes the ceiling supports, machine fittings and a complete fan burst.
- `foundry` follows the three seals using the G guide and separately reloads a hollowed spot. The pilot starts with a staged kit.
- `ballroom` records a 1M clear, shop, first promotion and Winter Garden reload with simulated controls and assisted aim. Every sweep goes through gameplay. This measures the scripted route.
- `collector-train.py <exe> --sha256 <hash>` measures stationary, driving and suction loops separately from video. Pair with `scripts/benchmark-tour.py` and its on-foot train checks.

### C05 interactions

Record three extra routes through the same private runner after the C04 set. Also retain the two hotel UI films recorded with the opening commands. Use the UI output folder in the manifest. The UI pass copies both save generations and the three earned album photos from the real-time hotel. It checks keyboard focus, Settings, a movement input while paused, the two room albums, a reload and the original profile hashes.

- `choices` checks a base motor, the inherited sweep, maximum shockwave, early travel, last eligibility, promotion, carry-over and reload. Inspect the confirmation copy and skill card in both presets.
- `locator` checks the F marker from above and below, during walking, suction and expiry, then after a perfect clear. The last two columns are staged.
- `relay` uses `--fps 20` to catch repeated Q, the miss and reacquisition, pause, reload and deposit. Compare the counts in both receipts.

Use the original chapters and local frames when supplying evidence. For readers unable to play a local movie, decode frames locally. Do not transfer the clips to external file or playback services.

### Load, frame and memory checks

Run `python -B scripts/test_train_load.py` before measurement. Keep the two on-foot and one collector output directories from the standard runs. Pass the directories printed on the first line of each launch, without a preset suffix.

```powershell
python -B scripts/benchmark-tour.py $package --train
python -B scripts/benchmark-tour.py $package --train --low
python -B scripts/whole-game/collector-train.py $package --sha256 $hash
python -B scripts/whole-game/train-table.py --package $package --output "evidence/whole-game/$batch-train.json" <foot-normal-dir> <foot-low-dir> <collector-dir>
```

For comparisons, also run both preset commands for each of `--no-train`, `--empty-viewport` and `--game-pacing` separately. Append those six directories to the table command. The first pair hides the carriages and freezes their reflection. The second removes the whole scene. The last keeps the engine's startup frame cap and VSync. Each pair uses the same private desktop and real-time observer. Keep paired, saved-drive, uncapped and screenshot runs outside this table.

Follow [the published internal budgets](../../docs/hill-climb.md) per workload. Treat a 60 Hz limiter as a source of wait, and label this host separately from mainstream or minimum hardware. Report engine time to first draw and the room build separately. The first includes an initial Ballroom and a switch to Express, with no cache flush. Window creation, true cold boot and actual monitor presentation remain separate questions. Peak working set is the Windows process counter. If the exit reading is missing, only a lower bound is known. The two graphics-memory readings are renderer counters. The phase summaries exclude warmups and include first-use costs in each pose. Wait, GPU, simulation and submission timings can overlap. Each phase carries its own engine clock endpoints.

### Test the first automatic save on a long drive

Use `python -B scripts/whole-game/collector-train.py $package --sha256 $hash --save-window` with the default 60 Hz cap. This keeps both idle sections at 558 ticks and extends suction to 1,218 ticks. The observer reads the alternating files from the test profile, checks each checksum and replays the dirty clock through every physics step. Expect the first checkpoint on the 900th active tick with unpaid paper. Compare the 558-tick prefix and every pickup between presets. Append `--expect-legacy-timer` **only** to reproduce the old behaviour on 3f84391, where driving before suction already advances the timer and the first pickup saves immediately.

Run `python -B scripts/whole-game/check-collector-saves.py <evidence-dir>` to inject 14 checkpoint and 8 cadence faults per preset in memory. Pass the same legacy flag for the earlier build. Compare CPU work, frame intervals, train drift and actual checkpoint times separately. Check the host load in each receipt. This test cannot establish frame presentation on a player's display.

Run `stage-collector.py <output>` or `stage-collector.py <output> --route garden` only after the matching route passes. Each launcher uses the retained untouched first checkpoint and a disposable profile. Recheck the prior worktree decisions using `worktree-audit.py <new-json-file>` before merging.

## Audit the same-build bundle

Use Python 3.11 or later with ffmpeg and ffprobe on PATH. Run the following commands in the repository root. Pass each original MP4 to `index.py` after encoding, including the extras. The indexer takes one frame per chapter and rejects an unsigned set of existing stills or a changed video. Keep the original route folder intact if a retake is needed.

Store the following configuration under `evidence/whole-game/<batch>-input.json`. Build and focused paths are relative to the repository. Capture paths are relative to the configuration file. Use only results from the exact clean export. The first extras folder includes both detours and passages.

```json
{
  "build": "evidence/verify-<id>",
  "focused": "evidence/focused-<id>",
  "normal": "tour-<normal-id>",
  "low": "tour-<low-id>",
  "branches": "branches-<id>",
  "handoff": "handoff-<id>",
  "hotel": "c05-hotel",
  "hotel_ui": "c05-hotel-ui",
  "extras": ["c05-extras", "c05-ride", "c05-garden", "c05-depot", "c05-shore", "c05-lane", "c05-claim", "c05-props", "c05-foundry", "c05-ballroom", "c05-choices", "c05-locator", "c05-relay"],
  "routes": ["detours", "passages", "collector", "garden", "depot", "shore", "current", "claim", "props", "foundry", "ballroom", "choices", "locator", "relay"]
}
```

```powershell
$prefix = "evidence/whole-game/$batch"
python -B scripts/whole-game/audit-release.py "$prefix-input.json" "$prefix-audit.json"
python -B scripts/whole-game/check-timelines.py "$prefix-input.json" "$prefix-timelines.json"
python -B scripts/whole-game/meter-clips.py "$prefix-audit.json" "$prefix-levels.json"
```

The release audit requires all fourteen C05 side routes and the hotel UI in both presets, both Tour ledgers, a real-time five-phase hotel run, the rear-door handoff and the rank-four branches. It verifies the actual executable and video hashes, chapter labels and each linked still. A C05 capture contains 34 films. The previous C04 manifest keeps its original 26. The audit compares the complete Ballroom gameplay transcript, last-scrap pulls, workshop and gate choices, and repeated Shockwave input and payment records across presets. The focused action and economy must match. Render timestamps, layout dimensions and generated button instance names can vary. The timeline check independently compares observed footage with the underlying sample markers. Keep the failed report and correct its cause before moving on. Audio levels are measured from the encoded game tracks in isolation. Reserve sound and animation scores for reviewers who could actually hear or watch them. Include the unedited files, lossless split points or remuxed parts for file-size limits, timestamps, train logs and known staging with each review.

### Lobby-first campaign

Before recording a new build, run the title checks using an earned Tour checkpoint from a disposable evidence profile. Example in PowerShell with the variables above.

```powershell
python -B scripts/whole-game/campaign-title.py --package $package --sha256 $hash --tour evidence/c05-story/first-01/checkpoints/entry-2 --out "evidence/whole-game/$batch-title"
```

The observer copies the Windows build and save slots, verifies their hashes and runs in separate private desktops with Dummy audio. New Game, Resume Game, the Settings-only case, a real pickup, cancellation and a confirmed restart are exercised at 720p and 1080p. The Tour-only case checks an older saved contract with no hotel slots. Use `--case hotel` to test only the fresh path. The separate handoff film covers the actual rear door from the hotel ending, then the Title action and Resume Game back into the same paid-for Ballroom fittings.
