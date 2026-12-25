# Connected service routes

Use a separate process and a new, disposable absolute `--save-dir` outside user data for each row. Run the normal title with `--fixed-fps 60 --audio-driver Dummy`, no `--walk`, at game speed 1. Use a headless window for rehearsals. The private recording runner must also enforce no focus, mouse passthrough, the foreground watchdog and a hard timeout for native runs.

Copy `campaign-side.gd.txt` to a temporary `.gd` beside the host and load it by absolute path. Call from the persistent observer at the first untouched title, before selecting New Game. Use the same observer callbacks as [the connected tour](campaign-tour.md). Attach the connected route Pilot as `host.h` and turn off input accumulation. The host implements `check(ok,note) -> bool`, `chapter(title)` and asynchronous `shot(id) -> bool`. Each shot waits for one rendered frame in capture and returns promptly. A headless host can simply record each unique shot name and await one process frame.

```gdscript
var side = load(absolute_path).new()
var passed: bool = await side.run(self, stage, annex_first)
# On success side.payout is the integer payment for this case.
```

| Stage | annex_first | Expected shots | Route |
| --- | --- | --- | --- |
| 4 | false | 14 | Clock, sale, Annex, Lens |
| 4 | true | 14 | Annex, Lens, clock, sale |
| 7 | false | 12 | Two intakes, cross the current, reject early claim, third intake, Pearl, freight, sale |
| 8 | false | 13 | Velvet Limited, Cam, drive, collect, brake, step off, sale |

The setup starts a disposable journey at the title and stages a serviced vacuum, Motor equal to stage plus three, Big Sweep III, Fast Motor III, Roomy Bag III, Shockwave II and the room visit. The earlier rooms and purchases are skipped. The room starts untouched. The observer reloads the scene and chooses Resume by keyboard. All subsequent interactions use gameplay controls with smooth viewport mouse motion, W, primary suction, E, arrow keys and normal menu navigation. The service guide supplies only deck waypoints. Express also uses V and Space. Game door transitions and boarding retain their own authored camera motion.

Assertions include actual targeting, the two-pump shortcut, the reward card text and manual rotation, retained part and bonus, exact entrance pose restoration, unchanged wallet through the side job, one station sale with fractional credit, 1,920 service pieces in lifetime progress and no second claim or payment after returning to title, reloading the scene and resuming. The reopened venue re-enters the passage with E and checks the hidden discovery. This tests a new scene reading the same disposable profile in the same process. It does not measure performance, prove prior campaign earnings or certify visual quality.
