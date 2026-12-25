# Late Checkout

A retro hotel at the end of an event shift. Warm terrazzo and brass make the lobby comfortable. Petrol teal walls and cyan and pink lighting give the dance floor its own contrast. The same palette warmed by first light carries into the future ballroom. Confetti stays bright in both playable rooms, and its size and colors remain the same on low graphics.

Built-in ImageGen produced the room and prop references and the item atlas. The Godot environments, pickup meshes, furniture, cleanup equipment, station, and fan use original geometry and procedural surfaces. The item atlas supplies transparent prop art and UI imagery.

## Room reference

[Late Checkout triptych](../assets/references/late-checkout.png)

> Original indie 3D cozy cleanup game Confetti Afterparty, production environment reference triptych, low-poly geometry with hand-painted screenprint textures, warm ivory, petrol teal, coral red and gold. Three first-person floor-level spaces in distinct panels: modest 1980s hotel lobby with terrazzo floor and brass reception/light fixtures, deep petrol neon disco dance floor with magenta cyan strips and a big industrial stage fan, huge ballroom with pink sunrise through tall windows. Paper confetti clusters on all floors, clearly visible, quiet morning after vibe. No lettering, no logos, no people, no guns. Stylized diorama-quality art direction.

## Item atlas

[Party items with transparency](../assets/art/party-items.png)

> Game asset sheet with four large clearly separated individual cutouts arranged 2 by 2 with wide transparent gutters and genuine transparent background. Stylized semi-isometric retro 1980s hotel cleanup props, detailed hand-painted game texture, petrol teal, cream, brass and coral palette, bold silhouettes, no words or logos or shadows on background. Top left cream and teal chunky portable floor suction tool with wide intake nozzle. Top right an opalescent brass roller skate party relic. Bottom left coral handheld industrial stage fan remote, tactile glowing green button and grilled speaker. Bottom right an abandoned crushed metallic party crown and paper party streamer cluster. No overlap between quadrants.

The sunrise ballroom is a room reference for later production. The broader benchmark room exercises the renderer and fan against a larger footprint.

## Lobby Vac hardware reference

[Lobby Vac hardware sheet](../assets/references/lobby-vac-hardware-v2.png)

The first input was the native equipped-vacuum capture in `evidence/native-prop-review-20261211-171729-0d16cd/normal-equipped-vacuum.png`. The second was the Late Checkout room reference. The approved in-game anchors, motion and dimensions govern the Blender model.

> Create one wide landscape production reference sheet for the original indie Godot game Confetti Afterparty, to guide a Blender cleanup of the Lobby Vac, its most visible first-person prop. Image one is the current in-game asset, the authority for silhouette and connections. Image two is the original Late Checkout venue art, the authority for warm hotel-era materials and colour. Preserve the portable compact period vacuum, creamy warm enamel top, petrol-teal lower shell, modest coral stripe, dark ribbed flexible hose, and broad flat straight-edged low-profile pickup nozzle. Improve the close construction while preserving the actual game prop's grip handle position, canister proportions, two wheel positions, hose entry and exit, nozzle footprint and proportions. Give the wheel real depth: recessed charcoal rubber tire, subtle tread along the outside, dished satin aluminium hub, short central axle cap. Use small recessed screws where shell sections meet, a purposeful mould seam, and a mechanically credible dark ferrule and clamp collar on each end of the black ribbed hose. A clean straight nozzle lip with softened outer corners and a slim shallow join line. Do not change this into a standing domestic vacuum or add gadgets, lights, weapons, long tubes or logos. Practical 1980s luxury hotel service equipment with just enough wear at wheel, grip and nozzle, plain studio lighting and no photobashed noise. Three views of the exact same design, left half hero front three-quarter, right top a grounded side profile with wheel and hose socket readable, right bottom a macro crop of the wheel hub and hose junction. Consistent scale, precise mechanically plausible geometry, diffuse warm grey neutral backdrop, stylized high quality 3D rendered prop reference, no captions, text, arrows, UI, watermarks or borders. Helpful medium polygon silhouettes, not photorealistic product advertising.

## Dance floor confetti banks

The Disco Skate sits under a 224-piece bank on the open west side of The After Hours. The bank reuses 192 pieces from outside the runway and keeps all 32 skate pieces at floor level. Seven staggered layers taper from a nominal 2.16 × 1.44 m footprint to a crest up to 0.55 m high. Sweeping from the front strips back the crest and exposes the floor around the skate.

The stage fan starts with 240 pieces in seven tighter layers. The nominal footprint is 1.68 × 1.28 m and the crest reaches up to 0.66 m before the fan drops the paper into the marked runway. Larger, more rumpled cuts help both banks read as overlapping sheets. Every cut uses its own pickup ID.

Saves still record the seed and collected IDs. On a save from before the banks were added, remaining donor and skate IDs appear in the new bank and previously collected IDs stay gone. The remote and runway retain their original paper placement. If the fan has already run, its IDs still restore to their original runway destinations.

## Quietest Guest

The portrait beside the Lobby gate introduces the guest of Room 101. Look for the monocle again in the east gallery of Sunrise Ballroom. The award plaque is a joke. Walking up to the picture leaves every discovery, wallet and door unchanged.

The square oil portrait in `assets/art/guest-101.png` is an original ImageGen illustration made for this game on 12 December 2026. The walnut frame, mitred brass trim, picture light, fasteners and nameplate were modeled for this wall. Rebuild the joinery from the project root with Blender 5.3.

```powershell
blender -b --factory-startup -noaudio --python-exit-code 1 -P scripts/blender/room101_frame.py -- --out assets/props/room101-frame.glb
```

The opening is 2.04 m square. A centimetre of print tucks behind the lip on each side. The emitter and a low level of self-illumination on the canvas keep the painting readable without adding a light or a shadow pass. The architecture check measures the mounting plane and the plaque, then tests six sightlines through the imported frame. The props walkthrough includes a frontal view and a view from the gate.
