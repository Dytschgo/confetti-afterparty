# Local consolidation ledger

## C03 · requested checkpoint · reviewed and held

Reconstructed since installed b9f0dfa. Earlier work did not retain a per-PR tally. The following are 15 local feature groups for review, grouped by independently testable outcome. This is a retrospective checkpoint, not a claim that 15 hosted PRs existed or were reviewed. Each group includes its tests and subsequent fixes. Docs alone do not count. Counting restarts with the first independently reviewed work after this checkpoint.

| Unit | Accepted scope under verification | Source anchors |
|---|---|---|
| 01 | Input between ticks and station-to-door Tour | 665eac2, 6ebf4b3 |
| 02 | Gallery, Room 101 and interactive discovery viewer | c28cdaa, b700e43, 700e19f |
| 03 | Clock portals, room furniture and lighting | 9dd99ad, e127db0 |
| 04 | Save recovery and contact updates | a6cc83f, ecc1373 |
| 05 | Garden pass and Winter station shortcut | 458262c, c9d1a26 |
| 06 | Ocean dispatch | 6b4ab93 |
| 07 | Arena, orrery and Aurora cleanup milestones | 65e6ae9, 80b474e, d55be7d |
| 08 | Arctic, tower progression and Void suction | 7b34ecc, f83fe70 |
| 09 | Shockwave visuals and mix | b33b521, fd71a20, 0e2fbc8 |
| 10 | Shared workshop and four upgrade tiers | 5d91aaf, 12d2ecb, a6c036d |
| 11 | Foundry Night Key and parallel chunk rebuilds | fcf67f2, 9527ad5 |
| 12 | Express Piston, train timing and replay | 343d204, a07cba8 |
| 13 | Three linked passage routes, rewards and returns | 8e56b2a, 3387ff5 |
| 14 | Boarding signs, inspectable parts, individual pumps, labs and moving panorama | d0fa1ad, e0ed06c, c22e3fa |
| 15 | Tidal marine life, lighting review and balance measurement | 8b656f9 |

## C03 first review · held

15 of 15 local groups reviewed together. No hosted PR total inferred. Current standard b9f0dfa remains unchanged. Corrections and capture tools belong to C03 and do not tick the next batch. Archive the previous standard with manifest before any future local swap.

Original clean build 8b656f9. SHA-256 46C916664FACE968FA986217AB262E28778B69C0F4867B73234CCA0C663BA321. Evidence and eight movie hashes under evidence/whole-game/review.md and c03-audit.json. See Opus-review.md, Neon-review.md, Muse-review.md and Grok-review.md in that folder for the original independent reports. Scores in rubric order. A dash means unmeasured.

| Reviewer | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | Bounds | Access |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Opus |7|7|6|7|–|6|7|–|5|–|45–75|Extracted stills across all eight MP4s and checked audio meters|
| Gemini Neon |7|7|7|7|8|7|7|–|5|–|55–75|Seven videos with game mix, hotel stills and logs|
| Muse Spark |7|8|7|7|7|8|8|–|7|–|59–79|Two silent movies, selected stills and chapter indexes|
| Grok |5|6|5|6|5|6|6|–|6|–|45–65|Timed stills and logs across eight movies|

All four recommended holding the candidate. Confirmed rank-four Ember promotion message was wrong at 28M, though the 60M requirement and onward travel were correct. See branches-2c72f73aabe6. At 313 s the hotel count masks part of the rear sign. At 37–49 s in Normal passages the sea needs depth, varied schools and convincing glass. The 0.299 m minimum measured swept fish clearance rules out an actual dry-hall intersection in the tested orbit. The apparent Tour balance difference was a time offset. All nine per-room result objects match. At handoff 8 s the first Big Sweep pip is active and $510 is the second-tier cost. Ownership should be more explicit.

## C03 confirmation · local playtest only

Candidate f4d685b, SHA-256 1948DDE9ABD2CF6DF098DFD9E6A56CEA480D2E369A16D8F9F4551BACC9DEC0B9. See evidence/whole-game/confirmation.md and scripts/whole-game/README.md. The new shared eligibility check leaves prices, thresholds, saves and promotion choices intact. All 84 focused cases passed. The 139-check branch replay at branches-64f9d78f248b directs rank four to the exit in Ember and still offers promotion for a full Tidal clear. Zero drift in ten train loops per preset. No promotion pending human mix, lower-end, progression and quality evidence.

All four independently confirmed the corrected Ember and Tidal behavior. Their local reports are in evidence/whole-game/{Opus,Neon,Muse,Grok}-confirm-review.md. A blank rating expands the range by ten points. These are independent judgments with different levels of access. Do not average the bounds into a score.

| Reviewer | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | Bounds | Access |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Claude Opus |–|–|–|7|–|7|7|–|8|–|29–89|Gate pair and two Tidal stills. No playback|
| Gemini Neon |7|7|7|8|7|8|8|7|8|7|74|All eight movies with game audio including both hotel parts. Mirrored train logs reviewed|
| Muse Spark |7|7|6|–|–|6|7|–|7|–|40–80|Four stills, all chapter indexes and branch results|
| Grok |6|6|6|7|–|7|7|–|8|6|53–73|Stills across all eight and branch receipts. No playback|

Neon supplemental review covered both hotel parts and the mirrored Ember replay logs. In part 00 at 00:18 and part 01 at 02:32 the unload interrupts the station hint. Part 01 at 02:12 cuts the overtime line, and at 01:32 the gust ends while the fan keeps turning. The sack crosses the left screen edge and station text collides with progress. Both train traces match with zero drift but p99 reaches 28 ms on the test GPU. No lower-end performance claim.

