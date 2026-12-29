# Confetti Afterparty

The party's over. Pick up confetti by hand in the Hotel Lobby, earn enough for a vacuum and work your way through eleven rooms to Confetti Works. Your three active skills become Ultras when you face the Proprietor.

## Play on Windows

**[Download Confetti Afterparty 0.10.0-beta.18 for Windows (ZIP)](https://github.com/Dytschgo/confetti-afterparty/releases/download/v0.10.0-beta.18/ConfettiAfterparty-0.10.0-beta.18-windows.zip)**

[What's new](docs/beta-18.md) · [GitHub prerelease](https://github.com/Dytschgo/confetti-afterparty/releases/tag/v0.10.0-beta.18) · [All releases](https://github.com/Dytschgo/confetti-afterparty/releases)

Extract the whole ZIP to a fresh folder. Inside `ConfettiAfterparty`, choose how to play.

- **Campaign** — Run `ConfettiAfterparty.exe`. Choose **New game** for your first shift or **Continue** to pick up your save.
- **Boss practice** — Double-click `Play-Proprietor-Maxed.cmd` beside the game. Go straight to the [Proprietor](#the-proprietor) with all six Ultras and six passives maxed, a charged meter, full ammo, six tonics and a revive. Practice never opens your campaign save. Press **Esc** to restart or quit.

Use 64-bit Windows 10 or 11 with a Vulkan-capable graphics card. The executable is unsigned, so Windows may show a warning. If the game runs slowly, try **Settings → Picture → Low graphics**. **Reduce motion** is on the same page.

### Updating from an earlier beta

Close the game and extract the new version into a fresh folder. Your campaign lives under `%APPDATA%\Confetti Afterparty\Collection 06\room-preview`. Copy that folder first if you plan to go back to an older build.

Choose **Continue** to load your existing Collection save. The game converts older skill purchases to [the new skill tree](docs/progression-economy.md#skill-points) and keeps compatible slot assignments. Check your slots in Supplies. **New game** starts over with fresh rooms, cash and equipment. **Keep my collectibles** carries your finds into the new run. **Erase everything** starts without them.

**Beta.18** has **193 purchases** across the same 11 rooms and 103 equipment tiers, up from 171 purchases. Every part improves your gear immediately. Existing Collection saves keep their purchases and bag capacity. The new Motor and Pull Power values apply to those saves too, lowering maximum sustained suction from about 2.87 million to 1.85 million pieces per second before bonuses.

## Your first shift

Move with **WASD**, look down and hold the **left mouse button** over nearby paper. Clean around the bell cart before buying a vacuum and the hotel lends you one for 40 pieces. It sells those pieces as you sweep. Once the loan ends, keep picking up paper by hand.

Follow the arrow to the cleanup station when your bag fills. Press **E** and stay until the sale finishes. With $108, press **B** and buy the **Lobby Vac** under **Upgrades**. The Motor row shows your next fitting and its price. In beta.18 you can buy each fitting as soon as you can pay for it, in any room.

### Spend your first two skill points

Press **B** and choose **Skill tree**. On a fresh save, spend 1 SP on **Find** and 1 SP on any active skill. You can do this before buying the vacuum. Try **Annihilator** to clear a circle where you aim. It goes straight into the first empty slot.

- Press **F** to mark remaining paper for eight seconds. Find uses no slot.
- Use **Q**, **C** and **X** to cast your equipped skills. Drag a skill onto a slot to move it, or select a slot to change it.
- Raise two neighbouring skills to level 3 to unlock the passive between them. All unlocked passives work automatically while cleaning. Unlock all six to turn Find into **Afterglow**, which also sweeps nearby paper.

Each room clear earns 2 SP, with 4 extra for Aurora Grand Finale. Starting in Sunrise Ballroom, you also earn 2 SP at 25%, 50% and 75% clean. Your first win in each minigame earns 3 SP and each complete collection earns 2 SP. The [progression guide](docs/progression-economy.md) lists the skill pairs, Motor prices and shopping routes.

## Beyond the Lobby

Clear the floor and press **E** at the exit. In The After Hours, find the Stage Remote, clear the striped runway and press **E** to run the fan. In Sunrise Ballroom, place all three portraits to open the next door. Watch the symbol below the sight as you sweep. Hold steady on frozen or wet paper until it comes loose. The [room guide](docs/confetti-materials.md) explains each finish.

| Default controls | Action |
| --- | --- |
| Shift | Sprint while moving. |
| I | Inspect a find. Drag or use the arrow keys to turn it. |
| J | Cycle through unfinished games in halls that have them. Press E at a game to play. |
| H | Open **How to** during a minigame. Press H again to continue. |
| Esc | Pause. Use **Where to?** when available to revisit rooms. |

Change key and mouse bindings under **Settings → Controls**.

On a controller, click the left stick (**L3**) during a minigame to open **How to**. Press **L3** again or **A** to continue. **Menu** closes a guide you reopened. At the opening guide, **Menu** leaves the minigame. In Suitcase 101, **View** selects the next trunk.

After **Aurora Grand Finale**, enter **Confetti Works**. Press **V** by the collector to drive it. Brake with **Space** and press **V** to get off. Follow the markers to the four mills. Use **E** to take and plant the dynamite, then follow each dial's prompt. Return to the Master Detonator in the square when all four are armed.

### The Proprietor

At the **Before the Fight** counter, press **E** for supplies or **B** to change your [fight kit](docs/bring-your-build.md). Your three active skills become Ultras. Pick up to two boss passives in slots **I** and **II**.

| Default controls | In the arena |
| --- | --- |
| Tab or middle mouse | Toggle lock-on. |
| V or mouse wheel | Switch Curtain Call between gun and blade. |
| Left mouse | Fire or slash. Hold for a strong blade attack. Blade hits recover ammunition. |
| Right mouse, R, Q | Hold right mouse to aim, press R to reload or Q for Rift Tear. |
| Ctrl, Alt or a tap of Shift | Roll. Hold Shift to sprint. Space jumps over waves. |
| F, E | Drink a Sun Tonic with F. Press E to riposte when the core opens. |
| C, X | Cycle Ultras with C. Land hits to charge, then cast with X. |

In the campaign, press **Esc** and choose **Prepare next attempt** to change your kit. **Resume** keeps the current attempt intact. **Restart fight** uses the new kit. The [encounter guide](docs/proprietor-fight.md) explains the clock, bells and attack cues. After a campaign win, look for the Proprietor's Crown above Lost & Found in the Lobby.

[Report a bug or suggest a change](https://github.com/Dytschgo/confetti-afterparty/issues/new). Include the version, room, what you tried and what happened. A screenshot helps.

## Run and test from source on Windows

Use Git, Python 3.12 and PowerShell 7. Run [setup_pc.ps1](scripts/setup_pc.ps1) from the project root to install Godot 4.6.3 and the Windows export templates. If you already have the matching editor and templates, set `CONFETTI_GODOT` to its Windows x86-64 console executable and skip the setup command.

```powershell
pwsh -NoProfile -File ./scripts/setup_pc.ps1
$godot = $env:CONFETTI_GODOT ?? "$env:LOCALAPPDATA\ConfettiBuildTools\Godot_v4.6.3-stable_win64_console.exe"
python -B scripts/check.py quick --import
```

Launch with `& $godot --path .` or open [project.godot](project.godot) in the editor and run the project. A normal launch uses the same saves as the Windows beta.

### Try your edits on Windows

1. **Check your edits.** Run `python -B scripts/check.py changed`. To [pick a group](docs/focused-tests.md#everyday-edits), replace `changed` with `settings` for menus, `settings-load` for recovery or `quick` for smoke and economy checks. After changing assets or import settings, run `python -B scripts/check.py quick --import` to refresh local imports.
2. **Play locally.** Run `python -B scripts/playtest.py` to build your current game files, including uncommitted edits. The first build imports assets from scratch. Later builds reuse verified imports from a separate playtest cache when the inputs match. It checks the Windows package and plays **New game** and **Continue**. Open the verified EXE at the printed path, `dist/Local-Playtest-N/ConfettiAfterparty-LOCAL-ONLY.exe`, to play with a separate **Local Playtest** profile. This build skips the full suite and publishes nothing. Do not distribute it.
3. **Build a [tested beta ZIP](docs/releases.md#build-and-test-locally).** Commit your changes. From a clean checkout, run `python -B scripts/release.py beta VERSION --dry-run` with your beta version. **Omitting `--dry-run` here publishes to GitHub.**

For a fresh campaign and checks for affected features, run `python -B scripts/check.py full`. Add `--base REV` to include committed changes or `--list` to preview the selection without starting Godot. For every case and variant, run `python -B scripts/check_all.py --all --no-retry`. See [focused tests](docs/focused-tests.md#smart-full-test) for rerunning failures, worker counts and the shared 15% Windows CPU cap.

Use the [local balance report](docs/progression-economy.md#run-the-local-balance-report) to compare skill builds, shopping routes and proposed reward or price changes.

[Art direction](docs/art-direction.md) · [Afterglow and title artwork](docs/interaction-options/README.md)
