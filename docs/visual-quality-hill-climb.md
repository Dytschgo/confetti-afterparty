# Confetti Afterparty · Visual quality hill climb

11 December 2026 · Next task after the first standard build is verified. The aim is a game that holds up from the doorway, at arm’s length, and while the player cuts through paper. Prioritize exposed hardware and the unfinished paper surface. Keep the existing crew, palette, room footprints, campaign IDs, first-tool pacing and stage-fan payoff.

## Pinned candidate and baseline

The first consolidated Windows candidate is source `90b0326496142e69cd7fcefc2a7419ec66d2b9c6`, SHA-256 `65E1D2A3D59DBDA0DE219A0C12A80BC86FFF5D4948ECBE7842AF6AAB961B5486`. Use the [consolidation receipt](consolidation-and-quality.md) for exact paths. Its eleven headless focused cases passed and the executable started and exited with Dummy audio. The installed build remains the previous verified one until full Windows acceptance.

Score each category out of ten using the existing [quality rubric](consolidation-and-quality.md). My provisional ratings use exact gameplay assertions and offline image evidence where available. A blank means a current native run, listening test or benchmark is mandatory before assigning a rating. It contributes 0–10 to the interval.

| Category | Lead score | Evidence and missing proof |
| --- | ---: | --- |
| 1. Architecture and hardware | 6 | The current dance-floor doorway establishes a coherent room with authored panels, stage and floor. Inspect actual brackets, wall mounts, fasteners and lamp housings up close in both rooms. |
| 2. Props and close-up detail | 5 | The fan, vacuum and station are recognizable. The vacuum wheels and simplified glove still read soft at the enlarged view. Check the complete prop circuits and replace visible geometry shortcuts. |
| 3. Materials and texture | — | The paper body uses large smooth color bands, which already reads poorly in Blender. Evaluate the material treatment in the actual renderer on both presets. |
| 4. Lighting and readability | — | The lighting code has explicit Normal/Low limits and the offline room reads clearly. Native floor contrast, reflection and presentational evidence are missing. |
| 5. Hands and machine animation | 6 | Head and hose motion were sampled across 108 positions, and the nozzle anchor and sleeve were checked across 130 poses. Inspect in-game sweep, release and first purchase while the player turns. |
| 6. Confetti depth and payoff | 4 | The 2.40 m bank and cut to bare tile work. The front and exposed cut read as a smooth striped barrier, and the 140 initially above-eye cells cover a small fraction of the room. |
| 7. Interface and feedback | 5 | Eighty-eight UI checks and logical cue tests passed. Need current 720p/1080p native legibility, especially small states, long labels and the bag bar. |
| 8. Sound and mix | — | Cue dispatch and resource checks pass under Dummy. Timing against visible actions, captured master peak and listening approval are open. |
| 9. Progression and reliability | 6 | The merged source proves standing vacuum, old save, payout and fan routes in staged cases. The exact candidate still needs full exported normal-input progression and first-player pacing. |
| 10. Performance and stability | — | Scoring fixture and comparators are checked. Current native frame, load and memory measurements are missing. |

My baseline is **32–72/100**. Muse Spark independently reported **29–73/100**, agreeing that the tall-bank surface is the main visible defect. The starting gap to 90 is at least 18 points on my evidence. No category currently earns 9. Keep the original buried-venue score separate. [Independent review](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3A58dd36d7-81bf-4430-9a01-cf86a6bb9500%3Adelegate-task%3Aconfetti-consolidation-muse-quality-baseline-v1)

## First quality wave

