# Packed one-to-one paper pile

The standalone prototype explores burying the 25 × 22 m dance floor in individually addressable pieces. The campaign trial below uses that renderer in the main scene.

| File | Role |
| --- | --- |
| `game/buried/packed_pile.gd` | Recipe, packed state, ray aim, pickup, settling, walking clearance, save mask |
| `game/buried/packed_pile_view.gd` | One MultiMesh per 2 × 2 m chunk through `RenderingServer`, dirty-chunk rebuilds |
| `game/buried/packed_paper.gdshader` | Opaque per-piece geometry in the original palette and silhouettes |
| `game/buried/packed_pile_prototype.tscn` | Ready-to-draw scene in the real `Venue` dance floor. WASD, mouse, hold click to vacuum |
| `verify/focused/packed_pile.gd` | Silent proof, including 63 pile checks at 50k and 100k plus two binary16 checks |
| `verify/focused/packed_pile_bench.gd` | Headless CPU workload. Writes `bench.json` and logical instance records from the upload audit |
| `verify/focused/packed_pile_export.gd` | Exports several shell depths for the offline occlusion audit |
| `scripts/blender/packed_pile_render.py` | Offline reconstruction from logical instance records in the imported room GLBs, plus an ID pass |

## Model

The room is the 100 × 88 quarter-meter grid of `verify/buried_floor_mask.json`, with 0.07 m layers up to 37 layers (2.59 m). Each occupied slot is exactly one piece. Pile IDs are dense, `0..N-1`, assigned column by column from the floor up, so a column owns one contiguous ID range. A seeded dune field is solved to a fill level that yields exactly N pieces. It has a broken front ridge facing the entry, slopes near the angle of repose wherever the pile meets open floor and soft-rounded crests. The footprint is X −12.0 to 8.75 m and Z −8.75 to 5.5 m. It excludes the fan and remote rectangle, the booth row, the stage apron and the entry corridor from the return gate to the station apron. Room walls are not edges, so paper banks against them.

The persistent state is one spent bit per ID, plus `(recipe version, seed, count)`. Removing a piece lets the pieces above it settle one layer in their original order. Every live piece is always supported. Reload rebuilds the recipe and replays the mask, which gives the same slots. Aiming is a bounded voxel traversal over live slots (160 steps). A hit is the first occupied slot entered through an open face. `take_hits(hits, limit, commit)` dedupes by ID, revalidates the slot and exposure and calls an optional ledger callback with the offered IDs. It removes only the IDs the callback accepted, and only after the callback returns.

## Rendering

Each piece is a 17-vertex, 16-triangle fan for Normal or a 9-vertex, 8-triangle fan for Low. The vertex shader bends its rim into one of six silhouettes: strip, torn square, blob, card, scalloped square and plus. It folds the piece along a crease and colors it from the original seven-color palette. Normal mixes in the existing confetti atlas as paper detail. The geometry is opaque, so there is no alpha test, no transparency sorting and no overdraw beyond depth-tested opaque triangles. Pieces deeper in their column are shaded darker, so cut faces show depth.

A piece's instance record holds 16 floats. The transform rows take the first 12, followed by two packed ID and style channels, fold, and the number of pieces above it in its column. Compatibility stores the custom channels as binary16. The upload biases the low 12 ID bits and the remaining ID bits combined with shape and palette into exactly representable signed integers. The shader reconstructs the full ID before applying its phase and brightness hash. Audit and offline export readers get the full ID and `shape * 8 + palette` in the same two positions.

A 64-byte pose cache per piece holds the recipe pose. A column that has never been cut is uploaded as one contiguous slice of that cache. A cut column patches the height and cover of each settled piece. A pickup dirties only the chunks it touched, and they rebuild in the same frame, so no taken piece lingers and no newly opened face waits. There is one draw per visible chunk per pass. Each chunk has a fixed custom AABB, so Godot's frustum culling needs no buffer scan. Capacity grows by 25% plus 32 instances, and spare slots are zero and not drawn.

### Two layouts and the occlusion finding

- **ALL_LIVE (default).** Every live ID is instanced. The proof checks that the uploaded IDs equal the live set exactly.
- **SHELL (optional).** This layout skips a piece whose slot center is more than `shell_meters` from the nearest open-air slot. Pickups maintain it incrementally.

One-to-one paper at this density is porous. At 100k pieces filling about 440 m³, each piece occupies about 4.4 dm³ and is 0.28–0.40 m across. An offline ID pass of the all-live pile measured which piece is visible in every pixel. Visible pieces were found about 1 m in from the open air. A surface shell either drops visible pieces or saves little. The table compares a shell with the all-live ID render (`shell-leak.json`), in pile pixels whose visible piece is missing:

| Shell | Instanced at 100k | Doorway | Close-up | Inside cut | Doorway after cut |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0.5 m | 37,821 | 3.51% (792 pieces) | 2.99% | 0.89% | 3.06% |
| 0.7 m | 50,960 | 0.91% | 0.61% | 0.34% | 0.82% |
| 1.0 m | 69,352 | 0.067% (54) | 0.045% (22) | 0.032% | 0.058% |
| 1.3 m | 83,550 | 0.0018% (5) | 0.0015% | 0.001% | 0.0019% |

Larger, flatter pieces lower the visible depth only modestly. At 0.32–0.44 m pieces, 1.0 m still missed 0.01–0.02% of pixels. A 2-layer surface shell missed 3–5% of pixels at this piece size. ALL_LIVE is therefore the default. SHELL at 1.0 m is a measured option that saves 31% of instances and loses roughly 1% of visible pieces as slivers. Keep it off unless native GPU numbers require it.

## Headless results

These ran on a Ryzen 7 9800X3D in Godot 4.6.3 `--headless --audio-driver Dummy`. The headless display uses the dummy rasterizer, which accepts every RenderingServer call and draws nothing. Timings are CPU-side only and include GDScript, packing and the call into the server. They exclude the GPU upload and drawing. The host was shared with a concurrent native graphics run, so these are not scoring numbers. Values below cover three serial runs. Each run has 251 cut pulses for 100k, 210 for 50k, and 600 broad-sweep pulses. One pulse takes up to six IDs, as with the basic Lobby Vac.

