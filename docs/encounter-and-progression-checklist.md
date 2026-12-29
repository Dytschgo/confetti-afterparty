# Encounter and progression checklist, 27 December 2026

This is a historical record of separate development builds. The scores, test counts, exports and practice saves below belong to those builds. They do not establish release readiness for 0.10.0-beta.16.

For the current campaign, see [skill points and equipment](progression-economy.md), [the fight kit](bring-your-build.md) and [the encounter guide](proprietor-fight.md). A fresh save starts with 2 SP. Find costs 1 SP. The six active skills each have six levels. Neighbouring actives at level 3 unlock a passive. All six passives can work while cleaning. The fight uses three active slots and two separate passive slots. The full tree costs 163 of the 166 available SP.

Each workstream had ten checks and a target of nine points. An observed result or passing test earned one point. Unverified items stayed open. These scores measured delivery and automated verification. They cannot tell us how much a player enjoyed the game.

**88 of 90 checks complete · 9.78/10 overall.** The casual boss pass met ten of ten checks. The presentation and voice pass had two open checks for speech recordings and listening.

## Casual final boss

- [x] Check the Proprietor’s 9,000 HP, full damage through the 4,500 HP wing reveal, armor damage and earned belt. Check a campaign from its first room through victory and return to the Lobby.
- [x] Introduce pressure at 65% and 30%. Cross each threshold during a held attack and check that its timing stays intact.
- [x] Consider distance, retreat, orbit, recent misses, cooldowns, damaged parts and space near the rim. Run 900 decisions at each of four health levels.
- [x] Observe only visible actions. Check the 400–700 ms delay, single response, shared cooldown and the ability to bait a miss.
- [x] Bound prediction to one small lead on sustained movement. Reverse a real strafe and leave the attack lane after the boss plants.
- [x] Cap combinations at two blows. End them on contact or escape and restore the full recovery. Check the 0.90 s post-hit grace period.
- [x] Check both bells, the clock, paired marks, and updated defeat advice. Inspect Vulkan captures with free aim, lock-on, full graphics and reduced motion.
- [x] Keep the escape lane open. Test the violet leap with a jump and without one at 30, 60 and 120 Hz. Require six backpedaling tests to end in an actual defeat.
- [x] Exercise all six Ultras and six passives. Check a live Chrono cast against the moving blade, floor ring and Nick’s shot at all three rates.
- [x] Run [scripted attempts](../verify/focused/boss_pace.gd) with three levels of equipment, slower reactions and an expert using heavy attacks. Record first attempts and learned retries separately.

## Equipment, Neon and Works

- [x] Deliver the original three-branch prototype, its skill list and node data. The [approved Afterglow design](interaction-options/README.md) superseded that prototype.
- [x] Split the first $160 into five fittings. Verify all five on the Lobby floor, including a bag-first start.
- [x] Pay no loose foil at Luck 0. Check all five paid ranks on new pickups, with no back pay or extra income on reload.
- [x] Reproduce the stage 7 Motor rush. Check Tip Jar X and Luck V still leave the player at Motor VIII in Foundry with over $146 million in reserve.
- [x] Check the cleanup requirements for all 18 later Motor purchases, cash and prize eligibility, immediate head changes, free service and existing saves.
- [x] Confirm that the last fifth takes less active vacuum time in all [36 simulated room and build combinations](../verify/focused/collection_pacing.gd). Include travel and unloading separately.
- [x] Exclude skills and respecs from the [equipment budget](progression-economy.md). Buy all 171 steps before the boss under eight purchasing strategies.
- [x] Complete the campaign and load the 26 archived saves. Check the shop, room effects, recovery and repeat purchases.
- [x] Use only the [eleven Circuit WAVs](circuit-audio.md) in the Neon race. Match their decoded samples, cap the pitch, listen to the World bus recording and verify both formats and the ZIP.
- [x] Reproduce the floating train trail in the Works. Check the [merged sweep](../verify/focused/factory_valley.gd), full and low graphics, a bag filling partway through the cast, intact terraces and clean shadows.

## Combat

- [x] Inspect the Proprietor, arena, Curtain Call, roll, stamina, spells and camera before changing combat.
- [x] Give recommendations before starting. Keep the minute hand, glove, paper cranes, waves and wing reveal.
- [x] Use the visible blade, arm and glove and sweep the moving player during the active interval.
- [x] Lock heading at commitment and limit the directional roll buffer to 150 ms.
- [x] Use a 400 ms dodge window, 600 ms total action and 20 stamina. Keep the neutral backstep.
- [x] Observe visible actions only, with a delayed chance to react. Vary the attack choice with distance, habits and phase.
- [x] The original fight tested a three-beat string. The casual pass replaced it with a two-strike limit and a delayed overhead.
- [x] Verify breakable winding caps, recovery exposure, stagger resistance, phase persistence and retry.
- [x] Verify hit registration, camera transforms and dodge distance at 30, 60 and 120 simulated frames per second. Inspect the rendered debug overlay.
- [x] Check sword-only viability, careless play, circling and each dodge window after final tuning.

