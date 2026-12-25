# Confetti Afterparty · Tour checkpoint 1

Scope is local Grand Tour play on Windows at 56d904866a968827a9ccd98bdf3a70d571cdb1ab, clean master, origin Dytschgo/confetti-afterparty. Parent candidate e127db0 has identical game and assets. Only docs and the external benchmark changed. Preserve the original hotel rubric in hill-climb.md and the visual review in visual-quality-hill-climb.md. This is a separate readiness measure, never an art rating or a continuation of the old numbers.

## Decision

Baseline 59–80 (79% known). Alternate baselines 59–80 and 61–80 respectively. Four actions matter immediately. Show unsaved progress even after a reward and let Esc retry. Exercise real write failure and recovery in isolation. Stop sending unchanged aim data every tick. Reject malformed high-generation saves before indexing their fields. Keep the trial on the current save format, original metallic panels and existing nine rooms. No new dependencies, pushes, distribution changes or live player writes. Old isolated builds remain the rollback.

## Frozen TC1 criteria

Five binary criteria in each track. Each true earns 20 in the track, false zero, unknown spans both. Weighted sum on 100. Product/testing/performance/reliability use 40/25/20/15 for visible player value and the cost of missing data loss. Also compute 55/20/15/10 and 30/35/15/20. Three weighted points matter. Below 60 rebuild, 60–79 improve, 80–89 promising, 90+ target. Only the lower endpoint counts. Always block a candidate for a new payout, save, pointer or game-route regression, skipped critical logic checks or any change in the nine scripted removal totals. Unmeasured timing blocks speed and hardware claims and promotion. Compare timing only on matching hosts, 3 serial runs with <=15% CPU before and after each, identical seeds and settings. Reject >5% median regression across qualifying per-run worst-room p95. No timing exception grants release permission.

| Track | Ordered criteria and baseline | Proof |
|---|---|---|
| P | 1110? · Unload at the station and travel, take a second path through the gallery and earn Q once, rotate and dismiss a find without a second reward, persistent unsaved signal through motor success and key dismissal with retry guidance, 4/5 new players find a station and explain Q unprompted | tour-contracts, tour-gallery, tour-entry, fault fixture, external first-use observation |
| T | 1110? · All focused cases, injected duplicate detected for the correct reason, 3/3 consecutive isolated critical subsets with no retries, dedicated Grand Tour write-failure regression including retry, median subset <=15 s on quiet host | verify.ps1, source-negative.log, T runs, recovery case |
| F | 110?? · Windows export <=155 MiB, <=256 visible flights and zero left after release in all nine rooms, <=1 brush submission per material on 120 static ticks with live changes preserved, worst 1080p Normal p95 <=16.67 ms and p99 <=25 ms on RTX 3060, first frame <=5 s and working set <=512 MiB on that card | package, B runs, game/scale/grand_tour.gd _show_target and stationary probe, external host |
| R | 11110 · Reopen interrupted save, conserve spent IDs across reload, prestige retained across lap, exact paid balance after restart, recover readable prior generation from valid digest but missing required motor or malformed skill data | tour, scale-field, core, malformed fixture |

Testing assesses fault detection. Product assesses visible behavior. Reliability assesses the saved state. Coverage includes hardware fit only under F. This offline game has no hosted service, analytics, or remote account path. Release provenance and listening remain separate gates. Most anchors are direct deterministic observations. Failures P4, T4, F3 and R5 start from source inspection of _buy_motor overwriting the failure, no targeted test, unconditional per-tick uploads, and unchecked d.motor and d.skills reads. Reproduce against old code before accepting fixes.

## Execution order and disproof

All four are ready locally under prior authorization. Select by prerequisite first, then expected weighted gain with equal effort, then safety. Each forecast is one binary step if successful and zero if rejected. Under base weights P4/T4/F3/R5 yield 8/5/4/3. UX weights yield 11/4/3/2. QA weights yield 6/7/3/4. All intervals overlap zero. QA moves testing first and recovery ahead of rendering. Always create the red fixture first, then handle recovery and UX, then rendering. Independent reviewers can challenge contracts in parallel. Serialize overlapping writers and all timed runs. Keep each change reversible as a local commit.

1. T4. Simulate a file instead of a save folder within the test fixture. Reject a test that passes unchanged on old code. Avoid a mock-only result.
2. R5. Bound checks before converting fields. Use the prior generation on a bad candidate and refuse two invalid records. Reject any loss of supported legacy data. No migration.
3. P4. Persist retry guidance until a successful save. Avoid a modal on every autosave. Reject replayed payments, lost in-memory purchases, or a notice concealed by later messages.
4. F3. Cache last submitted brush across ticks, invalidate on room rebuild, compare movement, full bin and stop. Reject stale lighting or an optimization that loses aim updates. This measures submission count only.

## Six levels

Each level enters with the preceding proof unless explicitly exploratory. Local safety improvements can run before hardware gates.
0. Pin project, older art decisions, raw observations and known unknowns. Exit with reviewed TC1.
1. Enter on identified failures. Exit with all four local changes verified and the complete suite and isolated package green.
2. Enter with stable saves. Exit with both hardware thresholds and the quiet test budget, no regressions. Get real RTX 3060 access and include a cold process, memory peak and AMD follow-up before minimum requirements.
3. With stable pacing, prototype a looping shortcut in a second venue. Compare a fixed station return route, require 25% fewer walking ticks and every paper cell still accessible over ten seeds. Discard a path that bypasses the contract. Check voluntary exploration with five first-time players.
4. After identifying the dominant pulse cost, try incremental surface updates on the worst 100M route. Require 10x fewer submitted bytes over 300 frames with identical exposed IDs, no stale cuts and p99 <=25 ms. Reject before engine work if an offline changed-record audit cannot support 10x.
5. With bounded streaming cost, trial two connected 100M halls with independent saved masks. Cross the threshold ten times including an interrupted transfer. Require exact balances and IDs, <=512 MiB working set and no transition over 100 ms after warmup on target. Discard the streaming design on any duplicated payment. Test whether players return voluntarily to finish the previous room.

