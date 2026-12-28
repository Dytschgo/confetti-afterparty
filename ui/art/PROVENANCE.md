# UI art provenance

The interface follows the owner's approved [Afterglow design](../../docs/interaction-options/Afterglow-SP.html).
`ui/ui_assets.gd` draws the glass surfaces, including button states, meter tracks and fills.
The following 34 pictures are the textures used by the interface.

## Title

`title_party.jpg` is the 2560×1440 title and settings backdrop. The approved source is
[`title_party_a.png`](../../docs/interaction-options/title_party_a.png). Encoding its RGB pixels
with Pillow at JPEG quality 93 and default subsampling reproduces the shipped image.

## Afterglow

`tools/extract_afterglow.py` cuts nine skill medallions from the approved concept sheet
`01-afterglow.png`. It covers the tick badges on Shockwave and Magnet with detail
from the opposite corner. Supernova, Disco Ball and Time Warp come from the vector
symbols in the approved HTML. Pass their PNG renders as the optional glyph folder.

| Texture | Used for |
| --- | --- |
| skill_* (12) | Skill tree, loadout, skill shelf, boss Ultras and passives |
| wake_train, wake_saw, wake_prism | Backgrounds behind skill details |
| confetti_left, confetti_right, confetti_floor | Skill tree sky |

`tools/draw_controls.py` draws the four remaining control pictures. The settings
theme displays `slider_thumb`, `toggle_on` and `toggle_off` at half size. The HUD
uses `progress_tick` to mark the gate on its cleanup meter.

## Modern metallic

The approved modern metallic artwork is original ImageGen output made for
Confetti Afterparty. The owner approved it after a composited review. The 19
original PNGs and their prompts were kept outside Git in the project evidence
folder (`ui-modern-metallic/`, with `index.md` and `prompts.md`). Seven source
sheets supply the 11 sprites still used by the game.

| Texture | Source sheet | Used for |
| --- | --- | --- |
| bag_fill | 04 Bag and tool | Green-to-amber-to-red confetti strip in the bag meter |
| icon_width, icon_speed, icon_capacity, icon_value, icon_unload | 10 Upgrade icons | Upgrade rows and tool icons |
| item_skate | 15 Disco Skate | Relic shelf |
| item_remote | 16 Stage-fan remote | Relic shelf |
| item_fan | 17 Stage fan | Relic shelf |
| item_crown | 18 Party Crown | Shop and boss report |
| item_vac | 19 Lobby Vac | Supplies shop and stock vacuum |

`tools/manifest.json` records the approved source SHA-256 hashes, search boxes,
original scales and final pixel sizes. The extractor checks the source hashes,
keeps connected sprite pixels, trims the fringe and downsamples in premultiplied
alpha with Lanczos. It uses the exact sizes in the manifest, including 644×52
for the bag strip, so the old bag faceplate is no longer needed for scaling.

Rebuild these 11 PNGs with Pillow, NumPy and SciPy installed. An optional second
argument directs the output to a separate folder for comparison.

```sh
python -I ui/art/tools/extract_ui_art.py <path-to>/ui-modern-metallic
```

`tools/.gdignore` keeps the authoring tools out of Godot imports and exports.
