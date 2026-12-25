# Grand Tour hall assets

The six Blender halls share a 24 × 20 m clear play area, a 4.5 m overhead clearance and a centre compass revealed by cleanup. The imported floor is at Y = 0. Its trim rises by at most 2 mm. The player enters at (0, 1.64, 8) facing −Z. Decorative objects outside the play area have no physics bodies.

| Venue | Landmark and detailing |
| --- | --- |
| Sunrise Ballroom | Sunlit skyline, faceted chandeliers and pleated velvet swags |
| Winter Garden | Brass clock above the snow line, suspended planters and a glass vault |
| Ocean Terminal | Harbor beacon and crane loads, riveted roof trusses, signal flags and lifebuoys |
| Neon Arena | Stepped spectator seating, illuminated equalizer and suspended lamp trusses |
| Orbital Pavilion | Ringed gas giant, stars and bolted observation hatches |
| Aurora Grand Finale | Crystal crown, alpine silhouette and procedural polar lights |

Each hall loads its own GLB on demand. Materials batch by finish. The Normal preset adds stone aggregate on the deck, two accent lights and movement in the polar lights. Low retains all architectural geometry and static sky color. Both use a directional key and four work lights, with no shadow maps.

## Rebuild and verify

Run from the repository root. The optional scratch export writes comparison files outside the imported asset tree.

```powershell
& $Blender --background --factory-startup --python-exit-code 1 --python scripts/blender/contract_halls.py
& $Blender --background --factory-startup --python-exit-code 1 --python scripts/blender/contract_halls.py -- --scratch --previews
& $Godot --headless --audio-driver Dummy --path . --editor --import --quit
& $Godot --headless --audio-driver Dummy --path . --script res://verify/contract_halls.gd
```

Blender 5.3.1 produced byte-identical GLBs for the direct and scratch exports. Offline previews under `evidence/scale-venues/` omit the Godot horizon and deck shaders, game props, player tools and paper. Use the tour camera captures for actual gameplay appearance.

The Godot 4.6.3 check walks each imported triangle, including the two prop instances where present, and rejects any bounds crossing into the play area between 3 mm and 4.5 m. It also verifies tile height and count, material bindings, shadow settings and light count. The Orbital Pavilion has a broader floor highlight and reduced direct specular lighting to keep the pickup counter readable against pale tile. The tests also check its material and light settings. All 184 checks passed on the six rooms in both presets. The checks cover static floor and player clearances. Intentional joints outside that envelope and viewmodel proximity to walls still require visual review.
