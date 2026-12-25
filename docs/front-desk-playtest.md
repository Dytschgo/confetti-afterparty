# Front Desk Windows playtest · C07

13 December 2026 · Review open · Local use only

The [playtest](active-playtest.md) is the last complete Windows run on a clean main checkout. The active comparison uses revision `4a010441e0bc4cb1d2034f9b815777cf07d73ed0`. [Verification receipt](../../confetti-afterparty/evidence/verify-20261212-195637-413442/verification.json) and [executable folder](../../confetti-afterparty/evidence/verify-20261212-195637-413442/candidate).

`SHA-256 65512212325FF0767BE6CF8B39CA71089B2E80ABD9423FA031EE211563278559`

The [Ballroom search record](ballroom-search.md) continues the player diary and the new-build comparisons. Results below belong to C07.

## What this build establishes

| Check | Result and limits |
|---|---|
| Clean integration | [90 registered worktrees and 37 unmounted branches](../../confetti-afterparty/evidence/c07-trees-4a01044.json) were reviewed at the freeze. [162 focused cases](../../confetti-afterparty/evidence/focused-20261212-195644-d78c93/summary.json) and headless startup passed. |
| All 11 rooms | Both [Windows routes](../../confetti-afterparty/evidence/c07-theatre/films.html#journey/normal/99/pair/0) used fresh profiles and assisted input. Both cleared 414,001,900 scraps, placed three portraits, reached Last Stop and resumed the completed Express. Neither bought Find. These timings include rehearsed navigation. |
| Early cash | The earlier preview valued 1,800 Ballroom scraps at $1.80, carrying the fraction after a whole-dollar payment. The new base pays $1,800 immediately. With $392 entering, the first 1,800-piece sale brought the wallet to $2,192. Motor III cost $620, leaving $1,572. Choosing service later returned $1,228 once, reaching $2,800. Another 1,800 pieces after service paid $1,800. |
| Purchases | The [main route ledger](../../confetti-afterparty/evidence/c07-theatre/ledger.html) ends at $2,065,668,180. It bought 23 upgrades at Winter Garden and spent no more after that. A [separate assisted source rehearsal](../../confetti-afterparty/evidence/c07-paid-rehearsal/index.json) staggered 48 purchases and finished with $2,066,542,215. Do not substitute its numbers for the Windows run. |
| Accounting | [30 deliberately corrupted copies](../../confetti-afterparty/evidence/c07-followup-01/accounting-controls.json) were rejected in memory. The intact originals passed, including the [earlier diagnostic](../../confetti-afterparty/evidence/c07-followup-01/historical-check.json). |
| Private review | [Muse’s personal run](../../confetti-afterparty/evidence/c07-player-report/player-diary.html) uses choices made from rendered frames. Two cold Resumes, a complete 520-piece Lobby and the $215 balance after its final unload are verified. Later personal coverage, both presets, side areas and a final diary remain open. No human completion time has been established. |
| Hardware | One RTX 5070 Ti on a private desktop. In Express, engine frame intervals were about 17.3 ms at p95 capped and about 23 ms with game pacing. The longest observed game-paced interval was about 50.8 ms. [The empty control](../../confetti-afterparty/evidence/c07-followup-01/frame-intervals.md) also had long intervals. The source, physical display behavior and lower-tier GPU results remain open. |

## Personal Lobby playtest

Three private sessions on the same build, with an isolated profile, Normal at 1280×720 and silent output. Muse chose movements, aim, purchases and the route from the game view. Times below count the submitted inputs at 60 Hz. They exclude the time spent interpreting images and deciding what to try.

| Moment | Observation |
|---|---|
| [First vacuum](../../confetti-afterparty/evidence/muse-03/000125.png) | Six hand loads of 18 paid $108 in total. Buying the Vac used it all. |
| [Accidental purchase](../../confetti-afterparty/evidence/muse-03/000166.png) | A click intended for Tip Jar landed in Roomy Bag, at (760, 300). It took $75 and raised capacity to 105. The receipt showed only the charge. |
| [Partial sale](../../confetti-afterparty/evidence/muse-03/000197.png) | After 67 paid $67, Tip Jar I cost $120. The next 66 paid $132. Partial unloads work at the station. A previous attempt just outside the action range had no guidance. |
| [Eight left](../../confetti-afterparty/evidence/muse-03/000212.png) | Motor I left $11 cash, plus $38 pending. The $90 Find price exceeded what this route could pay even after selling 519 scraps. The largest balance before clearing would have been $63. |
| [Final pair](../../confetti-afterparty/evidence/muse-03/000286.png) | From 512 to 520 took 282.37 seconds of recorded input, including inspection of the key cabinet. The last two alone took 157.33 seconds. They lay together near the window, just below the brass strip. |
| [Door opens](../../confetti-afterparty/evidence/muse-03/000287.png) | The bonus raised cash from $11 to $161. The last 27 scraps paid $54 [at the station](../../confetti-afterparty/evidence/muse-03/000290.png). $613 in sales and $150 in awards minus $548 in purchases left $215. |

[Muse’s own Lobby chapter](../../confetti-afterparty/evidence/muse-diary-c07/chapter-01-lobby.md) describes the first vacuum, earning upgrades, the final search and the city through the glass. The [time reconciliation](../../confetti-afterparty/evidence/muse-diary-c07/times-reconciliation.md) counts the command time separately. Commands 288–301 alone account for 44.10 seconds after the last pickup. These include selling the bag and walking to the door. The room clock had already stopped.

### Controlled repeats on the next branch

The [first 106 inputs on Windows](../evidence/replay-sale-01/comparison.html#frame=02/000086) reproduce the approach. At step 86 the player is 2.45 m away and the station says “Move closer to sell · $9 pending”. At this angle the HUD masks part of the overhead sign. The follow-up fits an UNLOAD plate to both counter edges. The [first-sale test](../evidence/focused-20261213-031422-9c15c1/first-sale/first-sale.log) checks placement at both missed approaches. Native appearance still needs review.

The same inputs can collect different numbers when a pulse retains its fractional time. The headless replay through step 303 with that change collected three more scraps on step 146, had two more at the sale on step 197 and reached After Hours with the same $215. The [comparison against the original](../../confetti-afterparty/evidence/c07-lobby-trace-01/full06/audit.json) preserves the mismatches. No playtester chose the following alternate steps.

| Timing in isolated repeat | After input 203 | After selling, buying Find for $45 and pressing F |
|---|---|---|
| [Previous fractional timing rule in a disposable copy](../../confetti-afterparty-tail/evidence/c07-fittings/muse-stalls/c07-lobby-trace-01/qa6findold/fixture/cadence-control.json) | $11 cash plus $34 pending | $0 and 10 marks |
| [Current timing and synthetic suffix](../../confetti-afterparty-tail/evidence/c07-fittings/muse-stalls/c07-lobby-trace-01/qa6find01/fixture/summary.json) | $15 cash plus $34 pending | $4 and 8 marks |

The two repeats hold aim steady. The marks expire without collecting anything. At a counter, E is named only in range. After a sale, B can open the Abilities tab and leaves purchase confirmation to the player. The [keyboard test](../evidence/focused-20261213-030551-de0894/finish-help/finish-help.log) checks a nine-second pause during the hint. A [separate memory-only comparison](../evidence/qa-dummy-20261213-031226-6f940d/boundary.log) covered old paid Find ownership, a $44 wallet plus $1 pending, and both service decisions.

The [assisted campaign](../evidence/focused-20261213-030551-de0894/connected-tour/connected-tour.log) reached Last Stop on this development branch with no Find purchase. It bought 16 tiers in Winter and one motor at each later stop, finishing with $2,065,665,730. The [door and checkout retest](../evidence/focused-20261213-030927-6cfae1/summary.json) passed after correcting stale denial receipts and the 720p notice height. See [the model](one-rate-model.md) for prices and old profile eligibility. These are source checks before full packaging.

## Replay and save checks · local branch only

The [input replay](../../confetti-afterparty/evidence/c07-lobby-trace-01/full04/audit.json) reproduced 28 of 28 wallet and bag checkpoints through command 303, including two cold resumes. The [personal diary](../../confetti-afterparty/evidence/c07-player-report/player-diary.html#03/000302) records the original impressions. Replay provides additional context.

* The two attempts with 9 of 18 in the bag were 3.19 m and 2.45 m from the station. The old selling range was 2.05 m. The Windows repeat above confirmed the new prompt at both positions.
* The missed E at the lit door rail landed 1.27 m from centre against a 1.25 m limit. Verify aim at both handles and at the adjacent wallpaper.
* After Hours adds a Lobby command to pause. The keys on step 305 selected it. The new pause menu names the destination. Verify the route again after packaging.
* The [old build failure](../../confetti-afterparty/evidence/c07-bag-boundary-20261213-023410-5f9175/) came from a synthetic split profile with a paid 136-slot bag. At 104 held, the displayed limit fell. At 106 and 136, a new connection could fail on cold Resume. The local fix preserves the original hotel slots. Existing C07 players should keep the source profiles and their copies separate.
* The [headless bag and gameplay tests](../evidence/focused-20261213-024210-f886f7/summary.json) included 461 migration checks. [Interrupted cleanup](../evidence/focused-20261213-024342-efe20d/summary.json) included 114 publication checks. [Two live processes and a cold restart](../evidence/qa-claim-pair-01/pair_07/proof.json) confirmed the second window could neither publish nor replace the active run. The recovered profile had $18 cash, 18 lifetime pieces and no second payment. These results use temporary data, Dummy audio and the isolated development branch at `1775ed3`.

## Decision

The [same-hash packet](../../confetti-afterparty/evidence/c07-packet/windows-4a01044/Review.md) includes 72 chaptered films. The [three independent assessments](../../confetti-afterparty/evidence/c07-followup-01/review.md) give 62–72 for Opus, 75–85 for Grok and 65–75 for the separate Antigravity Opus session used in place of Neon. These are ranges. No reviewer heard the mix. Only Grok reached 9 in both lead categories. The target remains 90 with all ten measured. Keep the installed rollback and previous Windows packages intact.

## Next checks in dependency order

1. Repeat the [two-preset 136-slot transfer](../../confetti-afterparty/evidence/legacy-bag-check01/summary.json) and [12 competing writer cases](../evidence/qa-race-af02edb95fc94e70bdd3b9e7f694040a/proof.json) on the next package. Keep synthetic data isolated.
2. Repeat the first-sale approach, the Roomy Bag purchase, the key cabinet and the last scraps. Separate player observation from controlled replays and preserve the input journal. Confirm the fourth score and personal diary independently.
3. Keep the $1 base, Tip Jar effect and early equipment prices. Check the single proposed Find price change separately. Compare the open shop, later motor access and a larger midgame bag. Check the number of trips, missed sweeps, purchases, progression and reload on a complete run before choosing.
4. Repeat close views of doors, held tools, the front desk, paper and exterior scenery on both settings. Compare default and capped pacing under the same conditions. Carry unresolved issues to the next reviewed batch.

[Detailed local handoff](../../confetti-afterparty/evidence/c07-coordinator.md) · [Original playtest requirements](one-campaign.md) · [Review process](consolidation-and-quality.md)
