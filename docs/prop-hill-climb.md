# Confetti Afterparty prop hill climb

Starting revision `3e5d81a184e38092992561492e34e8dcd0dec93d`, clean on `master`, with `origin` set to the existing Confetti Afterparty project. This pass covers five props in the existing two-room slice. The parallel metallic UI uses a separate worktree. The ballroom, new mechanics, and publishing are outside this pass.

## Scorecard v1

Each criterion below is pass or fail and earns one fifth of its dimension. Unknown criteria retain their full interval. Compare under the same procedure at pinned revisions. Three weighted points are meaningful. A progression, persistence, legibility, export, or budget failure blocks promotion irrespective of score.

| Dimension | Weight | Five criteria |
| --- | ---: | --- |
| Product and visual clarity | 45 | One each for stage fan, cleanup station, Lobby Vac, Disco Skate and remote. A prop must be an authored 3D mesh with a recognizable silhouette, separated materials, and matching real-game captures at normal approach and close range. Match the selected artwork's graphite housing, brushed light metal, restrained teal, and brass or coral accents as the reference calls for. The station must remain identifiable in each room. |
| Verification | 20 | Deterministic checks, duplicate-payout negative control, Windows normal-input fan route, restart/transaction route, and a reproducible asset check that rejects a malformed GLB or missing named rotor. |
| Performance | 20 | At 1080p, dense p95 <=16.7 ms, dense p99 <=25 ms, 50k stress p95 <=25 ms, peak working set <=512 MiB, first draw <=5 s. Require three serial quiet samples for the pinned baseline and candidate. 720p low mode retains readable confetti and the gameplay cues. |
| Architecture and reliability | 15 | Retain anchor positions and boundaries, retain save schema and exact payouts, pin editable Blender sources or deterministic authoring script, isolate the rotor as a named node in the authored GLB, and document offline regeneration plus provenance for imported assets. |

The baseline in `game/venue.gd` uses procedural boxes and cylinders for the fan and station, a flat vacuum billboard, and a primitive skate with a nearby billboard. None reaches the authored-mesh criterion. The pinned run in `evidence/verify-20261211-133018-6dbaf6` passed the deterministic checks and caught the planted duplicate payout. Before the pending route and timing evidence, 72% of the scorecard is known with an interval of 14–42. Product is 0/100. Verification is 40–80, since the deterministic and negative checks pass, the route and restart are pending, and the GLB smoke check is absent. Performance is 0–100. Reliability is 40/100 for existing interaction anchors and save semantics. Blender source, a named authored GLB rotor, and regeneration are absent. Previous 1080p captures use an earlier revision. This machine is a proxy for mainstream and lower-spec hardware. Discard timings that overlap other builds or tool installation.

The station is a compact hotel service counter with a warm brass worktop, teal-painted steel doors, graphite kickplate, brushed handles, and a recessed illuminated unload slot. Keep the existing cleanup signage legible and the interaction footprint stable. Give the vacuum's station and equipped views the same cream-and-teal body, ribbed hose, and coral trim. Use the approved modern metallic item sheet for the other silhouettes.

## Wave order and sensitivity

| Rank | Candidate | Test and rollback | Forecast dimension gain |
| --- | --- | --- | --- |
| 1 | PROPS-01 fan and repeatable Blender export | In an isolated worktree, author the wheeled fan based on 17-stage-fan.png. Check named rotor transforms and silhouette, reach the fan and clear its lane, then compare dense and 50k timings. Revert the venue/model commit on a failed guardrail. | Product +20, reliability +40 |
| 2 | PROPS-02 prop smoke and malformed-asset negative control | Prove the validator rejects an injected missing rotor or malformed GLB, then run against the genuine assets. Keep the existing gameplay harness. | Verification +20 |
| 3 | PROPS-03 station, vacuum, skate, remote | Apply the fan's material and export workflow. Check both stations, pickup display, close silhouettes, navigation and visibility in 720p low graphics. Compare full Windows route and paired runtime budgets. Revert individual prop changes on failure. | Product +80, dependent on PROPS-01 |

Expected gains are hypotheses. The first ready production bet remains the fan under baseline (45/20/20/15: +15 vs +4), visual emphasis (60/15/15/10: +16 vs +3), and verification emphasis (30/35/20/15: +12 vs +7). Asset verification can start alongside it after review. The final four props are sequenced after the reusable fan pipeline even though the visual upside is larger. No score is awarded for a forecast.

## Six levels and finish

| Level | Entry | Exit |
| --- | --- | --- |
| 0 Baseline | Pinned two-room source and known public upstream | Reviewed criteria, runnable baseline and documented timing gaps |
| 1 Foundation | Scorecard reviewed | Blender can emit a self-contained GLB with an isolated fan rotor and a checked regeneration path |
| 2 Excellence | Foundation verified | All five meshes pass appearance checks. The full two-room Windows route and save transaction checks pass. A copy of a pinned baseline save reopens through normal input, and station approach, unload reach, and fan activation are exercised |
| 3 Differentiation | Level 2 build | Capture all five props at matched views in normal and low graphics, including the vacuum displayed and equipped. Verify the rotor moves independently of its grille through fan activation and reentry |
| 4 Exceptional | L3 evidence and paired baseline | Run the same dense/stress battery on the improved export without any regression greater than max(15%, 0.5 ms) at p95 or max(15%, 1.0 ms) at p99. If this fails, test material sharing, grime baked to textures, and renderer-side batching before making more props |
| 5 Delusional | L4 meets all thresholds and a new venue is authorized | A reusable modular prop kit authors ten scene variants and exports them through one reproducible command. An assembly spike must fit the existing 50k stress envelope or be dropped. No new venue work in this pass |

