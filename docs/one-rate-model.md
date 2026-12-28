# One rate across the campaign

A scrap sells for the same amount in every room with the same equipment and pay bonuses. A fresh campaign starts at $1 per piece. Each Tip Jar level adds $0.10, up to $2 at level X before any retained bonuses. The [price table](../game/campaign/upgrade_trials.gd) lists the rates in cents.

The [sale calculation](../game/campaign/supplies.gd) uses the rate when you sell the bag. Buy Tip Jar I before unloading 1,800 pieces and the sale pays $1,980 instead of $1,800. Fractional dollars carry over to the next sale. An older save can keep a higher promised rate or an unpaid fraction from the previous system.

- [Luck](../game/campaign/foil.gd) pays immediately for loose gold foil on new pickups. Its value depends on the venue. A Luck purchase gives no back pay.
- Paper donated to East Port Mail earns no cash. The donation counts toward the 500,000-piece goal.
- Skills use [skill points](progression-economy.md#skill-points). A fresh save starts with 2 SP. Find costs 1 SP to unlock and uses no active slot. Press **F** to scan without spending more points.

## Motor fittings

Cash alone cannot unlock a Motor fitting. [The campaign](../game/campaign/journey.gd) checks how much of the named floor you have cleaned. A room key cannot stand in for that work. Once you meet a target, you can buy the fitting from another room. Equipment already fitted on an older save stays in place.

For example, after Motor III, the first Motor IV fitting costs $787 at 5% of Sunrise Ballroom. The second costs $963 at 45%. Selling 1,800 pieces at base pay covers the cost of both, but the sale does not unlock either fitting. See [the full schedule](progression-economy.md#fitting-the-motor) for the five Lobby Vac adjustments and every later floor target.

The [campaign economy check](../verify/focused/collection_economy.gd) tests prices, prize eligibility and the purchases on each side of a cleanup threshold. The [current simulation](progression-economy.md#purchasing-power-by-venue) includes the Works, foil and the cash equipment budget.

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

The early-tip run with small lots could buy Motor XI after just 70,000 Ballroom pieces. The current campaign reserves its last fitting for 35% of Confetti Works. The old fixture counted sales and purchases. It did not measure walking, aiming or human playtime.
