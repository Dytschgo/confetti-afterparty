# Interaction options: five cleaned-up UI directions

These are design mockups for choosing a direction. They change no production code.
Each option renders the same 14 states with the same numbers, so frame `A-07` can be compared directly with `B-07` through `E-07`.

All five keep the original Hotel Lobby **Supplies** look: the shipped `ui/art` metal plates (shop shell, shop rows, slot cards, buttons, keycaps, HUD plates, relic shelf, toggles, sliders) are nine-sliced with the fractions in `ui/ui_theme.gd`, in Bahnschrift, using the theme palette. Nothing is loaded from the web.

## Files

| File | What it is |
| --- | --- |
| `index.html` | Entry page: the five options and the frame ID scheme |
| `A-front-desk.html` … `E-tour-map.html` | One sheet per option: a pitch, then 14 frames at 1280×720 |
| `compare.html` | Each state as one row, with all five options side by side at half size |
| `frame-ids.txt` | All 70 export targets, as `<file>#<frame-id>` |
| `build.py`, `build_common.py` | Generator (stdlib only). Run `python -I -B docs/interaction-options/build.py` to rebuild every HTML file and `frame-ids.txt` |
| `render_frames.py` | Optional PNG export for the lead: `python -I docs/interaction-options/render_frames.py <chrome-or-edge.exe> [out-dir]` |
| `shared/core.css` | Plate classes mapped to `../../../ui/art/*.png` |

**Frame IDs** follow `{option}-{state}-{slug}`, for example `C-08-travel-stats`. Open `C-in-world.html#C-08-travel-stats` in a 1280×720 window and the page shows only that frame (this needs CSS `:has()`, available in Chromium 105 and later). Every frame is a `div.frame` with that `id`, so any element-screenshot tool can grab it.

## The five options

| ID | Name | Distinct idea | Cooldowns (bottom right) | Prompts | Travel stats | Prestige metaphor |
| --- | --- | --- | --- | --- | --- | --- |
| **A** | Front Desk | Faithful: the shipped Supplies layout with an *Unlock Abilities* tab in its title bar | The existing relic shelf, three sockets with a dark sweep and seconds | One small prompt plate, bottom centre | One dialog card: %-cleared line (ghost = best run), four stat plates, Continue | **Late Checkout** ledger: ring the front-desk bell |
| **B** | Inspector | The left vac card becomes an inspector for the focused row: now › next in measured numbers, one Buy button. Rows keep the original one-line descriptions | Three round brass dials | World tag with a leader line to the object | The door opens on the left; a tall shift report on the right | **Guest Book**: a stamp per milestone, sign for perks |
| **C** | In-World | Diegetic: the shop is the cleanup station's mounted terminal; the doors and pedestals carry their own lit plaques | Three lamps on the vac's dashboard; the bag is the vac's window | Printed on the object (door plaque, pedestal plate) | A split-flap departures board in the doorway | **Renovation blueprint** pinned on the lobby wall |
| **D** | Catalogue | No scrolling: side tabs and a two-column grid of original rows (Vac / Movement groups), plus a "your bar" loadout strip | Three square sockets in a bar, draining fill, keycap below | Micro chip right under the crosshair | Pieces per 30 s bars with peak, splits against the best run | **Service elevator**: milestones light floors 1M–1B |
| **E** | Tour Map | Built around the route: a room-chain strip replaces the room plate; abilities become three big socket cards | Quarter-arc fan from the corner, Q largest | Glyph + key beside the crosshair | Route map; every cleared room keeps its own sparkline | **Constellation** skill tree with three branches |

## The 14 states (identical across options)