**Disposition** Held. Do not promote. See evidence/whole-game/confirmation-audit.json for the exact clip hashes. A 1× scripted hotel clear of the lobby and fan lane is not a 100% dance-room clear. Handoff confirms Big Sweep I with a 0.87 m radius. Both Tours have identical results for all nine rooms including purchases and $308,165 final balance. They use accelerated field pulls between interactive opening and ending passes. Hero art, slow-route balance, speech interruptions around menus, visible hotel sign overlap at 313 s and lower-end hardware remain open. The Velvet visit order 1/3/2 is scripted, not mandatory. Human 2–3 hour completion is unproven.

## C04 · 15 / 15 locally reviewed changes

Integrated on master from t3/reef-preview-c04 in sibling confetti-afterparty-reef-preview. These are local review units. No promotion. Preserve the separate C03 package. Corrections and measurements for an existing unit do not increment the count.

| Unit | Scope and reviewer | Evidence |
|---|---|---|
| 01 | 9cabe3d Tidal art, light and duet. Muse Spark reviewed both presets via stills and logs. | Main evidence/whole-game/reef-final. Entry shows distant whales. Glide and reef shots are guided. Improve the runner crop and empty right porthole. |
| 02 | 0b59949 and 2da72e2 depot storage, progression and save validation. Independent Astra sound and economy reviews. | Preview tour-upgrades 316 checks and tour-pacing. Rank zero with Motor IV and Bag IV keeps 6.4M capacity from Aurora through Express. Never share the enlarged save with older builds. |
| 03 | bfc3acd Supplies ownership and next price. Astra economy review. | Preview workshop-play and workshop-repeat. Confirm inherited Big Sweep I on the live handoff. |
| 04 | b3a2816 and 2da72e2 speech scheduling and first introduction. Astra economy review. | Preview voice, narrator, tour-contracts, recovery and Ocean route. An early snapshot changed pristine rooms. Store introduction state on the Tour record instead. |
| 05 | 371d73b hotel countdown inside the existing progress strip. Astra economy review. | Preview UI 106 checks. Six-digit packed trial and alternate aspect ratios still need fit inspection. |
| 06 | aa60407 attached pouch and guarded station and Port Mail launches. Astra economy review. | port-dispatch 77 checks. Normal native port-b9fb09e, 32 snaps, 18 chapters, $99 and $100, no dropped capture samples. |
| 07 | b9fb09e fan powered only during the gust. Astra economy review. | Fan 69, foley 64 and music 20. The accelerated hotel-b9fb09e ending shows OFF. Audible pause continuity unverified. |
| 08 | a992437 Glass Undertow pump-two crosswalk. Astra sound review. | service-routes 303 checks. At 0455ef3 both private lane captures cross the open grate in both directions. The third pump still gates the Pearl Impeller. |
| 09 | a992437 and 0455ef3 Claim 101. Astra circles review. | claim-ticket 89 checks plus gallery 100. Three portraits, Ocean dispatch, conductor callback and old mask 7. Intervening clears staged. |
| 10 | a4af4c1, 0455ef3 and 7bf47e0 Rail Collector. Astra sound review. | ride-collector and ride-game. Real pickups and braking in ride-0455ef3 revealed offset rings and a handheld HUD. Corrected in 7bf47e0 along with the hotel door toast. |
| 11 | 2d739d5 prestige eligibility and next stop. Astra review. | Rank four skips Ember for Tidal. Verify the names at both gates in the branch run. |
| 12 | 9a1f072 load, brake and traction sound. Independent Astra audio review. | collector-audio fixture. Check mixed game channels in the full route. |
| 13 | 27eec82, 3368ad9 and 474d45d parked collector. Astra review and two follow-ups. | The original ride could show a boarding prompt across a blocked path. A 1.25 m travel cap then left a 1.4765 m gap at (8.30, 8.15). Focused run 114316-770c7b at clean 474d45d passed 169 checks and 2,115 parking poses per preset with telescoping jacks. |
| 14 | 7037071 and 9470adf Ember guidance. Independent Astra recheck. | G and the pin share a live target after the central column is empty. Shutters and the displaced ring retain priority. |
| 15 | 23ca48a and a79c94d side-window whale dive and living portholes. Astra review. | Reef checks include seabed anchoring. Verify visibility during the walk without the insert cameras. |

Clean Windows preview 2da72e2200e4c7d41d772d3a9cb55fac3b4ca4f8, SHA-256 316302AEB0CC74FB7F2007198EAB1AC356833342D30591C38960440DDA1DE8DC. Preview evidence/verify-20261212-105638-cfcb1a, focused-20261212-105642-b73959 (84/84), tour-rehearsal-20261212-105822-17ce93 (both presets). Close the batch at 15 or earlier on direct request. Keep all public release and installation decisions separate.

The 1× hotel-2da72e2 capture finished five phases with no dropped samples. See c03-voice.json vs c04-voice.json in evidence/whole-game. 6/25 to 24/25 voiced windows match the station instruction. The random overtime line did not meet the detection threshold on this run. The ending matched 10/10. The first handoff probe had a parse error. Corrected handoff-fd7e17e54d90 confirms Big Sweep I, the 0.87 m radius, speech finishing in Supplies and no repeat on reopen. The transient door notification can still cover a sign after the countdown moved.

Preview b9fb09e68ba2fb6b9c31812b0ea642154a342256, SHA-256 293FE259C52B01389F6DE53F6B64A4533A3F74A7F5D84697114734790B9C8E01 passed 84 focused cases, startup and both nine-room rehearsals at verify-20261212-110322-11ef69. Fresh hotel-b9fb09e is accelerated 3× and cannot prove real-time sound alignment.

