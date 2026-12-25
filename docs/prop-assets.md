# Blender props

The meshes are original geometry authored by [`scripts/blender/build_props.py`](../scripts/blender/build_props.py). The visual studies were `15-disco-skate.png`, `16-stage-fan-remote.png`, `17-stage-fan.png`, and `19-lobby-vac.png` from the local `evidence/ui-modern-metallic/` review, along with `assets/references/late-checkout.png` and the approved cleanup-station brief. The GLBs contain geometry and materials built locally with no linked textures, downloaded meshes, or Blender add-ons beyond the bundled glTF exporter.

Regenerate from a local Blender 5.3.1 installation at the repository root. The script uses Godot coordinates and exports in meters. The generated GLBs live in `assets/props/`. To inspect the editable operations in Blender, open the script in the Scripting workspace or place a breakpoint before the mesh assembly and export from a local development copy.

```powershell
& 'C:/path/to/blender.exe' --background --factory-startup --python-exit-code 1 --python scripts/blender/build_props.py
```

Append `--` followed by one or more GLB names without the extension to regenerate selected props. For example, `-- hotel-reception booth-furniture` regenerates the lobby furniture. To compare a regeneration without overwriting a tracked GLB, append `-- --output-dir evidence/prop-regeneration` and compare the GLB file hashes.

The venue kit uses the same brass, petrol, coral and graphite palette as the cleanup equipment. It includes the guest-facing reception counter, booth and cocktail table, palms and party debris, gate, opal pendant and neon housings, and the stage, speaker and mirrored ball. The first-person pickup glove uses camera-local coordinates. The grip is authored around the Lobby Vac handle and rides on the equipped tool only. The imported neon `LightLens` stays separate so both rooms can recolor the same fixture at runtime.

`FanRotor` and `FanHousing` are sibling mesh nodes. The rotor's origin is the center of the grille and its local Z axis is the running axis. The venue sets the stage placement and yaw and the existing game loop rotates the rotor.

`UnloadLamp` is separate from the cabinet so the unload animation can scale it. The display uses `lobby-vac.glb`. The equipped tool uses `lobby-vac-equipped.glb` with the same canister and grip placement. Its `Nozzle` has a `SuctionPose` child that marks the intake's full draw. `Hose` uses two blend shapes to follow the nozzle and keep both end rings seated in their couplings. Regenerate both vacuum GLBs with `-- lobby-vac lobby-vac-equipped`.

Pass the equipped model as the fourth argument to `ToolAnimation.new`. Call `set_suction_active` with held suction and the current gameplay locks before animating the tool. Drive it from the same intent as the vacuum sound so it works over clean floor and releases during fan activation or unloading. Reset the animation outside active play. Pass frame delta as the fourth argument to `show_low_graphics` for the same local nozzle and hose motion.

The skate and remote use the existing visibility state.

`scripts/verify.ps1` checks asset structure and the Godot import. The asset check also creates a truncated file and removes the rotor name in memory so both failure cases run without modifying tracked assets. To run only the asset check after a Godot import, pass `--headless --path . --script res://verify/prop_assets.gd` to the Godot console executable.

Run the vacuum's focused pose check with `--headless --audio-driver Dummy --path . --script res://verify/focused/vacuum_suction.gd`.

To capture the props in the game renderer after importing, run `verify/prop_captures.gd` with the Godot console executable in a graphical session. The script uses fixed viewpoints and captures the same views in standard and low graphics. Run `scripts/verify.ps1 -Visual` to exercise the exported playable route and save transactions.

```powershell
& 'C:/path/to/godot_console.exe' --path . --resolution 1280x720 --script res://verify/prop_captures.gd -- --out=evidence/prop-captures --save-dir=evidence/prop-captures/scratch-save
```
