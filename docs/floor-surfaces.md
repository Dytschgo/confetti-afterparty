# Venue floor surfaces

The hotel uses warm honed terrazzo, dark limestone at the walls, and a flush brushed-brass inlay. The club uses a satin graphite and petrol checker, a graphite margin, and a thinner aged-brass inlay. The finish follows the approved hotel, club, and modular floor studies (`01`–`03` in the local `evidence/venue-architecture-reference/` set) and the [Late Checkout triptych](../assets/references/late-checkout.png). The textures are original and embedded in the GLBs.

| Room | Scene | Room-local X | Room-local Z | Tile module | Inlay centerlines and width |
| --- | --- | --- | --- | --- | --- |
| Hotel lobby (`0`) | [`lobby-floor.glb`](../assets/floors/lobby-floor.glb) | −9 to +9 m | −10 to +10 m | 1.40 m | X ±8.46 m, Z ±9.46 m, 50 mm |
| The After Hours (`1`) | [`dance-floor.glb`](../assets/floors/dance-floor.glb) | −12.5 to +12.5 m | −11 to +11 m | 1.35 m | X ±11.34 m, Z ±9.70 m, 32 mm |

## Placement

Preload both GLBs as `PackedScene` resources in `game/venue.gd`. In `build(index)`, replace the existing `box(Vector3(0, -0.17, 0), Vector3(width, 0.33, depth), CREAM).material_override = floor_material(dance)` call with `place_prop(DANCE_FLOOR if dance else LOBBY_FLOOR, Vector3.ZERO)` and remove the unused `floor_material()` method. Use the imported transform at unit scale and zero yaw. On first Godot import, include the generated `.glb.import` files with the integration change.

The top is Y = −0.005 m, matching the old slab exactly, and the underside is Y = −0.335 m. The perimeter, inlay and tile tops share that plane. The ring meets the field at a cut tile edge and stays inside the room shell, leaving space for wall bases. The meshes supply only the slab visual. Keep the existing movement bounds, Y = 0 aim plane, paper height, station and door anchors, gate thresholds, and save positions.

Each GLB supplies one `FloorSlab` mesh with 28 triangles across three material surfaces. The field uses one repeating 1024 × 1024 albedo texture, the inlay uses a 128 × 32 albedo texture, and the margin uses a solid finish. The narrow tile joints and fine aggregate are baked into the field color. The grout, brass and field have no raised geometry where confetti can sit.

The committed Godot import settings keep the textures embedded in the imported scenes using **Embed as Uncompressed**.

## Regeneration

Run Blender 5.3.1 from the repository root. `--output-dir` can redirect the GLBs to a scratch directory.

```powershell
& 'C:/Program Files/Blender Foundation/Blender 5.3/blender.exe' --background --factory-startup --python-exit-code 1 --python scripts/blender/build_floors.py
```