Clean preview b0c455e9895d24580c7bfb38a6ddf0274543a505, SHA-256 53DA37C59FE56A771CEAE905D53069BB73F062C10341A8A83A2831657788737A. Evidence in the preview checkout under verify-20261212-112008-a11078, focused-20261212-112012-dbf750 and tour-rehearsal-20261212-112152-5dad14. A prior run failed the near-rest rotor speed assertion. Measuring the blade direction resolved quaternion roundoff. Three isolated fan passes, then 87/87 focused cases, package startup and both nine-room rehearsals passed.

Master evidence/whole-game/ride-b0c455e shows 322 ticks per preset, 1,097,712 collected and 98,902,288 live. The collector stopped from 6.8 m/s in 1.445 m and reversed 1.606 m through 0.704 radians without extra pickups. The profile restored after dismount. Staged loadout and scripted input. See normal/collector/04-steer.png for the centered intake and seated HUD. No claim of real-time frame pacing.
On the same b0c455e export, lane-b0c455e completed 1,788 ticks in each preset. Both walks reached the north and south markers with [0, 0, 640] remaining and the main contract untouched.

The b0c455e preview also passed an isolated Winter Garden round trip in each preset. In 636 simulation ticks, the first boarding granted a shockwave and 3,900 scraps survived a reload before transfer. Repeated boarding granted no additional charge. The station paid $3 once. See `evidence/whole-game/garden-b0c455e`. On-foot `evidence/c04-ride-b0c455e-*` records ten wraps per preset, zero reflection drift and the identical 33,849,472-piece sweep. Worst wrap was 17.148 ms Normal and 17.264 ms Low. Both had 12 of 1,677 samples above 25 ms. Seated `collector-train-2e4b62da63d7` collected 6,087,312 per preset. Windows RTX 5070 Ti, private desktop and 60 fps cap. These are engine observations on one machine.


### C04 frozen game and replay

Local Windows build `b50bfc798a52ed81f9e860e6f6793e2593160f79`, SHA-256 `DB9FFA04DCBF14DF8E42B7E511C65A5AD60D635F9043D22BB95CC01723CC7CDF`. Use [the isolated launchers](../evidence/verify-20261212-114747-461ed2/PLAYTEST.md). Source and startup, 90/90 cases in focused-20261212-114751-9234bf, two packaged nine-room rehearsals in tour-rehearsal-20261212-114938-823d6d and the 70-worktree reconciliation passed. The installed b9f0dfa and the earlier C03 build remain available. No replacement or distribution.

The local evidence directory `evidence/whole-game` contains c04-input.json, c04-review.md, c04-audit.json, c04-timeline-results.json, c04-levels.json and the split-file index c04-parts.json. The 26 original movies span 1,500.5 seconds, with 427 chapters and zero reported timing mismatches. The isolated Master track is stereo. The strongest encoded true peak was −4.2 dBTP. Machine measurements cannot establish perceived dialogue or listener comfort. For reproduction see [capture and audit commands](../scripts/whole-game/README.md).

| Evidence | Scope and outcome |
|---|---|
| c04-hotel and handoff-4613cf426cf3 | 1× synthetic hotel route with fan ending, reopen, interrupted $8 transfer and paid reopen. Club had 810 of 1,380 at the ending. Walked 8.715 m to the exit, entered Sunrise, retained Big Sweep I and completed the introduction through Supplies. |
| tour-333f4222e598, tour-d62be89dc2cf and branches-38a2f81d8b8d | The two Tour ledgers match on nine rooms, 414M, five promotions and medal mask 511. Middle segments use bulk pulls. The 139 branch checks cover rank-four Ember giving the exit and Tidal offering the achievable full sweep. |
| c04-ballroom and c04-garden | Assisted Sunrise at normal simulation speed with no bulk pulls. 732 primary sweeps, 236 empty and 15 productive bursts. $365 remained before choosing the first skill. The separate Garden walk retained 3,900 after reload and paid $3 once. |
| c04-extras, c04-lane, c04-shore and c04-claim2 | Two guided marine inserts in the passage reel. A separate walking route visits the east windows. The shortcut opens after pump two with 640 still remaining at pump three. The baggage claim checks the portraits, $99 dispatch and conductor with intervening clears staged. |
| c04-foundry2 and c04-props3 | Live G approach and three seals, 6,386,688 swept and $6,386 paid once. A second fixture reloads the hollow centre. Directed close and turnaround views show hardware and fan power states. |
| c04-ride and c04-depot | 1,646,568 scraps in the drive, braking from 6.8 m/s in 1.445 m, reverse turn, dismount and reopen. A staged nearly full bin reached 25.6M and paid $25,600 once in each preset. |

Train checks ran in isolation from recording on Windows 11, Ryzen 7 9800X3D, RTX 5070 Ti, 60 fps cap, VSync off, private desktop. Normal 1080p and Low 720p each cover ten on-foot and ten seated crossings in three viewing conditions. Zero train drift, two Normal reflection decks and none on Low. See evidence/train-8f303d4ee54b, train-3a3c687559db and collector-train-7c6d41745dd5. Worst on-foot crossings were 22.270 and 18.403 ms. First sweeping frames reached 47.028 and 34.460 ms. The 93 scripted pulses removed exactly 33,849,472 each. Seated peak crossings were 19.414 and 16.864 ms with 2,594,592 collected. An early viewpoint change and an idle save timer warrant separate controls. No display cadence, quiet host or lower-end hardware claim.

The separate assisted rank-zero Aurora comparison in evidence/c04-qa-pacing/paired-results.json reached 100M in 16 loads with Motor IV and Bag IV. The last 4M was a partial load. The previous 125-load number was a capacity bound for an earlier version. Shockwave III and IV took 940.083 and 835.967 simulated seconds. This excludes shop decisions and natural search time. The 120–180 minute human target is open.

### C04 independent reviews · held for local playtesting

All four reviews refer to the frozen DB9FFA04…7CDF package. Each row follows the [ten categories](consolidation-and-quality.md) in order. A dash means no score. Bounds show the sum of rated categories with 0 to 10 for every unknown. The upper bound is not a measured score.