| Workload | Recipe | View setup | Pulse take+rebuild p50 / p95 / p99 | Cut pulse p95 | Chunk rebuilds per pulse p95 | Bytes uploaded per pulse p95, worse of cut and sweep |
| --- | ---: | ---: | --- | ---: | ---: | ---: |
| 100k ALL_LIVE | 99–102 ms | 106–108 ms | 161–165 / 331–357 / 395–487 µs | 82–86 µs | 2 | 302 KB |
| 100k SHELL 1 m | 99–101 ms | 185–191 ms | 206–217 / 425–453 / 517–559 µs | 345–354 µs | 4 | 371 KB |
| 50k ALL_LIVE | 102–122 ms | 54–77 ms | 127–138 / 289–319 / 344–443 µs | 76–124 µs | 2 | 253 KB |
| 50k SHELL 1 m | 99–102 ms | 121–123 ms | 187–191 / 395–467 / 469–580 µs | 339–342 µs | 4 | 362 KB |

Isolated single-pulse maxima reached 2.7–8.2 ms in some runs and are consistent with host contention. Every run's p99 stayed under 2.3 ms. The previous plan's budget was 1.5 ms p95 for chunk work.

| Count | Layout | Live | Instanced | Doorway chunk draws per pass | Doorway instances / triangles | Close-up instances | Persistent | Model | Pose cache | Instance buffers |
| --- | --- | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 100k | ALL_LIVE | 100,000 | 100,000 | 76 of 84 occupied | 95,778 / 1.53 M | 80,643 | 12.5 KB | 0.45 MB | 6.4 MB | 8.2 MB |
| 100k | SHELL 1 m | 100,000 | 69,352 | 76 | 65,680 / 1.05 M | 54,910 | 12.5 KB | 0.45 MB | 6.4 MB | 5.7 MB |
| 50k | ALL_LIVE | 50,000 | 50,000 | 74 of 82 | 48,478 / 0.78 M | 40,661 | 6.3 KB | 0.25 MB | 3.2 MB | 4.2 MB |
| 50k | SHELL 1 m | 50,000 | 41,955 | 74 | 40,433 / 0.65 M | 33,185 | 6.3 KB | 0.25 MB | 3.2 MB | 3.5 MB |

Low halves the triangles for the same instances. Persistent state is 0.125 bytes per piece. Derived CPU state is about 68.5 bytes per piece: 4 bytes of slot index and 64 bytes of pose cache, plus about 53 KB of column arrays. Any engine-side buffer copy is not measured here.

**Terrain.** At 100k, 4,476 columns (280 m²) are occupied, mean height is 1.56 m, the crest is 2.52 m, and 1,901 of the 4,428 scoring cells (43%) start above eye height. At 50k, 3,786 columns are occupied, mean height is 0.92 m, the crest is 2.38 m, and 561 scoring cells start above eye height.

**Proof.** `verify/focused/packed_pile.gd` runs 63 pile checks for seed 4819 at 50k and 100k, plus two binary16 checks:

- The recipe is deterministic, the count is exact and seed 212 differs.
- Service waypoints and the entry-to-station corridor are clear, and no paper sits in reserved areas.
- Every live ID is unique, supported and addressable at its settled layer.
- The dense layout instances exactly the live set. Low draws the same IDs as Normal.
- Every piece open to the air on any side is instanced, and every uploaded record sits at its piece's settled layer with the correct cover.
- Duplicate hits offer one ID, and a refused commit leaves the piece live.
- The 1 × 3 m strip cuts to bare floor and the player walks in. At 100k this takes 1,473 distinct IDs in 251 pulses. Every newly opened piece in the cut walls (776 at 100k, 645 at 50k) is instanced.
- A +30° side aim inside the cut hits the wall above eye height, and a stale hit never pays again.
- Reload from the spent mask restores the same columns, the same slot for every ID and the same drawn set.
- Godot's half-float conversion preserves the packed ID and style at the precision and overflow boundaries and at the model's maximum ID. The audit recovers the full ID and original style field.

## Visual evidence

`evidence/packed-pile-20261211/` is gitignored and local to this worktree. It contains labeled PNGs and a contact sheet with matched views: doorway before, the same doorway pose after the cut, a close-up at the face, inside the cut, Low at the doorway before and after, and 50k at the doorway before and after. It also holds the three `bench-run*.json` files, `shell-leak.json` and the proof log.

**Every image is an offline Blender 5.3 EEVEE reconstruction from the Godot view's logical instance records, inside the imported dance-floor GLBs.** The paper colors use the shader's unshaded math per triangle. The room lighting is approximate. To regenerate:

```powershell
& $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_pile.gd
& $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_pile_bench.gd -- <out>
& $Blender -b --factory-startup --python scripts/blender/packed_pile_render.py -- --records <out>/100k-all-live-initial.f32 --bench <out>/bench.json --camera doorway --out <png> [--low] [--id-pass]
```

## Missing proof

- No native Godot frame, GPU time, frame-time percentile, VRAM or upload cost has been measured. Do not extrapolate these CPU numbers to rendered scores. The first native check is the prototype scene at 1080p Normal and 720p Low, from the doorway pose and while cutting, on the development host and on a lower-spec GPU.
- The prototype's walking uses only pile clearance and simple room bounds, not the venue colliders.
- Shadows are on for Normal and off for Low. Their cost and look are unverified.

## Opt-in campaign trial

Start the game with `-- --packed-trial --save-dir=<separate-directory>`. The trial uses 50,000 pieces and stores its shift in a `packed-trial-v1` child directory. Use `--packed-trial-stress` instead for 100,000 pieces and a different save directory. The stress count uses steeper pile edges to fit the same room and access paths. Both use ALL_LIVE in Normal and Low.

