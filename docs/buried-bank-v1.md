# Buried bank V1

The standalone scene uses a 6 × 6 m bank with a 2.30 m crest and a 1.64 m standing camera. The front hides a shallower seam in the directed cut. The bank contains 576 occupied columns, of which 366 start above eye level. The 1 × 3 m cut spans world X −0.50 to 0.50 m and Z 0 to 3 m. The fixture starts at X 0 and Z −0.92 m, facing along positive Z into the bank.

`game/buried/bank_prototype.tscn` is the scene entry point. The preview uses WASD, mouse aim, and hold left click to collect. Escape releases the mouse. The scene has no save dependency or audio nodes.

## Integration contract

- `layer_field.gd` takes sparse `Vector2i(x, z)` depths and a world-space floor origin. Cells are 0.25 m square and layers are 0.12 m, with up to 22 layers. The height limit clips the top layer to the authored crest. `setup()` assigns IDs in increasing Z, X, and layer order starting at the caller's `id_base`. Supply disjoint ID ranges when composing independent fields.
- `aim(from, direction, horizontal_reach)` returns a `Hit` with ID, cell, layer, face normal, world position and traversed-slot count. `id == -1` means a miss. The query visits at most 64 slots and treats the body as opaque. Use the current camera and pass 2.75 m for hand aim or 3.8 m for vacuum aim. The caller should check any venue geometry that occludes the bank.
- `take(hit)` expects a fresh hit from that field. It validates the slot and exposed face, spends exactly one ID, packs the remaining IDs downward in stable order, and emits `column_changed(cell)`. It returns the collected ID or `-1` if the hit is stale or invalid. Vacuum batches re-aim after each removal. Confirm free bag capacity first and commit accepted IDs to the integrated bag/payout transaction. When integrating, keep one authoritative owner for live, held and credited IDs.
- `height(cell)` exposes the current stack height. `can_stand_at(point, radius)` and `can_walk_axis(from, to, radius)` query clearance against columns higher than 0.30 m. The prototype uses a swept circle and a flat floor. The venue will supply its own room fixtures, collision bindings and safe spawn/return waypoints.
- `bank_view.gd` derives exterior body meshes and visible folds in 8 × 8 cell chunks. It rebuilds at most two queued chunks per frame, including affected neighbors across chunk seams. It allocates at most 12,000 folded-paper instances on Normal or 6,000 on Low, even when the source exceeds those counts. No airborne pieces are spawned in V1, so integration can use its separate 256-piece effects budget.

The recipe uses two packed 32-bit coordinates and one initial-depth byte per occupied column, plus one spent bit per ID. The fixture uses 6,286 bytes of authoritative payload for 8,810 IDs, excluding fixed metadata, container overhead and derived traversal, mesh and draw buffers. Formula and bit order are represented by `recipe_bytes()` and `spent_mask()`. Level 2 integration will need the versioned recipe and reader as part of the existing save transaction.

V1 assigns one collectible ID to each occupied slot. The Level 5 coverage target would need at least 31,010 occupied slots at this resolution, beyond the 1,380-piece campaign count. Keep cell occupancy and collectible ownership separate in the production adapter, for example by mapping one collectible to multiple supported slots or deriving occupancy from a chunk capacity. The spike calls out this decision before any campaign counts or payouts change.

## Headless evidence

```powershell
& $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/buried_bank.gd
```

The fixture takes both Normal and Low through standing +30° side aim, top aim, stable compaction, a 424-ID cut to tile, and a walk through the opening and back. It reconciles live and picked IDs, compares replay traces and spent masks, and checks body triangle winding, empty chunks, dirty-neighbor updates, visibility allocations and the traversal bound. Append `-- --negative-buried` to inject one duplicate into the trace and require exit 1.

This evidence uses the standalone authored seam and single-piece directed trace. The integrated 20-second sweep, graphical inspection, chunk CPU budget, save and payout transactions, campaign pacing, and fan or collapse behavior remain Level 2 or later work.