Stop this pass once Level 4 is verified for the five scoped props, or an evidence blocker prevents any further authorized independent work. Repeat the same isolated graphics route and benchmark after each integrated change that can affect a gate. Preserve the last verified export if a candidate fails. Reopen on an export regression, a budget miss, or a separately authorized expansion.

Base procedures: `pwsh -NoProfile -File scripts/verify.ps1`, `pwsh -NoProfile -File scripts/benchmark.ps1 -Exe <pinned-exe> -Revision <sha> -Dense`, and the same command without `-Dense` for 50k. Run both with `-Low` for 720p. Keep raw captures and builds local. Preserve the shipped collider extents, camera obstruction checks, station interaction zone, fan mechanics, and persistence. Record before and after captures with the existing driver and separately inspect prop silhouettes and floor readability.

Freeze after the PROPS-01 read-only review and corrections above. For each metric take the median of three per-workload results, then the worst workload median. Keep peak and worst-stall outliers in the report. Both the absolute caps and paired regression limits gate promotion. Capture a matched close-fan camera position in the dense workload on both variants. If that requires a driver-only patch, run the same patch against the pinned baseline and candidate, retaining explicit source and harness revision identifiers.

Group the four benchmark cases for each export with the same `-EvidenceRoot`. Save `provenance.json` in each root with `gameplay_revision`, `harness_revision`, `driver_sha256` (the benchmark driver), and `export_sha256` (the executable). Run `pwsh -NoProfile -File scripts/compare-prop-benchmarks.ps1 -Baseline <baseline-root> -Candidate <candidate-root>` to grade the median per-workload tail, memory, and first draw. Samples over 15% host CPU are retained and excluded. Replace each excluded sample and separately check that builds or other graphics processes did not overlap.

## Execution checkpoints

- PROPS-01 review corrections incorporated before delegation. The pinned Windows baseline passed fresh, reopen, unload interruption, unload completion, and paid reopen. It also passed all 82 UI checks and the smoke benchmark. Verification rises to 80/100. The known scorecard weight is 80%, with a 22–42 baseline interval pending quiet timing.
- Blender 5.3.1 from Blender Foundation runs locally from the checksum-verified portable archive after the MSI required elevation. The Sol high worker owns Blender sources, GLBs and venue integration. The lead owns the matched close-fan benchmark, baseline timing and promotion. The approved UI remains in Opus's separate checkout.
- The grouped baseline in `evidence/prop-baseline-20261211-133343-703f62` has three eligible runs for every case on the Ryzen 7 9800X3D and RTX 5070 Ti development PC. A 1080p stress run sampled 25% CPU and was retained as diagnostic data and replaced. The comparator passed the baseline against itself and rejected the planted close-fan p95 regression. Local performance earns 100/100 on this host, making the local baseline 42/100. The representative-hardware interval remains 22–42.

| Baseline case | Worst workload median p95 / p99 | Worst frame | Peak working set | Latest first draw |
| --- | ---: | ---: | ---: | ---: |
| 1080p · 1,380 pieces | 1.405 / 3.629 ms | 15.557 ms | 302.57 MiB | 835 ms |
| 1080p · 50,000 pieces | 2.725 / 4.795 ms | 20.767 ms | 275.77 MiB | 868 ms |
| 720p low · 1,380 pieces | 1.177 / 3.504 ms | 19.327 ms | 226.45 MiB | 822 ms |
| 720p low · 50,000 pieces | 2.475 / 4.860 ms | 19.831 ms | 261.96 MiB | 792 ms |

## Accepted outcome

The five authored props reached Level 4 at `918567f`. All appearance, verification and architecture criteria passed. The baseline save reopened with matching room masks, $1,733 and zero pieces in the fan lane. Blender 5.3.1 regenerated all five GLBs byte for byte. The fixed-view standard and low-graphics captures show readable paper and equipment, including the equipped vacuum, an independently rotating fan, and both cleanup stations. The local score rose from 42 to 100, with an 80–100 interval pending representative hardware. The props-only comparison is in `evidence/prop-candidate-20261211-135000-d2b902/comparison.txt`.

The separately approved metallic UI was integrated for Windows build `6cea313`. Full verification passed all 87 UI checks, all five gameplay and transaction phases, and all deterministic and injected-failure checks. The combined executable also passed all 48 paired workload and tail checks, with three eligible runs per case. The exact verified executable was promoted to `dist/ConfettiAfterparty/ConfettiAfterparty.exe`. The previous verified executable is retained with the local comparison evidence. One child run emitted a Godot `ObjectDB` warning on interrupt-phase exit. The final integrated logs did not reproduce it.

| Combined case | Worst workload median p95 / p99 | Worst frame | Peak working set | Latest first draw |
| --- | ---: | ---: | ---: | ---: |
| 1080p · 1,380 pieces | 1.517 / 3.678 ms | 19.282 ms | 246.74 MiB | 807 ms |
| 1080p · 50,000 pieces | 2.778 / 5.217 ms | 16.899 ms | 280.36 MiB | 934 ms |
| 720p low · 1,380 pieces | 1.346 / 3.289 ms | 18.574 ms | 233.46 MiB | 849 ms |
| 720p low · 50,000 pieces | 2.458 / 4.540 ms | 19.175 ms | 271.92 MiB | 861 ms |

Combined evidence is in `evidence/verify-20261211-140157-e3fe93` and `evidence/metallic-props-release-20261211-140157-d35529`. The acceptance run covers one development PC, an accelerated Windows walkthrough, and 16:9 rendering. First-time pacing, representative hardware and ultrawide coverage are open. The five-prop scope is complete. Reopen if a supported hardware tier misses its budget, a save or progression regression appears, or the modular venue work is separately authorized.
