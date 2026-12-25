# Buried venue benchmark fixture

The fixture uses the v1 benchmark manifest, seed 4819, the fixed 25 × 22 m dance floor, and eight workloads at 60 physics Hz. The scoring mask, fixture and typed resolver can be checked with Godot 4.6.3 in headless mode with Dummy audio. The checks run without importing assets or instantiating the main scene.

```powershell
pwsh -NoProfile -File scripts/verify-buried-fixture.ps1
```

The runner retains source inputs, `buried_trace_draft.json`, a receipt and the static check log under `evidence/buried-fixture-*/`. A draft identifies missing bindings and hashes its own bytes as `draft_trace_sha256`. The staging checks use synthetic coordinates and recipes in an isolated temporary directory to exercise the resolver and file loader. The check log establishes fixture geometry and command behavior. Live paper, timing, presentation and state equivalence require the integrated driver.

## Scoring floor

`buried_floor_mask.json` stores a half-open rectangle of scored indices in the full 100 × 88 quarter-meter room grid. Index `[0, 0]` starts at the low X/Z corner. Its center is at the corner plus 125 mm in each axis. The rectangle spans X indices `[3, 85)` and Z indices `[12, 66)`. All 4,428 cells count, equivalent to 276.75 m². Scoring IDs increase along X first and then Z. `score_index()` yields `-1` outside the scoring rectangle and `center_mm()` maps a room-grid index to a world X/Z center.

Use the same mask for every seed, stage, case and build. For coverage, count occupied scored cells once and use the manifest’s strict height comparison at 1.64 m. Measure accessible-room counts separately. The gate, station, fan and lane waypoints pass a static corridor check against the current walking bounds and station blocker. V1 must check live clearance from these stances and its added poses on the player-clearance-expanded grid. The static 2 × 10 m strip inside the existing runway supplies geometry for that check. A walkable route after the fan is a separate gameplay assertion.

## Trace and pending bindings

The resolved artifact stores the floor-level XYZ waypoints in millimeters, the route and target geometry, and an ordered stage array. Each stage has an ID, an XYZ camera eye and one command per stage-local physics tick. Commands have absolute Godot yaw and pitch in millidegrees, local right and back inputs in thousandths of a full axis, and held states for pickup and interact. A press at tick 0 and release at tick 1 are represented by `true` then `false`. Each linear leg includes its start and end, with the reversal point appearing on both sides of the leg boundary. The sweep and overlap use the same stationary approach and angular track. All movement inputs are zero under v1.

| Stage | Current binding |
| --- | --- |
| Idle, camera | Doorway at (0, 1.64, 7.9) m, heading toward negative Z. Camera sweep uses that same heading and position. Confirm the bound V1 recipe puts loaded paper in view. |
| Face | V1 supplies an approach and a reachable +30° face target. Verify that the horizontal look is inward along the actual bank normal. |
| Top | V1 supplies the hand stance and a reachable +48° target for the exposed top slot. Verify the actual pickup at the first tick and the +47° look starting at tick 105. The geometry check establishes angular alignment and range. |
| Cut, overlap | V1 supplies a common vacuum approach, a 1 × 3 m strip, and the left and right exposed points on the near 3 m edge. The resolver checks every sweep ray against the edge and the 3.8 m horizontal reach. Verify live pickup twice along that one track. |
| Fan | The switch stance uses the existing walkthrough approach at X/Z (6.1, −7.5) m. The stage still needs a remote, cleared runway, a live payload and fan off. |
| Unload | The station stance uses the manifest’s X/Z (−8.6, 5.05) m. The stage still needs held IDs and an idle payout transaction. |

To bind, add the V1 approach waypoints and fill the `face`, `top` and `sweep` poses using the existing `{waypoint, look_yaw_pitch_mdeg}` shape. Fill the target fields in integer millimeters. Put sweep endpoints within the outermost 250 mm of the edge at either end, ordered left to right as seen from the approach. Bind each case’s `initial` recipe and a `presets` object keyed by all eight stage IDs. Each entry uses `{recipe_id, parameters}`. The runtime defines supported recipe IDs and parameters, including the exact deterministic choices that determine world slots, bag and credited IDs, equipment, unlocks, currency and transaction state. Allow no implicit layout or preset fallback.

## Freezing and packaged ingestion

Once V1 supplies the bindings and the driver checks their preconditions in the actual world, freeze the selected case.

```powershell
pwsh -NoProfile -File scripts/verify-buried-fixture.ps1 -FreezeCase DENSE
```

The command fails while a pose, initial recipe or stage preset remains pending. A successful freeze writes `buried_trace.json` and the chosen case’s `buried_layout.json` beside verbatim manifest, source fixture and mask copies. The trace is shared across cases. The case layout includes its seed, piece count, initial recipe, ordered stage presets, waypoint geometry and resolved start poses. Keep each retained directory intact across export builds. The SHA-256 values cover exact file bytes.

The packaged main-scene benchmark entry should preload `verify/buried_trace.gd` and pass the artifact directory, case ID and expected digest values from the launcher’s build receipt to `load_frozen()`. It reloads the retained source fixture, requires complete bindings, verifies that the retained trace and layout match the resolved bytes, and checks all five input hashes before returning the layout. A failed load returns an empty dictionary with an error. The external files allow both builds to use the exact same inputs without relying on JSON being included in a PCK.

On success, consume the returned recipes through the runtime’s checked staging API. Load the initial recipe, capture the initial semantic checkpoint, and apply each stage preset and start pose outside its timed window. Prepare each tick’s absolute look and controls before the corresponding physics step using the normal gameplay control path. Derive button edges from the held states, start each stage with released buttons, and release them after its last sample. Capture a stage-end semantic checkpoint after its last physics step. Keep the fixed tape even if rendering stalls. Use the manifest for warmup, startup, sampling, semantic hashes and quiet-run requirements.

Copy `manifest_sha256`, `floor_mask_sha256`, `trace_sha256` and `layout_sha256` from the verified input receipt into the run’s provenance. `fixture_sha256` additionally authenticates the source fixture at ingestion. The launcher provides harness and executable hashes and full Git revisions. The comparator pairs the layout hash by case and requires the same manifest, floor mask and trace across cases. The runtime still needs to produce every semantic checkpoint and the paired build still needs to match it before the comparator grades measured samples.