Stop this local foundation wave at verified level 1 with no remaining eligible TC1 defect, or log an evidence blocker. Reopen on a reproducible failure, external machine, user observation or newly qualified timing. No replacement of installed playtest. Later level experiments require their stated entry evidence.

## Review freeze

TC1 drafted separately after clean baseline. Independent Astra reviews accepted the arithmetic and local wave with conditions. Standards requires persistent visible HUD, true Escape path, whole numeric checks and legacy defaults. Spec requires both slot orders, bad pairs, autosave backoff and stationary material updates after stage changes. Keep old files untouched on failed read. No timing credit from first samples, which have pre-load but omit post-load. A held-out reverse-order test and a manual 720p review guard the implementation.

Red evidence on unchanged game files with new fixture only, evidence/focused-20261212-033326-937ee6/tour-recovery. Motor and key warnings vanished, missing motor raised an invalid key error, and a dictionary in skills caused an int conversion error. The previous disk balance was intact. Existing write-failure coverage in the hotel did not exercise these paths.

## TC1 local decision · 12 December 2026

Keep the local candidate at ecc1373 available separately. Retain the installed game and earlier launcher. The two records in [tour-climb-results.jsonl](tour-climb-results.jsonl) pin the builds, suite IDs, per-room removals and run IDs. All raw paths below start at the local evidence directory. Test saves were isolated. Nothing was published.

| Decision | Direct observation | Base points |
|---|---|---|
| T4 keep | Red fixture at e4dc5ed on unchanged game code. New recovery case passes 50 checks, including forced I/O failure after replacing a directory with a file. | +5 |
| R5 keep | Both slot orders exercised for six malformed inputs including valid checksums and missing motor. Refusing two damaged records leaves both hashes intact. | +3 |
| P4 keep | A motor purchase and key find preserve retry guidance after another notice. A real Escape event retries the write. The reopened motor, key and balance match. | +8 |
| F3 keep | The old setter counted 120 writes on each of three materials over 120 fixed ticks. The new probe counts one on each. Movement, suction, release, full bin and a room reload also check shader values. | +4 |

The old setter reproduction in climb-dec12/old.log uses the pinned Grand Tour script with only the calls wrapped for counting and current dependencies. This proves the call count only. The integrated run at focused-20261212-033847-695fba passed 33/33, including the Encore audio fixture. Its first run had 45 functional checks pass but engine resources still live at shutdown (focused-20261212-033604-ac4c1a). The fixture now waits for queued changes before releasing players and allows an extra 200 ms after release. Error detection remains enabled. The negative control in verify-20261212-033842-78d7d4/source-negative.log detected both repeated payout failures.

Independent final spec and standards reviews had no blocking objections. The spec review led to live material checks, and a stale second warning was reproduced in focused-20261212-033818-b5e690 before removing the redundant transient in ecc1373. The standards review called for repeat evidence on delayed teardown.

### Benchmarks and limits

The exact Windows export passed headless startup and tour-rehearsal-20261212-033941-f3a1d7 in both presets. The external sweep probe ran on a private Windows desktop with Dummy audio in Normal at 1920×1080 on the RTX 5070 Ti. Compare B0–2 to C0–2 for collection totals, flight bounds and drainage only. No room's removal count changed. The probe exits nonzero if any flights remain. The three critical test subsets on each side (T0–2, U0–2) ran serially without retries. Commands are in tour-climb.json and local CPU observations in climb-dec12/samples.jsonl.

Exclude the elapsed times. The first batch omitted post-run load, and the trial's sweep runs all exceeded the quiet CPU threshold. Neither faster rendering nor minimum hardware support is established. Level 2 requires paired quiet measurements and a target GPU. P5 still needs an observed first-use study. The local test does not rate sound quality or visual polish.

Three additional paired Encore and recovery runs passed without engine errors in focused-20261212-034235-27509f, focused-20261212-034239-3f17cb and focused-20261212-034242-d00031. Fixed waits can still be sensitive to host load.

The private-desktop Windows test in express-100m/recovery/1280x720-layout captures warning.png and saved.png on the same executable. The test used a staged workbench purchase, temporarily blocked path and pause/resume calls. A first synthetic purchase before layout (1280x720-verify) placed the cash badge over the objective. Waiting for the menu to lay out placed the actual debit under the wallet. The test checked the restored motor and $50. The separately verified Escape input is in the focused case. This was not a complete interactive walkthrough.

Level 1 passes locally. The 147,915,160-byte package grew by 7,688 bytes. Peak in-flight count was 254 on both sides and all flights drained. Base and UX ranges moved from 59–80 to 79–100. QA moved from 61–80 to 81–100. Each lower bound gained 20 with the same unknowns P5, T5, F4 and F5. The base lower bound of 79 remains in the improve band. No promotion. Reopen when matched hardware, five first-time players or a new reproducible issue is available.