The trial can copy pre-gate progress from the supplied directory and leaves its source files intact. The import refuses a shift with dance progress, an open lobby gate, or unreadable source save slots. Legacy saves do not record a dance visit that took no paper, so an open gate cannot prove the shift never entered. The trial validates its own recipe version, seed, count, spent mask and fractional credit on reopen.

Recipe 2 keeps the original room footprint and reserves the existing run from the door to the cleanup station, a runway from the door to the fan lane, and branches to the skate and remote. The original 1,380 IDs still use the floor system and all 240 fan IDs follow their existing path. The packed IDs have their own bitset. Loose pickups skip IDs under packed columns taller than the walking threshold. The fan ending uses the original runway and landing conditions. The $350 dance floor bonus requires both the original field and the packed pile to be empty.

The base vacuum tries up to 35 rays per packed pulse and commits at most 32 distinct exposed IDs. Packed pulses use a 0.12-second period with the base vacuum. The trial keeps the lobby's purchase price, pickup timing and gate threshold. One packed piece occupies 1/100 of a bag slot and earns one cent. Unload pays whole dollars and retains leftover cents in the atomic snapshot. Packed flights reuse the resting mesh, material and recorded pose at the moving vacuum intake, sharing the existing 256-effect budget with loose paper and the fan.

The `packed-campaign` focused case cut a 1 × 3 m strip to bare floor in 80 pulses and 11.80 modeled seconds at 60 Hz on the 50,000-piece recipe with seed 4819. It uses the real aim, pickup and movement methods and checks save isolation, both pickup systems, payout and the scene's fan ending. The case uses Dummy audio and a headless display. Native rendering, real-time input feel and the above-eye scoring target remain outside this evidence.

## Exported trial walkthrough

`scripts/verify.ps1 -PackedTrial` adds a headless rehearsal of the trial route on source, with Dummy audio and no captures. With `-Visual` it also drives the exported candidate through the same phases in a no-focus, mouse-passthrough window with Dummy audio. The Windows foreground check runs throughout. Without `-PackedTrial`, `-Visual` follows the hotel route, captures `03-lobby-clear.png` and checks that the Lobby stays clear after Continue.

The game accepts `--packed-trial` with `--walk` only at 50,000 pieces and only with the walkthrough's separate `--save-dir`. The benchmark still refuses the trial. The runner fails if the default player shift in `user://shift-v2` changes. Each trial save directory must contain a shift under `packed-trial-v1` and no files at its root.

| Phase | Save | Route through normal input |
| --- | --- | --- |
| `packed-fresh` | `walk-save` | Fresh title, lobby by hand to the $108 Lobby Vac, Big Sweep, open gate, packed dance floor. It captures matched doorway views and a view down the strip axis from a step-quantized stance, then cuts the 1 × 3 m strip with held LMB and walks into the cut. It leaves through the door and re-enters for the exact spawn pose. Then it unloads for whole dollars plus a carried fraction, and a second E pays nothing |
| `packed-reopen` | `walk-save` | Snapshot equality, including the packed bitset, then E at the station pays nothing. It then clears the relic, remote, runway and fan, and lane-sweeps to the saved ending. The packed mask is unchanged and its remainder stays live |
| `packed-ending-reopen` | `walk-save` | Continue restores the fan ending and the empty lane. Packed paper remains, so the dance floor is still marked incomplete |
| `packed-cleared` | `staged-save` | The driver runs the fan, removes all loose paper and stages a save with only the front 2 × 4 columns of the strip left. After Continue, the driver holds LMB to collect the last packed IDs. The game saves the full clear and $350 reward |

Each phase writes `walk/<phase>-result.json`. The verifier checks the final pacing milestone in order (`unload-paid`, `ending`, `ending-reopen`, `staged-full-clear`). In the staged result, `staged_sweep.taken` must match `staged.kept_packed_ids`. The final snapshot must show zero packed and loose dance paper, both rooms cleared and exactly $350 in cash. The visual run captures `s01-staged-near-clear.png` and `s02-staged-cleared.png` in `walk/`.

Progress results track the legacy masks and the packed bitset separately (`mask_sha256`, `packed_mask_sha256`, `packed_live`, `packed_bag`, `packed_carry`). Loose dance paper the nozzle takes during the cut is allowed but must equal the change in the legacy mask. Each result records game-time and wall-clock pacing per milestone. The fresh phase counts visible packed flights over 12 frames and saves the intake clip (`p05-intake-*.png`) only in the visual run. The headless rehearsal presses menu buttons through their `pressed` signal and sends look motion to the game's input handler, because the headless window has no area.

## Level 5 coverage experiment · recipe 3

The one bounded 100k layout experiment from [the hill climb](buried-venue-hill-climb.md) passed the headless coverage, crest, access, and conservation checks on all 12 seeds. Recipe 3 keeps the 25 × 22 m room, the outer bank footprint and the campaign service lanes. It reserves two additional strips inside the footprint for the pinned station apron and fan-switch approach. It uses a 3.5× edge slope scale and 0.55× mound relief. The 4,428-cell scoring mask and 1.64 m camera threshold stayed fixed. The 50k trial and its 100k stress option still use recipe 2. Recipe 3 accepts exactly 100,000 IDs and is reached through the explicit proof script.

| Recipe | Seed | Scored cells above eye height / 4,428 | Accessible-room cells above eye height / 7,681 | Crest (m) | Setup (µs) |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 baseline | 4819 | 1,901 | 1,907 | 2.52 | |
| 3 | 4819 | 2,672 | 2,776 | 2.52 | 84,574 |
| 3 | 7001 | 2,740 | 2,832 | 2.52 | 81,201 |
| 3 | 7002 | 2,683 | 2,780 | 2.59 | 79,315 |
| 3 | 7003 | 2,755 | 2,856 | 2.52 | 100,231 |
| 3 | 7004 | 2,715 | 2,816 | 2.52 | 108,991 |
| 3 | 7005 | 2,705 | 2,799 | 2.52 | 112,576 |
| 3 | 7006 | 2,776 | 2,876 | 2.52 | 110,157 |
| 3 | 7007 | 2,725 | 2,820 | 2.52 | 112,583 |
| 3 | 7008 | 2,752 | 2,857 | 2.45 | 108,176 |
| 3 | 7009 | 2,775 | 2,870 | 2.52 | 103,513 |
| 3 | 212 | 2,737 | 2,842 | 2.52 | 109,618 |
| 3 | 7401 | 2,752 | 2,856 | 2.52 | 103,455 |