| Reviewer and local record | Architecture | Props | Materials | Light | Motion | Paper | UI | Mix | Progression | Performance | Bounds |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| [Opus](../evidence/whole-game/c04-Opus-independent.md) | 6 | 6 | 5 | 6 | — | 7 | 6 | — | 7 | — | 43–73 |
| [Neon](../evidence/whole-game/c04-Neon-independent.md) | 8 | 9 | 8 | 9 | — | 8 | 8 | — | 8 | 7 | 65–85 |
| [Muse](../evidence/whole-game/c04-Muse-independent.md) | 9 | 9 | 9 | 9 | 8 | 9 | 8 | — | 9 | — | 70–90 |
| [Grok](../evidence/whole-game/c04-Grok-independent.md) | 8 | 8 | 8 | 8 | 7 | 8 | 7 | — | 8 | 7 | 69–79 |

Opus decoded contact sheets and measured file loudness. Grok inspected sampled frames and receipts. Grok's motion opinion rests on separate frames. Neon inspected chapter images and logs after a 1 GiB request limit. Muse viewed the silent depot, hotel, rear doors and both prop reels and resumed from 28 stills and logs. No C04 reviewer heard the game. The Muse reader reported handing a video to the Meta Files API before the Ballroom timeout. Retention is unknown. Both retries used stills and logs. For future reviews provide paths to the local videos and allow only local decoding. Avoid readers that transfer media to a provider.

| Where to look | Follow-up |
|---|---|
| Normal props 14–15 s and 26.75 s | Check the floor finish and station fittings. The ball already has mounts. Check whether a player can actually see the suspension. |
| Normal Ballroom 6.84 s, 25.6 s and roughly 126 s | The Q ellipsis denotes recovery. Replace it with time remaining. Show the next shop tier. Make skill purchase, ordinary travel and the actual retained or reset amounts explicit. |
| Garden 3 s and collector 10 s | Fit the north sign inside its arch and clear the steering hub through a hard stop. |
| Foundry 10–20 s | Keep the moving target visible over dense paper and preserve the seal cue. |
| 93-pulse replay and parked collector | Isolate first-use simulation work from frame wait. Check whether long intervals repeat. Add load and memory evidence. |

The 15 reviewed changes are closed as a local assessment. The game stays available for comparison. No promotion, installation or publication. No reviewer established all ten categories at the target. Human time, listening and lower-end hardware remain unmeasured. The new tally starts after this record.

## C05 · 15 / 15 reviewed changes · integration checkpoint

Local integration branch `t3/interaction-c05`. Numbers identify distinct player-facing changes. Observer and documentation commits do not count.

| Unit | Scope and source | Review and verification |
|---|---|---|
| 01 | 504d580, c37f961 floor-edge sweep and Crosswind | Astra review. In the matched 300-pulse sample, misses fell from 287 to 19. Assisted Ballroom misses fell from 236/732 to 176/712. Time spent searching for the last scrap remains open. |
| 02 | 43fcf62, 25011ab collector stop and depot guidance | Astra review. Actual stopping speed, available boarding and full-bin states checked. |
| 03 | 294ecb7, b843bfd collector gauges and rollers | Astra review. 178 clearance checks. Minimum prompt clearance of 8.65 px at 720p and 12.97 px at 1080p. |
| 04 | ca3a968 glove, grip and cuff | Astra review. 7,748 triangles. Native equipped, steering and station frames retained. |
| 05 | cd8b2e0, 1bd7e43 station case, foot tread and fasteners | Astra review. Five surfaces retained. Both floor fits checked. |
| 06 | 3f84391 enamel arch signs | Astra review. North and station paired images and both-direction play at each preset. |
| 07 | 07c1347 first automatic checkpoint | Astra review. 56 focused checks. Replayed both timers with disk validation and 14 checkpoint plus eight cadence fault injections per preset. |
| 08 | 9227983, f103d41, ac175e1 Aurora Relay | Astra review. Earned at 25M on Aurora. Hold Q for a quarter second with suction over live paper to repeat. Tapping remains available. Misses retain the cast. The meter distinguishes holding Q from a stored burst. |
| 09 | bd42929 exit and upgrade choices | Astra review. Distinct ordinary and prestige actions. C05c reopens with $365 and Motor II after travel, $0 and Motor 0 after Boost. The shop shows the next tier. |
| 10 | 58035d4 high-contrast aim | Astra review. Keyline, central pip and mount transition. The walking brush is cleared on boarding. |
| 11 | 454f230, f103d41 last-scrap locator | Astra review. Press F to show the nearest reachable scrap for 3.25 s. The amount collected takes priority. See c05d-locator, shots 07–08 in both presets. |
| 12 | cc0c847 first-use skill reveal | Astra review. Card and two-note cue on a real skill award. No repeat on ordinary travel or reload. Six skills plus stamp covered. Native choices and large window checks. |
| 13 | e7418f8 canopy and clamps | Astra review. Matched Blender outputs and 240 geometry checks. 4,152 triangles across the five fittings. Opposing close views of the ceiling seats and tube shoulders. |
| 14 | 9442a83 tile finish | Astra review. Same three floor surfaces. In all 12 paired fixture shots, center scrap support stayed within one pixel of baseline at a 20-value difference on 8-bit luma. Yellow on beige was weakest. |
| 15 | 3d632fc, ac175e1 wrist pressure | Astra review. Staged trigger, pickup, turn, release, restart and burst. Normal moved the cuff roughly 3.5 px down on load and 3.6 px up on release at 720p scale. Low kept the steady grip. |

