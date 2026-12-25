# Guest 101 through nine contracts

This optional Windows QA route starts with the Tour entry from `handoff.py`. It follows the guest key, walks the Sunrise gallery, stamps three portraits, sells a real Ocean load by Port Mail and boards the Velvet Limited on arrival at Midnight Express. It cleans all three baggage aisles, inspects the cam in 3D and replays its first-class callback. It reopens the same slot from disk in Ocean and Express, then finishes at the final gate without starting a new lap.

## Before running

Use Python 3.11+ and the existing whole-game prerequisites. Keep `run-story.py`, `audit-story.py` and `story.gd.txt` next to `run-extra.py` with the shared `launch_isolated` watchdog. Use the package from a clean `scripts/verify.ps1` export, under `candidate/ConfettiAfterparty.exe` beside its parent run's `verification.json`. Pin the expected SHA-256 independently. Keep the completed private hotel capture and its `handoff.py` output alongside each other with their original folder names. The entry must be the known, untouched generation-one Big Sweep I save. The tool checks both hotel slot hashes against the original walk, the two handoff receipts, the initial Tour hash and the package receipts. It never looks up a user's save.

Set $exe, $sha, $handoff and a new $out. $handoff is the whole handoff directory. The launcher determines the Tour subfolder. Use a separate target for each run, outside all sources. A non-existent output directory is required. From the repository root:

```powershell
python -B scripts/whole-game/run-story.py --package $exe --sha256 $sha --handoff $handoff --out $out --timeout 600
```

This defaults to Normal headless Dummy. For migration-only testing, add `--prior-sha256 OLD_SHA256` to explicitly allow a different handoff build. The tool rejects an unpinned mismatch and records `migration` separately. A migration run cannot prove the new hotel's own handoff.

For a private native recording add `--native`, use a fresh destination and raise the timeout to 1800 seconds (also the default). Keep runs serial. `--low` selects Low 720p instead of Normal 1080p. `--fps 12` sets the recorder ceiling between 1 and 30. `--raw` skips the optional FFmpeg encode. The native launcher uses the shared private-desktop watchdog, no-focus, mouse passthrough, Dummy audio and game-only Master capture. Keep at least 8 GiB free, with more for high frame rates. A STOP file in the run folder requests cancellation. Failed folders must be retained under distinct names.

## Offline checks

For an existing run set $verification to its original verification.json. The first command rechecks hotel and package provenance from receipts. It does not hash or launch the executable. Include the same prior digest flag for a migration. The second command replays accounting from retained evidence and exercises 14 deliberately corrupted in-memory controls. Neither command opens the engine or needs a desktop.

```powershell
python -B scripts/whole-game/run-story.py --check-run $out --handoff $handoff --verification $verification
python -B scripts/whole-game/audit-story.py --controls $out
```

A successful new run retains `receipt.json`, `events.jsonl`, `summary.json`, checkpoints, a normalized LF observer copy, logs and `story-audit.json`. The latter is only written after independent reconciliation. Check for five promotions, masks 1/3/7, one paid mail receipt, three service piles of 640, two identical card bodies and reloads 2 and 8. The 1,920 maintenance scraps are separate from 414,000,000 sold contract scraps. Inspect `sales`, `buys` and per-room reconstructed balances. A valid optional Sunfire stamp in Ember may persist. This controller never purchases that finish, so an installed marker is rejected.

The route uses assisted nearest-paper steering, W, held primary, stationary Q and focused UI button signals. The two dock reloads are scene recreations within one process. The active clock uses fixed 60 Hz inputs, excluding modal waits and human decisions. This evidence alone does not establish human pacing, visual quality or hardware performance. Keep the original neutral pacing and no-prestige checks separate.
