# Recording the connected Tour

This is a private continuation for the exact exported build. It starts after the played hotel's second forward report is confirmed, on the first blank Sunrise Ballroom. It finishes in the restored, already completed Midnight Express. The host owns the process, foreground and audio isolation, disposable save, file names, recording and shutdown. Keep the two observer scripts outside the game.

## Integration

Copy campaign-tour.gd.txt and floor-walk.gd.txt to the private observer folder with .gd suffixes. Load both from absolute paths in the same persistent autoload Node that drove the hotel. Set 60 Hz physics, --fixed-fps 60 and time scale 1. Release the hotel controls first. Use the no-focus and mouse-passthrough flags and Dummy audio, including on all scene transitions. The host must retain its watchdog, deadline and isolated save throughout both reloads.

~~~gdscript
var floor_script = load(directory.path_join("floor-walk.gd"))
var actor = load(directory.path_join("campaign-tour.gd")).new()
if not await actor.run(self, floor_script):
    return
print("Floor count ", actor.reports.size(), " purchases ", actor.purchases.size())
~~~

Required host interface

- h is a connected_route.Pilot child of the persistent host. The actor rebinds h.game to the active scene after changes. The host must not inject other controls while run is active.
- chapter(title: String) is synchronous. Record host time here, including the first held sweep, the first crossing of 70 percent, inspection, purchase, sale, portrait and door chapters.
- shot(id: String) returns bool and may await a draw. The ID is a unique basename without a suffix, starting with tour-03 through tour-11. The held shot is deferred so it does not suspend live inputs. The host should use the next rendered frame and avoid lengthy waits. The other shots pause the pilot with controls released. A false result aborts the route.
- check(ok: bool, note: String) returns bool. The host handles any failed check. Also treat a false return of run as failure.

## Scope

The starting wallet must be $2,315 with Big Sweep I and Motor III service earned after both hotels. The pilot reads live paper positions. It uses ordinary keyboard purchases, input events for turns, walking and vacuuming, and E at stations and doors. It does not invoke Find or write player poses, choices, physics state or rewards. It confirms the closed exit before collecting the paintings, hangs all three, cancels travel from the unlocked report, returns to the Lobby, reloads the title scene and selects Resume and Return Away. The second cold scene read follows Last Stop. Both reads use gameplay's existing save path.

Each TOUR_BUY event records a real debit, tier and resulting cash. TOUR_FLOOR records the live drive result. Use campaign_motor for the actual purchased tier. The legacy motor field caps at four. A sale excludes any separate guest key reward. Compare the initial wallet, purchases, sales and key receipts before checking the final balance. The route checks a total of 414,001,900 main-floor pickups. Optional side passages, donations and prestige are outside this run.

The controller is assisted. A fixed-rate run and rapid turns cannot measure human pacing. Headless rehearsal can prove callback behavior and transaction order. Native framing, sound and capture timing must be reviewed on the exported run separately.

## Expected one-rate receipts

These are predictions from the unprestiged rate-version 2 price list. The Lobby earns $520 plus $150 and spends $108 on the vacuum and $85 on Big Sweep. After Hours sells 1,380 pieces for $1,380, earns $350 and recovers the $108 through service. Expect $477, $2,207 and $2,315 at those checkpoints.

The Ballroom sells 1,000,000 pieces and grants a $25 key. In Winter Garden the same greedy shopping order now buys all 23 available tiers of Motor, Tip Jar, Fast Motor, Big Sweep and Roomy Bag. This costs $339,785 of $1,002,340. The Winter Garden key still pays $25 because it was valued on entry. Seven subsequent keys pay $800 each. The remaining 413 million pieces at $5 each bring the final wallet to $2,065,668,180. The expected 22 Tour station sales depend on filling the bag before unloading. This stress route maximizes equipment early and cannot demonstrate a gradual upgrade curve.

Use `--paced --pickup-tips` together for a fresh paced campaign with the pickup-time key fix. This route fits each drive before sweeping the floor. It expects $50 for Winter's Room 102 key with Motor IV, $3,975 for all nine keys, $339,785 spent and $2,065,666,505 in the wallet. These are expected amounts for this one purchase order. The key pays at pickup and replay shows its paid status. Earlier campaigns through `b8270a7` fixed each key tip on room entry. Omit `--pickup-tips` for those recordings, using `--paced` only for their paced runs. Choose the rule from the recorded build before checking the ledger.

Run `python -B scripts/whole-game/campaign-audit.py PATH/normal/journey --sha256 DIGEST` for each recorded preset. Check the matching build and actor scripts. The audit requires the versioned rate, individual room payouts, first-sale snapshots, purchases and an empty bag with zero fractional credit. The older unversioned fixture remains available only via `--rehearsal` on its source log and saves.

## Historical rehearsal on b09b75e (earlier prices)

A fresh isolated source run used the hotel pilot at time scale 3 until the first Ballroom report, switched to time scale 1 before pressing Continue, and kept Input.use_accumulated_input false. The headless stand-in for shot waited one process frame and rejected duplicate IDs. The continuation completed 93 chapter calls, 86 unique shot requests, 9 floor reports, 23 purchases, 75 station sales and 9 key inspections. There were 140,138 sampled drive boundaries excluding hook waits, hotel play, menus, gallery walks and travel. Budget for the whole session, including both cold reads, when setting the host timeout. At 60 frames per second the drive samples alone correspond to about 39 minutes.