Preview A, 3f84391, SHA-256 `1EF4C897CBC076D45801603BB3D012BB801E2679CD238DF6DCE41FB182E22969`. See the sibling preview evidence under verify-20261212-124758-b67b17. All 92 focused cases, startup and both nine-room rehearsals passed. In the main evidence/whole-game directory, c05a-garden retained 7,148 pieces after the return and paid $7 once. c05a-ride, c05a-depot and c05a-props cover the 1,646,568 drive, $25,600 transfer and hardware. Ten crossings in each of four on-foot and seated combinations at train-2bc833d7074f, train-2aae4a52169f and collector-train-7cd3c99b89c2. Maximum crossing interval 23.423 ms with no motion drift. Overall frame intervals included slower frames.

Preview B, 07c1347, SHA-256 `B587FDEACBA92850FEA1D98AA3882E52B28489916A5269F41F81B1D86678AA0A`. Sibling verify-20261212-130151-0ca3fc, 93/93 and package startup. Compare evidence/collector-train-539d8161dc8d (A) with collector-train-50e18bdce0ca (B). The 203 pickups were identical, 7,683,984 pieces per run. A saved at suction ticks 1 and 901. B saved at 900. The first simulation step took 6.928 / 6.875 ms in A and 3.521 / 3.400 ms in B. Corresponding frame intervals were 23.894 / 25.089 ms and 24.441 / 24.179 ms. Recorded host load exceeded 15% on all four, so this establishes a scheduling change only. In evidence/c05-save-probe/readback-2 the two B checkpoints restored identical columns, 4,889,808 held and 95,110,192 live. See [reproduction instructions](../scripts/whole-game/README.md).


Preview C, cc0c847, SHA-256 `28DD48778DEDDDFE556218A65237F8EA67DA662B74A4903BFC3EE93174E39FEF`. Sibling verify-20261212-132618-2a6a78 passed 97/97, startup and both nine-room rehearsals. See c05c-choices, c05c-relay, c05c-locator, c05c-ride and c05c-foundry in evidence/whole-game. The large dialog checks at 3440×1440 and 3840×2160 passed in evidence/c05-choices/large-02. The initial observer needed a correction for the new aim pip.

Preview D, ac175e1, SHA-256 `7B842A267EF4CEB9D8472560A7DBEFEB7A70E9901354B7B543558438B555712F`. Sibling verify-20261212-135205-1933f7 passed 98/98, startup and both rehearsals. The earlier 3d632fc run failed on audio teardown in the grip fixture. Stopping its voices and yielding two actual frames passed seven verbose runs before the full suite. c05d-relay, c05d-locator and c05d-props passed in both presets. At evidence/c05-fixtures and evidence/c05-wrist compare before-01 (C) with after-01 (D). Each preset has 36 paired static views and 270 staged grip ticks with 28 images. Maximum projected intake difference was 0.00269 px at 720p scale. These are visual and geometric checks only.

The staged rank-zero Aurora comparison starts with Motor IV and Roomy Bag IV. In the sibling evidence/aurora-relay/compare-3-ea81b7fb3a.json and compare-4-334ca4a8a8.json, Q presses fell from 480 to 133 at Shockwave III and from 457 to 128 at IV. Simulated seconds changed from 942.03 to 943.45 and from 834.93 to 832.63 respectively. Both earned $130,000. These are assisted action counts, without human pacing claims. See scripts/whole-game/aurora-relay.py in the preview.

The local inventory in evidence/whole-game/c05-inventory.json checked 70 registered trees against prior decisions and the preview. The two outstanding experimental drafts and line-ending-only worktrees remain preserved. No unresolved integration changes were detected.

### C05 decision · 12 December

Held for improvement. The integrated master Windows game `a75a61deab0269e768274e85cd25735a3f660dba` has SHA-256 `1514E12EF057D0EC97E6719F3A8DEA16F444C07A46E3BBEA94E3D48E4AFDE5F3`. [Verification](../evidence/verify-20261212-140135-107f1d/verification.json) and [98 focused cases](../evidence/focused-20261212-140140-8aac5b/summary.json) passed. The [shared packet](../evidence/whole-game/c05-review.md) indexes 35 movies and 703 chapters. [Replay audit](../evidence/whole-game/c05-audit.json) and [continuous ledger](../evidence/c05-story/native-ledger-01.json) are separate. The latter tracks 414 million sold, a separate 1,920 in the coach, 35 sales, 43 purchases, 130 productive shockwaves and five promotions. The controller knew where to aim. The 625.98 active simulation seconds cannot estimate an unaided human playthrough.

| Independent assessment | Score or bounds | What the reviewer actually used |
|---|---|---|
| [Claude Opus](../evidence/whole-game/c05-Opus-independent.md) | 55–75 | Sampled chapter stills, decoded hotel frames, measurements and logs. Motion and audio left blank. |
| [Gemini Neon](../evidence/whole-game/c05-Neon-independent.md) | 78 | Eleven clips including game audio, 80 stills and logs. No host listening test. |
| [Muse Spark](../evidence/whole-game/c05-Muse-independent.md) | 66–86 | 52 timecoded stills, four branch images, stream checks and logs. Motion and audio left blank. |
| [Grok](../evidence/whole-game/c05-Grok-independent.md) | 68–78 | Decoded frames, stills and ledger, cue and cadence data. Audio left blank. |

The 90-point bar remains open. [Train measurements](../evidence/c05-main-summary.json) are for one RTX 5070 Ti on a private desktop. At the 60 Hz cap the train wraps stayed below 17.9 ms. The on-foot sweep hit 41.03 ms at worst on Normal, with similar tails in the train-free control. Default VSync on this desktop reached about 23 ms p95. The presenting display, lower hardware and actual player pace remain open. Preserve the C05 executable, the installed version and earlier playtests. This closes the 15-unit C05 review cycle. The counter starts over for C06.

## C06 · 15 reviewed local changes, verified and held for quality