Accessible-room counts use centers inside the fixture walking bounds and outside the station blocker, before applying paper collision. Every recipe 3 seed occupied 3,167 columns (197.9375 m²), down from 4,476 (279.75 m²) for the seed 4819 baseline. Minimum scored coverage was 2,672 cells (60.34%), 457 cells above the 2,215-cell gate.

The pinned gate, doorway, station, lane and fan-switch segments all cleared a 1 m collision radius, including the 10 m lane segment. The in-game apron, approach, viewpoint, skate and remote stances cleared the 0.28 m player radius. All 240 original fan IDs landed at their authored destinations without overlapping packed paper. Each experiment run found exactly 100,000 supported live slots and 100,000 distinct ALL_LIVE upload records. A duplicated aim hit spent one ID. The proof found 99,999 live slots and 99,999 instances after settlement and rebuilt the exact slots from the recipe and spent bitset.

Run from the project root using the existing Godot 4.6.3 console build. These commands perform a headless import, the opt-in proof, and the relevant regressions:

```powershell
. ./scripts/common.ps1
$Godot = Get-GameTool
$Out = New-Evidence 'packed-coverage-v3'
Run-GameProcess -Exe $Godot -ArgsList @('--headless','--audio-driver','Dummy','--path',$ProjectRoot,'--editor','--import','--quit') -Log (Join-Path $Out 'import.log') -TimeoutSeconds 180
foreach ($CaseName in @('packed_coverage_v3','packed_pile')) {
    Run-GameProcess -Exe $Godot -ArgsList @('--headless','--audio-driver','Dummy','--path',$ProjectRoot,'--script',"res://verify/focused/$CaseName.gd") -Log (Join-Path $Out "$CaseName.log") -TimeoutSeconds 60
}
./scripts/verify-buried-fixture.ps1
./scripts/verify-focused.ps1 -Case packed-campaign,core -Jobs 1 -SkipImport
```

The experiment passed 90 checks in 15.037 s of process wall time. The packed-pile regression passed 65 checks, the pinned fixture passed 40, and the 50k campaign trial and deterministic ledger cases passed. The setup column reports one CPU-side recipe build per seed. Process wall time includes startup, coverage sampling, ID and upload audits, fan landing, pickup and replay for all seeds. The Dummy rasterizer provides no rendered-frame or GPU timings. This run measured the clearance of the lane and fan landing positions. The switch-to-walkable active-simulation timing, collapse replay limit, native appearance and 100k frame budget remain open for the full Level 5 gate.

## Level 5 fan and single-collapse proof · recipe 4

The headless `--packed-chokepoint-proof` trial adds a supported paper strip across the reserved runway at X −1.5 to 1.5 m and Z 2.5 to 3.25 m. It borrows 180 of recipe 3’s 100,000 slots from tall columns while preserving above-eye coverage and the crest. The strip starts five layers high (0.35 m). At the original fan’s settle event, one top ID per column moves 0.75 m toward the station and drops to the floor. The four remaining layers are 0.28 m high, below the 0.30 m walking threshold. The station approach and the 240 original fan landing positions stay clear of the obstruction.

| Seed 4819, two fixed 60 Hz replays | Result |
| --- | --- |
| Confirmed E switch to first walkable physics tick | 169 ticks, 2.817 active seconds |
| Authored route | 2 m clearance, 10 m lane segment, 12.55 m along the lane from the far end to the apron turn |
| Packed redistribution | 36 exact top IDs, at most 0.801 m in 3D |
| Above 1.64 m, before and after | 2,672 / 4,428 scoring cells and 2,776 / 7,681 accessible cells |
| Crest and room | 2.52 m in the fixed 25 × 22 m dance floor |
| Settled IDs | 100,000 supported slots and ALL_LIVE records, 240 original fan IDs at their authored destinations, zero flights |
| Ledger | 101 exact packed IDs collected, including all 36 moved IDs, with $1 paid once and 1¢ carried |

The driver stages the remote and clears the loose runway through the ledger. It checks that the packed strip stops the player's approach across the runway, then sends E to the main scene and advances the actual fan timer and effects in fixed ticks. A pause does not advance the timer. After the first walkable tick, the driver walks the authored waypoints from the switch across the strip and into station range using the game’s movement method. It exercises packed picking through the pile aim and ledger, and starts and completes unloading through the main scene.

The proof uses its own `packed-chokepoint-proof-v1` save directory. The same atomic snapshot commits the fan flag and spent mask. The flag reconstructs the settled slot mapping on reload. The driver checks disk reload before the switch, during an interrupted fan with a torn staging file, after settlement and after payout. Both replays produce settled state SHA-256 `819ba08ae4caf6128ec3844b17f8c287b144bbe7309235e70d253e68d4e53536` and paid state SHA-256 `9c37f4de1fa361aca4d123784ec765f0225fc00887f14d940a0d472cb603ddca`. Hashes cover the ledger snapshot without its save revision, packed ID locations, and original dance-paper positions and heights. The log records every paid ID.

Run from the project root with Godot 4.6.3 and a fresh evidence directory:

```powershell
. ./scripts/common.ps1
$Godot = Get-GameTool
$Out = New-Evidence 'packed-chokepoint'
Run-GameProcess -Exe $Godot -ArgsList @('--headless','--audio-driver','Dummy','--path',$ProjectRoot,'--editor','--import','--quit') -Log (Join-Path $Out 'import.log') -TimeoutSeconds 180
Run-GameProcess -Exe $Godot -ArgsList @('--headless','--audio-driver','Dummy','--path',$ProjectRoot,'--script','res://verify/focused/packed_chokepoint.gd','--','--packed-chokepoint-proof',"--save-dir=$Out/save") -Log (Join-Path $Out 'proof.log') -TimeoutSeconds 60
```