| Candidate | Change and constraints | Proof and rollback |
| --- | --- | --- |
| Q1 · Build the volume from individual pieces | Replace the visible body and sparse surface sampling with individually addressable, batched paper geometry throughout the bank. Use original confetti shapes and the screenshots as references for density and overlap. Keep support, aim, collision and the canonical collection rules authoritative. Opus owns the efficiency prototype. | Match seed 4819 doorway, 1 m close-up and cut views. Reconcile live IDs with available instances at 50k, stretch to 100k and show freshly exposed individual layers. Measure packed bytes, dirty-chunk work and native timings before accepting the renderer. Keep the existing 1×3 m strip and source suites green. Retain the previous playable executable during the experiment. |
| Q2 · Remove exposed model shortcuts | Inspect both rooms at ordinary standing height and close up. Inventory brackets, mounts, tubes, stage supports, trim, hinges, vacuum wheels and other visible hardware. Replace the worst three actual defects first and reuse the existing material palette. | One labeled before-and-after close shot per repair plus game-distance view. Verify anchor, interaction and performance preservation. Rank by player exposure and visual effect at the 77° camera. |
| Q3 · Native verification views | Use the desktop-safe release runner in a permitted Windows session. Capture the entrance, stage, station, gate, lighting corners, props and controls in Normal and Low. Keep visible and audible modes separate. | Current revision and same-camera comparison receipts, no focus or cursor takeover, no audio in a silent run. Missing consent or missing hardware leaves claim blank. |
| Q4 · Protect presentation and follow-through | Reuse current bank, foley and save checks. Listen in a separately selected run, finish unresolved benchmark bindings, and time the same scripted trace. | Preserve the player route and payouts. Use captured master peak and quiet native render evidence to unlock blank ratings. Roll back any meaningful capability or performance regression. |

Q1 and the read-only part of Q2 are the first independent art tracks after verified consolidation. Q3 provides acceptance evidence for both. Q4 can prepare fixtures in parallel and runs quiet measurements serially. The lead owns the verified export and score. A visual reviewer independently checks fixed views before acceptance. Use Opus when focus, readability or motion still falls short. Give the user visible checkpoints before a major look is frozen.

The user explicitly requested Q1’s efficiency prototype from Opus while consolidation verification is still in progress. Per-piece geometry is required in the interior as well as on the starting surface. Low may simplify meshes and materials. Culling must have a geometric reason such as being outside the camera frustum or being fully occluded. The previous 6,000/12,000 visible quotas are historical tests for the old bank. Leave their evidence intact and version the new renderer’s workload and scoring contract once measured. If mapping all pieces individually requires a new campaign density or economy, plan a deterministic migration that preserves prior payouts and existing cleared work before wiring it into gameplay.

## Levels and finish condition

| Level | Exit |
| --- | --- |
| 0 · Baseline | Exact candidate, provisional ten scores, independent review, and unmeasured categories recorded |
| 1 · Evidence | Verify the standard build and collect repeatable native shots and a safe test workflow |
| 2 · Visible repairs | The bank reads as paper in matched views and the three highest-priority visible hardware shortcuts are replaced |
| 3 · Coherent look | Both rooms, gameplay props and tool motion have consistent materials and illumination in Normal and Low, with each rating measured |
| 4 · Standard | At least 90/100 and at least 9/10 for architecture and props. A full verified playable export, save and frame/resource gates all pass |
| 5 · Durable quality | Repeat the release proof after the next 15-change consolidation, retain the visual scores and independently review remaining close-up risks |

If an asset pass is valid headlessly but native acceptance is blocked, keep the latest verified executable and record the specific evidence gap. The next standard build should retain the room-height and machine-cut goals from the [buried venue plan](buried-venue-hill-climb.md). Start the production part of this task after consolidation, and stop this visual pass once its gates clear or permitted evidence is exhausted with no useful independent work left.

## Native Windows checkpoint

The clean `16448e23bdcd123d44c6b987bd8e0323b9f01755` Windows candidate passed `pwsh -NoProfile -File ./scripts/verify.ps1 -Visual -RealTime`. The executable SHA-256 is `12128CCBD1ED245FEFAF185E26697CDA17D6097B2FB87C6A4DC700F627F84589`. Retain it under `evidence/verify-20261211-172350-dec9ab/candidate/` as the native gameplay reference. The existing executable in `dist/ConfettiAfterparty/` remains the installed fallback while the replacement for the striped campaign bank is verified.

