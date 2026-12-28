# Confetti Afterparty 0.10.0-beta.16 for Windows

## Spend your first two skill points in the Lobby

Press **B** and open **Skill tree**. On a fresh save, unlock **Find** for 1 SP and choose your first active skill with the other point. Press **F** to spot the last scraps. Raise two neighbouring skills to level 3 to unlock their shared passive. With all six passives, Find becomes **Afterglow** and sweeps up nearby paper.

Room clears, cleanup milestones, first minigame wins and complete collections earn SP. Spend cash on equipment in **Upgrades**. The Lobby Vac now has five early fittings, and the Motor row shows which floor to clean for the next one.

## Around the hotel

- Clear both hotel floors to unlock free **Hotel service**. It fits Motor III and refunds what you paid for the Lobby Vac, tuning and Motor I–III. New prizes from keys or clams no longer increase the refund.
- Hold the vacuum on frost or damp paper to peel it loose. Gold Sunburst patches boost suction in Sunrise Ballroom, and live wires in Neon Arena can pull in two more piles.
- In Neon Arena, the **Stage Drums** bonus now uses your Tip Jar rate at pickup. Your bag still sells at the rate you have when you unload.
- Press **J** to find a game. During play, press **H** or click the left stick (**L3**) to reopen **How to**. Try the rebuilt games in Orbital Pavilion or use the mouse to work the levers and move luggage on Midnight Express.
- Use **Where to?** in the pause menu to revisit rooms as they open for travel.

## Bring your skills to the Proprietor

Sweeping Confetti Works is optional. Each quarter you clear earns 2 SP. Press **B** at the **Before the Fight** counter or beside the armed **Master Detonator** to spend them in **Skill tree**. Any remaining Works points arrive as the fight starts and can fund a retry.

The skills on **Q**, **C** and **X** become your Ultras. Choose two boss passives separately. Watch the clock hands meet before you roll, then attack while he recovers. **C** cycles Ultras and **X** casts when charged. To change your kit for a retry, choose **Prepare next attempt** from pause.

## Updating

Extract the ZIP into a fresh folder and run `ConfettiAfterparty.exe`. Choose **Continue** for an existing Collection save. Older skill purchases convert to the new tree. Check the active and boss slots before you fight.

## For developers working from source

Run `python -B scripts/economy.py` from the project root to compare skill builds and equipment purchases in `evidence/economy/report.html`.