The proof covers the staged seed 4819 trace. The packed shift takes effect at settlement, with the original loose paper providing the gust animation. The experiment refreshes the affected ALL_LIVE chunks in place. The proof compares every live instance record and all 36 relocated collection poses with a fresh view in both presets. Rendered appearance, the native settlement frame, the separate 100k performance gate, and a full fresh-save exported route remain unverified.

### Native settlement-frame benchmark · opt-in, staged

`scripts/verify-packed-chokepoint-native.ps1` measures the recipe 4 settlement frame through the real main scene. `verify/focused/packed_chokepoint_native.gd` extends the proof above and runs all 43 of its checks unchanged. It draws one frame per fixed 60 Hz fan tick, so tick 169's four-chunk relocation is followed by its own frame. The headless proof's hooks are no-ops, and it still draws no frames.

The runner defaults to a **headless rehearsal**. Each preset case uses `--headless`, Dummy audio and its own `--save-dir`. Six fault checks confirm that each gate refuses. The main scene rejects `--packed-chokepoint-native` unless the SceneTree script is this harness. The headless proof rejects the native flag. The harness requires the native flag and a preset, rejects `--native-window` on a headless display and refuses an existing proof save. The runner also checks that the 43-check count holds, that both cases reproduce the documented settled and paid hashes, that the player shift in `user://shift-v2` is unchanged and that case saves hold only `packed-chokepoint-proof-v1` and `packed-trial-v1`.

`-Native` is the explicit flag for windows. It writes a no-focus `override.cfg` and removes it in a `finally` block. It launches the GUI build once per preset: Normal at 1920 × 1080 and Low at 1280 × 720, with Dummy audio and vsync off. It uses the foreground kill, outside memory sampling, `WM_NCHITTEST` passthrough probe and cursor-clip comparison from `verify-packed-pile-native.ps1`. The main scene keeps the pointer free under this harness. Each process runs both replays. The replay whose preset matches the window is marked `measured`. Its Low replay also disables MSAA, accent lights and the spotlight on the renderer only, so the ledger hashes stay equal.

```powershell
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1             # headless rehearsal + faults
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1 -Native     # visible run, needs a lead opt-in
```

The `confetti.packed-chokepoint-native/1` `result.json` keeps three blocks apart:

| Block | Contents |
| --- | --- |
| `gameplay` | Proof checks and failures (expected 43 / 0), seed, fixed dt, both replays' ticks, movement and settled and paid hashes |
| `native_checks` | Window flags, pointer, ALL_LIVE upload coverage before and after, renderer readback of all chunks before and the refreshed chunks after (native only), measured settlement frame |
| `performance` (`gated: false`) | Per replay: 120 warmup frames, 169 fan frames, 120 after frames. It records frame interval, viewport GPU and render CPU time, draw calls, primitives and objects, plus `settlement` (tick, tick CPU, `relocation_usec` from `refresh_recipe_cells`, chunks, uploaded bytes). It also has the settlement frame with the worst GPU time of the next three frames, ±30 raw frames, cold stalls above max(33.3 ms, 3 × fan p50), memory before the fan and after settlement, and snaps (native only) |

`summary.json` is the evidence receipt. It records the revision and dirty paths, the Godot binaries and their SHA-256 hashes, cases, faults, hash match, isolation, host and the reproduce command.

#### Packaged entry · headless, opt-in

Godot release templates ignore `--script`. A probe on the `2407a4a` candidate started the usual main scene, which exited 2 with the reserved-flag error. The exported game therefore has its own benchmark entry, and that entry needs a file written next to the executable:

- The harness declares `class_name PackedChokepointNativeBenchmark`. `verify/focused/packed_chokepoint_native_entry.tscn` is an empty `Node` scene.
- `-Package <exe>` copies the exact candidate into the evidence folder, checks its SHA-256 and writes an `override.cfg` beside the copy. The override sets `application/run/main_loop_type` to the harness class and `run/main_scene` to the entry scene. It also adds the no-focus settings when `-Native` is passed. The copy and the override are removed in a `finally` block, and the candidate itself is never launched.
- The default package cannot pick up the entry, because the export filter excludes `override.cfg`. Without the override, the package starts `main.tscn` under a plain SceneTree, and the main scene refuses `--packed-chokepoint-native`. The default UI, the pointer, audio and user saves are unchanged.
- The harness refuses any main scene other than the entry. This prevents a live `main.tscn` from running underneath the proof. A native window also requires `display/window/size/no_focus` from the runner's override, in both source and package runs.
- An empty `run/main_scene` is not an option. Godot refuses it with "no main scene defined", and in a release build that refusal is a blocking alert.

Every packaged launch is headless and uses Dummy audio, its own `--save-dir` and its own `--log-file`, so the console and engine logs are separate. Each launch has a 60 s timeout. Six package faults run against the copy, each with an explicit override state:

| Fault | Override | Expected refusal |
| --- | --- | --- |
| `package-default-rejects-native-flag` | none | exit 2, reserved-flag error from the main scene |
| `package-entry-rejects-live-main-scene` | harness with `main.tscn` | "is not the benchmark entry" |
| `package-entry-requires-native-flag` | entry | proof gate |
| `package-entry-rejects-window-flag-headless` | entry | "needs the runner's no-focus override.cfg" |
| `package-entry-requires-preset` | entry | proof gate |
| `package-entry-requires-fresh-save` | entry | proof gate |

`result.json` gains a `runtime` block. It records `exported`, `debug_build`, the executable, the entry scene, the main loop type and the main scene. For `-Package` cases, the runner requires `exported`, the entry scene and the harness class. `scripts/verify.ps1 -ChokepointBenchmark` runs the package mode on the candidate it has just exported and checked at startup. It records `packed_chokepoint_package_headless` and the evidence path in `verification.json`.