The integration base is `3ad0c59`. The preview contains `b236d77` in full. The two campaign merges, test drivers, import IDs, regression repairs and these notes add no units. This is a feature freeze for the combined export. Preserve the [running playtest](active-playtest.md) and all earlier binaries. The standard installation remains unchanged.

| # | Accepted change | Sources | Independent Astra review and remaining proof |
|---|---|---|---|
| 1 | One hotel-first campaign with New Game and Resume Game | a3e5d3f, aa085f4, 0968966 | Circles and Economy reviewed the title, legacy cases, actual rear-door marker and fallback. The preview passed 40 checks and both window sizes. The new 70-check pass adds damaged companion saves, temporary settings, rejected writes and one-way disclosure. Require both title captures and the real handoff. |
| 2 | Clock and Orrery in either order with one Gravity Lens | e3df969, 5e8f398 | Economy reviewed 440 checks per preset. Repeat the paired walks with the new lab equipment. |
| 3 | Recover the last Ember seal with Q and buy permanent Sunfire | 39dd610, 91f2075, 8a82c97 | Circles reviewed the $12,000 debit, pending-sale lock, retained finish and opener. Require a second purchase attempt and reopen. |
| 4 | Shockwave IV accents and visible cab crown | 6a51422, 780aa69, 993dce7 | Arcane Sound reviewed the strike measurements, iris and wrist gate. C06b audio predates the cab correction. Require a new mounted view. |
| 5 | Raise workshop contrast and clarify prices, pending sales and installed tiers | 76e0c76 | Circles checked the metallic shop and focus. C06b matched row contrast increased from 3.445 to 5.31. |
| 6 | Quietest Guest and the Room 101 clue in the lobby | f78244e | Economy checked the Low frame and brass key fob. The engraving is a close-up detail. |
| 7 | Skip repeated column work during deep sweeps | c4b4f2f | Arcane Sound checked 2,232 matching update traces. Fewer loop visits alone cannot establish higher FPS. |
| 8 | Wrist and elbow response on loaded casts | 85a3ffa | Arcane Sound checked the intake pivot, productive casts and Low. Compare the matched motion trace on the export. |
| 9 | Fit Nautilus Riptide after two pumps | b003bdd, c59251a | Circles and Economy checked the $24,000 purchase, same-visit guard and 87 focused assertions. Require shots before and after the Pearl. |
| 10 | Consistent sensitivity across physical display sizes | 6759d83 | Arcane Sound checked physical motion and the scripted fallback. Check both game modes at 720p, 1080p and ultrawide. |
| 11 | Working instruments in the three star labs | 9c59dba | Economy reviewed mount contacts, 32 assertions and the geometry budget. The earlier walkthrough predates the six new detail views. |
| 12 | Keep unclaimed key text away from the frame edge and locator | baf5bf6 | Economy reviewed the occlusion guard and 114 projection checks. Inspect rendered letters and a partly offscreen key. |
| 13 | Winter Garden direction and boarding cues after reloading | d025695, 993dce7 | Economy reviewed the 104 checks including first ride, return and immediate post-sale objective. |
| 14 | Filtered palm pattern between the hotel picture rails | aad6854 | Circles reviewed the selected material and additional fragment math. Compare the grazing view, contrast and motion. |
| 15 | Ease sustained Void motor pressure without dulling Q | 99d656b | Economy checked the 1.4–2.95 second transition. All 290 synth checks passed. Compare held mixes and mark listening separately. |

The serial headless rehearsal at `99d656b` passed 104/104 in sibling `evidence/focused-20261212-155636-2a6d23`. The subsequent title, entry, ledger, UI and packed campaign retest passed in `focused-20261212-160610-a723da`. Those results precede the combined release. The [source inventory](../evidence/whole-game/c06-worktrees-source.json) found all 70 worktrees. The two unfinished alternatives and both sets of line-ending-only import differences remain where found. The [semantic decisions](worktree-reconciliation.md) for unchanged branches still apply.

### C06 closed on 12 December

Master `ed822b2cfc1b5a7e2260988618e9898d282feca1`, Windows SHA-256 `42DA7CDDA11C40BA764A3409C50B846AFC0B8F216A59D64F93C8EB24C8C8043D`. The primary checkout holds the [packet](../evidence/whole-game/c06-review.md), [measurements](../evidence/whole-game/c06-measurements.md) and the clean startup record in `evidence/verify-20261212-160932-274cf3`. All 104 focused cases passed. The 41 movies contain 862 chapters. The lobby opening uses real-time synthetic controls. Later rooms include assisted and accelerated routes. No human completion time was measured.

| Fresh independent session | Measured subtotal and possible range | Evidence opened |
|---|---|---|
| [Claude Opus](../evidence/whole-game/c06-Opus-independent.md) | 62 of 90, 62–72 | Sampled chapter sheets, full-size stills, short local decodes, receipts |
| [Muse Spark](../evidence/whole-game/c06-Muse-independent.md) | 69 of 90, 69–79 | About 40 stills, selected brief sequences, logs |
| [Grok](../evidence/whole-game/c06-Grok-independent.md) | 64 of 90, 64–74 | Stills, local fan and suction sequences, receipts |
| [Second Grok session](../evidence/whole-game/c06-GrokExtra-independent.md) | 64 of 90, 64–74 | Independent local samples, stills, levels and timing |

Neon was unavailable on Antigravity and Cursor. Dylan requested Opus or Grok as the fourth review in this situation. Both Grok sessions started independently. None of the four heard the mix. All left sound open. The reported ranges include its ten unmeasured points. Keep the installed build unchanged. The 90-point requirement remains unmet. Address crowding around the station and doors, persistent prompts, hand and intake motion, paper contact and frame pacing. The 5070 Ti at 1080p capped delivered 17.55 ms p95 and 23.123 ms p99 with a 47.227 ms maximum. Game-paced p95 was 22.03 ms. Low was on the same host. Engine intervals do not establish monitor presentation or lower-end performance.

