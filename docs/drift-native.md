# Natural drift renderer check

Use PowerShell 7 in the imported Godot project. Both commands below run with headless display and Dummy audio. Repeat with seed 9173 for the second layout.

```powershell
pwsh -NoProfile -File scripts/verify-drift-native.ps1 -Seed 4819
pwsh -NoProfile -File scripts/verify-drift-native.ps1 -Seed 4819 -DenseEdge
```

The default path runs the original lattice. `-DenseEdge` selects `Drift.EDGE_PITCH`. Each run launches Normal and Low serially, with a 90-second timeout per process. Evidence goes to a fresh `evidence/drift-rehearsal-*/` directory. The summary compares live IDs, ordered pickup IDs, heights, displaced placements, counts, slides and tick numbers across presets. The headless path records CPU setup times only and leaves the frame list empty.

## Visible mode

Append `-Native` only when a visible test is wanted. Two muted windows open in sequence, Normal at 1920×1080 with 2× MSAA and Low at 1280×720 without MSAA. The runner uses the same no-focus override, foreground watchdog, mouse passthrough hit tests and cursor clip check as the chokepoint benchmark. It refuses an existing override. This source harness constructs the venue and paper view directly. It never runs the pilot input handler, loads a save, or simulates OS input.

Under `evidence/drift-native-*/`, each preset has a `window.json` watchdog receipt and a `result.json` with measurements. The matched before, partial and after poses come from `verify/focused/drift.gd`, with five Normal views and the doorway and front views in Low. Each checkpoint drains flights to match the offline audit and verifies every drawn instance ID by renderer readback. The front PNG must change after cutting. Use these images to inspect shading and depth. The Blender ID audit remains the source of the frozen gap measures.

The cut has three animation steps per 20 Hz pull and draws one uncapped frame per animation step. This measures the paper simulation and renderer in the pilot venue, omitting the tool model and HUD. The target follows the audit nozzle offset. Frame intervals exclude the screenshot and ID-readback breaks. GPU samples can lag by several frames. Raw samples and p95, p99 and maximum values are diagnostic and have no performance pass threshold.
