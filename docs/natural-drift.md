# Natural drift art pilot

Open `res://drift_pilot.tscn` directly in Godot 4.6.3. This standalone scene builds the dance venue, equipped vacuum and one drift. It never opens a ledger or player save. The main scene, economy and fixed dense benchmark retain their defaults. Launch the Windows export with `ConfettiAfterparty.exe -- --drift-pilot` to enter directly. The pilot uses the animated hose, intake and wind effects. Progress resets on exit.

```powershell
& $Godot --path . res://drift_pilot.tscn -- --seed=9173
```

The default seed is 4819. Append `--low` for Low. Use WASD and mouse look. Walk up to the toe, aim down and hold the left button. Follow the opening forward while sweeping the shoulders. R rebuilds the scene. Esc releases the cursor and a click captures it again.

## Denser edge experiment

Append `--dense-edge` after `--drift-pilot` to halve the horizontal spacing to 50 mm. The default pilot retains 100 mm spacing. Both use the same FLOOR scraps, 28 mm layer spacing, world-space brush radius and room footprint. The finer layout generates its own IDs. Never reuse a saved mask or placement list across spacings.

For a matched offline comparison, repeat the silent reproduction below with a separate output root and append `--edge` after the seed on the drift proof command. Keep the Blender arguments unchanged. Each root must contain both seeds.

```powershell
python scripts/compare_drift_edges.py evidence/drift evidence/drift-edge-50mm --require-pass
```

The comparator checks 42 views. Each view must have at most 1% holes on both the 30 cm solid mask and the 8 px eroded mask, with no removed ID visible. These are settled-state image checks. See [renderer measurements](drift-native.md) for the separate timing rehearsal.

## How the pile moves

Three warped, overlapping profiles form an asymmetric crest and apron on a 10 × 7.6 m grid. Local hash minima space the loose singles. Each 100 × 100 × 28 mm slot holds one ID with the approved FLOOR shape and size. Ground scraps lie nearly flat. The same stacks supply aim, swept player collision, drawing and the offline export.

Each pull samples the first live column along the sightline within 3.8 m. A tapered 57 cm radius brush takes one to three exposed layers near the hit. A deterministic queue moves top IDs into lower neighbors until every adjacent step is at most four or five layers, depending on the edge. Every transfer lowers potential energy. The grid settles immediately and the view interpolates those changes. A lifted ID keeps its own draw slot through the flight to the moving nozzle. Reaching the intake retires the slot and increments the displayed collection count.

A spent bit prevents a second pickup. Restoring the mask alone reconstructs ownership and settles a fresh recipe. Exact historical positions also require the ordered list of displaced live IDs and destination columns from `placements()`. The test checks both forms. Neither touches campaign persistence.

## Silent reproduction

Run in this checkout with absolute executable paths. Python needs NumPy and Pillow. Optional Numba accelerates the same 4 mm ray samples. Blender 5.3 runs in background mode.

```powershell
& $Godot --headless --audio-driver Dummy --editor --import
foreach ($s in 4819,9173) {
    $out = Join-Path $PWD "evidence/drift/$s"
    $audit = Join-Path $PWD "evidence/drift/audit-$s"
    & $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/drift.gd -- $out $s
    if ($LASTEXITCODE) { throw "Drift proof failed" }
    python scripts/dense_pilot_audit.py --export $out --blender $Blender --out $audit --jobs 3 --pitches drift
    if ($LASTEXITCODE) { throw "Render or measurement failed" }
    & $Godot --headless --audio-driver Dummy --path . --script res://verify/focused/dense_pilot.gd -- "evidence/drift/fixed-$s" --seed=$s
}
```

The replay sweeps a downward aim from a standing eye at z = 5 m. It advances 45 mm per input only where a 28 cm radius player can move. The partial checkpoint occurs when the player reaches z < 2.65 m. The final one follows the crossing. No rectangular cut or predetermined ID list is used. The proof checks repeated inputs, toe pickup, opposite aims, supported stacks, both FLOOR presets, mask restore, the moving draw slots, exact settled records, a traversable strip and a blocked shoulder.

## 50 mm results

The 50 mm option passed both 1% limits in all 42 offline views. Seed 4819 had 251,783 scraps and 83,275 pickups, with worst eroded and solid gaps of 0.084% and 0.000%. Seed 9173 had 251,806 scraps and 83,879 pickups, with worst gaps of 0.078% and 0.001%. Both crests reached 2.128 m. No removed ID remained visible. Including the outer fringe, the worst gap across the entire collision mask was 1.497%.

All 24 original binary exports matched byte for byte. Keep the denser setting optional pending native frame measurements, particularly during cascades. The two routes each required roughly 720,000 slide hops.

## Original 100 mm results

**The visual audit fails the 1% eroded-mask target on both seeds.** The 30 cm solid mask stays under 1% in every view. The 8 px eroded mask includes holes across the shallow apron. The worst eroded result for each seed is the Normal doorway after the cut. The worst solid result is the Normal front at partial depth. No removed ID appeared in any pass.

| Seed | Initial IDs | Partial collected | Final collected | Live | Transfers during dig | Checks passed |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 4819 | 62,932 | 10,883 | 20,962 | 41,970 | 86,708 | 425 |
| 9173 | 62,977 | 10,991 | 20,876 | 42,101 | 86,118 | 419 |

Both crests reach 2.128 m above the floor at a 1.64 m eye height. Transfers count individual hops, so the same live ID can contribute more than once.

| Seed | Solid max | Solid over 1% | Eroded max | Eroded over 1% |
| --- | ---: | ---: | ---: | ---: |
| 4819 | 0.497% | 0/21 | 3.842% | 12/21 |
| 9173 | 0.500% | 0/21 | 3.547% | 15/21 |

Each stage repeats the six fixed camera/preset pairs and adds one wide Normal shot. Across only the six original pairs, eroded failures are 10/18 and 12/18 respectively. The fixed bank still passes its 84 logic checks for each seed. Its p15x records, depths and removed IDs match the prior exports byte for byte. The drift changes the geometry and the cut, so these results do not supersede the fixed-bank density findings.

## Local evidence

Generated files stay under ignored `evidence/drift/`. In each `audit-4819/` and `audit-9173/`, open `sequence.png` for the three matched stages, `renders/` for 960 × 540 beauty and ID passes, `overlays/` for the marked holes, `holes.json` for every metric and `gaps.json` for failing views. The respective `4819/pilot.json` and `9173/pilot.json` record the gameplay proof. Its pass status covers logic only. A completed measurement can still report a failed visual target.

These are offline Blender reconstructions of settled states. They omit the handheld tool and flight animation. Native appearance, controls and GPU performance remain unverified.