All eleven focused cases, packaged startup, and all five native walkthrough phases passed. The fresh automated route bought the first vacuum in 1:54 and cleaned the fan lane in 5:29, both at normal game speed. The phases also checked pause and settings, the first stat upgrade, the lobby photo reward, the gate, the relic and remote, and exact-once payout after closing mid-unload and reopening. This is automated route timing. The first-time human playtime remains unmeasured. The Windows foreground observer took 4,898 samples during the five routes without finding the game in the foreground. Godot reported a free pointer at every phase exit. All runs used Dummy audio. The final console logs are free of warnings and errors after stopping the audio players and letting the mixer release playback before exit.

The same run's 1,380-piece smoke on Windows 11, Ryzen 7 9800X3D and GeForce RTX 5070 Ti at 1280×720 Normal showed a highest workload p95 of 1.98 ms, p99 of 4.11 ms and a worst frame interval of 15.79 ms. Peak process working set was 259.5 MiB. First draw was 828 ms on the engine clock. These are application frame intervals for a single smoke run. Lower-spec performance, presentation scaling, GPU timings and the packed-pile load remain open.

| Category | Lead score | Native evidence |
| --- | ---: | --- |
| 1. Architecture and hardware | 6 | The lobby gate and true booths hold up at close range. The club ceiling still needs believable suspension and the stage curtain needs depth. |
| 2. Props and close-up detail | 5 | The skate's laces and charm and the remote's controls read under native lighting. The central fan looks shallow behind the grille and the vacuum wheel face reads as a flat disc. |
| 3. Materials and texture | 5 | Normal and Low views show separate terrazzo, tile, wood and upholstery finishes. The roughness and geometry of the curtain and hero hardware still flatten the finishes. |
| 4. Lighting and readability | 6 | The rooms have distinct warm and cool lighting. The paper and gate target remain readable in matched Normal and Low captures. The empty ceiling makes the club lighting feel detached. |
| 5. Hands and machine animation | 6 | The straight nozzle and paper in flight appear in the native relic-drift capture. A fixed-camera, real-time motion review still needs to cover suction, release and the fan's running profile. |
| 6. Confetti depth and payoff | 4 | The native fan sweep reads clearly, and the small paper drift leaves bare tile. The current tall campaign bank still reads as striped slabs. |
| 7. Interface and feedback | 6 | Real 720p menus, bag, prompts and room progress work on the native route. 1080p evidence comes from the UI harness. |
| 8. Sound and mix | — | Cue dispatch and clean audio teardown pass under Dummy. Audible sync, balance and headroom still need a listening capture. |
| 9. Progression and reliability | 7 | The normal-speed Windows suite reaches the ending and preserves the shift across interrupted and completed transactions. The packed-pile campaign and human pacing are open. |
| 10. Performance and stability | — | The exact export passed the 1,380-piece smoke. The agreed dense workload, Low performance and lower-spec host remain unmeasured. |

The updated provisional score is **45–65/100**. Keep the performance and audio categories open until the required evidence arrives. The stage fan, roof supports, and curtain are the first three art repairs from the close native inspection. The review's earlier stepped-slab finding concerns the old confetti bank. The booths already have upholstered backs and piping. The review ranks the ceiling mounts first, then the fan's pitched blades and motor detail, then tinsel depth and trim. [Native wide review](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3A58dd36d7-81bf-4430-9a01-cf86a6bb9500%3Adelegate-task%3Aconfetti-native-windows-art-review-v1) · [Native hardware close review](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3A58dd36d7-81bf-4430-9a01-cf86a6bb9500%3Adelegate-task%3Aconfetti-native-hardware-close-review-v1)