## C07 · Frozen for review

[Windows review and follow-up](front-desk-playtest.md) records the 15 integrated groups as one candidate on master. Three packet assessments are in. The fourth belongs to Muse Spark, who started a blank Windows profile and is recording a personal run. Keep the count open and the main package unchanged. Follow-up work stays in the separate QA checkout.

### Required Muse Spark playthrough before sign-off

- [x] Record Dylan’s request on 12 December. Use the planned independent Muse review of this batch. Preserve the existing user playtest, original saves and rollback.
- [x] Assigned Muse Spark the frozen Windows file, a private desktop, a blank profile and [turn-based controls](private-player-review.md). The [current diary](../../confetti-afterparty/evidence/c07-player-report/player-diary.html) separates fixed command time, engine wall time and elapsed time. Dummy audio only.
- [ ] Start a new Lobby game. Cover After Hours, all nine later main rooms, side paths, returns, a cold Resume, optional choices and Last Stop. Record what Muse directly controlled, what a route assistant drove, what was viewed only as footage or stills and anything unseen. If the provider cannot drive the build, report it explicitly. Never label footage as a played room.
- [ ] Deliver the room diary to Dylan with timestamps, active and elapsed time, earnings, equipment, ability use, progression, high points, stalls and unclear instructions. Include ordinary walking views on Normal and Low, with a prioritized list of window backgrounds, lighting, depth, atmosphere and readability fixes.
- [ ] Give every finding a severity, build, reproducible steps, expected and actual behavior, and a supporting image or clip time. Link fixes and same-route retests. Preserve the independent scorecard and give all four reviewers the same full packet. No promotion until the evidence and open issues are reconciled.


The following 15 review groups are the full scope of this local batch. Changes under review earn a slot only after acceptance. Their fixes, tests and documentation stay in the same group. No promotion on the first preview. Keep the private playtest separate from working saves.

| Group | Change being checked | Source anchors |
|---|---|---|
| 01 | Reachable hotel survivors and occluded interactions | 17c022b, ede6a01, 19ae73b |
| 02 | Mapped columns and safe floor access in all nine venues | db37018, fc20776, 84c4dec |
| 03 | Eleven persistent rooms, legacy wallet migration, recovery and return | 068a041, 3a050c7, ed3eab0 |
| 04 | Door geometry, 100% access rules and lobby shortcuts | ca62412, ae6aec1, acf930e |
| 05 | Voluntary restart, permanent choices and lifetime credit through 1B | ef33194, 9f7b0f1, d2823c4, 3555e20 |
| 06 | Common wallet, capacity, station service and rates | be991fe, 922d26d, 3878f75, c7a4be9, c5d95e2, f5d316f, 60fd4b8 |
| 07 | Equipped hardware, engine and returning Void Vacuum | 2971fcd, fef366f, e4acaba, d54725d, 41fb992, 6d415f2 |
| 08 | Walk, sprint and stamina | 08fd3e7, f953b1e |
| 09 | Timed powers, charge, paid Find and impact feedback | 8071157, 75a5c5b, 2b6f655, 87f873f, c7a7940, adc285b, f029a35 |
| 10 | Lost and Found and permanent benefits | 8083c4f |
| 11 | Buried paintings, framed exhibits, dialogue and claim | 37c654a, 2624c73, 3906a19 |
| 12 | Garden pass, hidden juice counter and doses | d7c4cad, 2bd175f, 41e3c59 |
| 13 | Optional cargo and Port Mail voyage | 644f09a, 7e1989d |
| 14 | Front Desk supplies, abilities, pause, settings and prompts | 3f7de4e, 8d05947, e6b68ae, 0916fec, c3961de |
| 15 | Active-time reports, recognition at the bell and restart choices | 993e3dd, 8d05947 |

First preview `e7caa97` has 130 passing focused cases and two-resolution staged UI evidence. The original Opus designer returned corrections after examining 720p and 1080p. Integration and final review are still open. See [the connected campaign](one-campaign.md) for the design decision and control requirements.

The corrected preview `0916fec` and staged transaction captures are linked on the [playtest page](active-playtest.md). These are revisions within the same 15 groups. The author of option A reviewed three successive UI sets. The resulting 720p changes are under verification. The [tree audit](../../confetti-afterparty-campaign-pay/evidence/c07-preview-6e5379a.json) at `6e5379a` passed for 90 registered worktrees and 36 unmounted C07 branches. Repeat it on the final revision.

The private review controls were exercised against the earlier verified Windows package with a clean throwaway profile. The [first session](../../confetti-afterparty-campaign-pay/evidence/view-01/000002.png) collected two pieces by hand. The [second session](../../confetti-afterparty-campaign-pay/evidence/view-02/000004.png) resumed with both pieces and $2 still pending. This tests input, capture and a cold save copy. Muse's independent run will use its own fresh profile on the integrated build.

## C08 · Local verification plan

C07 stays under independent review. These are test groups in a separate checkout. No group below counts toward consolidation until the evidence has been reviewed. A shared integration commit may implement several separate checks. Shared checks can cover several groups. Notes and test-only follow-ups do not add a unit.

