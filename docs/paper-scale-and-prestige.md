# Confetti Afterparty · Paper scale and prestige

## First wave

Pinned source is `2febf92`. The [packaged Level 5 fan run](visual-quality-hill-climb.md#packaged-level-5-fan-settlement) supplies matched Windows views, a 100,000-ID conservation check and targeted timing on one host. The pack uses nominal 280–400 mm paper diameters. The loose-paper recipe starts at 82–136 mm on the long axis before fan-lane and Low multipliers, and the legacy stack renderer applies its own 1.68 multiplier. Measure the actual silhouette bounds because the packed radius and floor atlas rectangle are different inputs. [Floor size recipe](../game/paper_view.gd) · [Packed size recipe](../game/buried/packed_pile_view.gd)

Muse Spark independently reviews the existing screenshots at the doorway, at the cut and after the fan. Opus owns a local, reversible art candidate. Start with the six approved floor silhouettes, shared world-size distribution and paper finishes. Use that scale from the floor through the heap, fan flight and nozzle intake. The stack gets its size from accumulation. It must still look deep and hold a freshly carved face made entirely of individual scraps. Measure rendered footprints in world units with camera distance held fixed. Inspect two matched presets and confirm that the paper the player sees agrees with the space their body and tool can reach. A porous miniature test can establish scale and density requirements, but stays experimental if it leaves invisible obstructions.

The expected first-wave gain is clearer paper scale. Acceptance requires measurable scale agreement, close and distant readability, a clean cut, exact ID and payout reconciliation and a paired renderer measurement for any default change. Preserve the verified build and current saves while work is experimental. The first wave ends at a reviewable candidate and a matched native check when a window is authorized. No new room or prestige implementation enters this wave.

### Independent art review

Muse found oversized angular pieces in the bank and cut walls, and near-camera sheets in the fan burst. The settled fan lane is the reference for both scale and palette. The six in-engine shapes are the regions and shader masks used by [PaperView](../game/paper_view.gd) and [its shader](../game/confetti.gdshader). The atlas image alone does not show the two masked shapes. Compare each shape at the same pose and size seed. Target no more than 5% footprint deviation from its floor counterpart in the same preset, including the airborne shape before its disappearance at the nozzle. Check perspective separately using matched camera distances.

For a dense pilot, render a matched piece-ID mask from the doorway, at the front face and inside the cut. Measure background visible through the intended solid-looking face in each view. Use 1% as the initial screen-space gap budget inside a marked bank interior. Inspect the edge separately, where gaps between real scraps are desirable. Failure at the current pitch is evidence to increase density or reshape the pilot. Keep banking, aim and collision backed by the same piece locations. The [offline dense pilot](packed-pile.md#dense-pilot--experimental-offline-only) measures this for FLOOR paper. At 12.5 × slot density it meets the budget at the doorway and fails it on two views of the cut walls. At 15.6 × it meets the budget on every view for one seed. A second seed misses on the after-cut in-cut view at 1.22%.

Both before/after player PNG pairs from the packaged run had identical hashes. The overview changed in both presets. The capture fixture now fixes both stand positions on the route and checks that the PNG pairs differ. Native confirmation is open. Muse also flagged overlapping fan status copy and fractional bag readouts; those are separate UX candidates. [Independent screenshot review](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3A58dd36d7-81bf-4430-9a01-cf86a6bb9500%3Adelegate-task%3Aconfetti-muse-paper-scale-native-v1)

### Floor-scale prototype

Opus measured actual silhouettes at 67–158 mm for loose paper and 188–400 mm for the original packed pieces in Normal. The new floor profile uses 70–160 mm silhouettes and shares the loose-paper palette. Vacuum flights inherit the new size. The large fan shapes in the native sample came from up to 265 mm bank pieces passing close to the camera. The fan already carries the same physical size into settlement, so its trajectories and bank scale warrant a separate visual test.

At the original spacing, offline rays saw through 23–39% of the floor-profile bank in Normal, including 67–74% of the barrier strip in the measured Normal views. The scoped test passed 73 checks. Opus kept the patch at `c2c9fa5` in its isolated branch because solid collision with that much visible open floor fails the art gate. No art points are awarded yet. The next isolated pilot tests two denser pitches in a smaller footprint with real collectible IDs and a cut all the way to tile. It must show overlap without masking collision gaps with decorative fill. [Scale prototype](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3A58dd36d7-81bf-4430-9a01-cf86a6bb9500%3Adelegate-task%3Aconfetti-opus-floor-scale-pile-art-v1)

The standalone 2.5 × 1.0 × 1.75 m pilot at `7236d74` compared 8× and 12.5× density. With 100 mm horizontal and 35 mm vertical spacing, the 9,707-piece bank measured 0.74% gaps at the doorway and passed 10 of 12 solid-interior views. The two after-cut views measured 1.13% and 1.89%. The stricter close-up mask still failed. The cut removed 4,138 IDs, exposed 98.7–99.6% bare tile across the trial cuts, and reopened from the saved mask. All 54 headless pilot checks passed. The art criterion remains open and the result stays experimental. A bounded follow-up tests 28 mm vertical spacing and a size-preserving change to exposed poses if needed. No native capture or GPU figures are available. [Density pilot](t3-thread://v2/950f5165-f55d-4ffd-9b15-4b87e10b4d15/thread:delegated-task:command%3Amcp%3Ad1ca7d9d-f36c-474b-b7b4-3e8bb53d37d4%3Adelegate-task%3Aconfetti-opus-floor-density-pilot-v1)

## Scorecard for the expansion

Each track has five 20-point anchors. Count evidence that passes at the pinned revision and show unknowns as a range. A conservation, old-save, invisible-collision or desktop-safety failure blocks acceptance regardless of total. Keep the existing ten-category art score separate.

| Track | Weight | Current range | Anchors in order |
| --- | ---: | ---: | --- |
| Product and art | 45% | 20–20 | Existing clear-to-fan payoff, unified scrap scale, readable dense cut, differentiated higher rooms, five distinct prestige payoffs |
| Tests and verification | 25% | 40–40 | Silent isolated runner, injected failures, automated 1M staged route, 100M bounded interaction replay, five-prestige end-to-end route |
| Performance and resources | 20% | 0–20 | Repeated quiet-host 100k acceptance, 1M frame and load budget, 10M streaming budget, 100M stress and storage budget, representative lower-spec confirmation |
| Architecture and saves | 10% | 40–40 | Stable piece IDs through settlement, exact-once unload and reopen, chunk reconstruction by recipe, bounded residency at scale, atomic prestige and legacy migration |

The baseline is 23–27/100. The alternate 60/20/10/10 art-heavy profile gives 24–26. The 35/20/35/10 scaling profile gives 19–26. Paper scale carries 9, 12 or 7 possible points across the profiles. A repeated 100k benchmark carries 4, 2 or 7 possible points. The scaling profile would tie those candidates by score. Paper scale stays first because the target size determines the density workload. These are candidate gains, with earned points pending review. Freeze after independent review and keep the exact benchmark inputs for each iteration.

## Six levels

| Level | Exit test |
| --- | --- |
| 0 · Baseline | Pin the executable, exact camera poses, source sizes and current score. Separate observed defects from missing proof. |
| 1 · One paper design | Floor, stack and airborne pieces share measured scale and recognizable shapes in matched views. Headless collision, save and payout checks stay green. |
| 2 · Dense cut | One pilot heap holds a human-height face at the approved size. Two presets show the same exposed piece set and a cut to bare tile. Follow the cut with a save and resume. |
| 3 · Million-piece room | One new authored room runs a million stable IDs. Prove chunk reconstruction and bounded active work, then clear a route with a tool that feels materially stronger. Match native measurements to a repeatable camera, cut and reopen trace. |
| 4 · Escalating shifts | A 10M fixture advances the streaming and memory gates. Five prestige routes unlock distinct capabilities. Verify reset, retained unlocks, cash and old-save migration, and time a non-prestige baseline against the prestige route. |
| 5 · 100M spectacle | Verify 100M seeded IDs and exact settlement, collection and payout across chunk boundaries, with fixed active memory, auditable saves and an exported finale route. Test on the development host and a named lower-spec host before calling it a supported scale. |

## Scale and machines

Use deterministic chunk recipes that give every scrap a stable address. Only keep chunks near potential visibility or interaction resident. The surface and each newly exposed layer draw genuine addressable scraps. Far or occluded pieces can be streamed out or rendered with simpler geometry without changing ID ownership. Never add per-piece scene nodes, physics bodies or callbacks. Never generate a second independently payable copy for motion or visual detail.

The current slots are 250 mm apart horizontally and 70 mm vertically. A candidate 80 mm horizontal pitch and 30 mm vertical pitch would give about 23 times as many slots in the same volume. This is a capacity estimate. Use the pilot to measure the overlap and pitch required for the approved scrap shape, then size the first room from those measurements.

Key saved IDs by room, shift generation and recipe version as well as local address. Prove the 1M case across compact, reload and resume before scaling the count. Verify that prestige rollback and old-save migration cannot give the same address two owners.

A 100M-bit flat mask alone is about 11.9 MiB. At the current 64-byte GPU record, uploading every piece at once would need about 5.96 GiB before overhead. Benchmark chunk-level compressed or sparse persistence under partial and complete clearance, and work toward a measured bound on peak load and dirty-chunk rebuild cost. Keep unload and prestige transactions recoverable when interrupted. Changing the recipe requires a versioned mapping before loading an old shift. Measure 100k, 1M, 10M and 100M at the same camera, graphics preset and movement trace per case. Log foreground and audio isolation, first draw, frame p95 and p99, worst stall, peak RAM and VRAM, touched chunks, save size and exact conservation. Quote targeted headless timings separately from shipped GPU evidence.

Start with the existing 100k frame gates as provisional budgets. For later cases, target 1080p Normal at frame p95 ≤16.7 ms and p99 ≤25 ms on the development reference and 720p Low at p95 ≤33.3 ms and p99 ≤50 ms on the named lower-spec reference. The 100M case must have explicit residency and memory caps measured before it becomes a room. Three quiet serial repetitions per configuration and a negative test for duplicate payout or missing exposed pieces are required to award the relevant points.

Throughput is part of the level design. Removing 100M in an hour needs about 27,800 pieces per second on average before travel and unloading. Reserve ordinary suction for precise cleanup, and unlock powered conveyors, a driveable collector and venue machinery that can prepare or take many independently accounted scraps as one bounded operation. Measure actual elapsed route time including travel, unloading and barriers. Keep a full clear optional at each room and let a cleared route visibly reveal a landmark or machine.

## Prestige

Working design is a soft gate. Five prestige resets are the intended path to the finale. A player can theoretically finish without prestiging, but the time cost should be measured and displayed honestly. Never make the first two-room slice require prestige. Clear the current shift and award one permanent currency transaction. Show the reset before committing it. Reset cash, normal upgrades and unlocked routes for the next contract. Keep the permanent tree, relics, photo album, accessibility settings and earned milestones. Save the shift transition and currency award together so reopening cannot duplicate either.

Give the five shifts different verbs and escalating rooms. The first gets a faster start and larger bag, the second opens wide-area suction and station handling, the third moves banks with venue equipment, the fourth introduces a driveable collector, and the fifth prepares an industrial finale. Branches cover collection shape, logistics, machinery and discoveries. Offer mutually interesting choices before higher-tier conjunctions. Scale payout and bag transfer so speed upgrades reduce trips as well as vacuum time. Retain meaningful upgrades between feature unlocks and record unlock time, trips, actively cleaned area and tool changes per shift.

Cap stacking percentage bonuses or make their returns diminish. Test the most efficient tree path against the intended pacing so a permanent bonus cannot erase the next shift's new machine or room mechanic.

At each rung, quash an experiment that makes the room feel thinner, forces long identical unload loops, loses or duplicates IDs, or justifies a new room only with synthetic counts. The current first-wave completion is judged on art evidence. The larger climb starts with the smallest viable pilot after that style is accepted.
