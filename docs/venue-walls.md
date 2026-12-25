# Venue wall assemblies

The wall assemblies are original Blender geometry based on the hotel lobby, dance floor, modular kit, and double-door studies in `evidence/venue-architecture-reference`, and on [Late Checkout](../assets/references/late-checkout.png). The hotel uses textured honey plaster and walnut, recessed petrol panels, brass rails, and opal gate sconces. The club uses chamfered acoustic ribs, steel posts with bolted plates, cyan channels, and an overhead connection to the return gate.

## Placement

Place one GLB at `Vector3.ZERO` with unit scale and zero rotation after the existing floor and ceiling are built. Each scene uses the existing room coordinates in meters.

| Room | Scene | Wall faces covered |
| --- | --- | --- |
| Lobby | `res://assets/architecture/lobby-walls.glb` | `z = -10`, `z = +10`, `x = -9`, `x = +9` |
| Dance floor | `res://assets/architecture/dance-walls.glb` | `z = -11`, `z = +11`, `x = -12.5`, `x = +12.5` |

The Lobby's west wall includes four recessed casements. The glass opens onto the Bellhop Line. The foreground railway and lamps, station clock, crowned hotel, far roofs and river share one opaque, unlit surface of 3,300 triangles. The depth comes from separate geometry at different distances. The dawn sky fills the rear and the sides. Retain the `CityLights` node name so the venue preserves its vertex colours.

Campaign play removes each imported gate surround and fits the current destination and return doors. The standalone venue still uses the original surrounds for its legacy gate. The room controller owns collision and floor markings. Both graphics settings share the same meshes.

Verify the import with the `architecture` focused case. It checks eight landmark sightlines through the actual wall geometry, including the clock and a near lamp at two different walking positions. For a visual check, start in the Lobby, turn toward the west windows, walk up to the second window from the entrance and step sideways. Compare the two silhouettes and check the lettering and floor against the dawn light at both presets.

## Regeneration

Run the authoring script with Blender 5.3.1 from the repository root. The plaster and walnut textures are generated and packed into the lobby GLB during export. The builder imports [bellhop.py](../scripts/blender/bellhop.py) for the riverside geometry. A direct colour connection on the Blender material exports as `KHR_materials_unlit`.

```powershell
& 'C:/path/to/blender.exe' --background --factory-startup --python-exit-code 1 --python scripts/blender/build_venue_walls.py
```

Pass `-- lobby-walls` or `-- dance-walls` to export one assembly. An optional `--output-dir` after `--` redirects the GLBs to another directory.
