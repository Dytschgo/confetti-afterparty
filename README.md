# Confetti Afterparty

The party's over. Pick up the confetti, cash in the bag, and turn the tools from housekeeping into stage machinery.

## Download and play

**[Download Confetti Afterparty 0.10.0-beta.14 for Windows (zip, 389 MB)](https://github.com/Dytschgo/confetti-afterparty/releases/download/v0.10.0-beta.14/ConfettiAfterparty-0.10.0-beta.14-windows.zip)**

1. Click the link above. [What is new in this version](https://github.com/Dytschgo/confetti-afterparty/releases/tag/v0.10.0-beta.14)
2. Unpack the whole zip, then start `ConfettiAfterparty.exe`.
3. The game is not signed yet, so Windows may show a blue warning. Choose **More info**, then **Run anyway**.

You need Windows 10 or 11 and a graphics card that supports Vulkan. If the game runs slowly, turn on **Low graphics** in Settings. A new version keeps your save.

**Found something, or have an idea?** [Open an issue](https://github.com/Dytschgo/confetti-afterparty/issues/new) and tell us where you were, what you did and what happened. A screenshot helps. Every version is listed under [Releases](https://github.com/Dytschgo/confetti-afterparty/releases).

## How to play

Choose **New Game** to begin by hand in the Hotel Lobby, or **Resume Game** to continue. To build the game yourself, open the project once in Godot 4.6.3 so it imports, then export the **Windows Desktop** preset to `dist/ConfettiAfterparty/ConfettiAfterparty.exe` (create the folder first).

For a tour of all 11 rooms, run [Play All Rooms](scripts/Play-All-Rooms-Tour.cmd) with the packaged sandbox installed. Choose **Resume Game** to start in Aurora, then use **Esc → Go to Lobby → Esc → Other rooms**. The launcher copies the unlocked checkpoint into a separate slot. If you start a new campaign there, the next tour opens another unlocked copy and leaves the restart in its own folder.

1. **Get the Lobby Vac.** Walk with WASD, look down with the mouse and hold left click over nearby paper. Follow the arrow back to the station when the bag fills. Press **E** and stay until the sale finishes. The hotel lends you a vacuum for the first pieces, then you work by hand until you can pay the $108 for the Lobby Vac. Press **B** to open Supplies.
2. **Build a loadout.** Open **Unlock Abilities** in Supplies. Focus an owned skill and press **1**, **2** or **3** to bind it to **Q**, **C** or **X**. The bottom strip tracks each cooldown. Buy Find Paper to scan with **F**. Press **Esc** to pause or change settings.
3. **Open the doors.** Clean the entire floor and press **E** at a lit door. Use the Stage Remote in The After Hours and hang all three portraits in Sunrise Ballroom. Cash, equipment and finds travel with you. Inspect a find with **I**, then use the arrow keys or drag to turn it.
4. **Take a detour.** In the six halls with games, press **J** to cycle through unfinished activities or stop the guide. Press **E** at a game to play. After all three wins in Midnight Express, follow the guide to the prize at the back of the train.
5. **Enter Confetti Works.** Take the north door after clearing Aurora. Use **V** beside the collector to drive or dismount. Follow the workshop markers. At each mill, take the dynamite, plant it and tap **E** as the needle crosses gold. Return to the square after arming all four mills.

### The Proprietor

| Action | Controls |
| --- | --- |
| Lock on | Tab or middle mouse toggles lock. |
| Gun or blade | V or the mouse wheel folds Curtain Call into a paper blade and back. During an attack the change is an attack too. |
| Blade | Left mouse to cut, again to chain. Hold it for a strong attack. Hits win tickets back. |
| Gun | Left mouse to fire, hold right mouse to aim, R to reload, Q for Rift Tear. Holding right mouse also fires from blade form. |
| Avoid attacks | Space to jump, Ctrl or Alt to roll. Tap Shift to roll or hold it to sprint. |
| Recover and counter | F for a Sun Tonic, E to riposte when prompted |
| GIGA ULTRA | C cycles the six attacks. X fires the selected attack when charged. |

Esc opens the combat controls and retry menu. Victory saves the Crown. You can inspect it in the Lobby before starting another run.

### Check the rebuild

`python scripts/check_all.py` runs every headless test and prints only what broke (`--part 1/40` for one minute of it). For the shorter battery, run `pwsh -NoProfile -File ./scripts/run_gates.ps1` from the checkout. The battery checks the Godot import and 23 focused suites. Export the **Windows Desktop** preset to the path above.

<details>
<summary>Earlier standalone playtests and legacy campaign rules</summary>

The following instructions cover previous builds and their QA fixtures. Their room order, progression, saves and controls differ from the Collection campaign.

## Midnight Express playtest

On Windows, double-click [Play Midnight Express](scripts/Play-Midnight-Express.cmd) to use the installed build without opening either campaign save. Select **Watch the train** for a clear central platform or **Start with 100 million scraps** for the complete job. Esc opens reset and exit options. All playtest progress is temporary.

## Grand Tour

The rear doors lead to Sunrise Ballroom. This is a one-way trip. Sell your bag and spend hotel cash before leaving. Big Sweep, Fast Motor, Roomy Bag, Tip Jar and Easy Empty travel with you. The Tour starts with its own wallet and bin. The nine venues hold 414 million pieces in total. Hold left mouse to vacuum, F to face the nearest scrap, R to face the cleanup station. Walk to it and press E to unload or B to shop. Tab skips a room introduction. Walk to the exit to advance or prestige. When the HUD shows a charge, press Q to pull a wide circle of paper into the nozzle. Esc pauses and saves.

**Lost & Found** opens when you claim a room key, the Disco Skate or the Stage Remote. Drag or use the arrow keys to turn the item. Press Enter or Esc to continue. Press I to revisit the current contract's key or your hotel finds without receiving another payout.

**Sunrise Ballroom** has two passages along the east wall. Follow the red carpet and look directly at a painting, then press E. Inspect all three for a shockwave. Press R or F in the gallery to face the way back. Look up at the organ beside the north doors for another surprise. These detours leave your cleanup total unchanged.

Clear 70% to move on, or finish a room to earn its medal. Every first medal gives one permanent point to spend in **Esc → Mastery**. Momentum rewards continuous sweeping, Gravity extends your reach and Capacitor lets you build, store and fire stronger shockwaves. Both 100-million-piece finales require a complete clear.

A perfect clear unlocks prestige at the exit. Prestige trades your cash, motor and bin for a stronger machine and a permanent skill in Turbine, Intake or Logistics. You can also keep your cash and motor and advance without taking a rank. Shift enables sprint from rank one. Hold right mouse from rank two to use the machine's special action.

After Aurora Grand Finale, use the exit to visit Ember Foundry, Tidal Observatory and Midnight Express. At rank five, the vacuum changes again in each room. Feed the bellows with successive sweeps, reach across the water with Nautilus or sprint under piston power. Starting a new tour keeps permanent skills and medals.

In Orbital Pavilion, the clock and Orrery can be discovered in either order. Each directs you to the other. In Ember Foundry, take paper with Shockwave IV as the third brass seal lights or after all three are lit. Sunfire at the station costs $12,000 and changes the look and sound of Q. With the Nautilus and Big Sweep IV in Tidal Observatory, clear two intakes and spend $24,000 at the station for Riptide. Right mouse reaches two metres farther once the current is flowing.

Resume Game follows the active checkpoint. The first run keeps the hotel in `user://shift-v2` and the Tour in `user://grand-tour-v1`. A confirmed restart creates a new numbered campaign with separate photos and saves. A damaged companion save cannot block a healthy checkpoint. When both Tour slots are unreadable, the next crossing uses a separate recovery folder. Use [the Grand Tour evidence notes](docs/grand-tour.md) to reproduce the tests.

## Play

Open the installed build at `dist/ConfettiAfterparty/ConfettiAfterparty.exe`. The game saves your shift locally. You can return to either room for a full clear and its photo.

| Input | Action |
| --- | --- |
| WASD, mouse | Walk and look |
| Shift | Move faster |
| Hold left mouse | Pick up by hand or sweep with the Lobby Vac |
| E | Unload, open a room door, or activate the stage fan |
| B near the cleanup station | Open supplies and upgrades |
| Esc | Pause or return to play |
| P in either hotel room | Open room photos |

</details>

## Build and verify on Windows

Use **PowerShell 7**, **Git**, the **Godot 4.6.3 Windows x86-64 editor** (the console executable), and its matching **Windows x86-64 export templates**. Install the templates through Godot's export template manager. You can set `CONFETTI_GODOT` or put the console executable on `PATH` in place of `-Godot`.

```powershell
pwsh -NoProfile -File ./scripts/verify.ps1 -Godot '<path-to-Godot_v4.6.3-stable_win64_console.exe>'
```

The default run imports the project, checks prop assets and the planted payout fault, and runs the full focused suite, including deterministic save and UI focus checks. It exports one Windows candidate and starts its packaged main scene with a separate save directory. All of those processes use the headless display and Dummy audio. The candidate, its SHA-256, startup logs and `verification.json` go under `evidence/verify-*/`. The focused summary has its own path under `evidence/focused-*/`. Failures and timeouts exit nonzero.

Use `-Visual` on an interactive Windows desktop with OpenGL 3.3 to add the full exported walkthrough, screenshot capture and performance smoke. It starts a byte-identical test copy in a no-focus window with Dummy audio and drives the normal game handlers with synthetic input. It uses separate saves for the campaign and for the interrupted and completed unloads. Add `-RealTime` with `-Visual` to run the route at normal game speed.

```powershell
pwsh -NoProfile -File ./scripts/verify.ps1 -Visual
```

Add `-PackedTrial` to rehearse the opt-in 50,000-piece packed-paper trial headlessly. Combine it with `-Visual` to run its exported walkthrough instead of the default one. See [packed pile](docs/packed-pile.md#exported-trial-walkthrough).

Both modes stage the candidate in evidence. Installing a build in `dist/ConfettiAfterparty` is a separate step after reviewing the native evidence.

### Focused checks

Run from the repository root. By default the runner imports and tests headlessly with Godot's dummy audio driver. Each run writes isolated saves, logs and `summary.json` under `evidence/focused-*/`.

```powershell
pwsh -NoProfile -File ./scripts/verify-focused.ps1
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case piles,fan
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case audio
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Changed
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Changed -Base HEAD~3
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -List
```

The stage-fan watch scene is opt-in. `-Watch` opens a silent window, and adding `-WatchAudio` enables sound.

```powershell
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Watch
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Watch -WatchAudio
```

See [focused tests](docs/focused-tests.md) for case coverage, timeouts and runner options.

## Benchmark on Windows

Run the commands serially on a quiet host with the specified executable already in `dist/ConfettiAfterparty`. The default is a seeded 50,000-piece stress workload with deeper piles in the same 25×22 m dance floor. Add `-Dense` for the playable 1,380-piece layout, or `-Low` for 1280×720 and low graphics. Change the export with `-Exe` or the repeat count with `-Repeats`.

```powershell
pwsh -NoProfile -File ./scripts/benchmark.ps1 -Dense
pwsh -NoProfile -File ./scripts/benchmark.ps1
pwsh -NoProfile -File ./scripts/benchmark.ps1 -Dense -Low
pwsh -NoProfile -File ./scripts/benchmark.ps1 -Low
```

Reports contain hardware, resolution, engine-ready time, Windows peak working set, frame time percentiles and worst stalls across idle, camera motion, sweeping, fan activation, and unload. Each run also retains the frame samples and process log. The synthetic workload expands the dance floor to 76 by 68 meters and uses the same rendering and gameplay mechanisms. The report includes indexed and full-scan query timings and checks that both find the same IDs.

For each added room, extend the named route in `verify/driver.gd` before release. Exercise collection, room unlock and completion, persistence, and the room mechanic through the normal input handlers. Keep the entire fresh-to-ending route runnable.

## Art and scope

Late Checkout is an original retro-hotel look using terrazzo, petrol teal, coral, brass, and fluorescent dance-floor accents. The [room references](assets/references/late-checkout.png) and [transparent item atlas](assets/art/party-items.png) are original ImageGen outputs for this project. Godot builds the rooms and navigable props using those references. The current slice ends with the stage fan. The sunrise ballroom and driveable collector remain future work.

See [the art direction and generation prompts](docs/art-direction.md), [hill-climb scorecard and roadmap](docs/hill-climb.md), and [gameplay/UI contract](docs/ui-contract.md).
