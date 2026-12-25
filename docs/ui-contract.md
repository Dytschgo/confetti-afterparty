# Gameplay UI contract

Game instantiates res://ui/interface.gd with new(), adds it as a CanvasLayer, connects action(name: String, value: Variant), then calls render(state: Dictionary) when gameplay publishes new state. Game owns mouse capture and gameplay gating based on state.mode. UI may implement keyboard focus and menu navigation. The game handles Escape (pause/resume/back), E context action, and B toggles shop at the station. Game owns all gameplay actions, settings persistence, and photos.

Modes are title, play, pause, settings, shop, photos, ending. Signals expect start, resume, settings, back, shop, buy (value is upgrade ID), photos, volume (0–1 float), sensitivity (0.25–2 float), low_graphics (bool), quit. Action callbacks can run synchronously during render frames. Use persistent controls to preserve focus. HUD label and button text should wrap at 720p.

Upgrade rows also have a boolean `locked_by_tool` so the shop can explain the Lobby Vac prerequisite before quoting a cash shortfall.

State fields always exist. mode: String, room: String, room_index: int, bag: int, capacity: int, pending: int (cash in bag), cash: int, cleaned: int, total: int, gate_target: int (piece count), tool: String, prompt: String, objective: String, notice: String, unload_progress: float (-1 if inactive), relic: bool, remote: bool, fan: bool, lane_left: int, volume: float, sensitivity: float, low_graphics: bool, has_save: bool, before_photo: Texture2D or null, after_photo: Texture2D or null, upgrades: Array of dictionaries {id, name, detail, cost, owned, available, level} with integer cost (0 if maxed) and level, bool owned (maxed), bool available. IDs vacuum, width, speed, capacity, value, unload. Render view state only and emit actions. You may use other files within ui/. Default viewport scales from 1280×720. Settings back destination supplied by game.

Art direction: Late Checkout. Stylized 1980s hotel events venue with warm ivory, desaturated petrol teal, brass, coral red, terrazzo, sharp geometric print cues and hints of fluorescent disco cyan. The lobby is comparatively quiet and airy, the dance floor is deep petrol with neon rails and clearly lit ground, the future ballroom uses the same materials washed by sunrise. Generated art arrives separately under assets/art/. Never depend on generated files at parse-time while iterating in the isolated checkout. Use subtle paper edges, restrained typography, breathing room and high contrast. Prioritize readable quick-feedback numbers and stationary focus.

## Changing rooms

`ui/room_card.gd` covers every change of scene. A hall is built in steps behind it: `Rooms.build` and `View.setup` run on a worker thread, before the room is in the tree. So a map's `build` must not ask for `get_tree()`, `get_viewport()` or `global_transform`; do that in `_ready` or later. A step on the main thread that takes longer than about 60 ms needs an `await Card.beat("name")` in the middle.

Check every change of room without a window: `room_change.gd --room=3 --to=4`. It prints the longest frame and where the time went. After new models or sounds, run `python scripts/room_assets.py` to refresh the list of files read ahead.

The same goes for a node that already stands in the tree: the worker may not even read its `position` and silently gets zero. Read the output of `room_change.gd` for `ERROR`, not only for the times. `works_card.gd` proves that the Works built behind the card is the same as the Works built in one go.

## Where to?

`Journey.places()` lists every place reached so far, with the Works (11) and the Proprietor (12) as places like the halls. `last_place()` is the one the player was in last, `can_reach()` says whether it is open. The Lobby's door, "All rooms" in the pause menu, the goal line and the door sign all read these; add no second list. With only After Hours open the door leads straight there. After a lost fight, and in the pause menus of the Works and the fight, `last_hall()` gives the hall to go back to.

`verify/focused/place_choice.gd` walks the ways between them and compares cash, bag, finds and cleaned paper. With `--from=<folder>` it plays a copy of a real save; the folder and the new `--save-dir` must both end in `collection06-v3`.

## Words on screen

One goal at a time, as an action and its prize, at most about 45 characters: "Sweep the gold stars: Shockwave +1 m". The reading after it ("0/3") does not count. A hint such as "J  Show the way" stays away for good once used: `Options.learn(settings, id)` and `Options.learned(settings, id)`.

### Who has the goal line

`venue_link.gd _job()` is one list. The goal line and its arrow both come from the entry it returns, so they cannot disagree. The order:

1. Places with rules of their own (inside the service car, on the collector, on the ice), and a way the player asked for with J.
2. The exit, for whoever stands at the open door.
3. A running event. A load that asks for sweeping waits while the bag is full, because the bag takes no more paper.
4. A prize that is ready to be taken. It needs no room in the bag. J puts the part from the games off.
5. A full bag.
6. The current job on the floor.
7. The exit.

A show file joins with up to four functions. Nothing has to be registered for `deliveries/*_show.gd`, `winter_press.gd`, `aurora_show.gd` and `sailing.gd`; anything new goes into `_shows()`.

| Function | Returns |
| --- | --- |
| `goal() -> String` | The one thing to do now. Empty passes the word on. |
| `waypoint() -> Vector2` | Optional. Where the arrow points; `Vector2.INF` for no arrow. |
| `rank() -> int` | Optional. `OneTask.Rank.EVENT`, `PRIZE` or `JOB` (`game/campaign/one_task.gd`). Without it a running load counts as an event and everything else as a job. |
| `riding_goal() -> String` | Optional. What an event asks of somebody driving the Rail Collector. |

Messages carry facts and receipts ("The lights rise", "Clear · Tip $60k"), never an order. `one_task.gd` compares the words; the HUD drops a message that only repeats the goal or the prompt. A locked thing says why it is shut ("Opens after Glassworks"), not what to do first. `verify/focused/one_instruction.gd` walks each hall from arrival to the open door and fails when two of the three texts repeat each other or give different orders.

Write every prompt with the standard keys ("Hold Space to brake"). `Controls.say` puts in the player's own key or controller button; `Controls.sign_key` does it for a sign in the room. Text drawn by a game's own scope needs one of the two.

Goals, prompts, messages and captions follow "Text in the game" (1 to 1.3): size them with `Options.sized(label)` or `Options.text`. `ui_fit.gd` checks them at all three sizes, with keys and with a controller. Then look at real pictures: `menu_gallery.gd --part=hall --room=5 --sizes=1280x720,3440x1440 --text=1.3 --pad`.

Places on the screen in play: message and save warning at the top centre, caption left of the centre above the bag plate (the vacuum is held on the right), prompt at the bottom centre. The arrow slides inwards around these plates. `one_instruction.gd` checks that none of them meet.
Text in dialogs and on signs needs `Controls.say` too, not only prompts. `controls.gd` moves ten keys and reads every line of the source for a letter that stayed behind.
