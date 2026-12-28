# Campaign progression and balance

On a fresh Collection save, you can afford the cheapest fully upgraded fight kit **halfway through Aurora** for **76 SP**, with no minigames or guest keys. To buy the **entire skill tree** for your first fight, you need every qualifying win, every set and a full Works sweep.

These figures are a **beta.16 snapshot**. [Run the local balance report](#run-the-local-balance-report) to check the current game or try a change.

## Skill points

Open **Supplies → Skill tree**. Spend your first point on **Find** and the second on any active, even before buying the vacuum. **F** marks paper for eight seconds without using an active slot.

Each active costs 1, 2, 3, 4, 5 and 6 SP for successive levels, or **21 SP** in all. Two neighbours at level 3 unlock their shared passive for free. Its next levels cost 2 and 4 SP. They cut the cleaning cooldown from 90 to 75 to 60 seconds and the combat cooldown from 45 to 35 to 25 seconds.

| Neighbouring actives, clockwise | Passive | While cleaning |
| --- | --- | --- |
| Juggernaut Express + Typhoon Servitors | Overdrive | Sustain a pull to double suction for 10 seconds. |
| Typhoon Servitors + Annihilator | Shockwave | Sweep a circle when dense piles surround you. |
| Annihilator + Solar Guillotine | Supernova | A large pickup starts blasts in nearby piles. |
| Solar Guillotine + Prism Ricochet | Disco Ball | Beams collect from several nearby piles. |
| Prism Ricochet + Chrono Singularity | Magnet | Paper just out of reach widens suction for 12 seconds. |
| Chrono Singularity + Juggernaut Express | Time Warp | When two equipped skills are cooling down, recharge twice as fast for 15 seconds. |

All unlocked passives work while cleaning. Two unlock **Enhanced Find** for dense piles, four unlock **Master Find** for visible gold foil and six unlock **Afterglow**. It sweeps nearby paper up to your bag limit. You can refresh the markers during the eight-second sweep cooldown. In the [fight kit](bring-your-build.md), the actives in **Q, C, X** become Ultras. Only the passives in **I, II** work in combat.

### What you can spend before detonation

These are cumulative SP before spending, in [door order](../game/campaign/venue_identity.gd), with no guest keys or games.

| Start | Lobby | After Hours | Sunrise | Winter | Ocean | Neon | Foundry | Orbital | Tidal | Express | Aurora |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 4 | 8 | 16 | 24 | 32 | 40 | 48 | 56 | 64 | 72 | 84 |

The two hotel clears pay 2 SP each. In After Hours, uncovering the **Disco Skate and Stage Remote** completes a required set (+2 SP), bringing you to 6 before the clear takes you to 8. From Sunrise onward each floor pays 2 SP at 25%, 50%, 75% and completion. Sunrise needs all three portraits to finish. Aurora pays 4 extra on completion.

**The Works sweep is optional.** Arm all four mills and use the Master Detonator to advance. Spend your points with **B** before detonating. Any missing Works awards arrive as the arena opens, too late for the first loadout. They can fund a retry. The first victory adds another 2 SP.

| Works swept before detonation | 0% | 25% | 50% | 75% | 100% |
| --- | ---: | ---: | ---: | ---: | ---: |
| Spendable without optional awards | 84 | 86 | 88 | 90 | 92 |
| Maxed kits affordable without optional awards (of 300) | 96 | 96 | 258 | 258 | 258 |
| Spendable with all optional awards | 156 | 158 | 160 | 162 | 164 |
| Added at detonation on either route | +8 | +6 | +4 | +2 | 0 |

The starting grant and all floor awards through the Works total **90 SP**. The required set brings that to **92**, even if you sweep nothing in the Works. Victory brings it to **94**. With all optional awards those totals are **164** at detonation and **166** after victory.

### Builds and optional rewards

**19 SP fills all five fight slots.** Buy Find and raise three neighbouring actives to level 3 (1 + 3 × 6). Chrono Singularity, Juggernaut Express and Typhoon Servitors unlock Time Warp and Overdrive for free. You can afford this halfway through Winter without optional rewards. It doesn’t guarantee a win.

Each build starts from scratch and includes Find. Three adjacent level-six actives cost **64 SP**. Max their two shared passives for **76 SP**, or raise the other three actives to level 3 for **82 SP** with Afterglow. Both together cost **94 SP**. The **full tree** maxes all six actives and all six passives for **163 SP** (1 + 6 × 21 + 6 × 6).

There are 20 ways to choose three actives and 15 ways to choose two boss passives, ignoring slot order. Each extra active needed to unlock those passives costs 6 SP to reach level 3. A full Works sweep plus one optional guest key set brings you to 94 SP, enough for **any of the 300 kits** with Afterglow.

- **18 first qualifying wins × 3 SP** add up to 54 SP. Lighthouse Island pays cash on the first finish. Only first place earns SP, even if you get gold on a replay. In Foundry, uncover all three seals, then play **Glassworks → Sun Press → Magnetic Crane**.
- **Nine optional sets × 2 SP** add up to 18 SP. Collect the guest key alone in Sunrise, Winter, Ocean, Neon, Foundry and Aurora. Orbital, Tidal and Express each require their own key and a part. Win all three games in that venue, then take the Gravity Lens, Pearl Impeller or Conductor’s Cam respectively. On Express, play **Clocktower Junction → Suitcase 101 → Summit Run**.

With all ten sets, you can skip **one** of seven wins and still buy the full tree after victory. Any Ocean or Neon game works, as does Magnetic Crane. Missing Lighthouse gold leaves **161 SP** at detonation and **163** after victory. Missing Summit Run also costs the Cam set, leaving **159** and **161**. Skipping an earlier Express game blocks the later ones too.

A **$10,000,000 reset** refunds spent SP except Find and clears the other levels, slots and Find evolutions. Starting a [new game](../game/campaign/journey.gd) with **Keep my collectibles** retains completed sets and their points. If you’ve beaten the Proprietor, you also keep the Crown and its 2 SP. Repeat victories earn no extra SP.

Older Collection saves retain compatible skills and slots. The [training rules](../game/campaign/skill_training.gd) cover any conversion shortfall with a one-time credit that shrinks as needed to keep the lifetime total within 166 SP.

## Cash upgrades

Buying all 12 equipment tracks outright costs **$1,187,641,968** across 103 tiers and 171 purchases. Seven tracks split tiers after the first into 40% and 60% payments. Motor IV to XI split 45% and 55%. The [equipment prices](../game/campaign/upgrade_trials.gd) exclude skill resets, room fittings and boss supplies.

### Fitting the Motor

The $108 Lobby Vac starts at six scraps per pulse. Each fitting requires the preceding one. Clean the named floor to unlock a purchase, even with a prize card. You can buy it later from another room. After both hotel clears, optional free service fits the vacuum and Motor through III and refunds covered purchases once.

| Fitting | Floor progress needed | Cost of each purchase | Base pull after each purchase |
| --- | --- | ---: | ---: |
| Lobby Vac tuning | Own the vacuum | 20 / 25 / 30 / 35 / 50 | 8 / 10 / 13 / 16 / 20 |
| I | Finish tuning | 160 | 36 |
| II | After Hours 20% | 340 | 145 |
| III | After Hours 70% | 620 | 780 |
| IV | Sunrise 5% / 45% | 787 / 963 | 1,115 / 1,450 |
| V | Winter 15% / 50% | 135,000 / 165,000 | 2,375 / 3,300 |
| VI | Ocean 15% / 50% | 607,500 / 742,500 | 5,150 / 7,000 |
| VII | Neon 15% / 50% | 1,890,000 / 2,310,000 | 8,400 / 9,800 |
| VIII | Foundry 15% / 50% | 4,050,000 / 4,950,000 | 11,500 / 13,200 |
| IX | Orbital 15% / 50% | 7,200,000 / 8,800,000 | 19,100 / 25,000 |
| X | Tidal 25% / Express 30% | 12,150,000 / 14,850,000 | 33,900 / 42,800 |
| XI | Aurora 30% / Works 35% | 22,185,000 / 27,115,000 | 54,664 / 66,528 |

### Finishing a room

**Big Sweep** gains extra width from 55% to 80% clean. At tier X the nozzle radius rises from 2.34 m to 4.50 m before relics. **Tip Jar** raises the [sale rate](one-rate-model.md) from $1 to $2 per piece in $0.10 steps. **Luck** pays for [gold foil](../game/campaign/foil.gd) immediately on new pickups. Each level adds one find per hundred pieces after the first 108 Lobby pieces. A Works find pays $70. Unsold paper counts as pending income.

## Purchasing power by venue

The **paper and foil model** uses shop quotes, bag capacity, sales with Tip Jar and immediate foil income. On all nine routes, the [simulated shopper](../verify/focused/collection_shopper.gd) saves for the **$108 Lobby Vac first**, passing up the $30 Roomy Bag at $36. The cheapest-first strategy applies after that purchase. It sells and shops at full bags, room ends or after at most a tenth of a room.

- On arrival at the Works, this shopper has **169 of 171 purchases** and **$70,695,970**. A zero-sweep finish earns no Works paper or foil income.
- The last Motor fitting unlocks at **35%**. Buying it while carrying paper can finish all equipment with $46,080,970 in cash. Selling the bag adds $70,000,000, enough to cover both boss aids. The regular shopper finishes at 40%, the full-bag shopper at 50% and shoppers who defer Tip Jar or Luck until the Works at 90%.
- Selling the entire Works floor leaves the cheapest-first shopper **$473,580,970**. This surplus assumes all 100 million optional pieces.

In live play the hotel adds **$634** ($500 for clears and $134 in discovery tips). The Skate adds 15 bag slots and 10% foot speed. The model omits these, the Lobby demo, free service and refunds, inherited perks, boosts and arcade prizes. Earlier cash and capacity change what you can buy next, so adding $634 to the final balance won't reproduce a live run.

The SP routes track arcade cash separately. Finishing all 18 games pays **$5,625,000** in first-completion envelopes even if you miss Lighthouse gold.

For simulated travel, pickup and unload times, use the separate [pacing check](../verify/focused/collection_pacing.gd). It takes hotel service and moves directly between patches. It excludes time spent shopping, searching and playing minigames.

### Selling at the Motor gate or after a full sweep

At each endpoint, `income_grid.csv` compares 66 pairs of Luck and Tip Jar limits. Each run starts fresh, buys the vacuum then the cheapest upgrades, and sells all carried paper. To qualify, a run must reach both limits, finish the other ten tracks and keep **$55 million** for an Extra Sun Tonic and a Second try. Filter for `best=True` to find the qualifying runs with the lowest spending on Luck and Tip Jar, including ties.

| Works swept | Luck | Tip Jar | Spent on both | Cash before aids |
| --- | --- | --- | ---: | ---: |
| 35% | V | VII | $12,664,495 | $59,380,970 |
| 100% | IV | III | $464,495 | $77,740,970 |

Under this strategy, leaving at 35% means sweeping 65 million fewer pieces and spending $12.2 million more on income upgrades. The full-sweep plan uses lower limits from the start.

## Run the local balance report

Follow the [Windows source setup](../README.md#run-and-test-from-source-on-windows) for Python 3.12 and Godot 4.6.3. From the project root, run

```powershell
python -B scripts/economy.py --out evidence/economy
```

Open `evidence/economy/report.html` locally. The script runs `economy_sp` and `economy_cash` with isolated Godot saves and the [headless worker and CPU settings](focused-tests.md#cpu-and-workers). These cases stage progress and exercise purchases without playing every input. The script imports on a clean checkout. Use `--import` after asset changes.

- `sp.csv` shows SP by venue and source. Use `works.csv` for the first loadout, `goals.csv` for build costs and `mixes.csv` for feasible wins and sets.
- `cash.csv` shows venue and Works balances. `cash_routes.csv` compares strategies and flags the first unaffordable purchase.
- In [`income_grid.csv`](#selling-at-the-motor-gate-or-after-a-full-sweep), `luck` and `tips` are requested limits. Check `luck_level` and `tips_level` for levels reached, `investment` for their cost and `balance` for cash after selling.
- `report.json` holds the combined data. Keep `capture.json`, `economy_sp.json` and `economy_cash.json` together for fast reruns.

### Project a change without running Godot

**Projections leave the game unchanged.** `--reuse` checks the previous capture for stale inputs or altered receipts. Use a separate `--out` to keep the baseline. The default report includes the first two SP examples below and equipment at 90% and 110% of current prices.

```powershell
python -B scripts/economy.py --reuse evidence/economy --out evidence/early --path straight --start-sp 4 --finale-sp 2
python -B scripts/economy.py --reuse evidence/economy --out evidence/wins --path completionist --win-sp 2
python -B scripts/economy.py --reuse evidence/economy --out evidence/mix --wins 17 --sets 10
python -B scripts/economy.py --reuse evidence/economy --out evidence/motor --cash-route gate --track motor --price-percent 110
```

These experiments model **fresh runs**. Beta.16 still gives 2 SP at the start, 4 extra at Aurora and 3 per qualifying win.

- **4 starting SP and 2 extra at Aurora** let you buy Find and three actives immediately. On the straight route the first free passive becomes affordable at 50% of Sunrise instead of 75%. The total after victory stays at 94 SP.
- At **2 SP per win**, a perfect run ends at 148 SP, 15 short of the full tree. Converted saves can still reach 166 with legacy credit.

Use `--clear-sp` for quarters, clears and victory together, or `--set-sp` for every set. Choose a captured `--path` (`straight`, `keys`, `middle`, `missing_part`, `no_gold` or `completionist`) **or** specify a mix. Include After Hours in `--sets`. The third example reaches 163 SP only after victory. The script rejects impossible combinations and fills in the highest feasible missing count. For example, `--wins 0` allows seven sets.

The last projection prices each Motor purchase at 110% on the route that shops at the gate. Omit `--track` for all equipment. Income and purchase order stay fixed. In beta.16 the higher tuning costs leave the shopper **$5 short on the first bag upgrade** in the Lobby. The route stops there. The remaining margin is only a budget comparison.

### Measure an edited game

After editing [rewards](../game/campaign/skill_training.gd), [skill costs](../game/campaign/skill_ring.gd) or [equipment rules](../game/campaign/upgrade_trials.gd) in a private copy, run a fresh capture without `--reuse`.

```powershell
python -B scripts/economy.py --out evidence/changed
```

The script passes `--economy-measure` to the two Godot cases internally. It still rejects inconsistent receipts and calculation errors. Changed balance targets appear as warnings in the console, near the top of the HTML report and in `report.json` under `measurement_notes`.

### Check existing saves and run strict tests

**Test copies of existing, converted and reset saves before shipping.** All 1,098 SP awards matched the projections across six staged routes in beta.16 and the two experimental builds. Reloading older saves exposed two separate problems.

- Raising `START` to 4 lowers `_legacy_limit` from 143 to 141 even with the offsetting Aurora change. A converted save with 143 SP of credit fails to reload both before and after a skill reset.
- Lowering `WIN` to 2 cuts earnings on an Ocean save with two wins and no guest keys from 38 to 36 SP. The player already spent 37 on Afterglow, so the save won’t load. Changing the legacy credit cap (`MAX_EARNED`) alone cannot cover that shortfall.

`check_all.py`, the PowerShell checks and release tests keep strict balance targets. Recheck both credit limits and the full tree cost (`MAX_SPENT`). Compare the first changed receipt with the intended rule before updating [training checks](../verify/focused/skill_training.gd) or the [equipment budget](../verify/focused/collection_economy.gd).

The first command includes the automated hotel route. The second runs the direct campaign test, one of the five [`--long` cases](focused-tests.md).

```powershell
python -B scripts/check_all.py --only economy_sp,economy_cash,skill_training,collection_economy,connected_route_collection --no-retry
python -B scripts/check_all.py --only whole_game_direct --no-retry
```