## Presentation and voice

- [x] Profile the entry and move slow reads behind the loading screen.
- [x] Start the impact, roar and score at reveal. Raise the battle score 3.5 dB and entrance cue 1.5 dB.
- [x] Rebuild Nick's head, cap and curls and verify the 23-joint rig.
- [x] Rebuild the Proprietor's brass case and correct the sword path and wrist rotation.
- [x] Study gait, shoulder rolls and head turns. Check both imported models at three simulation rates.
- [x] Write four contextual lines each for the Proprietor, Cleaner and Narrator.
- [x] Select ElevenLabs v4 voices and prepare a repeatable mastering workflow.
- [x] Verify subtitles, speaker routing, voice cooldowns and optional line selection.
- [ ] Generate the 12 new recordings. Runtrace declined the ElevenLabs reservation for missing provider quota data.
- [ ] Listen to the new takes in the final mix and check speech against warnings.

## Venues and activities

- [x] Rebuild the Orbital ice game.
- [x] Rebuild the Orbital eclipse game.
- [x] Rebuild the Orbital comet game.
- [x] Check real cabinet completion, mouse controls, record persistence and replay.
- [x] Refine the boat race independently. Remove automatic catch-up, reward drafting and test three finishing positions.
- [x] Hide the first Express boarding sign until the final prize is ready.
- [x] Keep keyboard controls and add direct lever clicks, suitcase taps and drags, and pointer driving.
- [x] Raise and speed up the Tidal wave and carry the view underwater.
- [x] Upgrade the Lobby, After Hours, Winter, Aurora and Express Blender assets.
- [x] Upgrade the Foundry, Works and Tidal assets. Import and test the shared project.

## Skills and economy (archived three-branch prototype)

