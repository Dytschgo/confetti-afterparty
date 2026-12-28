# Guard log

## How to check

Run `python -B scripts/check.py full` for the [smart full test](../focused-tests.md#smart-full-test). Add `--list` to see which cases run and why.

For all ordinary and long cases, including the extra variants described below, run `python -B scripts/check_all.py --all --no-retry`. See [focused tests](../focused-tests.md) for individual cases, partitions, workers, retries and logs.

The runner discovers runnable `SceneTree` scripts directly in `verify/focused/`. In `scripts/check_cases.py`, list every helper and photo tool in `NOT_TESTS`, regardless of filename suffix. Put custom arguments in `CASES` and cases that need the real clock in `REAL_TIME`. Use `--all --list` to check discovery. An unclassified nested script or a broken base class stops the run.

The original pre-merge checklist called for `whole_game_*`, `old_saves*`, `room_changes_*`, `watch_list_*` and the tests of the room.

## What is guarded

| Tests | What they notice |
|---|---|
| `whole_game_*` | Real game, from the title through all eleven halls, the Works and the fight. Buying, selling, every delivery, every hall game opened and left, save and restart in every hall. Counts, money, doors, script errors. Each part starts its first hall from a prepared save; `--long` plays it in one go from a new game. |
| `old_saves`, `old_saves_halls_*` | 26 saves made by build `36dc407`, before and in the middle of each hall. Every piece, dollar, upgrade, skill and key is still there. |
| `room_changes_*` | Ten changes between two halls. Nodes, orphans, objects, resources and memory stay level. |
| `quit_*` | Twenty ends from each pause menu, each in its own process, all with code 0. Every fourth one goes to Main menu first and quits there. |
| `card_*` | The moving card: the window is closed at many steps of the building, keys and Alt+Tab all the time, Quit in the first picture. The game ends by itself with code 0, and a second start finds everything in the save. |
| `built_beside_card` | Alternate the two hotel rooms on a worker for 25 real seconds. Check at least 60 builds. Counter and door signs must wait for the main thread, then every sign must match the reference build. Headless runs must measure the live card's text during at least 60 worker builds. |
| `quick_*` | There and back three times without waiting, then the window is closed at once. No half built room stays behind, nothing is lost. This also leaves halls while a worker still lines up a delivery. |
| `delivery_saves_*` | In every hall with deliveries: saves at the start, in the middle and near the end of each one, then a power cut. Every piece is there and the rest still arrives. A hall that gets deliveries is covered by itself. |
| `moved_*` | Parts of the whole game played with moved keys in three layouts, every menu worked with real clicks. The keys survive a restart. |
| `damaged_settings_*` | Every setting with every kind of wrong value: the game starts, can be seen, played and paused. Half a save is never replaced, and the title says so. `options` checks that good settings survive a restart. |
| `parking_*` | The collector bays of the Express and the finale: nothing under or hidden behind the machine, get on, drive off, get off. |
| `watch_list_*` | Real time in every place: no two voices at once, no sound that goes on after every key is let go. |

Not covered: the game never takes the mouse without a window, so the mouse rule is only read from the source (each script that takes the mouse must also give it back). Pictures, frame rate and how it sounds need `gpu_run.py` and a person.

## Round 1: commit `239cdb9`

| Break | Steps | Cause | State |
|---|---|---|---|
| A save could not be opened at all | Use a skill under the old, longer waits, save, open with the new, shorter ones | `239cdb9` changed the waits; `ability_belt.gd` refused every wait longer than today's | Fixed in `39e464b`: the wait is cut |
| Upgrading a skill while it rests wrote a save that build `36dc407` could not open again | Use a skill, upgrade it before it is ready, save, restart | Older than this round | Already gone in `239cdb9`. Such saves now open (fixture `14-upgraded-while-recovering`) |

Small and left alone: the developer's train demo (`--express-playtest`) leaves one small script behind when it ends. Players never start it.

## Round 2: `overnight/one-game` with the Express, Orbital, Aurora and the new interface, then also Winter, Neon, Foundry and Tidal, then Works and Ocean, then Lobby, After Hours and the fight

| Break | Steps | Cause and owner | State |
|---|---|---|---|
| The title does not come up | Start with a save whose volume, voice level, mouse speed or graphics setting has a wrong type | Older than this round. `0ecfc55d` cleans only the settings it added. Interface | Fixed: `ledger.gd` cleans all of them |
| Closing the window does nothing | Close it while the moving card builds a room. The request is lost and the game goes on | `d88fa89e`, the moving card. Interface | Fixed: the request waits until the card opens, then the game saves and ends |
| The finale's collector cannot drive off | Get on at its bay and press W, with or without steering: it stops at the station after 0.9 m. Only reverse works | `f955f574`, the new bay. Aurora | Fixed: the machine and the marks on the floor face west |
| Engine errors in the log at every click | Put another action on a mouse button | `9617691a`, own keys. Interface | Fixed |
| **The game closes without a word** while the Lobby or After Hours opens | Go to the Lobby or the club about forty times. Without a window 12 of 1017 changes of room, with a graphics card 2 of 28 cold starts. Exit code `0xC0000374`, heap corruption | `102f041e` builds the hotel on a thread beside the card. Four signs measured their text there while the main thread drew one. All fonts share the engine's fallback font, which has no lock. Interface | Fixed (`851bfd42`): `game/lettering.gd` measures on the main thread. After it 1221 changes, none crashed |
| Engine error, pause menu without focus | Alt+Tab while the card builds the Works | `d88fa89e`. Interface | Fixed |

`late_drive`, `loaded_burst`, `sweep_save` and `roller_contact` were out of date, not the game: each had the Express's old bay written into it. They now ask for the bay. `parking_9` shows in the real hall that the bay is bare, no stack is hidden behind the collector, and it drives off.

After the Lobby, After Hours and fight were merged, two tests were out of date: `delivery_saves_8` did not know that Tidal's second tide waits for the clam, and `shift_receipts` expected a greeting at once, while the speakers now leave a pause. Both repaired.

Stopped while a room loads, on the state with Works and Ocean. Every start was followed by a second one that compared the save:

| How | Times, of them during loading | Result |
|---|---|---|
| Window closed, no graphics card | 120, 84 | All end by themselves with code 0, every save whole |
| Window closed, real renderer | 26, 15 | The same |
| Engine ended at once, real renderer | 15, 9 | No hang, every save whole, many engine errors |
| Engine ended at once, no graphics card | 23, 19 | 8 crash at the end, all while the walls are being built, every save whole |

A player cannot end the engine at once: Quit and the window both wait for the card. No run looped or hung.

**Rule for rooms built on a thread:** do not measure text there (`get_string_size`). Use `Lettering.fit`.

Known and left alone:
- A journey save that is cut in half cannot be resumed from the older one of the two files. The game says so and offers New Game. This is on purpose (`profile_records.gd`), and the game writes saves so that a cut one should not happen.
- Godot 4.6.3's Dummy renderer can lose a material RID when the main thread flushes frees while a worker allocates. In `built_beside_card`, the headless card measures its title and caption while the worker builds. It draws again after the worker finishes. With `gpu_run.py` the same test draws frames throughout the build. The `card` and `quick` cases still use the ordinary room change. Engine errors fail every case, and release runs never retry.

## Proof that the tests can fail

Each fault was put into a copy of the game. The test had to fail, and it did, 17 of 17 in round 1 and 12 of 12 in round 2. The long wait above was not put in: its test failed before the fix.

| Fault put in | Caught by |
|---|---|
| Old save loses its skills | `old_saves` |
| Old save loses one dollar | `old_saves` |
| An old hall floor is refused | `old_saves` |
| A delivery loses paper | `whole_game` |
| A delivery never starts | `whole_game` |
| A sale pays one dollar less | `whole_game` |
| A door opens too early | `whole_game` |
| Leaving a hall game does not give the camera back | `whole_game` |
| The last scraps stay away | `whole_game` |
| The victory is not saved | `whole_game` |
| Quitting ends with code 3 | `quits` |
| Quitting hangs | `quits` |
| Every hall leaves a node behind | `room_changes` |
| Every hall leaves 2 MB behind | `room_changes` |
| The vacuum hums on after letting go | `watch_list` |
| Two voices at once | `watch_list` |
| A script takes the mouse and keeps it | `watch_list` |
| A save forgets the paper in the air | `delivery_saves` |
| Damaged settings are not repaired | `damaged_settings` |
| Closing the window behind the card is forgotten | `card` |
| A moved mouse button no longer clicks in menus | `moved` |
| Moved keys are not read from the save | `moved` |
| The old room is never freed | `quick` |
| Quit in the Works does nothing | `quits` |
| Main menu in the fight does nothing | `quits` |
| The finale's collector faces the station | `parking` |
| A delivery starts before the worker has lined it up | `map_express` |
| The counter sign is measured on the thread again | `built_beside_card` |
| The door sign is measured on the thread again | `built_beside_card` |

One fault is not noticed: a hall left at once without waiting for that worker. The worker only reads copies of its own, so nothing goes wrong for the player. The wait is a precaution.

## Old tests

None of them had found a fault in the game. Exact prices, texts and times were replaced by what a player would notice.

| Test | What was wrong | Now |
|---|---|---|
| `ui_headless` | Walked through the menus from before the campaign; those are gone | Deleted. `campaign_title`, `campaign_menus` and `ui_fit` cover today's menus |
| `hotel_complete` | Its own start used an upgrade list that is gone | Only the helper of `connected_route`, which plays the same two rooms |
| `foley` | Clicked a shop row and expected a purchase; today a row selects and a button buys | Repaired |
| `foley_wave_two` | Compared with an old list of sound files | Checks that each sound is there, audible and not a loop |
| `gallery_foley` | Demanded an exact loudness | Checks that nothing clips |
| `short_press` | Its click at the corner hit the Quit button of a menu that was not laid out yet | Clicks beside it |
| `key_card` | Exact texts and tips | Checks that the card can be read and pays once |
| `temper`, `garden_approach` | Exact notice text and time | Follow the game's own |
| `collection_unload` | Not enough money for today's prices, and needs `--collection-06` | Repaired |
| `aim_contrast` | Read a colour that only exists with a window | Reads the shader |
| `voice_checks` | Exact pause between two lines, from the old list of lines | Uses the pause the game itself uses |
| `tour`, `drift`, `packed_campaign`, `packed_chokepoint`, `progression_commentary_and_menus`, `express_playtest` | Need options | `check_cases.py` knows them |
| `dense_pilot`, `packed_paper_scale`, `connected_route` | Only slow on a shared computer | Run in simulated time |
| `connected_tour`, `ember_route`, `wallet_cycles` | Over 100 seconds | Pass; run with `--long` |
| `boss_models`, `boss_reach`, `tour_scenes` | Tools that take pictures or print numbers, not tests | Listed as tools |
