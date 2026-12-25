# Connected machine captures

Use [the service route host](campaign-side.md) with the same safety requirements, Pilot, callbacks and fresh title. Copy **both** campaign-machines.gd.txt and campaign-side.gd.txt to the same external directory as campaign-machines.gd and campaign-side.gd. Start each case in a new process with a fresh disposable absolute --save-dir outside player data, --fixed-fps 60, --audio-driver Dummy and normal game speed. Use headless for rehearsals. Native observers must continuously enforce no focus and mouse passthrough, watchdog and timeout across scene transitions. Keep shot callbacks to one frame, especially while W and primary are held.

~~~gdscript
var actor = load(directory.path_join("campaign-machines.gd")).new()
if not await actor.run(self, "arena"): # or "aurora" or "forge"
    return
print("Freight payment ", actor.payout)
~~~

The service helper stages only a fresh visit and serviced kit with Motor VI, VIII or IX respectively, Big Sweep III, Fast Motor III, Roomy Bag III and Shockwave II. This skips prior room progression and purchase costs. The floor is untouched, the wallet empty and Q uncharged. After a title reload and keyboard Resume, the pilot walks, aims by mouse and uses primary, E, Q and menu inputs. The Foundry pilot reads live pin positions. No G or Find.

Each chapter starts with Staged machine-<route> followed by a slash and action name. Shot IDs start with machine-<route>- and use the suffixes below, in addition to staged-title first and paid, reopen-title, restored last.

| Route | Shots | Additional shot suffixes in order | Checked event |
| --- | ---: | --- | --- |
| arena | 9 | field, sweeping, encore, ceiling, marquee | 24 productive pulls, Encore, completed marquee wave |
| aurora | 14 | beacon, shelf, approach, wind, home, inside, field, sweeping, million, ceiling | Arctic Shelf, E wind mast, E return, Tailwind feat and first aurora at 1M while boosted |
| forge | 13 | pin-1, lit-1, pin-2, lit-2, pin-3, lit-3, casting, night-key, shock | Three seals and cue dispatches, wall casting, +1 m radius on equipped Blast Bellows, earned Q spent on real paper |

All three verify station sale and fractional carry, field conservation, lifetime count, same wallet and venue reward after saving, reloading the title scene and resuming within the process. Temporary polar wind expires on reload. The Aurora route covers tier one of five. The Night Key is a wall model conferring an ability bonus. No physical key attachment, audible playback, frame quality or full-room clearance is asserted.
