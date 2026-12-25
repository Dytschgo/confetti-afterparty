# Proprietor fight · 8.1 → 9
**Files:** `game/factory/boss/`.
**Problem:** neither save records a win. The "Turn it into a gun" hint stays. Three warning sounds are easy to miss.
Keep the soulslike handling, the sword that becomes a gun, the music and the entrance exactly in spirit. Do not redesign the fight.
1. The weapon hint goes away once used, for good.
2. After three losses offer a start at the second half. A win that way counts and is named honestly.
3. Warnings: `wind_claw` 6 to 8 dB up; when a warning starts, held fire and ordinary hit tails dip 3 to 4 dB for 180 ms; the ring gets a clear leading edge (first 150 ms +3 dB, slam tail −4 dB); the dry click of the gun 120 ms later.
4. The skills now rest at least 30 seconds and are weaker. Check that the fight is still fair with a bare kit and with a full one, and set the health so that a good player wins in 4 to 6 minutes.
5. The win is saved and shown, and gives the ending it deserves. Test it.
6. Read the extra tonic and the second try if the Works offers them (plan `works.md`, point 5). Agree on the name `boss_help` in the kit: a dictionary `{tonic: bool, second_try: bool}`. Missing means none.
**Aim:** 9 without losing anything that got it to 8.1.