```powershell
pwsh -NoProfile -File ./scripts/verify.ps1 -ChokepointBenchmark                     # one export, startup, packaged rehearsal + faults
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1 -Package <exe> -PackageSha256 <hash> -TimeoutSeconds 60
```

`-Package -Native` uses the same no-focus, passthrough and foreground watchdog path on the copied executable. It has not been run.

The headless rehearsal passed on the development host. The proof's 43 checks passed in both presets, settlement occurred at tick 169 with four chunks and the documented hashes matched. Rehearsal frame timings come from the dummy rasterizer, which draws nothing, so they are not performance evidence. The following remain unmeasured until a visible run: GPU time, renderer readback of the refreshed chunks, the settlement frame interval, cold stalls, VRAM, outside peak private bytes, passthrough hit tests, Normal and Low snaps and the overview camera framing. The visible benchmark runs the source project in the Godot 4.6.3 GUI build. The exported package has passed only the headless packaged rehearsal: `verify.ps1 -ChokepointBenchmark` at `f635d79` (candidate SHA-256 `8EE89493…A0BE`) passed Normal and Low at 43 / 0 with the documented hashes, plus all six package faults.

## Floor-matched paper sizes · opt-in, porous

The staged pile draws 0.24–0.40 m sheets. The loose floor scraps from `game/paper_view.gd` are 2.5–3 times smaller, the fan and relic bank papers about 1.5–2 times smaller. The pile also shows a darker palette. `PackedPileView.paper_scale` adds two opt-in profiles that take each piece's size, silhouette and color from that floor source. Launch them with `--packed-paper=bank` or `--packed-paper=floor` next to `--packed-trial`. The default stays `LEGACY`, because the smaller paper leaves the bank visibly porous over its unchanged collision columns (below).

| Source (Normal; Low × 1.12) | Long side of strip · torn square · disc · card · scalloped · plus, mm |
| --- | --- |
| Floor scrap, `paper_view.gd` base 82–136 mm, strips and cards × 1.24 | 92–156 · 72–121 · 74–124 · 95–158 · 78–129 · 67–111 |
| Fan and relic bank paper, × 1.68 (airborne and settled alike) | 156–261 · 124–206 · 125–207 · 160–265 · 131–219 · 113–189 |
| Pile `LEGACY` (staged) | 280–400 · 267–382 · 256–366 · 280–400 · 237–339 · 188–269 |
| Pile `BANK` | 159–264 · 125–207 · 123–204 · 162–269 · 133–220 · 117–194 |
| Pile `FLOOR` | 95–157 · 74–123 · 73–121 · 97–160 · 79–131 · 70–115 |

Measured as minimum-area bounding boxes of the floor atlas alpha at the floor shader's 0.38 cutoff and of the 16-rim pile polygons. At 1080p and 2 m the largest legacy sheet spans about 136 px, a fan paper 90 px and a floor scrap 53 px.

What the profiles change:

- **Size.** Each piece's half size is drawn from the floor recipe's 11 steps using the same random draw as the legacy radius, with strips and cards × 1.24, × 1.68 for `BANK` and × 1.12 in Low. Positions, orientation, shape, palette entry, fold, cover and IDs are unchanged.
- **Silhouette.** `floor_outline()` in `packed_paper.gdshader` follows the floor shapes. The card becomes the atlas's thin slanted slip instead of a 0.59-aspect rectangle. The scalloped square has scoops in its edges rather than pulled-in corners. The plus has rounded arm tips. The 16-vertex rim narrows the plus arms slightly, and Low's 8-vertex rim is coarser.
- **Color.** Native frames show the floor scraps at the palette hex (red ≈ 232, 74, 94) and the legacy pile at the linearized values (red ≈ 140, 6, 16), measured in `after-overview-normal.png` of the packaged settlement benchmark. Both profiles pass the palette unconverted, like the floor.
- **Motion.** Packed pickup flights reuse the drawn pose, so they shrink with the pile. The fan's airborne and settled papers already use one `paper_transform()` size. The giant near-camera sheets in the fan walkthrough frame (`p14-fan-moving`) are 0.26 m papers at about 0.4 m from the camera on arcs 0.8–2.0 m high. That is perspective, not a size multiplier.

### Porosity over the unchanged collision

One piece fills each 0.25 × 0.25 × 0.07 m slot. `scripts/packed_paper_scale_audit.py` renders ID passes of the exported records and marches every pixel's ray through the live column heights that movement and aim use. It reports pixels where the ray enters a column and finds no paper (**hole**), and pixels where the visible piece lies more than 0.5 m behind the column surface (**deep**). Seed 4819, 960 × 540, offline Blender reconstruction:

| View | Hole % legacy / bank / floor | Deep % legacy / bank / floor | Barrier floor visible % |
| --- | --- | --- | --- |
| Recipe 4 overview, Normal | 1.4 / 7.9 / 23.4 | 5.1 / 32.4 / 49.3 | 7.4 / 38.0 / 70.0 |
| Recipe 4 strip stance, Normal | 2.7 / 14.3 / 35.3 | 5.3 / 29.5 / 39.3 | 6.1 / 33.0 / 67.2 |
| Recipe 4 doorway, Normal | 2.8 / 12.4 / 29.8 | 8.0 / 39.2 / 49.9 | 9.4 / 43.6 / 73.8 |
| Recipe 4 overview, Low | 1.5 / 6.8 / 20.9 | 5.8 / 29.2 / 48.8 | 8.2 / 34.0 / 67.2 |
| Recipe 4 settled overview | 2.3 / 10.4 / 26.1 | 4.9 / 31.1 / 47.4 | 7.8 / 39.2 / 71.9 |
| 50k campaign cut | 2.2 / 13.1 / 39.1 | 5.0 / 31.0 / 36.1 | — |

The barrier column is the 0.35 m recipe 4 strip that stops the player before the fan. With `BANK` a third of it shows bare floor, and with `FLOOR` two thirds. The pile edges and cut walls read as sparse confetti that the player still cannot walk or aim through. That is invisible collision, so neither profile can be the default under the current one-piece-per-slot recipe. Every drawn piece remains an individual addressable ID. No filler or extra pieces were added.