Opus's individual-piece prototype was integrated as an additive scene at `0af2326`. All 63 silent checks passed again in the main checkout. The 50,000-piece and 100,000-piece variants have crests of 2.38 m and 2.52 m, with 561 and 1,901 of the 4,428 scoring cells above the 1.64 m camera. The taller preset currently meets 43% above-eye coverage. The Level 5 target remains 50%. The baseline vacuum yields 40–48 second cuts in the prototype fixture against the 20-second target. Native rendering and a campaign trial proceed in separate worktrees. Keep the all-live renderer, preserve old save and fan routes, and give each new piece a positive value in fixed-point payout tests before enabling the trial by default. [Prototype notes](packed-pile.md)

## Individual paper and club hardware follow-up

The testable 50,000-piece campaign trial is integrated at `779c874`. Its focused campaign check cut to bare tile in 11.80 modeled seconds and verified fixed-point payout, save isolation, the fan lane and the ending. It remains opt-in with a separate save directory. The native normal-input campaign and the rendered after-photo are still open. [Campaign launch and test notes](packed-pile.md)

The Compatibility shader fix preserves full IDs across the two binary16 custom channels. All four native reruns at `935e0ff` passed with exact IDs read back from the renderer and zero record mismatches. At 100,000 pieces, the cut removed 1,473 unique IDs and left 98,527. In 1080p Normal on the RTX 5070 Ti, the doorway measured GPU p95 0.81 ms and frame-interval p95/p99 9.36/18.14 ms. The host reported 60% CPU load before that case. This run confirms rendering correctness on that machine. A quiet comparison and lower-spec hardware measurements remain open. See `evidence/packed-pile-native-20261211-174937-943b18/`.

The curtain, ceiling mounts and fan hardware were captured together in 38 native Normal and Low images at `ae0ff10` with the pointer-free capture fixture from `e438960`. The foil depth, fixture supports and pitched blades read in both presets, and the capture script verified that the rotor starts and resumes after re-entering the room. See `evidence/native-club-hardware-20261211-174744-253f78/`. The certified Windows gameplay fallback stays separate from these art and trial changes until the next exported walkthrough.

The 50,000-piece trial passed the full exported walkthrough at normal speed on clean source `3d0d030e17f167604ba98dac3970635ddd61f7f9`. Candidate SHA-256 is `EB0FCDF34EF1A1AC48FEE05A282A289B5031311578BE687254BBA63DF4D205B2`. The scripted route bought the vacuum in 1:53, removed 1,525 individual pieces from the cut in 12.87 wall-clock seconds, and paid $15 with 25¢ retained. The reopen phase reached the fan ending with the same 48,475 live packed IDs and an empty fan lane. A separate staged near-clear save verified the one-time bonus and photo pair. All 12 silent focused cases, all four rehearsal phases, and all four native phases passed. This is an opt-in release candidate. The quiet lower-spec benchmark and full 50,000-piece human pacing remain open. See `evidence/verify-20261211-182735-4e5c0c/`.

### Resume checkpoint

At `79aac96`, all 13 silent focused cases, the four 50,000-piece rehearsals, and the exported package startup passed together with the five British narrator recordings present. The candidate SHA-256 is `24F38A401DDB208AEBA6338F3B5E49D1E250F825AD2167AF15728DA8B7879634`. This run was headless with Dummy audio, with no new native rendering or listening evidence. See `evidence/verify-20261211-193430-b0faad/`.