The following checks used a 54-point tree with two training ranks per skill. The [current SP table](progression-economy.md#skill-points) replaces those prices and rewards.

- [x] Audit the original 21 tracks, 165 tiers including free Find, 11 floors, Works, boss, 18 games and 10 lost-property sets.
- [x] Keep basic tools usable. Offer nine existing belt skills in three branches, with two training ranks each.
- [x] Grant first clears, wins and full collections once. Require an actual gold finish in Lighthouse Island.
- [x] Present node states, prerequisites, costs, current and next values, keyboard and pointer navigation.
- [x] Show reward receipts, remaining points and the Supplies tab. Play existing shop sounds on success and denial.
- [x] Check save migration, cold reload, rollback, all prerequisites, ranks and effective ability outputs.
- [x] Make 54 points obtainable before the Works. The last two clears give four catch-up points.
- [x] Add 55 intermediate purchases and gold foil bundles without changing field IDs or increasing the number of draw calls.
- [x] Simulate every cash purchase with normal income, reduced income and Tip Jar delayed until the Works.
- [x] Verify final integration with the full regression battery and rendered gameplay.

## Room-specific confetti

- [x] Keep the Lobby ordinary, then introduce charged static clusters in The After Hours.
- [x] Give Sunrise a short suction bonus distinct from the existing gold foil income.
- [x] Show frost cracking, damp corners lifting, water spraying and a sheet breaking loose.
- [x] Link up to three real piles in Neon and conduct across different finishes in Aurora.
- [x] Match the airborne aim and flight origin to the top fold in Orbital and Foundry.
- [x] Change the soaked bands and rail trails under each of four tides and three trains.
- [x] Use existing Motor, Pull, Overdrive, Shockwave, Magnet and Riptide effects.
- [x] Test holds at 30, 60 and 120 simulation steps per second, with visible cues and quieter settings.
- [x] Check live IDs, full bags, locked zones, payout totals, delivery checkpoints and reloads.
- [x] Exercise held input in every themed room on Vulkan and compare the same warmed floor with and without surface treatments.

The [room guide](confetti-materials.md) includes controls, save behavior and reproduction steps. Leaderboards remain a design idea at the player's request.

## Bring Your Build (archived shared belt)

This pass used cash tiers and three shared slots. The [current fight kit](bring-your-build.md) has separate Ultra and passive slots and uses SP for skill levels.

- [x] Use only the campaign's three equipped, owned skills in socket order. Keep the six-cast developer rehearsal separate.
- [x] Let a cash purchase or the first training rank grant the skill. Keep a higher tier when the player trains.
- [x] Keep the gun, blade, Rift Tear, tonics and rolls available with no Ultra and hide the unused gauge.
- [x] Give Shockwave, Magnet and Overdrive passive effects that compete for the same three slots as Ultras.
- [x] Scale all six Ultras with equipment tiers. Give each two distinct training improvements and reserve gold mastery for Tier 6, Rank 2.
- [x] Show current and next combat effects in Supplies and the tree. Identify purchased skills whose next rank is locked.
- [x] Add live belt icons to the brass counter in the Works and open preparation from the stand or armed detonator.
- [x] Let the player change the kit from pause, loss or victory. Apply changes at the next whole or second-half attempt.
- [x] Verify save failure rollback and reload purchases, ranks, bindings and the existing paper reserve from disk.
- [x] Check casts at three simulation rates, controller and keyboard labels, live rendering, the campaign route and the optional Windows practice save.

## Find and the two-tab shop (archived free scanner)

These checks covered an earlier build that gave Find away. In the current campaign, spend 1 SP to unlock Find on a fresh save. Scanning is free after that.

- [x] Keep Upgrades and Skill tree in Supplies. Keep Fight kit and Skill tree during boss preparation.
- [x] Make Find the first selectable node in a room. Show all three paths, the assigned key and the eight-second duration.
- [x] Scan in the Lobby before the first sale, with no vacuum, no cash and no SP. Test expiry, travel, reload and New Game.
- [x] Grant Find to old saves and preserve their wallets, remaining tiers and belt slots. Reject corrupt tiers.
- [x] Buy tiers and train ranks from the same selected node. Retain the animated preview and key assignment controls.
- [x] Support mouse, keyboard, remapped keys and controller prompts. Stop previous purchase effects in reduced motion.
- [x] Keep Sunfire and Riptide under Upgrades. Exclude Find from the Tidal clam and test the fallback before vacuum ownership.
- [x] Recalculate the 219 paid steps in the Find build, simulate three purchasing routes and check every maximum.
- [x] Inspect the rendered shop and boss kit. Run the regression suite and verify the exported Windows game.
- [x] Recheck all four groups of minigames and verify access to their rooms from the included practice save.

## Verification record from the development builds

- **Casual final boss** — [Seven simulated profiles](proprietor-fight.md#results-from-27-december-2026) covered 560 starts and 653 fights. With slower reactions and partial equipment, 66 of 80 won on the first try and all 80 by the third. The decision tests covered 3,600 selections, visible reactions, feints, the two-strike limit and the recovery window. A person’s first encounter with these cues remains a playtest question.

- **Entry and controls** — The expanded suite passed 34 of 34 cases with 6,691 assertions. The final integration run passed all 20 cases and 3,027 assertions, with some overlap between suites. The real-time campaign completed 534 checks from the title screen through victory and a return to the Lobby. A [keyboard and mouse run](proprietor-fight.md#playing-through-the-encounter) used both weapons, two earned Ultras, healing and two ripostes. One earlier accelerated run exited unexpectedly in room 4. Four subsequent full runs passed, including one with verbose diagnostics. The cause of that exit remains unconfirmed.

- **Equipment and Works** — The final run passed all 36 focused suites. The [new cash test](../verify/focused/collection_economy.gd) passed 1,671 checks. Timing passed 614, effects 3,459, shop 246, the Works valley 252, [Circuit audio](../verify/focused/kart_audio.gd) 57 and [shared minigames](../verify/focused/collection_activities.gd) 476. A separate run of 17 cases passed without retries, including 490 checks from a fresh campaign through victory and a return to the Lobby. The train replay at 90,951,416 pieces swept left zero stale packets and zero stale shadows. It retained the 48,584 unswept yard pieces and all nine million terrace pieces. With only 700,123 slots free, the train collected exactly that many.

- **Find** — All 28 regression suites passed with 5,841 assertions. The [room scan route](../verify/focused/hotel_find.gd) passed 41 checks in the campaign and 35 in classic compatibility mode. The archived save tests passed 227 checks plus 57 inside the halls. Tests against the Windows game pack passed 67 tree checks, 720 minigame checks and 14 checks of the fresh campaign and practice room selector. The archive matched the original files by SHA-256.

- **Bring Your Build** — All 28 regression suites passed with 5,846 assertions. The [build suite](../verify/focused/boss_build.gd) passed 681 checks headless and 315 with Vulkan. The [host cycle](../verify/focused/factory_host.gd) passed 84 checks. A separate set of 19 cases passed without retries, including the five campaign segments, three destination routes, controls, Works help and both retry modes.
- **Balance and loading** — The same five [simulation seeds](../verify/focused/boss_pace.gd) finished with empty, partial and mastered belts. At 45 shots, 0.06 miss, 0.68 greed and 0.28 late, the respective median winning times were 221, 177 and 159 seconds. This models one play style. The [entry probe](../verify/focused/boss_entry.gd) with `--kit=sample` staged two Ultras. After prefetching their models, the reveal took 3.76 ms. The slowest of 210 live frames took 16.94 ms on the RTX 5070 Ti at 1280 × 720 with a 60 FPS cap. Hidden setup still included a 184 ms frame.
- **Windows sample** — The [practice save](../scripts/make_fight_pretest.gd) opens at the Lobby door with the Proprietor selected. The Windows export started in the campaign, the Works, the standalone arena and the extracted sample profile. The private ZIP matched SHA-256 after download. A Godot test using the game pack embedded in that EXE passed ten checks through Resume, the door, arena entry, the fight kit, victory, a purchase, a reload with the Crown and a rematch at the higher tier. The test applies scripted damage to reach victory. One headless exit reported an ObjectDB warning. The verbose reruns and exported-game checks exited cleanly.

- **Room finishes** — The [material suite](../verify/focused/paper_finishes.gd) passed 238 checks. Themed paper covered 24.57–31.63% of the original room inventories and 28.05–32.29% of incoming tide and train loads. All seven mid-delivery saves restored the exact floor and finish at every column. The [live input probe](../verify/focused/paper_play.gd) exercised all ten themed venues, plus reduced motion and Low graphics in After Hours, Winter, Ocean, Neon, Orbital and Tidal. The pressure cue and actual release coincided at 200 ms for Winter and 217 ms for Ocean and Tidal with the probe's equipment.
- **Full route** — The [campaign playthrough](../verify/focused/whole_game.gd) passed 493 checks from the title to victory and a return to the Lobby. It used held input and accelerated bulk cleaning. It accounted for all 414,001,900 campaign pieces. The test now follows a tide already in progress when a large bag triggers the delivery before the first sale. All 26 [old saves](../verify/focused/old_saves.gd) kept their contents after a fresh save and reload.
- **Room changes** — The six [repeat travel tests](../verify/focused/room_changes.gd) made 84 transitions. Node and orphan counts stayed level on return visits. All 35 focused cases passed. On the renderer, closing the shop could leave a completed skill model request uncollected. The [shutdown check](../verify/focused/wave11_swappable_skills_annihilator.gd) reproduced the fault before the fix. All six affected venues then exited cleanly in the renderer.
- **Closing during travel** — The room card finishes its fade on its own and keeps the shared hall template available between rooms. [Rapid travel](../verify/focused/quick_changes.gd) checks that the next trip can reuse it. The Vulkan runs for closing mid-transition and switching focus on the way into Ocean both exited cleanly. Each restart passed 17 save comparisons. Parallel headless tests still occasionally print an `ObjectDB` warning at shutdown. Three instrumented reruns exited with no pending reads or warnings. No save mismatches or growing node counts were observed.
- **Rendering** — The second warmed A/B pass at 1280 × 720 on an RTX 5070 Ti measured a median GPU cost within 0.05 ms of the same plain packets in Ocean, Orbital, Aurora and Express. Background GPU use was high. This comparison isolates the two drawing paths at a fixed camera position. Whole-game FPS varies with the rest of the scene. The reduced-motion Orbital scene left zero orphan nodes after the train lifetime fix.
- **Checkpoint reliability** — A Windows test reproduced an occasional failed directory rename in the absence of another writer. The [concurrency checks](../verify/focused/concurrent_save.gd) cover temporary and permanent refusal and a competing save between attempts. Six successive [campaign replays](../verify/focused/collection_route.gd) and six [hotel migrations](../verify/focused/hotel_bag_floor.gd) passed after the bounded retry change.

- **Regression** — Godot 4.6.3 imported the project with zero error lines. Two consecutive runs of `./scripts/run_gates.ps1` passed all 27 suites and 5,156 assertions. This includes 109 melee, 258 boss, 325 Express, 122 Ocean and 169 Tidal checks. A separate 36-case run of [the campaign tests](../scripts/check_all.py) passed on the first attempt with retries disabled.
- **Combat before the 9,000 HP revision** — [Boss fairness](../verify/focused/boss_fairness.gd) passed 78 checks headless and on Vulkan. Every simulation rate produced a 3.573 m directional roll. Four different strikes each hit once in their active interval. A seeded test opened 235 counter opportunities in 1,000 visible drinks and zero in 1,000 behind the mask. The response still competes with ordinary attacks. The shared cooldown blocked further reload counters. F8 in a debug build shows contact, protection and commitment. Simulation steps exercise the timing logic. Only the captured poses received visual inspection.
- **Entry** — On an RTX 5070 Ti at 1280 × 720, the [entry probe](../verify/focused/boss_entry.gd) took 5.64 ms to reveal the encounter. The slowest of 210 subsequent frames took 18.66 ms. A repeat measured 5.51 ms and 20.43 ms. The [fight benchmark](../verify/focused/boss_bench.gd) measured 3.55 ms and 4.18 ms at the 95th percentile in the two halves. The final blow peaked at 31 ms. Some preparation jobs still take over 300 ms under the loading cover. A shutdown-only ObjectDB warning was intermittent on the GPU probes and did not recur on the verbose entry rerun.
- **Animation and audio** — The Cleaner and Proprietor motion tests passed 34 and 52 checks. The entry probe confirmed that music waits for the reveal, then takes over from the opening cue. All twelve [lines](../game/factory/boss/combat_dialogue.json) display with the intended speaker. The test checked a 13-second quiet period and suppression of repeated optional lines. [Recording and mastering preparation](../scripts/combat_voices.py) is ready for ElevenLabs v4. Runtrace declined both the batch and single-line reservations with “No quota data for this provider.” No new recordings were purchased. The two unchecked items require an approved recording spend and a listening pass.
- **Activities** — [Orbital](../verify/focused/works_orbital.gd) passed 104 checks across the crystal run, eclipse shutters and comet course. On Express, click projected handles, drag a case, or hold the driving controls. The original keyboard route remains available. Winter route and station tests passed after adding stems to the fountain's frozen buds.
- **Original progression pass** — The first audit covered 21 tracks and three simulated purchase orders. Training passed 84 checks, tree navigation and layout 56, point receipts eight, the economy 88, shop 230, collection effects 3,077 and large-number layout 603. The rendered tree was captured after buying Magnet through Supplies.

For the focused checks, run these PowerShell commands from the project root after the regression import.

```powershell
./scripts/verify-focused.ps1 -SkipImport -Jobs 2 -Case skill-training,skill-tree-shop,skill-point-notice,collection-economy,boss-entry,boss-fairness,proprietor-motion,cleaner-motion,works-orbital
./scripts/verify-focused.ps1 -SkipImport -Jobs 2 -Case collection-shop,collection-effects,works-winter,winter-route,campaign-money-fit
```

## Research and combat brief

Use the [medium-roll breakdown at 0:49](https://www.youtube.com/watch?v=b60jGlaVBcw&t=49s), [invincibility discussion](https://www.youtube.com/watch?v=brfMEOK0lyw) and [slow-motion hitbox visualization](https://www.youtube.com/watch?v=adU0HMKjDoM) as references. The footage was inaccessible for frame extraction. Treat the game's own measured motion as the basis for tuning. The [official combat guide](https://www.bandainamcoent.com/es_mx/news/elden-ring-introduction-part-2-advanced-stats), [community attack parameter documentation](https://soulsmodding.wikidot.com/param%3Aatkparam), [animation event notes](https://soulsmodding.wikidot.com/format%3Atae) and [analysis of healing reactions](https://www.gamesradar.com/heres-why-elden-ring-enemies-stab-you-every-time-you-try-to-heal/) inform the design. The sweep algorithm and chosen numbers are specific to this project.

Keep contact legible from a low camera. Track the minute hand from hilt to tip, and the glove through its follow-through. Let players walk outside the path, roll through a swing or jump a crest. Expose the glove winding cap during recovery and on a kneel. A broken knee shortens lunges and dashes. A broken glove reduces claw damage. Keep the damage of Nick's sword intact and encourage aimed fire with a visible brass target. End the second chime combination with a held overhead. Preserve its recovery even after the transformation.

Motion references include [walking phases](https://now.aapmr.org/biomechanics-normal-gait/), [diagonal landing rolls](https://pmc.ncbi.nlm.nih.gov/articles/PMC5611495/), [head and trunk coordination](https://link.springer.com/article/10.1007/s00221-008-1525-3) and [gameplay displacement and contact correction](https://www.theorangeduck.com/page/code-vs-data-driven-displacement).
