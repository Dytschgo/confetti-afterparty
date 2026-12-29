# One rate across the campaign

A scrap sells for the same amount in every room with the same equipment and pay bonuses. A fresh campaign starts at $1 per piece. Tip Jar I and II add $0.10 each. In beta.18, tiers III–X each take two purchases, adding $0.05 apiece. All 18 purchases bring the [sale rate](../game/campaign/upgrade_trials.gd) to $2 before bonuses.

The [sale calculation](../game/campaign/supplies.gd) uses the rate when you sell the bag. With the first part of Tip Jar III installed, three pieces at $1.25 pay $3 and leave $0.75 in change. The next piece pays $2 including that change. An older save can keep a higher promised rate or an unpaid fraction from the previous system.

- [Luck](../game/campaign/foil.gd) pays immediately for loose gold foil on new pickups. Its value depends on the venue. A Luck purchase gives no back pay.
- Paper donated to East Port Mail earns no cash. The donation counts toward the 500,000-piece goal.
- Skills use [skill points](progression-economy.md#skill-points). A fresh save starts with 2 SP. Find costs 1 SP to unlock and uses no active slot. Press **F** to scan without spending more points.

## Motor fittings

After buying the Lobby Vac, you can fit the Motor in order in any room. Your next purchase depends on the equipment you own and the money in your wallet. Floor progress, achievements and unsold paper have no bearing on the price or availability.

For example, after Motor III, the first $51,750 fitting raises base pull from 780 to 1,115. The next $63,250 completes Motor IV at 1,450. The [full schedule](progression-economy.md#fitting-the-motor) lists all 24 Motor purchases, including five stock tune-ups.

The [campaign economy check](../verify/focused/collection_economy.gd) tests every purchase in a funded Lobby and checks that a partial Tip Jar reprices a held bag. The [shopping comparison](progression-economy.md#purchasing-power-by-venue) measures what paper and foil can fund across 11 rooms and the optional Works sweep.

## Archived comparison from the earlier shop

The original comparison measured how quickly a player could exhaust an unrestricted shop. It used the old prices, cash abilities and tank sizes. The fixture filled the bag, sold it and bought items in order until the next purchase was unaffordable. The 10k variants capped lots at 10,000 pieces until the last planned purchase. No run used permanent perks, optional discoveries or guest rewards.

| Historical policy | Service | Motor XI after Ballroom scraps | Last planned purchase after Ballroom scraps | All-room lots | Final cash |
| --- | --- | ---: | ---: | ---: | ---: |
| Motor first, then tips | No | 1,000,000 | 1,000,000 | 26 | $2,066,412,832 |
| Never buy tips | No | 1,000,000 | 1,000,000 | 26 | $413,546,392 |
| Early tips | No | 500,000 | 500,000 | 27 | $2,069,040,836 |
| Early tips | Yes | 500,000 | 500,000 | 27 | $2,069,042,064 |
| Early tips, 10k lots | Yes | 70,000 | 100,000 | 36 | $2,069,532,064 |
| Never buy tips, 10k lots | Yes | 310,000 | 460,000 | 71 | $413,547,620 |

The early-tip run with small lots could buy Motor XI after just 70,000 Ballroom pieces. The old fixture counted sales and purchases. It did not measure walking, aiming or human playtime.
