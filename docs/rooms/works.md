# Confetti Works · 7.3 → 9
**Files:** `game/factory/valley/`, `game/factory/factory_host.gd`. Not the boss folder.
**Problem:** up to three messages stack at the top. No Quit or Main menu in its pause menu (the interface owner adds that). Flat daylight. Opens in 3 seconds. The last lock sounds like the ones before it.
1. One message at a time, with an order of importance.
2. Low warm sun, long shadows, the citadel as the thing you see and want to reach.
3. The bigger piles make sense here: this is where all the confetti comes from. Raise the piles where the frame time allows, so the first valley view is the biggest confetti sight in the game.
4. Each workshop finished changes the valley in view (smoke stops, a flag goes up, a canal runs clear) and the citadel gate shows the count.
5. Money left at the end can buy help for the fight: an extra tonic and one second try, priced so that spare tens of millions matter. The boss reads this through one small documented value.
6. Give each lock its own step up in sound with the recordings we have: pickup lower, last latch about 120 ms later, repeats 3 dB down.
7. Halve the time to open.
**Aim:** First view, Clear goal, Reward, Loading and Effects at 9.

## One more hall of the same game

"Confetti work still feels different than the rest of the game." What differed from Ember Foundry and Midnight Express, by how much a player feels it, and what it is now:

| | Before | Now |
|---|---|---|
| 1. Paper | One-colour heaps from an engine of its own, with walls you bump into | The halls' `Field` and `View` (`valley_field.gd`, `valley_paper.gd`): one pastel carpet, drifts to 2.6 m, you stand on it |
| 2. Walking | Speed × 1.78, eased start and stop, a jump, eye at 1.73 m | The halls' step: full speed at once, no jump, eye at 1.64 m over the paper |
| 3. Look | Matte flagstones, noon light, own colour grading | Polished deck shader, low warm light, the halls' grading and edge smoothing |
| 4. Screen | ARMED plate, text arrow, shots label, round crosshair | CLEANED plate, goal line, one arrow, pending money, square aim point |
| 5. Money | The bag sold itself | E at the Cleanup Station, sack, timer. A full bag stops the vacuum. B opens Supplies |
| 6. Signs | Floating words | Gold letters on ink in a brass frame |
| 7. Collector | 18 m/s, swept by itself | The halls' 6.8 m/s and brakes, sweeps while the button is held |

Measured by `verify/focused/works_like_a_hall.gd` with the same machine and upgrades; Foundry, Express and the Works give the same numbers: walk 4.10 m/s, sprint 5.80 m/s, full speed in the first step, stop in the first step, no hop, eye 1.64 m, view 77°, aim point 6 px on 10 px.

Kept: the open valley, the four mills and their locks, dynamite, the collector, the detonator and the fight. Swept paper is saved (`valley_swept`), so coming back does not refill the valley. A walk past everything takes 3.3 minutes, sweeping on the way 4.7 (`works_pace_bench.gd`).
