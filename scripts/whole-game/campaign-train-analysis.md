# C07 Express draw and pickup analysis

Use Python 3.11+ in the same checkout as the C07 recording wrapper. This is an offline supplement to [connected-train](connected-train.md). It never starts the game. Supply each complete two-preset evidence directory once and the exact candidate file for hash matching. Choose a new output path.

```powershell
python -B scripts/whole-game/campaign-train-analysis.py --self-test
python -B scripts/whole-game/campaign-train-analysis.py --package $exe --output $freshJson $collectorFolder $footFolder $pairedFolder $collectorPacingFolder $footPacingFolder
```

Each folder is checked independently, so optional runs can be left off. Use the existing connected table separately for balanced repeat and process checks. Discard contaminated runs and record why. This report does not check host quietness or infer a performance grade.

- Read each run by mode, protocol, pacing and preset. The Motor XI collector actually holds suction. Its 155 attempts can include misses. Check counts and pieces in each third, last successful input tick, longest miss streak, and successful versus missed pull costs. Thirds span nominal ticks 0–185, 186–371 and 372–557. Productive in all thirds means at least one hit per third, not continuous collection. Inspect the first hit and attempt separately. A full bin tick is knowable only if the staged empty bin reaches capacity. The trace has no per-pulse reason for misses or exact input-to-display delay.
- Foot schedules 93 direct alternate pulls, bypassing normal input eligibility. Paired holds the train and camera to a fixed step for matching control and sweep. Do not infer real train speed from paired. Compare the two wrap windows together. A difference includes the history of paper removal and effects.
- For each pose compare wall speed to 3.7 m/s and the number of 10.3 m pitch lengths traveled. A large step residual against same-draw wall time can be scheduling or engine clock phase. Inspect the raw wrap ±1 windows and worst interval, especially phase breakdown, first sweep and long (>25 ms) intervals immediately followed by short (<12 ms) ones. Windows are clipped at pose edges. Pair indices name the long draw. Rates per ten seconds are normalized estimates. No interpolation across poses or skipped warmup.
- Low has no platform reflections and reports null for drift. The Normal drift compares the carriage uniform and transform, not rendered pixels. GPU samples can lag the draw. Private desktop post-draw intervals do not measure physical monitor presentation. Startup pacing bypasses hotel settings. A 9.3-second sweep cannot exercise the 15-second dirty autosave or imply time to clear all 100M.