Matching the floor size with an opaque look would need about 3–4 times as many pieces per volume for `BANK` and about 10 times for `FLOOR`, which matches the drawn area ratios, or thinner collision. Both are recipe and economy changes outside this renderer.

### Reproduce

```powershell
& $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/packed_paper_scale.gd -- <export-dir>
python scripts/packed_paper_scale_audit.py --export <export-dir> --blender <blender.exe> --out <audit-dir>
python scripts/packed_paper_scale_sheet.py <sheet.png> <sheet.json>
```

The proof (73 checks) runs as the `packed-paper` focused case without an export directory. Images are offline Blender EEVEE reconstructions with approximate lighting. `--native-color` encodes the shader output as the Compatibility frames display it. No native frame, GPU time or listening check was made for the profiles.

## Dense pilot · experimental, offline only

The `FLOOR` profile leaks because each 0.25 × 0.25 × 0.07 m slot holds one 70–160 mm scrap. `game/buried/dense_pilot.gd` measures how fine a lattice that paper needs. The pilot is a standalone 2.5 × 1.0 m bank with a 1.75 m crest, slumped shoulders and tapered ends on open floor at (0, 2). Its lattice pitch is a parameter. Each slot still holds exactly one scrap with a stable address: column x, column z and recipe layer map one to one to an ID. Poses reuse the packed pile's hash, tilt, fold and palette draws. Size comes from `PackedPileView.matched_half_size(..., FLOOR)` and silhouettes from the shader's `floor_outline()`. Only the lattice is scaled. Collision uses the live column heights of the same lattice, depth × vertical pitch. The cut peels every column whose center lies in a 0.8 m passage through the full bank. `dense_pilot_view.gd` uploads the live set to one MultiMesh with the packed paper shader. The game, its saves and the defaults never load either file.

| Trial | Pitch h / v | Slot density | Pieces | Cut IDs | GPU records | Spent mask | Records build |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline | 0.25 / 0.07 m | 1 × | 775 | 368 | 49.6 kB | 97 B | 1.5 ms |
| A | 0.125 / 0.035 m | 8 × | 6,182 | 2,203 | 396 kB | 773 B | 13 ms |
| **B, chosen** | 0.10 / 0.035 m | 12.5 × | 9,707 | 4,138 | 621 kB | 1,214 B | 19 ms |

Records build is the headless GDScript time to produce every live pose. One 960 × 540 offline Blender render takes 2.0–2.6 s at every pitch, almost all of it startup and room import.

### Holes in the marked interior

`scripts/dense_pilot_audit.py` renders ID passes with FLOOR silhouettes and native color. It marches each pixel's ray through the pilot's live columns. A **hole** is a pixel whose ray enters collision and finds no paper. The audit marks two interiors. The **eroded** interior is the collision mask less an 8 px band at 960 × 540. The **solid** interior holds rays that stay in live collision for at least 0.30 m. It excludes rays that only graze the stepped crest, shoulders and tapered ends. Seed 4819, standing eye at 1.64 m. Hole percentages for 1 × / 8 × / 12.5 ×:

| View | Eroded, uncut | Solid, uncut | Eroded, after cut | Solid, after cut |
| --- | --- | --- | --- | --- |
| Doorway 4 m, Normal | 63.5 / 3.8 / **0.74** | 65.1 / 4.2 / **0.81** | 63.1 / 3.7 / **0.71** | 67.3 / 4.7 / **0.94** |
| Front 1.1 m, Normal | 60.5 / 6.2 / 2.35 | 54.4 / 3.0 / **0.64** | 64.7 / 7.6 / 3.12 | 57.2 / 3.5 / **0.67** |
| Oblique, Normal | 57.0 / 4.1 / 1.13 | 55.0 / 2.8 / **0.69** | 70.3 / 8.3 / 3.74 | 66.1 / 5.5 / 1.89 |
| In-cut stance, Normal | 58.0 / 9.0 / 4.60 | 51.3 / 3.6 / **0.88** | 65.3 / 12.3 / 6.80 | 55.5 / 4.5 / 1.13 |
| Doorway, Low | 59.5 / 2.6 / **0.45** | 61.2 / 2.9 / **0.51** | 59.4 / 2.5 / **0.39** | 63.7 / 3.3 / **0.57** |
| Front, Low | 56.8 / 4.9 / 1.82 | 50.2 / 2.1 / **0.42** | 61.5 / 6.2 / 2.42 | 53.3 / 2.6 / **0.41** |

The 8 × trial never reaches 1%. The 12.5 × trial meets the 1% budget at the doorway in both presets and in 10 of 12 solid-interior views. It misses after the cut on the oblique view (1.89%) and the in-cut view (1.13%). The remaining holes are slivers on the outer crest and shoulder treads of the two cut walls, where the top piece of a short column covers only part of its 0.1 m tread. The eroded mask fails up close because its fixed pixel band is about 1.5 cm deep at 1.1 m and keeps those grazing treads. The 12.5 × pitch is chosen on measured holes, but the threshold is not met everywhere, so the pilot stays experimental.

After the cut, 98.7–99.6% of the emptied passage floor shows bare tile at 8 × and 12.5 ×, and 100% at 1 ×. The rest is fringe from the walls: at 12.5 × the furthest remaining scrap reaches 17 mm into the passage, and at 8 × it reaches 85 mm. No removed ID appears in any after-cut ID pass. Visible paper outside the collision columns stays at 0.3–1.7% of collision pixels. Only 1.7% appears in the Low doorway view after the cut. Visible piece centers more than 0.25 m inside collision drop from 14–28% with the 1 × lattice to 5–17% at 12.5 ×. That is depth seen between scraps, not a hole.

### 15.6 × pitch and an exposed-edge pose · still short of the budget

`PITCH_15X` keeps the 0.10 m column and tightens the vertical step to 0.028 m (15.625 ×). Sizes, silhouettes, IDs and collision follow the same rules. The views, cameras, cut, masks and Blender settings match the table above. Seed 9173 repeats the 12.5 × and 15.6 × trials. Fresh 12.5 × renders of seed 4819 reproduce the earlier `holes.json` exactly.

