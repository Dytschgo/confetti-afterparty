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
