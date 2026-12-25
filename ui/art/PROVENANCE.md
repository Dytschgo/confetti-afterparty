# UI art provenance

Every texture in this folder is a crop of the approved **modern metallic** UI artwork for Confetti Afterparty. That artwork is original ImageGen output made for this project and approved by the project owner after a composited review. The 19 source PNGs and their prompts were kept outside Git in the project evidence folder (`ui-modern-metallic/`, with `index.md` and `prompts.md`).

`tools/extract_ui_art.py` produced these files. It:

- crops a search box from a source sheet;
- keeps the sprite's connected pixels and drops faint generation fringe around them;
- trims to the sprite and downsamples with Lanczos in premultiplied alpha to twice the 1280×720 display size.

It does not repaint or regenerate pixels. There are two exceptions:

- The five button states are resized to one shared 960×92 footprint. In the source sheet they share a footprint, and only their trimmed fringe differs.
- `button_focus_overlay.png` keeps only the teal reveal line from the focused-button sprite, so the line can sit over any button face.

The two backdrops are re-encoded as JPEG at quality 88.

`tools/manifest.json` records the source sheet, search box, scale and output size for each texture, plus the SHA-256 of each source sheet. To rebuild:

```sh
python -I ui/art/tools/extract_ui_art.py <path-to>/ui-modern-metallic
```

| Texture | Source sheet | Used for |
| --- | --- | --- |
| room_plate, objective_plate | 01 Room and objective | HUD room plaque, objective banner |
| progress_plate, progress_tick, progress_fill | 02 Cleanup progress | Cleanup instrument, gate tick, teal fills (cleanup, unload) |
| cash_plate, pending_plate, delta_chip | 03 Cash and pending | Cash plaque, pending payout tab, cash change chip |
| bag_plate, bag_fill, tool_plate | 04 Bag and tool | Bag faceplate, green→amber→red confetti strip, equipped-tool tab |
| keycap, prompt_plate, unload_plate, alert_plate | 05 Interaction and alerts | Prompt keycaps and plate, unload backplate, notices |
| relic_shelf, slot_empty, slot_owned | 06 Relic shelf | HUD relic shelf, acquired-slot inlay, Lobby Vac shop card |
| button_primary, button_secondary, button_pressed, button_disabled, button_focus_overlay | 07 Button states | All menu buttons |
| slider_track, slider_fill, slider_thumb, toggle_off, toggle_on, readout_plate | 08 Settings controls | Settings sliders, low-graphics switch, value readouts |
| shop_shell, shop_row, shop_row_selected | 09 Supplies shop | Supplies shell and upgrade rows (selected = hover/focus) |
| icon_width, icon_speed, icon_capacity, icon_value, icon_unload | 10 Upgrade icons | Upgrade row icons |
| dialog_frame, stat_plate | 11 Menu shells | Pause, settings and ending dialogs; ending stat plaques |
| photo_frame | 12 Photo frame | Before-and-after photo mounts |
| title_backdrop | 13 Title backdrop | Title and title-settings backdrop |
| sunrise_backdrop | 14 Sunrise backdrop | End-of-shift backdrop |
| item_skate | 15 Disco Skate | Relic shelf |
| item_remote | 16 Stage-fan remote | Relic shelf |
| item_fan | 17 Stage fan | Relic shelf (fan milestone) |
| item_crown | 18 Party Crown | End-of-shift trophy |
| item_vac | 19 Lobby Vac | Supplies shop tool card |

`tools/` contains a `.gdignore`, so Godot neither imports nor exports it.
