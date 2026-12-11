# Confetti Afterparty hill climb

Frozen model v1. Starting revision 2b6d3f4bf79014104429223a5cc62599a625c369 on clean master without a remote. The two starting files provide no playable journey, verification command, or game persistence. Product, testing, and reliability score 0. Performance is unmeasurable until the first export. Baseline 0–20 with 80% known. Independent kickoff review confirmed the starting state and requested full-clear photo checks, separate low-tier thresholds, quiet-host comparison, and explicit UI handoff. Lead self-review incorporates these corrections below. User authorized production after this review.

## Frozen scorecard

Each row has five independently observable anchors worth 20 points each. Missing anchors carry a 0–20 interval. The weighted sum retains all dimensions. Compare pinned revisions under the same run procedure, and treat three weighted points as meaningful. Guardrail failures invalidate an acceptance decision regardless of total. Alternate weights change neither guardrails nor per-anchor scoring.

| Dimension | Weight | Five anchors |
| --- | ---: | --- |
| Product | 40 | Hand pickup and unload loop, vacuum and exercised upgrade, room gate plus displayed relic, fan relocates and player clears lane, readable UI/photo/pause inspected and normal first attempt takes 2–3 minutes to tool and 10–15 minutes overall |
| Verification | 25 | Deterministic checks, negative exact-payout control, release normal-input progression through ending, restart assertions around transactions, screenshots and performance smoke in one bounded fresh-checkout command |
| Performance | 20 | Cold load <=5s, peak working set <=512 MiB, representative dense p95 <=16.7 ms, dense p99 <=25 ms, 50k stress p95 <=25 ms. Use 1080p default on representative mainstream hardware, worst workload per criterion, cold launch, identical seed, warm-up and samples. |
| Reliability | 15 | Recovery from incomplete snapshot, exact-once unload, stable IDs and state accounting, idempotent full-clear payments, reproducible export and audited public source |

720p low-tier acceptance target is dense p95 <=25 ms, p99 <=40 ms, 50k stress p95 <=33.3 ms, peak <=512 MiB, cold load <=8 s and readable floor. Low-tier is tracked separately. Record worst stall and load per run, quiet-host CPU, resolution, adapter, presets and count. No representative hardware claim from a high-end proxy. Score-bearing comparisons require three quiet repetitions same settings and workload.

## Sequence

| Candidate | Forecast gain in own dimension | Dependency and acceptance |
| --- | ---: | --- |
| UX1 lobby and two-room loop | +60 | First coherent loop and retained lobby export, then verified fan and room traversal. Revert content tuning if gate becomes unreachable. |
| QA1 deterministic and exported driver | +60 | Start alongside lobby. Fail deliberate duplicate payout, assert real input route, restart and capture diagnostics. |
| PERF1 compact grid and MultiMesh | +40 | Start with indexed model and compare 50k against dense. Reject extra complexity with no measured leverage. |
| REL1 transactional snapshots | +60 | Stable piece IDs before room content; recover newest complete state after interruption. Preserve last verified export. |
| UI1 Opus interface | included in UX1 | UI contract pinned before isolated handoff. Verify title, shop, settings, pause/focus, relic and photo in game. Temporary UI if provider fails. |

Base predicted gains in table order are 24, 15, 8, 9. UX-heavy 55/20/15/10 gives 33, 12, 6, 6 and baseline 0–15. QA-heavy 30/35/15/20 gives 18, 21, 6, 12 and baseline 0–15. QA trades first place with UX under QA-heavy but both start together and data integrity is a prerequisite. Forecasts earn zero measured points. Gains have ±20 points dimension uncertainty. Publish only after a separate source/history audit.

## Levels and finish

| Level | Entry | Exit |
| --- | --- | --- |
| 0 Baseline | Identified clean project and agreed audience | Reviewed four-track model and evidence gaps |
| 1 Foundation | v1 frozen | Lobby boots, earns first tool, and survives unload and restart. Capture first export measurements. |
| 2 Excellence | Verified lobby | Fresh-save route reaches the fan payoff, exercises upgrade and displays relic, confirms bonus and photos, reopens, keeps exact counts and payments, and has a local Windows export and audited public source. |
| 3 Differentiation | Fan route repeatable | Ten seed fan cases conserve every moved ID in the lane and a normal sweep leaves a readable stripe. Reject on any dropped ID. |
| 4 Exceptional | Dense room meets guardrails | 50k seeded stress workload keeps bounded effects and p95 <=25 ms on mainstream hardware. Compare by workload and reject optimization if tails worsen. |
| 5 Delusional | L4 measured and expansion authorized | Future 100k-piece prototype with driveable collector preserves counts and L4 frame budget. Disprove using the same workload driver. |

The delivery stop is the verified two-room slice and audited public source, with later ballroom and release work outside scope. Run all useful local verification even if permissions, hardware or review dependencies remain external. Keep build, saves and raw evidence local. Restart on guardrail regressions or newly available external evidence.

## Iteration decisions

| Local revision | Decision and evidence |
| --- | --- |
| `5bb18ae` | First runnable two-room candidate. The exported route reached the fan ending. A save read-offset bug, a full-clear caption format error and an assertion that stringified JSON numbers caused failures during development. The early candidate remained a diagnostic artifact. |
| `98afe5f` | Full first-playable baseline. The exported route, reopen, unload interruption, resumed payment and paid reopen all passed. Retained this standalone export while iterating. Hardened save staging and checksum validation, retried missing after-photos at cleared-room entry, and required exact bonus and decodable photos across restart. The independent static and screenshot reviews found the floor and payoff readable and requested a matched lane camera angle. |
| `e8a153b` → `6bd4c1d` | The fan rebuilt all instancing batches at first. Updating just the moved paper preserved the deterministic fan cases and full-scan query agreement. On the same RTX 5070 Ti at 1080p, the median of the three per-run worst fan frames moved from 72.5 to 14.7 ms. The highest per-run p99 stayed about 4.9 ms. Observed host utilization varied, so these are descriptive local results. |
| `6cf2e28` and later | Increased the first purchase to six bags following the accelerated route measurement. Added matched lane viewpoints and a normal-clock mode. The directed, normal-clock lobby check at `f1192b3` bought the vacuum in 1 minute 52 seconds. First-time exploration and overall pacing still need player evidence. |

Each benchmark records the executable hash, resolution, settings, piece count, host utilization, and samples locally. Use [the manifest](../verify/benchmark-manifest.json) to compare runs. The single development PC has a Ryzen 7 9800X3D, RTX 5070 Ti, and 64 GB RAM. Results on its low graphics mode cover visibility at that setting. Both representative hardware tiers remain an evidence gap.

