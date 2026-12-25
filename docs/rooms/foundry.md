# Ember Foundry · 7.1 → 9
**Files:** `game/scale/deliveries/foundry_*.gd`, `game/scale/maps/foundry/`, `game/scale/activities/foundry/`, `forge.gd`, `forge_show.gd`, `foundry_bays.gd`, `pulse_iris.gd`, `seal_arc.gd`, stage 6 branches elsewhere.
**Problem:** the front piles hide the glassworks on arrival. Done in about two minutes.
**The event: the pour.** The crucible tips and pours a glowing load of confetti along the brass channel. It spreads over the floor from the channel outward, red hot and then cooling to its colours. Two pours. Do not cover a finished seal again: the recipe keeps the paper over the seals out of the delivery, and the seal rules in `forge.gd` stay right with held-back paper.
1. Lower the front pile so that the furnace is the first thing the player sees.
2. Each seal opened moves part of the machine, so that three seals lead up to the pour.
3. The glassworks makes something the player keeps in sight, and gives a clear prize.
4. Heat, sparks and light follow the pour. Low graphics keeps the shape of it.
**Aim:** 4 to 5 minutes. First view, Length, Reward and Cleaning feel at 9.
