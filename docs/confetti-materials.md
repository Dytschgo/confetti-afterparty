# How the confetti changes from room to room

The Lobby teaches the basic sweep. Beyond it, look for patches with a different sheen or shape. Aim for a moment to see a symbol and a tip below the sight. **Keep holding the normal vacuum button** to build pressure. Even the first contact pulls in some paper. Letting go or switching to a different patch releases the pressure.

| Venue | What to look for | How to use it |
| --- | --- | --- |
| Hotel Lobby | Ordinary confetti | Learn the reach of the tool, fill the bag and sell the load. |
| The After Hours | Purple slips with a white seam | Catch one to draw up to six nearby charged scraps into the same flight. The stage fan still protects its pile. |
| Sunrise Ballroom | Gold Sunburst patches | Start on gold, then move to nearby piles. A Sunburst adds 30% suction for 2.25 seconds. Each new contact refreshes the time. Sunbursts work at Luck 0. Buying Luck adds separate gold foil payouts on newly collected paper. |
| Winter Garden | Frost with fine cracks | Hold for up to 0.24 seconds to break the crust, then sweep through it. |
| Ocean Terminal | Dark, glossy wet paper | Hold for up to 0.25 seconds. The corners rise as the motor strains. When the sheet peels, follow the spray to the next patch. |
| Neon Arena | Violet foil crossed by flashes | Start a chain that reaches up to two more visible banks. Each jump can span 4.65 m. |
| Ember Foundry | Orange scraps rising together | Sweep the hot air above the pile, especially during a pour. Magnet helps catch more from farther away. |
| Orbital Pavilion | Floating blue and lilac slips | Catch the floating folds at their visible height. A marked pile gives 1.65 m of extra reach. Magnet widens the spiral. |
| Tidal Observatory | Heavy turquoise bands | Hold for up to 0.30 seconds or use Riptide. With Motor VIII or higher and Big Sweep IV or higher, clear two pumps to fit it for $24,000. Follow the moving wave for a stronger pull. |
| Midnight Express | Copper and gold strips | Aim along a trail to pick up more of it in one sweep. A fresh train extends the trail by one more section. |
| Aurora Grand Finale | A mix of Sunburst, frost, live wire and low gravity | Start on live wire to arc into other colours. Switch to a gold patch for a stronger follow-up. |

## Equipment and accessibility

Motor and Pull upgrades shorten the hold and improve the initial grip. **Shockwave** loosens a successful blast area for 3.5 seconds. **Overdrive** breaks the crust on contact. **Magnet** helps with hovering sheets. **Riptide** widens the stream through waterlogged paper. No special skill is required for a full clear.

The cue uses a symbol, words and a pressure bar. Reduced motion keeps those cues, stops the surface drift and simplifies the spray. Low graphics uses the same still surface. The volume control applies to the motor and all eight [contact sounds](../scripts/audio/paper_contacts.py).

## Implementation notes

- The [finish table](../game/campaign/paper_finish.gd) uses persistent room IDs. The mapped halls cache one byte per physical column. The hotel uses the existing loose paper IDs. No per-frame simulation visits every scrap.
- The [intake rules](../game/scale/material_pull.gd) limit a linked pull to one deposit and the remaining bag capacity. A release happens on the simulation tick when pressure fills. Special sweeps change collection speed only. Prices, stage totals, milestones and payouts stay the same.
- The [renderer](../game/scale/view.gd) encodes the finish in the exposed paper packet. It preserves the paper ID, shade, dye and number of visible pieces. The [surface shader](../game/scale/paper_finish.gdshaderinc) moves a subset of the top folds. The sight and takeoff calculation reuse their phase and height.
- A save stores the existing floor, load history and progression. A reload reconstructs the same patches from the layout and the latest delivery to each cell. As elsewhere in the game, a saved incoming delivery finishes landing on reload. Suction pressure, short bonuses and visual effects are temporary.
- These rules apply to the connected campaign. Hand pickups, classic modes, the collector vehicle, service jobs, minigames and combat retain their own controls.

## Reproducing the checks

Run the project import before using a fresh checkout. The focused runner creates disposable saves and logs under `evidence`.

```powershell
./scripts/verify-focused.ps1 -Case paper-finishes,paper-play,paper-static,collection-route
```

The campaign test follows an active delivery even if a large bag triggers it before the first sale. To exercise every venue, the quieter settings, old saves and the full trip back to the Lobby, run the following from PowerShell.

```powershell
$cases = (1..10 | ForEach-Object { "paper_play_$_" }) + @(
    'paper_finishes', 'paper_play_calm_1', 'paper_play_calm_9',
    'old_saves', 'old_saves_halls_1', 'old_saves_halls_2', 'old_saves_halls_3', 'whole_game'
)
python scripts/check_all.py --only ($cases -join ',') --jobs 3
```

For a real renderer pass, use an empty temporary save. The game runs on the project's isolated GPU desktop. Change `--room` to the persistent ID of the venue. Use `--calm --low` to check the quieter presentation. In a Grand Tour hall, `--measure` alternates the same visible floor with plain and treated packets on a warmed renderer.

```powershell
$out = (Join-Path (Get-Location) 'evidence/materials/play').Replace('\','/')
$save = (Join-Path $env:TEMP "confetti-paper-$([guid]::NewGuid())").Replace('\','/')
python scripts/gpu_run.py --exclusive -- --disable-vsync --resolution 1280x720 --script res://verify/focused/paper_play.gd -- "--save-dir=$save" "--out=$out" --room=4
```

Persistent IDs follow the [venue identity table](../game/campaign/venue_identity.gd). After Hours is 1, Ocean is 4, Aurora is 7, Foundry is 8, Tidal is 9 and Express is 10. The playable order differs from the save order.
