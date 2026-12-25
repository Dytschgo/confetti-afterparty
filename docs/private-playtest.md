# Front Desk · private Windows comparisons

13 December 2026. [Current test notes](active-playtest.md) · [Muse’s playthrough](../../confetti-afterparty/evidence/c07-player-report/session-04.html) · [Ballroom progress](ballroom-search.md)

## QA7 · earlier control

[QA8](winter-garden-playtest.md) includes the close, hand, speech and portrait fixes discussed below. Keep QA7 as the control.

[Play with a separate profile](../evidence/verify-20261213-065554-1c86a8/Play.cmd) or [continue a copy of an earlier preview](../evidence/verify-20261213-065554-1c86a8/Continue%20previous%20preview.cmd). Use the same launcher for Resume Game. New Game starts at the Hotel Lobby. On this build use **Esc → Main menu** before closing. Closing the window during active play can rewind timed effects. Preserve the installed game and all previous local previews.

Build `1cb43b12274b22292ee503ae216ad6be386aaf78` · Windows SHA-256 `383C70E983C54C74432D24B9F72FEE500C0B4BD07E9005194E5EBF63FF208959`. [Startup receipt](../evidence/verify-20261213-065554-1c86a8/verification.json) and [189 passing focused groups](../evidence/focused-20261213-065559-9b054f/summary.json). The startup test did no visual walkthrough. The comparisons below used separate copies on a private Windows desktop, game-only captures and Dummy audio.

## What changed after the playtest

| Player question | Windows result |
| --- | --- |
| Where do I find the paintings? | [The Room 101 key](../../confetti-afterparty/evidence/c07-next-playtest/portraits.html#guest-02-earned/low/pair) names the floor first. The gallery has routes back to it. [Look down](../../confetti-afterparty/evidence/c07-next-playtest/portraits.html#look-03-level/low/pair) only appears when a nearby uncovered portrait is below the player’s gaze. No camera turn or Find purchase. |
| How do I make progress at 96%? | [Resume from a stopped lab copy](../../confetti-afterparty/evidence/c07-next-playtest/ballroom.html#hint/both) with 36,208 scraps left and all three frames exposed. Walking off the counter mat and making no pickups for 20 active seconds brings up a turn towards a frame. E at the frame lifts it. Returning to the title and choosing Resume Game kept the painting, $1,007,556 cash and a 693,013-piece load worth $3,465,065. [The same walk in both presets](../../confetti-afterparty/evidence/c07-qa7-b96-read-ballroom9601/verified-notices.json) confirmed an obsolete instruction about buried works on return. |
| Is there a clue before buying Find? | [Look at the last eight scraps](../../confetti-afterparty/evidence/c07-next-playtest/garden.html#last8-eight-282/normal/pair). In Normal all five nearby pieces showed a strong reflection at all 17 sampled phases, up from one phase. Low held at 17. The comparison measures a change of at least 48 in one 8-bit RGB channel near each projected piece. It cannot say whether a player notices. |
| Can I afford Find before leaving? | [The $45 route](../../confetti-afterparty/evidence/c07-next-playtest/garden.html#find45-b-open/low/pair) starts with $11 and 19 held at $2 each. E pays $38. B opens Unlock Abilities when suggested. Buying Find leaves $4. F marks all eight for eight seconds and leaves collection to the player. |
| What does the Garden arch do? | [Look at the station arch](../../confetti-afterparty/evidence/c07-next-playtest/garden.html#garden-perks-garden-look/low/pair) and approach. The first ride reserves one charge. It survives [a title-screen round trip](../../confetti-afterparty/evidence/c07-next-playtest/garden.html#garden-perks-garden-resume/normal/pair) with 100,001 pieces held. Selling them, unlocking Q for $150 and selling its 7,800 pickups left $107,651. [Both presets](../../confetti-afterparty/evidence/c07-qa7-fresh-garden01/verified-arch.json) showed 12.12 m less straight-line walking to interaction range from the test position. The room started untouched with Motor III and the Room 102 key staged. |
| Does an old full bag still pay once? | [Eight process starts](../../confetti-afterparty/evidence/legacy-bag-check03/summary.json) covered the old $136 bag, import, settlement and another attempt after restart on each preset. [Six contested sales](../evidence/qa-race-72bf5f6aa7784f3d985a7a907243ff50/proof.json) used separate processes with the same $11 load. One payment survived each pair. |

The [gallery viewer](../../confetti-afterparty/evidence/c07-next-playtest/portraits.html) pairs 28 moments and [Garden and Lobby](../../confetti-afterparty/evidence/c07-next-playtest/garden.html) pairs 53. Both use guided inputs and prepared starts. The room clock excludes the tester’s planning time. Chapter holds and delayed presentation are reported separately in individual receipts. These tests establish no personal completion time, physical display pacing, listening score or lower-end hardware results.

## Follow-up controls

The open issues have paired controls on this build. [Direct close](../../confetti-afterparty/evidence/c07-check-baseline-timer01-direct/read/summary.json) was exercised through a scene notification. After five seconds a 17-second cooldown returned to 22. [Pause first](../../confetti-afterparty/evidence/c07-check-baseline-timer01-control/read/summary.json) retained 17. Check an item replay and an unwritable save in the same revision before offering another candidate.

[Rapid chute sales](../../confetti-afterparty/evidence/c07-check-baseline-portretry01/summary.json) caught an ignored second transaction before the first throw landed. Ordinary cash sales and optional Port Mail donations need separate checks. [Tutorial and gallery clips](../../confetti-afterparty/evidence/speech-qa7/summary.json) reproduced a purchase instruction continuing after fitting and 0.84 s Normal and 0.74 s Low of advancement under a hidden caption. These are playback positions reported by the engine. No one heard the device output.

## Isolated fix under review

[The paired source check](../evidence/qa-close-20261213-074508-60e292/check.json) applies the same tests to a control and the proposed changes, in a temporary project with isolated saves and Dummy audio. All seven negative cases failed on the expected assertions. All 16 groups passed on the proposed code, including 1,350 numbered assertions and the earned Lobby through Ballroom, Lobby return and Resume. All 13 source files matched the tested copies after integration.

* Closing while walking or inspecting a key writes elapsed cooldowns and stamina. A failed write exposes the warning. A later campaign change by a second writer still wins.
* The counter shows the new amount after every pickup in range. A second real load can be sold at either chute while the previous toss is finishing. The separate no-cash shipment still needs explicit confirmation.
* A successful first vacuum fitting retires the obsolete instruction. Backing out resumes the original line. With captions enabled, opening Supplies holds a portrait line until the same painting and text can reappear together.
* A held painting no longer prompts a fresh search under the paper. The objective follows the action indicated by the compass. It still points to an exposed work nearby when appropriate. The Low preset plays a hand movement on real contact.

**Next measurement** — after the independent player hands back the private renderer, verify startup and repeat the 96% walk through one pickup and Resume on both presets. Require a truthful prompt on entry, the correct next action while carrying and no search notice after Resume. Repeat the paired close, chute, supply, speech and hand controls, including prior-profile and competing writer tests. Keep the [frozen C07 review](front-desk-playtest.md) and its active diary independent.
