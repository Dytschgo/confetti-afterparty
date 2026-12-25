# Fresh Windows player review

The reviewer chooses where to look, where to go and what to buy from the game window. This is a turn-based input bridge to an unchanged local Windows package. An observer in a temporary copy supplies game input and reads its viewport. It pauses between commands. It has no aim assistance, target lookup, gear assignment or progress shortcuts. No pointer movement, real keyboard injection, audio device, desktop capture or publication is involved.

## Play

Use the provided build and session name. Only the coordinating operator starts a new session. One renderer runs at a time. All examples are PowerShell in the project root. Check status first. The response contains the path to the latest screenshot. Open the PNG with the local image reader.

```powershell
$view = "scripts/whole-game/player-view.py"
$room = "evidence/muse-01"
python -B $view status $room
python -B $view step $room --steps '[{"keys":["ENTER"],"ticks":2},{"ticks":45}]'
python -B $view step $room --ticks 30 --look 0 120
python -B $view step $room --keys W --mouse LMB --ticks 60
```

Choose future commands from the image. Positive horizontal look turns right. Positive vertical look points down. At default sensitivity a quarter turn takes about 683 pixels. Use steps for several consecutive inputs. Keep an input listed to keep it down. An omitted input releases. All inputs release at the end of a command. Set `"shot":true` for a numbered picture inside a command. Allow a few idle ticks after a key release or a menu click. Use real screenshot pixels for clicks. An example of a menu click followed by a wait is `--steps '[{"click":[240,350],"ticks":2},{"ticks":35}]'`.

WASD moves, Shift sprints, LMB collects. E interacts and B opens supplies. Esc backs out or pauses. Use arrows, Tab, Enter or clicks on the menus. Q, C, X and F depend on unlocks. I inspects finds. Use arrows or LMB and a look delta to turn items. V boards or leaves a vehicle. Space brakes.

A command accepts up to 120 steps, 3,600 ticks per step and 7,200 total ticks. Use short batches for decisions. A command journal, numbered PNGs and tick receipts are kept in the evidence folder. The initial screenshot is 000000.png. Check status after a timeout. Do not submit the same command twice. After ten minutes idle or if the player opens another game the session stops. Tell the coordinator if control is lost. Do not interact with any other desktop, session, executable or save.

## Save, return and compare

Pause first and verify the game has saved before stopping. Stop does not force a save. Use `python -B $view stop $room` and tell the operator when ready for the next session. A fresh process can continue the verified disposable copy. Choose Resume Game at the title. For Low use the real Settings menu. Window size alone does not select graphics quality.

The operator starts these blocking commands in a separate terminal session with the assigned clean verification directory. Keep both original and resumed folders.

```powershell
python -B scripts/whole-game/player-view.py start evidence/muse-01 --build $build --size 1920x1080
python -B scripts/whole-game/player-view.py start evidence/muse-02 --build $build --size 1280x720 --resume evidence/muse-01
python -B scripts/whole-game/player-diary.py evidence/muse-01 evidence/muse-02 --out evidence/muse-index
python -B scripts/whole-game/player-diary.py evidence/muse-01 evidence/muse-02 --verify evidence/muse-index
```

## Report to Dylan

Start with build revision, SHA-256, method, preset and coverage. Label every room or section as personally controlled, assisted, footage only or unseen. Only claim choices you made from the live game images. Write down your first impressions before seeing any recording or other reviews.

For each room, note screenshot number and clock, wallet entering and leaving, receipts, purchases and actual boost effects. Include the moment that made you want to continue, where you slowed down and what you expected to happen next. Check optional spaces, the way back, a genuine restart of the process, and the ending. Compare ordinary player viewpoints on Normal and Low. Rank visual improvements by their effect on play, especially the view through windows, light, depth, atmosphere and legibility.

For each problem include severity, exact steps, expected and observed behavior, proof and build. Keep a separate column for the eventual fix and repeat check. Do not label an untested fix as resolved. No sound is delivered by these controls. Keep that score open unless you receive distinct listening evidence.

Elapsed clock includes operator decisions. Command ticks at 60 Hz include menus and cannot establish natural human completion time or display performance. Use the door's active cleaning clock when available. Some temporary UI effects end on pause. Mark intermediate shots in the same command to judge a transient response.
