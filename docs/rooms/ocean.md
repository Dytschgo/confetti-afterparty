# Ocean Terminal · 7.6 → 9
**Files:** `game/scale/maps/ocean/`, `game/scale/activities/ocean/`, `game/scale/port_dispatch.gd`, `game/campaign/mail_ship.gd`, `mail_foley.gd`, `marine_life.gd`, `whale_skin.gdshader`, `pelagic.gd`, `reef_school.gd`, stage 2 branches elsewhere.
**Problem:** the best hall. "J Find games" reads like a menu, and the hall takes 3.3 seconds to open.
1. The goal reads "Play the harbour games" with what the next one gives.
2. The ship is the thread: cargo you clear or send goes on board, the ship sits lower, the horn sounds, it leaves with a show at the end.
3. Each finished game changes something on the floor (a crane lifts a pile open, a lane is flushed).
4. Find what makes it slow to open and halve it without a visible loss. Report what you learn: other halls have the same cost.
**Aim:** 4 to 5 minutes. Clear goal, Loading and Reward at 9.
