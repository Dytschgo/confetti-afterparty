# One rate across eleven rooms

Every sold scrap pays the same across rooms for a given kit. A donation to Port Mail is the only voluntary transfer here that pays nothing. Find costs $45 once per run, down from $90. It uses F, takes no active slot and costs nothing to use. A $1,800 unboosted Ballroom sale still buys the $1,750 Motor IV immediately if III is fitted.

## What a new game offers

Motor I through IV are available once the player has a vacuum and enough cash. From V onward, clean one quarter of the named room or find its room key. Either way unlocks the offer. Fitting the drive still costs the listed price. A later visit also counts if a previous room has no recorded clock. Buying equips the drive immediately. This is separate from room travel, which still needs a full clear and all three portraits in Sunrise Ballroom.

| Motor | Room | Key | Scraps for the offer | Price |
|---|---|---|---:|---:|
| V | Winter Garden | 102 | 750,000 | $3,900 |
| VI | Ocean Terminal | 103 | 2,500,000 | $8,000 |
| VII | Neon Arena | 104 | 7,500,000 | $18,000 |
| VIII | Orbital Pavilion | 105 | 15,000,000 | $36,000 |
| IX | Aurora Grand Finale | 106 | 25,000,000 | $52,000 |
| X | Ember Foundry | 107 | 10,000,000 | $68,000 |
| XI | Tidal Observatory | 108 | 17,500,000 | $86,500 |

Existing profiles without this rule keep unrestricted purchases on the current run. A voluntary restart uses the new offers with previously collected keys. A larger tank on Motors IV–IX offsets the extra station walks while the next drive is still locked. The `motor-doors` check buys each drive through the campaign, checks the threshold one piece on each side and verifies that a refusal replaces the last receipt without charging the wallet. The `storage-choice` check exercises prior capacity, active upgrades and held bags.

## Unrestricted comparison

The earlier c7a4be9 campaign allowed all retail purchases by Sunrise Ballroom. The comparison below runs Supplies directly without a campaign, using today's prices and tank sizes. It shows purchasing power if all stock is available. The separate campaign checks above govern access on a new save.

Run `pwsh -NoProfile -File scripts/verify-focused.ps1 -Case run-economy -Jobs 1 -SkipImport` in an imported source checkout. The check runs headless with Dummy audio. Look for `SHOP MAX` and `ECON TOTAL` in the case log. The purchase counters in JSON are cumulative. After the hotel they include 1,900 hotel pieces. Gross is in millionths of a dollar and includes first clears and any refund. Wallet and prices are whole dollars.

The fixture fills the real Supplies bag up to its capacity or room end, sells, then buys in list order until the first unaffordable tier. It starts a new bag in each room. The 10k variants cap each large-room lot at 10,000 until the last planned purchase. The two policies also differ in purchase order, so compare full and 10k on the **same** policy to isolate the effect of more trips. All runs in this table start without permanent perks. Optional discoveries, guest payouts and item buffs such as the skate's 15 extra spaces are excluded. A lot is an unload decision, not a measured walking trip.

| Policy | Service | Motor XI after Ballroom scraps | Last planned purchase after Ballroom scraps | All-room lots | Final cash |
|---|---|---:|---:|---:|---:|
| Motor first, then tips | No | 1,000,000 | 1,000,000 | 26 | $2,066,412,832 |
| Never buy tips | No | 1,000,000 | 1,000,000 | 26 | $413,546,392 |
| Early tips | No | 500,000 | 500,000 | 27 | $2,069,040,836 |
| Early tips | Yes | 500,000 | 500,000 | 27 | $2,069,042,064 |
| Early tips, 10k lots | Yes | 70,000 | 100,000 | 36 | $2,069,532,064 |
| Never buy tips, 10k lots | Yes | 310,000 | 460,000 | 71 | $413,547,620 |

The first Tip Jar purchase occurs at 276 pieces with early tips and at 126,900 total with motor first. The motor-first buyer gets Motor I after 276 Lobby pieces versus 465 for early tips. The former enters the Ballroom at Motor III with 650 pieces per base pulse, the latter at Motor IV with 1,450. Early Tip Jar III makes the first 500,000-piece sale worth $2,000,000. With 10k lots, early tips buy Shockwave IV at 40,000 Ballroom scraps and Motor XI at 70,000. Never buying tips delays those purchases to 150,000 and 310,000 respectively. The late machine has 66,528 nominal pieces per pulse and 51.2M storage with Bag IV. Availability, reach and bag headroom limit real hits.

These are purchase sequences under the stated arithmetic. No field, aiming, motion, cinematics, station distances or pickup cadence are simulated. The results cannot establish a two-to-three-hour game. The strongest next comparison is how long each tool actually stays equipped on a complete input route, especially after a player tries unloading a small lot. Price changes are outside this check.

## Wallet and replay boundaries

Every new piece earns $1 plus $1 per Tip Jar tier at sale, including pieces already held. Money I and II multiply the subtotal by 1.5 and 2. Exact fractions survive reload. At base pay each Tip Jar tier recovers its incremental cost after 120, 240, 520 or 7,680 subsequently sold pieces. The two clean hotel bonuses add $150 and $350 independently.

- Standard stock costs $464,568 including $96,505 in abilities. Skipping Tip Jar saves $8,560. The one-time hotel fitting covers the Vac and Motor I–III, including a refund of up to $1,228. Net cost for all stock is $463,340 with service. The only later conditional fittings considered separately are Sunfire ($12,000) and Riptide ($24,000). Neither is included in these purchases or guaranteed by this route.
- On the separate `uniform_sales.gd` input fixture, staged real hotel quantities and first clears fund Motor II, Bag II and extras with $392 left. The skate makes capacity 1,815. Before service, a 1,800-piece Ballroom sale previews and pays $1,800, unlocking Motor III ($620). A full 1,815 pays $1,815. After buying Motor III and claiming the $1,228 refund, 1,800 again pays $1,800. The earlier f65334a build paid $1, $2 and $2 in that sequence due to fractional carry. A 37-piece bag upgraded to Tip I goes back through the Lobby door for a timed $74 sale. The fixture checks both settings in separate invocations.
- The old retail stress lists were based on $3,780 from both hotels. With no tips or perks, that income is now $2,400. Those separate stress cases sell 1,380 additional Ballroom pieces when needed to recreate their previous budgets, including $2,070 at Money I. Without service the $2 extras-first build needs two more full lots. The hand-only Money I build retains $100 after the cheaper Find purchase and needs one more lot to afford the $108 vacuum. The old thousand-piece rate required 1,881 and 1,963 respectively.
- Giving 500,000 to Port Mail instead of selling it costs $500,000 at base, $2,500,000 on the early-tip run and $5,000,000 at max pay. All pieces still count toward lifetime milestones. The three-choice 5M restart and three further full clears reach 1,247,005,700 main-floor pickups. The test includes a voluntary plain replay and checks the last award once. The eight permanent points are separate from the temporary wallet.