Built-in ImageGen produced a Lobby Vac detail reference for the recessed hub, tire, shell joins and hose collars. The Blender pass and a bounded 100,000-piece layout experiment are in disjoint worktrees. The experiment must preserve saves, fixed room size, all individual paper IDs and safe routes while approaching at least 50% above-eye coverage. [Art reference and prompt](art-direction.md#lobby-vac-hardware-reference)

Recipe 3 cleared the above-eye coverage gate at `d0f220e`. Across 12 seeds, 60.34–62.69% of the fixed 4,428 scoring cells started above 1.64 m, with 2.45–2.59 m crests. The 90-check proof, existing packed-pile proof, pinned 40-check fixture and 50k campaign and ledger checks passed on the integrated branch. The new layout concentrates paper into less total floor area. Its coverage percentage applies to the scoring mask. The 50k campaign and the 100k stress launch retain their existing recipe. The next experiment starts with a genuine chokepoint and times the fan opening the route, with bounded redistribution and replay checks. See `evidence/packed-coverage-v3-integrated-20261211-194021-89eb61/` for the integrated proof.

Recipe 4’s staged fan proof now includes a four-chunk settlement refresh at `4bdca8f`. In six seed-4819 headless replays per version, median view CPU time fell from 182.12 to 1.28 ms and submitted bytes fell from 8,147,712 to 114,816. The separate model step still takes 26.64 ms median. These intervals exclude GPU transfer, drawing, and the save checkpoint. The integrated 43-check proof matched all live records and moved pickup poses against a fresh view in both presets. All 13 silent focused tests and packaged startup passed on the same clean revision. See `evidence/packed-settlement-integrated-20261211-195731-f09ab9/` and `evidence/verify-20261211-195745-64eb5a/`. Native continuity and the measured settlement frame remain open. The opt-in native fixture is being prepared separately.

The opt-in source benchmark at `2407a4a` passed the Normal and Low headless rehearsals, matching replay hashes, and six fault controls. The ordinary Windows export passed silent startup. An attempt to run the same harness from that export with `--script` loaded the normal main scene and exited 2 at the benchmark guard. The packaged benchmark needs an explicit entry point. No visible run was made. See `evidence/packed-chokepoint-rehearsal-20261211-200922-1278f3/` and `evidence/packed-chokepoint-export-probe-20261211-201042-924e38/`.

The packaged entry passed on the clean `239c345` export with SHA-256 `02B0E6AA0B0CD24A01F3BBED06815A885B450AA1706EE6E2E1FCFA48311C1244`. The default startup, 13 focused cases, both packaged rehearsals and six package fault controls passed under Dummy audio. Normal and Low rehearsals each passed 43 gameplay checks and seven harness checks, with the documented hashes and isolated saves. The executable is staged in `evidence/verify-20261211-203045-fcce15/candidate/`. The package rehearsal receipt is in `evidence/packed-chokepoint-package-rehearsal-20261211-203108-34561f/`. Actual frame data and rendered comparison require the explicit visible benchmark.

### Packaged Level 5 fan settlement

The approved muted Windows benchmark passed on clean revision `f4b3d61`, candidate SHA-256 `9AD4B9C30BC06DDD16CC53F8C930D440B1E7C81C288D084A5DE2DBD61FAE51C2`. An initial run counted Godot's default `-1` visibility value as a mismatch in 70 unallocated chunks. The readback now resolves that value to the allocation count and still checks every chunk. All 13 focused cases and six package fault controls passed after the fix. Each native preset passed 43 gameplay checks and 19 native checks. Mouse passthrough held, neither window took focus, and the player save was unchanged.

On seed 4819, the fan opened the route at tick 169 (2.82 simulation seconds). All 100,000 live IDs were conserved, 36 moved, four chunks refreshed, and 114,816 bytes were submitted to the renderer. The route is traversable after settling. The remaining band of paper still looks like a low barrier in the matched overview.

Windows 11, Ryzen 7 9800X3D, RTX 5070 Ti, Godot Compatibility. Frame intervals are uncapped wall-clock measurements from the staged fan scene.

| Preset | Fan p95 / p99 | Settlement frame | Fan worst, tick 1 | Warmup worst | View refresh | Peak working set |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Normal 1080p | 1.68 / 32.20 ms | 32.20 ms | 423.97 ms | 579.81 ms | 0.84 ms | 369.3 MiB |
| Low 720p | 1.63 / 28.90 ms | 28.90 ms | 139.02 ms | 601.00 ms | 0.83 ms | 368.2 MiB |

The first fan tick includes a large outlier in both presets. This targeted measurement gives one run per preset on one machine. The separate repeatable 100k workload and lower-spec performance targets remain open. Evidence and matched screenshots are in `evidence/packed-chokepoint-package-native-20261211-203738-63a63c/`.
