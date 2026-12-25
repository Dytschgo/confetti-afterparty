# Windows playtest notes · The Ballroom search

Updated 13 December 2026. The [current campaign](active-playtest.md) starts in the Lobby. Keep every existing installation, launcher and profile. Use the same launcher when you return to a test campaign. Keep all evidence local.

## What the player saw

[Muse’s illustrated diary](../../confetti-afterparty/evidence/c07-player-report/session-04.html#04/000535-003) includes 112 marked stops, 1,660 pictures and 39 wallet changes through input 560 on the frozen C07 Windows build 4a01044. Muse made the decisions using screenshots and private controls. Four sessions include 2,064 seconds of fixed simulation ticks. That covers menus and movement. Reading the screen between commands took additional time. A human playthrough time is still open.

| Room | Outcome | Next test |
|---|---|---|
| [Lobby](../../confetti-afterparty/evidence/muse-diary-c07/chapter-01-lobby.md) | 520/520. The last few scraps took about 85 commands to locate. | At $11 cash and $34 pending allow the player to sell, deliberately buy Find for $45 and press F. Finish another run without the purchase. |
| [The After Hours](../../confetti-afterparty/evidence/muse-diary-c07/chapter-02-club.md) | 1,380/1,380. Three paid bags earned $4,202. All 22 remaining scraps were in the settled fan lane at the long stall. | Allow the quiet Find suggestion in a settled lane. Keep it out of the active fan sequence. |
| [Sunrise Ballroom](../../confetti-afterparty/evidence/muse-diary-c07/chapter-03-progress.md) | 963,792/1,000,000. The last 17 gameplay commands added nothing in 73.4 seconds of input. A gold frame was visible on the floor while a key hinted at a picture already hanging in the gallery. | On the next cold start verify $1,007,556 plus 693,013 held at $5 each and all portraits still to find. Test correction independently of the blind run. |

The three collectibles on Pause match three visible cards for the [remote](../../confetti-afterparty/evidence/muse-04/000331-008.png), [skate](../../confetti-afterparty/evidence/muse-04/000389-006.png) and [key](../../confetti-afterparty/evidence/muse-04/000535-003.png). The portrait objective counts a different task. The $1,228 refund covers the Lobby Vac for $108 and the first three motors for $160, $340 and $620. The player kept those items. These two questions are resolved.

## Playable comparison · QA6

Use [Play](../evidence/verify-20261213-032552-311ad0/Play.cmd) or [continue a separate copy of an earlier preview](../evidence/verify-20261213-032552-311ad0/Continue%20previous%20preview.cmd). QA6 b8270a7 is an independent follow-up to C07. See [receipt](../evidence/verify-20261213-032552-311ad0/verification.json), [189 focused groups](../evidence/focused-20261213-032556-91f02e/summary.json), [concurrent writer tests](../evidence/qa-race-b366101ce2ba49dfa7eee1683e98de7d/proof.json) and [legacy transfer](../../confetti-afterparty/evidence/legacy-bag-check02/summary.json). Windows SHA-256 29395354DCF7D89CA000C315B5E8233AF07434C34675ED4257971F3BDB46F615.

* [Paid Find](../../confetti-afterparty/evidence/c07-next-playtest/find.html#find45-after-f/low/pair) marked eight scraps on a matched-input replay. [The earned $1,800 sale](../../confetti-afterparty/evidence/c07-next-playtest/receipts.html#earnedsale-es-before-quote/low/pair) passed before and after the optional free service. The second route separated the setup sale.
* [Winter Garden](../../confetti-afterparty/evidence/c07-qa6-fresh-garden01/verified-arch.json) started with Motor III, Room 102 and an untouched floor. On both presets, the first arch was 2.72 m away compared with 14.83 m to the counter trigger. The difference before rounding was 12.12 m. One 100,001-piece sale, a $150 unlock and a 7,800-piece sale left $107,651 after two cold reopens. Q started locked. The first ride reserved the charge. Direction was guided, so unaided discovery is still open.
* [Midnight Express](../../confetti-afterparty/evidence/c07-qa6-window-audit02/review.html#normal/12/step) uses a fixed camera after walking to an observation point on a staged cleared floor. Each preset supplied 45 lossless images at eight-tick intervals. The train travelled 21.71 m at 3.700 m/s through two carriage joins. The Normal reflection moved with it. Low has a static floor. A one-tick delay can escape this check. This comparison says nothing about physical display pacing. The first test script looked up unrelated materials in a typed list and its output was rejected. The corrected observer checks the material type before lookup.
* The [control for gallery turns](../../confetti-afterparty/evidence/c07-qa6-galleryvisit01/verified-gallery.json) reproduces a down arrow in both presets. The [Room 101 control](../../confetti-afterparty/evidence/c07-qa6-guest10101/verified-guest101.json) shows a misleading clue and repeated tip text on inspection, with no second payment.


## What changed after the diary

* **Portraits** now distinguish a buried work, a visible work and a carried work. Entering the gallery empty-handed points back to the floor. On the main floor, a visible frame can attract the direction arrow after 20 active seconds without a pickup. Pausing stops the timer. The arrow points toward the shorter turn when the target is behind. Directly above the frame, look down and press E. The game keeps the player's aim. A key pays once and gives a different clue after pickup.
* **The last few pieces** get a quiet fold on Normal between moving highlights. Low keeps its steady highlight. The stalled-search hint can appear once the club fan has settled. F still needs a deliberate $45 purchase, uses no socket and moves no paper. Opening Supplies from its hint starts with an explanation of F. Inspecting Shockwave still shows the current bag and reach.
* **The Front Desk** shows what is still short after selling a held bag. For example, a $136 bag and an empty wallet give “Short $24” on a $160 motor. A bag that closes the gap shows “Unload first”. Only cash pays. The fill meter empties with payment. At the station an affordable, newly available Motor IV or higher appears in the empty-bag prompt until its offer has been seen in Supplies. The suggestion never triggers a purchase. The $0 service stays optional.
* **Winter Garden** responds to a brief look at a visible arch when the first ride has a benefit or the arch is a shorter way back with a load. Walk up and press E to ride. At the shared stop a loaded bag sells first. A first ride before buying Shockwave saves a charge for later. Unlocking Shockwave still costs $150. A full charge gets no extra credit. Looking away clears the highlight. The pass and its first charge continue to use the saved record.

### Controlled checks

On [the previous Windows build](../../confetti-afterparty/evidence/c07-qa6-portraitwait01/verified-portraitwait.json), B and C were exposed in a prepared Ballroom with 141,637 pieces left. A lay nearer but was still buried. After 20 active seconds there was no direction to a distant exposed frame. This is a controlled case distinct from Muse’s actual 36,208 pieces remaining. On the [eight-piece control](../../confetti-afterparty/evidence/c07-next-playtest/c07-qa6-fold-last801-foil.json), none of five nearby scraps had a strong change at eight of seventeen sampled instants on Normal. All five showed one at every sampled instant on Low. A strong change means a pixel at least 48 levels away from its starting value in one RGB channel. The measure says nothing about which pieces people notice.

The first station trial showed that refreshing the shop after free service acknowledged the next motor even when the player had never opened its offer. The acknowledgement now follows a deliberate shop visit. A second setup put the viewer at bare floor height inside two older banks. The corrected close-up tests use the same standing height as play, keep the line-of-sight check and exercise a buried work before lifting an exposed one.


### Two shopping choices on the same floors

The [45-case report](../evidence/qa-combined-20261213-064243-e10a86/proof.json) includes two assisted, headless runs from New Game to Last Stop. Both clear all eleven rooms without buying Find and reopen twice. Both start the large rooms with $2,315, make the same 23 purchases for $339,785 and earn $2,066,000,000 from paper there. The [room comparison](../evidence/qa-combined-20261213-064243-e10a86/compare.txt) below excludes the two hotel rooms and menu time. Both policies use primary suction, with no Shockwave. Timing is fixed simulation input, so it cannot predict how long an unaided person would spend.

| Large-room measure | Fit at next room entry | Fit when available at a station |
|---|---:|---:|
| Deposits | 40 | 27 |
| Productive primary pulses | 16,854 | 13,018 |
| Movement and cleaning ticks at 60 Hz | 127,016 | 104,512 |
| Travel in metres | 3,709.68 | 3,400.09 |
| Key tips | $3,975 | $4,750 |
| Last Stop wallet | $2,065,666,505 | $2,065,667,280 |

The $775 difference comes from the motor fitted when the first five keys were picked up. Tips increased by $25, $50, $100, $200 and $400. The later four were already at $800 each. The independent balance check rejected 32 deliberately altered logs. These were test inputs. Both original records reconciled without a discrepancy.

### Paid Shockwave

Both [matched runs](../evidence/qa-paid-pressure-20261213-065125-c3e0c3/proof.json) buy all four Shockwave levels in Orbital Pavilion for $30,450. Only one uses Q, and only in Orbital and Aurora. The [independent check](../evidence/qa-paid-pressure-20261213-065125-c3e0c3/paid-check.json) found 32,116 versus 22,306 active ticks and 5,481 versus 3,065 productive applications across those two rooms. A primary pull and a Shockwave can occur on the same tick. Q collected 81,458,154 of the 160 million pieces. Both runs needed eight deposits in those rooms and finished Last Stop with $2,065,636,830.

The 30.55% tick reduction and 44.08% application reduction clear the targets of 15% and 20% without extra trips. This compares deliberate use with leaving Q idle after paying for it. Whether players discover the timing and choose to buy Q remains an open playtest question.

### Copy of the actual Ballroom stop

[Reopening the stopped laboratory session](../../confetti-afterparty/evidence/c07-qa6-ballroom9601/verified-lab.json) in QA6 brought back 36,208 pieces on the floor, $1,007,556 in cash and 693,013 in the bag worth $3,465,065. All three portraits were exposed and none had been lifted. The new bag capacity was 7,500,016. The station action took priority over the arrow. [Walking for 60 ticks](../../confetti-afterparty/evidence/c07-qa6-ballroom9602/verified-lab.json) cleared the station prompt. After twenty active seconds the old camera still showed no arrow. [The QA7 retest](private-playtest.md) reached a real pickup on both presets and retained it after Resume. Keep the original session sealed for the independent C07 review.

### Sweeping through the east arches

On the fifth private Windows session the player [sold the full load](../../confetti-afterparty/evidence/muse-05/000562-003.png) for $3,465,065. That brought cash to $4,472,621. [On the tile beside the carpet](../../confetti-afterparty/evidence/muse-05/000582-002.png), holding the mouse for 220 ticks left the counter at 963,792. The game had already put the vacuum away. This is easy to mistake for broken mouse input. Replaying all commands 561–594 from a separate copy of the closed checkpoint [matched the original readings](../../confetti-afterparty/evidence/edge-delivery-01/comparison.json). Both attempted menu clicks at y=227 landed just below the controls. Clicking the same Settings button at [y=200](../../confetti-afterparty/evidence/edge-delivery-01/000595.png) opened it.

The connected campaign now lets the player sweep the opening up to the red carpet. Attempting a sweep on the carpet briefly directs them back to the Ballroom floor, without covering an active prompt for a portrait. Moving west along the glass at the outer edge follows the 40 cm lip back onto the floor. The correction uses the requested step length. Aim stays under the player's control.

The [headless comparison](../evidence/qa-edge-20261213-082337-9d9b98/check.json) uses staged starting positions, a stock vacuum and no Find. Each preset failed ten checks before the correction. The same player inputs now take 12 and 87 pieces in the two openings, respectively. Each piece goes into the bag once with $1 pending. A shallow pass collects zero. Both return strafes stay within the walking bounds. These are isolated regressions. The original independent player still has to reach the next room.

## What to verify next

Use a disposable export for the changes, check its exact build ID, and repeat the same controls. Verify both presets before claiming visual improvements. Freeze each complete candidate for review under the [15-group ledger](consolidation-ledger.md). Keep the three earlier opinions and the outstanding independent playthrough attached to C07. Compare the next complete integration with four fresh reviews. The lower-tier host, physical presentation and listening evidence remain open. Do not issue a score for unheard sound.
