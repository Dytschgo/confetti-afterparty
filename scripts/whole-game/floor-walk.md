# Connected floor pilot

The private recorder may use this observer for one main Tour floor, from Sunrise Ballroom through Midnight Express. It reads live cell centres to choose targets. It moves with W, looks via viewport mouse motion, holds left click to sweep, dismisses the earned guest key with Enter and sells at the station with E. It never invokes Find, modifies the field or player pose, calls physics manually or edits the save. Gameplay itself performs its normal checkpoints. The route is assisted and makes rapid turns. It cannot establish human pacing or how easily a player finds a hidden scrap.

## Host contract

Copy floor-walk.gd.txt as floor-walk.gd into the private run directory outside the project. Load the absolute path after the game scene has started. Keep the exact executable, save isolation, title, shop, arrival, door navigation, camera recording, external timeout and foreground watchdog in the host. Use a disposable fresh campaign directory. No observer or override belongs beside a player build.

Use Dummy audio. A native window must already have no focus, mouse passthrough and an uncaptured pointer, including on return from inspection. For accelerated playback use --fixed-fps 60 with physics at 60 Hz and time scale 1. The pilot awaits the scene tree physics signal. Leave ordinary game input and physics enabled, automated false, and start on foot with an empty bag, no keys or buttons held, no modal and no auto-seek. Give the controller exclusive input until drive returns.

~~~gdscript
var FloorWalk = load(pilot_path)
var p = FloorWalk.new()
p.progress = observe_tick
p.checkpoint = observe_event
var result: Dictionary = await p.drive(g)
print("FLOOR ", JSON.stringify(result))
if not result.ok:
    fail(result.fault)
    return
~~~

Both callbacks are optional. Returning false requests a stop. An interrupted sweep releases W and left click. Do not change scenes, controls or pause state from a hook.

- progress(game, pilot) runs synchronously at each sampled physics boundary. Read game.field.live_count for progress and pilot.ticks for the boundary index. Queue frame captures on the host rather than waiting inside this callback. The pulse counter updates after the callback.
- checkpoint(game, pilot, event) can await frame draws. W and left click are released. Events are start, inspection before pressing Enter, sale immediately after a successful unload, and finish at the empty counter. For a sustained inspection shot, wait here before returning. Physics and rendering remain live during a wait. These extra frames are excluded from pilot.ticks.
- The host still owns gallery placement, story interactions, door unlock checks, purchases and navigation after drive. Supply one new instance per floor.

The report mirrors WholeFloor.Route with two additions. campaign_motor is the actual purchase tier. The historical motor field remains capped at four. ticks counts sampled physics boundaries, including initial alignment. station_paid excludes key rewards. Aggregate sale receipts with the starting wallet and any acquired key before comparing cash. A rejected start or released scene can return only ok and fault.

## Source check

In a disposable headless source harness, load the external script once, then use separate fresh connected sessions for stage 0 and stage 8. Test loadouts used Motor III and Big Sweep I in the Ballroom, then Motor XI and tier IV width, speed and bag in Express. Each staged fixture had the skate, no Tip Jar, and empty untouched paper. The test observed every tick, waited two process frames at each event and checked that every event had released input. Require ok, zero live, removed equal to the original room total, sale events equal to deposits, station_paid equal to 1,000 or 100,000 respectively, and callback count equal to ticks. This fixture checks the observer and does not prove earned purchases or native rendering.
