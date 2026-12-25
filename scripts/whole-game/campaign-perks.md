# Late Checkout, Winter Garden and Port Mail observations

Run one route per process and repeat each on Normal and Low. Use the normal title with a new, empty, absolute `--save-dir` outside user data. Supply `--fixed-fps 60 --audio-driver Dummy` at game speed 1, without `--walk`. Use headless for rehearsal. Native observation requires a private desktop, no focus, mouse passthrough, uncaptured pointer, foreground watchdog and hard timeout.

Use the [connected route host](campaign-side.md). Copy `campaign-perks.gd.txt` to a temporary external `.gd` beside the host. Start on the untouched title. The persistent host supplies `h` (connected Route.Pilot), `low` (bool), `check(ok,note) -> bool`, synchronous `chapter(title)` and asynchronous `shot(id) -> bool`. Disable input accumulation. For each shot wait one rendered frame and return promptly. In headless rehearsals record unique IDs and wait one process frame instead.

```gdscript
var actor = load(absolute_path).new()
var passed: bool = await actor.run(self, route_name)
```

| route_name | Chapters | Shot requests | Expected result |
| --- | ---: | ---: | --- |
| restart | 5 | 11 | One voluntary restart with three permanent choices |
| garden | 5 | 15 | One Leaf dose spent and one arch charge used |
| shipment | 6 | 21 | One sailing, one achievement and actor.payout of 13 |

Shot IDs begin with `perks-<route_name>-`. Keep the route logs and inspect the actual images. The host must survive scene changes. Cold Resume here means reloading the title scene and reading the disposable checkpoint in the same process.

## What is staged and what is played

Each isolated fixture stages a serviced Motor V vacuum, Shockwave I, the lost key, room visit, column counts and previous deposits before the first Resume. Earlier rooms and shop progression are skipped. After Resume, the observer uses gameplay input including viewport mouse motion, W, primary suction, E and keyboard menu controls.

- **restart** starts at 4,999,999 lifetime pickups with 12,000 held. The last targeted scrap earns the third point. Inspect the milestone trail, Speed preview, Cancel focus, Undo and the review of three selected perks including 12,001 unsold pieces. Confirmation returns to the Lobby. Resume must preserve the collectible and permanent choices with zero cash and an empty bag.
- **garden** leaves three live scraps. The first pull reveals the press. Inspect the lift and both jar prompts, then take Leaf once. The outbound arch charges Q. A burst collects the second scrap without spending Leaf. Returning yields no second charge. After Resume the last primary spends one of twelve doses.
- **shipment** starts at full cleanup with travel unlocked, 512,345 held, an alternative sale worth $513 and $0.655 carried from prior sales. Inspect default Sell focus, Cancel, then donations of 499,999 and one across Resume. The second confirmation triggers Return to Confetti. Follow the entire nine-second sailing through the east glass, including the burst and falling paper. The observer checks bearings, glass intersection and animation state. Verify actual occlusion in the stills. After another Resume, the west chute pays $13 once for 12,345 remaining pieces including carry.

These staged routes establish control flow and persistence. They do not measure pacing, rendering performance or human play.