| Trial | Pieces | Cut IDs | GPU records | Spent mask | Records build | Upload | Refresh after cut |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| B, 12.5 × | 9,707 | 4,138 | 621 kB | 1,214 B | 19.4 ms | 22.5 ms | 12.1 ms |
| C, 15.6 × | 12,139 | 5,175 | 777 kB | 1,518 B | 24.8 ms | 29.1 ms | 15.9 ms |

Times are medians of three headless runs with seed 4819. Upload covers poses, encoding and the RenderingServer calls on the headless dummy renderer, not GPU time. Seed 9173 builds 12,132 pieces at 15.6 ×. An offline Blender render takes a median 2.58 s for beauty and 2.12 s for ID at 15.6 ×, compared with 2.50 s and 2.07 s at 12.5 ×.

Solid-interior hole percentages, 12.5 × / 15.6 ×:

| View | 4819 uncut | 4819 after cut | 9173 uncut | 9173 after cut |
| --- | --- | --- | --- | --- |
| Doorway, Normal | 0.81 / **0.47** | 0.94 / **0.64** | 0.96 / **0.44** | 1.14 / **0.62** |
| Front, Normal | 0.64 / **0.49** | 0.67 / **0.67** | 0.90 / **0.49** | 1.06 / **0.78** |
| Oblique, Normal | 0.69 / **0.33** | 1.89 / **0.87** | 0.83 / **0.42** | 1.94 / **0.98** |
| In-cut stance, Normal | 0.88 / **0.54** | 1.13 / **0.78** | 1.29 / **0.69** | 1.63 / 1.22 |
| Doorway, Low | 0.51 / **0.30** | 0.57 / **0.49** | 0.62 / **0.22** | 0.78 / **0.33** |
| Front, Low | 0.43 / **0.34** | 0.41 / **0.49** | 0.65 / **0.32** | 0.76 / **0.54** |

At 15.6 ×, every seed 4819 view meets 1%, with a maximum of 0.87%. Seed 9173 misses on one view: the in-cut stance after the cut, at 1.22%, with 2,808 of 230,248 solid pixels. The after-cut oblique view sits at 0.98%. The 15.6 × pitch is therefore not accepted. At 12.5 ×, seed 9173 misses on five views.

The eroded mask stays separate and fails up close at both pitches. At 15.6 × it ranges from 0.11% to 6.73%, and 7 of 12 views per seed exceed 1%. These are the front, oblique and in-cut views. At the doorway it is 0.11–0.37%. About 71% of the eroded holes in the failing seed 9173 in-cut view lie in the top quarter of the frame. They are on the outer crest and shoulder treads of the two cut walls, which are the same slivers as at 12.5 ×. After the cut, 97.2–99.0% of the passage floor shows bare tile. The furthest remaining scrap reaches 18–19 mm into the passage. Paper outside collision rises to 0.5–2.3% of collision pixels. No removed ID appears in any after-cut ID pass.

One exposed-edge pose rule was tested and rejected. The top live piece of each column lay at the minimum 0.06 rad tilt, centered on its column. It kept the same ID, shape, size step, spin, palette and fold. The rule changed exactly the 250 top records before the cut and 160 after. It raised the solid-mask hole count in all 24 views, by 0.003–0.093 points, and seed 9173 in-cut after the cut rose to 1.30%. Centering removes the overlap that jittered top scraps gave the neighboring treads. The rule and its `p15xe` trial remain at commit `8f68c6a` for reproduction and are not in the pilot. The pilot keeps the higher pitch by itself.

### What the proof checks

`verify/focused/dense_pilot.gd` (focused case `dense-pilot`, 84 checks over four pitches) runs per pitch:

- The same seed rebuilds identical records, and another seed changes them.
- Every ID maps to one address and back. Each ID is drawn once.
- Every drawn size is a FLOOR step for its shape in Normal and Low. The dense trials cover every step. The half sizes are 50.8–84.3 mm for strips and cards and 41.0–68.0 mm for the others.
- Before the cut, the bank blocks a 0.28 m player radius walking through it.
- The cut removes exactly the IDs addressed in the passage and marks them spent. Live plus removed equals the initial count, and no removed ID is drawn.
- After the cut, the passage is walkable and the bank still blocks 0.8 m to the side. Every column outside the passage keeps its height.
- The spent mask alone restores the identical cut bank on a fresh recipe.
- The MultiMesh upload carries exactly the live IDs before and after the cut.
- Every drawn piece's center lies over its own collision column and below its live height.
- Peeling one column's top re-poses only that column. The cut re-poses no piece outside the passage.

Rerendered ID passes are pixel-identical.

### Limits and next data

- All images are offline Blender reconstructions. No Godot frame, GPU time or native check was made.
- The pilot is a single bank on open floor. It is not part of the dance-floor recipe, the save format or any economy.
- At 12.5 ×, a 100k-piece room would hold about 1.25 M IDs at the same volume, and about 1.56 M at 15.6 ×. The packed pile's record, mask and chunk costs scale with that number.
- The pilot has no chunks. Its view rebuilds one buffer of at most 12k instances. Locality is proven per column, not per chunk.
- Neither 15.6 × nor the flat, centered top rule meets 1% on every solid view for two seeds. The open data is a pitch closer to the plan's 23 × estimate on the same views and seeds, or a top-piece rule that adds coverage without removing the jitter overlap.
- Near-camera fan sheets are a separate perspective issue. They are outside this pilot.

```powershell
& $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/dense_pilot.gd -- <export-dir> [--seed=9173]
python scripts/dense_pilot_audit.py --export <export-dir> --blender <blender.exe> --out <audit-dir> --jobs 3 [--pitches p12x,p15x]
```

Use absolute paths. Blender resolves relative output paths against its own working directory. Six parallel renders crashed one Blender process with an access violation on the development host, and three ran cleanly.
