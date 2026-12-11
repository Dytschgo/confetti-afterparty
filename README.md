# Confetti Afterparty

The party's over. Pick up the confetti, cash in the bag, and turn the tools from housekeeping into stage machinery. Start in the hotel lobby and finish by firing up the stage fan at The After Hours and sweeping its collection lane.

## Play

Open `dist/ConfettiAfterparty/ConfettiAfterparty.exe` after verification or export. The game saves your shift locally. You can return to either room for a full clear and its photo.

| Input | Action |
| --- | --- |
| WASD, mouse | Walk and look |
| Shift | Move faster |
| Hold left mouse | Pick up by hand or sweep with the Lobby Vac |
| E | Unload, open a room door, or activate the stage fan |
| B near the cleanup station | Open supplies and upgrades |
| Esc | Pause or return to play |
| P after a full clear | Open room photos |

## Build and verify on Windows

Use **PowerShell 7**, **Git**, the **Godot 4.6.3 Windows x86-64 editor** (the console executable), its matching **Windows x86-64 export templates**, and a logged-in interactive Windows desktop with OpenGL 3.3. Install the export templates through Godot's export template manager. The command imports the project, runs deterministic, planted-fault and UI focus checks, builds a candidate, drives the Windows executable through normal inputs and menus, reopens the saves, and records a performance smoke run. It promotes the standalone executable only after the checks pass.

```powershell
pwsh -NoProfile -File ./scripts/verify.ps1 -Godot '<path-to-Godot_v4.6.3-stable_win64_console.exe>'
```

You can also set `CONFETTI_GODOT` or put the console executable on `PATH`. Outputs include isolated saves, process logs, screenshots and JSON under `evidence/verify-*/`. Failures and timeouts exit nonzero. The graphical phases require a desktop session. The engine-only checks use `verify/checks.gd` with `--save-dir` pointing to a new directory. The scripted route accelerates the game clock by default. Pass `-RealTime` for a route at normal game speed. `-LobbyOnly -RealTime` measures the first-tool route and promotes a separate lobby export.

## Benchmark on Windows

Run the commands serially on a quiet host with the specified executable already in `dist/ConfettiAfterparty`. The default is a seeded 50,000-piece ballroom stress workload. Add `-Dense` for the 1,380-piece dance floor, or `-Low` for 1280×720 and low graphics. Change the export with `-Exe` or the repeat count with `-Repeats`.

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