| # | Slug | What it proves |
| --- | --- | --- |
| 01 | `play-hud` | The After Hours while sprinting: three active cooldowns at bottom right (Q ready, R cooling, F empty), a stamina readout, and no other text |
| 02 | `find-marks` | **Find** is an F utility. It marks every scrap left, including ones behind the desk and vase (dashed), and leaves the camera where it is |
| 03 | `shop-supplies` | The player just bought Fast Motor. The shop stays open, cash drops by $570 and the row shows its next level. There is no keep-open toggle and no "Enter/B/Esc" legend. Quick Step (walk) and Second Wind (sprint + stamina) are on sale from the first room |
| 04 | `shop-abilities` | The **Unlock Abilities** tab spends the same wallet ($4,250). Find shows as Owned · F. Shockwave quotes radius and *pieces cleared here* (≈11.4k › ≈18.5k) instead of "8× power" |
| 05 | `shockwave` | Pressing Q shows the real count (11,412 pieces, +$1,141), and the Q socket sweeps its 12 s cooldown |
| 06 | `gallery` | The room is at 100% and **all three** exhibits are on their pedestals; the cleaner's voice line plays as a subtitle. No completion popup interrupts play |
| 07 | `doors` | Two unique doors set into the wall: an art-deco **Sunrise Ballroom** door with its name built in, and a brass **Hotel Lobby** door. Both use E, shown only on approach. The door's gate is 100% clean plus 3/3 exhibits |
| 08 | `travel-stats` | Walking through the door shows the shift stats and graph. There are no room photos, no Keep cleaning and no Save and quit |
| 09 | `lobby-wall` | Found collectibles stand on the lobby wall with their permanent boosts. Unfound ones show as silhouettes. They are kept through prestige |
| 10 | `pause` | Resume, Settings, Hotel Lobby, Quit to title. No prestige, titles, mastery or achievements |
| 11 | `settings` | Volumes, voice lines, sensitivity, FOV, subtitles, low graphics and invert look: the settings the old pause screen was missing |
| 12 | `prestige-reveal` | Prestige stays hidden until 1,000,000 lifetime pieces. At that point a separate, voluntary place appears in the lobby, with the ladder 1M · 2.5M · 5M · 10M · 25M · 50M · 100M · 1B |
| 13 | `prestige-perks` | At 5,031,880 lifetime pieces, three points are banked. The player picks three permanent perks from Wallet / Legs / Machine |
| 14 | `prestige-confirm` | One confirmation (hold E in B–E) restarts at the Hotel Lobby with all three perks. It lists what stays (collectibles, perks, lifetime stats) and what starts over (cash, supplies, abilities, rooms) |

## Playtest notes → where each is answered

| Note (Imnota Collection 04) | Frames |
| --- | --- |
| P1: the finished window, Room photos, Keep cleaning and Save and quit make no sense; I want a door, with stats and a graph when I go through it | 06 (no popup at 100%), 07, 08 |
| P3: give every level its own door in the wall, separate the ballroom and lobby doors, and stop mixing E and F | 07: two unique doors, E only |
| P4/P7/P9: a different buy menu turns up in the ballroom; I like the first shop's style; add an "Unlock Abilities" tab | 03, 04 in every option. All use the original shell and rows, and there is one shop everywhere |
| P9: buying kicks me out of the menu; remove "Keep shop open" and the key legend | 03: the menu stays open, with no toggle and no legend |
| P4/P8: prestige is unclear; collect it over the whole run at 1M…1B; choose one epic permanent boost; use a little skill tree | 12, 13, 14. Hidden until 1M, voluntary, separate from pause |
| P5: find exhibits on the floor, put them on pedestals, open the door only at 100% plus every exhibit, give the cleaner a voice line | 06, 07 |
| P6: "Look at a portrait · R Return route" is noise | Prompts show only on approach, as a verb plus a destination (07) |
| P7: items give permanent boosts and live on the lobby wall; abilities sit bottom right | 09, 01 |
| P8: pause is too heavy (prestige, title, achievements); settings are missing | 10, 11 |
| P8: walk speed and sprint with stamina from the start | 03 (Quick Step, Second Wind), 01 (stamina) |
| P8: Find should be bought, passive, not a cooldown slot, and should not move the camera | 04 (owned passive), 02 (marks only) |
| P8: Shockwave says 20× but does not feel like an upgrade | 04, 05: radius and measured pieces per blast, before and after |
| P8: the UI is greedy with text | Every option drops the hint lines. A prompt appears only when it is actionable |

## Assumptions to confirm

- **Ability names and keys.** Overdrive (R) and Magnet (X) are placeholder second and third actives. F is reserved for Find that Find is passive. The sockets read Q, R, F.
- **Where movement upgrades live.** Walk and sprint are in *Supplies*, available from the first room. The *Unlock Abilities* tab holds Find plus the three actives. Both tabs spend one cash wallet.
- **Exhibits and collectibles are separate.** Exhibits are three per room, go on that room's pedestals and gate its door. Collectibles are one per room, go to the lobby wall and give a permanent boost.
- **The numbers are illustrative.** They are consistent with each other across frames (the Arena has 60,000 pieces, 11,412 per blast, 5.5 m › 7.0 m giving ≈18.5k), but they are not tuned values. Perk names and effects are proposals.
- **Prestige access after 1M** is in the lobby in every option: the bell, the Guest Book, the blueprint, the elevator or the skylight. None of the options adds a pause entry.

## What is real art and what is a sketch

- **Shipped `ui/art`:** every plate, button, row, slot, keycap, the HUD progress, bag, cash and room plates, the relic shelf, toggles, sliders, the five upgrade icons, the item art (crown, remote, skate, fan, vac), and the lobby and arena backdrops.
- **CSS/SVG stand-ins, to be replaced in production:** the new ability icons (Shockwave, Overdrive, Magnet, Find, Quick Step, Second Wind), exhibit glyphs, the doors, pedestals, the clean room, the lobby wall, the vac dashboard (option C) and the prestige surfaces (book, blueprint, elevator, star map).