| # | Player outcome | Source anchors | Checks before acceptance |
|---|---|---|---|
| 01 | **Save recovery and permanent purchases** · Restoring each prior format keeps paid space. Only one window can confirm a sale or a restart. | `e322873`, `7e981b6`, `1775ed3` | `hotel-bag-floor`, `concurrent-save`, `repeat-awards`, `tour-stale`, `campaign-title` |
| 02 | **Sales at the station** · The same frame shows the correct E action and pending value before and after settlement. | `0d2a356`, `6686774`, `b329e93`, `072307a` | `first-sale`, `shift-receipts`, `hotel-find`, `connected-route` |
| 03 | **One shop and later motors** · Preserve price and power across doors. Show locked requirements, receipt, affordability and $0 service. Compare trips and use in all rooms. | `9ab2d3e`, `ee37da5` | `campaign-shop`, `campaign-money-fit`, `run-economy`, `hotel-machine`, `motor-doors`, `connected-tour`, `storage-choice` |
| 04 | **Final scraps** · A live ring matches pickup. Last scraps remain reachable without Find. Paid scanning expires and keeps aim steady. | `534f89d`, `6100f6a`, `ee37da5` | `hotel-access`, `tour-access`, `paper-scan`, `shift-counts`, `finish-help`, `paper-light` |
| 05 | **Boost timing** · Primary pull timing agrees at each door. Preserve earned seconds through pauses, held inputs, full bags, the fan and returns. | `1bbbb80`, `c56af9f`, `4d53a30`, `5b2cfaa`, `3438c17` | `held-rate`, `boost-visits`, `boost-continuity`, `timer-close`, `fan-stow`, `easy-empty-continuity` |
| 06 | **Gallery and personal discoveries** · Identify the spoken portrait when placements are close together. Preserve service rewards and the held bag through Resume. | `ce571a4`, `9ec7fcf`, `1004977`, `ee37da5` | `portrait-hunt`, `ballroom-edge`, `ballroom-edge-low`, `shift-subtitles`, `connected-gallery`, `connected-sight`, `impeller-return`, `item-wall` |
| 07 | **Travel and Late Checkout** · Recognize the lit rails, handles and door faces only. Preserve the previous room from the Lobby. Keep the late award clear of gameplay. | `035b399`, `ee37da5` | `hotel-doors`, `passage-doors`, `tour-doors`, `campaign-menus`, `connected-restart`, `checkout-bell` |
| 08 | **Rail Collector and reach** · Actual roller contact, dry probes, braking and emptying preserve reachable paper. | `b1427a4`, `ac8c7b4`, `9003749`, `b54261d` | `roller-contact`, `ride-game`, `cab-clearance`, `ride-collector` |
| 09 | **Purchase and machine sounds** · One measured audio event per sale, full bag and item. Distinguish measured timing from listening. | `69e3481`, `3c1f062`, `53626a4`, `2d86ce1`, `15d6ab3` | `rapid-confirmation`, `skate-full`, `skate-shock`, `collector-audio` |
| 10 | **Lobby and club views** · Inspect the window skyline, booth, tables, hat, desk and actual counter hardware. Verify fan scatter and clearance. | `5a53865`, `b055792`, `51e30f8`, `5fd13da`, `7705554`, `73bf0a4`, `ee37da5` | `architecture`, `furniture`, `fan-sweep`, `hotel-access` |
| 11 | **Winter Garden and Ocean Terminal** · Verify canal views, charge use and pier. Compare one free departure with ordinary sales, from both docks and after reload. | `39ada64`, `a5978d9`, `26053ee`, `b97ee11` | `garden-pass`, `garden-approach`, `garden-approach-low`, `garden-instant`, `garden-owned`, `garden-full`, `winter-press`, `press-profile`, `mail-ship`, `port-counter`, `connected-detours` |
| 12 | **Exterior depth on the later route** · Read the Neon chain, pavilion, arctic shelf and Express approaches in context, with the late banks present and cleared. | `7daa8b9`, `73bf0a4`, `ee37da5` | `arena-show`, `polar-expedition`, `orbital-link`, `tour-access`, `tidal-motion` |
| 13 | **Fitted bays and paper banks** · Compare window and wall seating, title fit and grain at every return. Verify unchanged count and clearing paths at tall bank edges. | `ee37da5` | `passage-doors`, `tour-doors`, `scale-field`, `aim-contrast` |
| 14 | **Hands and cleaning tools** · Check glove, socket, nozzle and moving paper alignment at windows and signs, during pickup and release. | `ee37da5` | `crew-wrist`, `grip-load`, `tour-motion`, `hotel-machine` |
| 15 | **Repeatable Windows evidence** · Bind each observer to its actual launch, compare independent copied inputs and retain omissions. | `11b7652`, `1d98161`, `b3a06f6`, `a8755f7`, `35b546d`, `ee37da5` | `connected-route`, `connected-tour`, `campaign-title` |

The [Ballroom search](ballroom-search.md) follows up on the first four diary sessions. The station, shop, final scraps, portrait guidance, sounds, hotel clearances and garden approach are work inside groups 02, 03, 04, 06, 09, 10, 11 and 14. The paired accounting controls belong to 15. [QA7 controls](private-playtest.md) extend groups 01, 02, 05, 06, 09, 11 and 14.

[The QA8 Windows comparison](winter-garden-playtest.md) adds evidence to those groups. In groups 01, 02, 05, 06, 09 and 14, `b85b1dc` covers orderly close, repeat sales, portrait prompts, speech and hand animation. In group 11, `04e7120` covers the first-ride charge. In groups 05 and 06, `b864aaa` and `ab1115b` cover tiled entrances, gallery carpet and boost transitions. In groups 05 and 09, `69502bb` covers paused time and a single greeting. Groups 12 and 15 now include two measured Express crossings per preset. The first capture exposed a one-tick lifetime delay. Keep the failed control and require simultaneous credit on the next revision. These updates add no extra units.

Keep a separate result for every Windows preset, photo pair, game-only meter and assisted or personal run. Compare each reviewed change against the existing frozen C07 executable. A complete run on the integrated revision and four independent assessments are still required. The installed rollback stays in place.

[Player observations and local repeats](front-desk-playtest.md) separate direct play, assisted input, staged scenes and source-only checks. Keep C07 frozen until its remaining independent review finishes.
