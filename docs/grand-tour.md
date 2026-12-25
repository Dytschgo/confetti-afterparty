# Grand Tour · quality climb

Starting revision c5490b6. Use the ten categories and proof for 9 in consolidation-and-quality.md unchanged. Prioritize architecture and construction. Retain the 45/25/20/10 scale audit in paper-scale-and-prestige.md separately. The muted 62,932 and 251,783 pilots and the installed game remain fallback builds. The 42 offline views prove interior coverage. They cannot establish realtime frame time.

* Architecture. Fix glass intersections and table contacts, verify clearances and review sightlines. Reject any replacement hiding a gameplay cue or visible penetration. Target +2 in architecture and props.
* Scale. Resolve stable addresses up to 100 million without allocating a Node or transform for every buried ID. Test end-to-end accounting, windowed residency, last pickup, restore and a planted fault. Reject count-only simulation and unbounded growth. Target +2 in cleanup payoff.
* Progression. Connect six venues to the title, five optional rank transitions and permanent skill choices. Keep original saves independent. Reject double rewards or any unrecoverable reset. Target +2 in progression.
* Evidence. Test a staged Windows export with Dummy audio, use pass-through captures and inspect the heavy rooms. Keep native and headless timings separate. Unmeasured lower-spec performance stays open. Retain the working installed game until promotion gates pass.

## Windows checkpoint · 11 December 2026

**90/100 on this PC** under the ten-category rubric. This is a local self-assessment with an independent visual review. The separate buried-venue hardware certification remains open.

| Category | Score | Basis |
| --- | ---: | --- |
| Architecture and hardware | 10 | Independent inspection of 42 original venue and 24 Tour frames found no structural intersections or floating mounts. Repeatable checks cover 45 contacts, 85 movement conditions and 184 hall assertions. Unseen camera angles remain possible. |
| Props | 9 | Table contacts, station, gate, grip, motor, blades and hardware hold up close. Upholstery and blades still appear flat in Low. |
| Materials | 9 | Window recesses, brass returns, tile grain, ribbed walls and paper folds read distinctly across presets. |
| Lighting | 9 | Static spill, contact shading and readable stations in both modes. One view overlaps the station label with a sconce, with the text still readable. |
| Animation | 9 | 1,595 motion checks and packaged equip, sweep and release frames. Aim clearance exceeded 29 px at 720p. |
| Confetti | 9 | Above-eye piles, a clean cut to tile and moving intake scraps. The original campaign groups folded scraps per legacy pickup. Tour simulates individual addresses and draws exposed samples. |
| Interface | 9 | Focused UI and real menu, HUD, reward and finish views. Long numbers fit at 720p and 1080p. |
| Sound | 8 | Full-volume Dummy capture peaked at −9.72 dBFS with zero clips. Speech recovered above the fan. Listening by ear remains open. |
| Progression | 9 | Five exported shift phases, save recovery, payout checks, Tour title round trip and player-height automated full clears. Human pacing remains open. |
| Performance | 9 | Three identical Windows package runs on this machine, six rooms in both presets, plus shift smoke. Lower-spec hardware remains unmeasured. |

### Play and scope

Enter the Grand Tour from the title and start sweeping immediately. Walk with WASD, hold left click to sweep and press F to find paper. Q spends a charge to clear a wide circle. R points you toward the cleanup station. At the station, E unloads and B opens the workshop. Esc pauses and saves. The Tour save is separate from the original shift.

At 70% the doors light up. Walk over and press E to leave with your current equipment, or keep sweeping to earn prestige. Aurora Grand Finale and Midnight Express need a full clear to open the doors. Prestige requires a perfect clear and a room with at least 1M, 3M, 10M, 30M or 60M scraps for ranks one through five respectively. Choose a permanent Turbine, Intake or Logistics skill at the exit. A promotion resets cash, bin and motor. Each room's first perfect clear also grants a Mastery point.

The base vacuum now takes 650, 1,450, 3,300, 7,000, 9,800 and 13,200 scraps per pulse by prestige rank. On the staged overhead route in `verify/focused/tour.gd`, the six complete clears took 1,721, 2,100, 3,045, 3,440, 4,912 and 5,060 pulses. That route uses the Logistics, Logistics, Turbine, Intake, Turbine path with no motor upgrades carried between rooms. The counts exclude walking, aiming time, flow, shockwaves and alternate fire. Human completion times remain open.

Sunrise Ballroom, Winter Garden, Ocean Terminal, Neon Arena, Orbital Pavilion and Aurora Grand Finale contain 1M, 3M, 10M, 30M, 60M and 100M respectively. Column depth and stable addresses represent buried pieces. Exposed rendering samples the surface and sides. Peak measured residency was 268,935. Individual high-count pieces are never all resident at once.

### Reproduction and release record

Local batch from c5490b6 through c9a3634, consolidated and closed. Integrated field and surfaces (cfc84fe, e5ba2c1, 3258116), halls (31f38e6, d9e596d, b5cbad6), existing venues and collision (c5b5770, 2c3d26f, 25d0508, c837172), campaign art (3bc037b), mix (c501d47), progression and verification (4ac4182, ba0cd02, 81f73de, c9a3634). No external distribution.

Standard local executable at dist/ConfettiAfterparty/ConfettiAfterparty.exe. Clean source c9a36348d5561bc8291e78e03b11693a95627fa7. Installed and candidate SHA-256 F32197CB5E1A5F635ACFE1AA4687B8627ECA249E63568159BE3AFFD3EA673144. Previous 59fc5ab executable and manifest archived in [local backup](../evidence/pre-grand-tour-20261211-222548-a5c903/).

Run scripts/verify.ps1 -Visual -ChokepointBenchmark and then scripts/verify-drift-native.ps1 -Tour -Native -Package <candidate-exe> three times with PowerShell 7. Visible runs use muted audio and focus checks. Windows, Godot 4.6.3 Compatibility, RTX 5070 Ti, Ryzen 7 9800X3D. The shift smoke recorded first draw at 945 ms. Across active cuts, worst per-room p95/p99 intervals were 5.016/8.632 ms at Normal 1080p and 4.493/9.779 ms at Low 720p. Peak sampled working set was 381.7 MiB. These are short active samples. The package harness accelerates the remaining clear with staged pulls. A separate headless player-height route used automated aim and cleared 204M through movement, brush, upgrades and transfers. No human full-length Tour was timed.

Local evidence under evidence/ (ignored by Git)

- focused-20261211-222315-9873c4 (24 passing cases), verify-20261211-222311-27c43a (five shift phases, shots under visual/walk, package and performance), packed-chokepoint-package-rehearsal-20261211-222341-38560a (two presets and six faults).
- tour-native-20261211-222649-adadf5, tour-native-20261211-222718-e98aa4 and tour-native-20261211-222747-52361a (per-room captures, timings and watchdog receipts).
- architecture-native-20261211-222234-d1cb5c, tour-native-20261211-221450-40a7af (independent art review, earlier Tour package), tour-route-20261211-222125-48f785 and tour-mix-20261211-221706.

## Encore · Windows checkpoint · 12 December 2026

Select Grand Tour and complete Aurora to unlock the three Encore contracts. The nine rooms contain 414 million addressable scraps altogether. The renderer batches nearby paper and draws the visible surface at distance. It never needs 100 million resident meshes. The older campaign and Grand Tour have separate saves. Tour checkpoints from before Encore can spend medals from previous perfect clears.

The lighting pass projects window panes, warm furnace spill, moving club lights and underwater caustics onto the paper. The Normal deck also samples a shared 48 KB live height map for contact shading. The Midnight Express floor projects the player's reflected view ray into the train's window plane, tracking its movement every frame. Low keeps simpler floor materials and stationary landmarks.

Five ElevenLabs generation prompts supplied source recordings for three edited ambience loops and three action cues. Each bed lasts 18 seconds and ducks under dialogue. The motor latch, upgrade rebuild and shockwave have their own cues. Decoded asset peaks stayed at or below −10.1 dBFS. The boundary step for each loop stayed below its 99th percentile adjacent-sample step. These file checks leave listening quality and final mixed peak open. Generation records live in [sources.json](../assets/audio/encore/sources.json).

The Normal and Low package runs perform the first sweeps, then accelerate the rest of each clear with overhead batches. The ninth-room replay purchases all four motors, fires a shockwave and checks a repeat during cooldown. The separate player-height test uses automated aiming, walking, capacity limits and transfers for all nine clears. Neither test measures human completion time. No other GPU was sampled.

Installed local revision 52768e4c4ff4ff71232e2f81456be93d2c35eade, SHA-256 71085EBFFAA934009B0AE5AF5733F8A694250B20D60E99EBDF7452B5F68D7163. The candidate, native test copy and installed executable matched. Previous builds and manifests remain under evidence/pre-encore-20261212-014415-7e7f94, evidence/pre-contact-lighting-20261212-014752-b7f415 and evidence/pre-sleeve-20261212-015159-f44f4b.

- [Focused suite](../evidence/focused-20261212-015353-db8757/summary.json) passed all 27 cases, including 44 Encore checks.
- [Package verification](../evidence/verify-20261212-015349-4b7db7/verification.json) passed startup from a clean checkout.
- [Native room results](../evidence/tour-native-20261212-015422-2e2ca3/summary.json) cover nine rooms in both presets on an RTX 5070 Ti. Worst room p95 frame intervals were 8.034 ms at 1080p Normal and 6.838 ms at 720p Low. Worst room p95 viewport GPU samples were 2.968 and 2.331 ms respectively. Windows stayed out of the foreground with Dummy audio.
- Reproduce with PowerShell 7 using `./scripts/verify.ps1` followed by `./scripts/verify-drift-native.ps1 -Tour -Native -TimeoutSeconds 155 -Package <candidate-exe>`. The latter opens two muted windows in sequence.

The previous executable remains in evidence/pre-coin-hud-20261212-015533-1d8cb4. The shared HUD uses a wider teal tab and a coin in the original cash plate. The UI harness checks 0 through 100 inclusive. Compare normal/clean-8.png and low/clean-8.png in the native results above. An earlier build showed a 102 ms Neon Arena p99. The same binary measured 7.5 ms on repeat. The source of that isolated hitch remains unknown.

### Self-assessment

90/100 overall. Architecture 10, props 9, materials 9, lighting 9, animation 9, confetti 9, UI 9, mix 8, progression 9, performance 9. This carries forward the existing architecture review. The independent review rated lighting 8.5 before the last contact pass and gave the UI and machines 9. My lighting score reflects the final overhead and edge shading checks. The sound score remains provisional until a listening pass.

## Reactive lighting, turbine motion and sound · 12 December 2026

Local build a3475ca0c23b6546ea1ebba4a0a00018fe968f94. SHA-256 27013FF886F4EDF5CF2644D993FF4A8664FCBE31BFED9C13B8EE88AE7C8560D0. The installed file, staged candidate and tested copy matched. The previous executable and manifest are in evidence/pre-sweep-lighting-20261212-020307-00a869.

Normal adds two soft light shafts, local foil glints, a pool at the collection point and a single warm sweep on a perfect clear. Low omits the shafts and projected effects. Both presets use the new spiral paths, turbine inertia, load reaction and nine locally synthesized musical cues. The [sound notes](../assets/audio/sweep/PROVENANCE.md) record generation and tuning.

- [28 focused cases](../evidence/focused-20261212-020007-8fb14e/summary.json) passed. The 256-piece flight probe measured p95 distance from the live intake on the last sampled frame at 3.5 cm, previously 13.1 cm. The animation update took 0.340 ms at p95, previously 0.289 ms.
- [Windows package](../evidence/verify-20261212-020003-3e76bc/verification.json) and [native runs](../evidence/tour-native-20261212-020034-e6f89e/summary.json) passed. Worst room p95 intervals were 8.505 ms Normal and 8.966 ms Low on this RTX 5070 Ti. The measured sweeps precede reel capture. No smaller GPU was tested.
- [12-second preview](../evidence/tour-native-20261212-020034-e6f89e/sweep-reel.mp4) uses half-speed sampled poses with staged transitions to the perfect clear. Shader time runs during capture. The soundtrack is a separate scripted Godot master-bus recording of the same three room themes, timed to the edit, with a 7 dB video gain and short fades. The raw capture peaked at −11.9 dBFS with no lost frames. Listening review remains open.
- The next target is 95/100, with a repeatable mixed audio pass and fresh independent motion review. The current 90/100 remains provisional. A faster performance score needs quiet repeats on comparable hardware. The slower Low sample overlaps the separate mixer probe.

## Midnight Express · 12 December 2026

Local Windows build b9f0dfaddb299e6036187ecd7ec04b739e297a57. SHA-256 F7DC58BAF39FFB1F7E0F7DABF925AC820E94A4A2B405A85CB375262092C074DA. Fallback under evidence/pre-express-20261212-020941-fcbcd9.

The previous 15 fps edit advanced the train on real time between synchronous PNG writes. Two extra snapshots doubled the train and reflection displacement. Live baseline source at the installed gameplay revision showed six smooth Normal wraps and a stationary Low train. The new recording drives landmark motion in 1/60 second increments. Both graphics presets animate the carriages in live play. Normal tracks window reflections using the moving carriage coordinate. Low retains its simple floor.

Run `pwsh -File scripts/verify-drift-native.ps1 -Train -Native -Package <exe> -TimeoutSeconds 190` for two muted passthrough windows. Sampling uses the station with a stationary and a laterally moving camera at a 120 fps cap. PNG writes are outside the measured frame samples. The separate fixed-step recording uses the playtest HUD and partially cleared room. The interactive launcher uses the normal desktop controls.

[Source baseline](../evidence/train-native-20261212-020606-625474/summary.json) · [Windows timing receipts](../evidence/train-native-20261212-020809-fdcd7d/summary.json) · [60 fps recording](../evidence/train-native-20261212-020809-fdcd7d/Midnight-Express-60fps.mp4). The new export crossed 13 live wraps in 8.015–8.509 ms with no stationary train frames. The worst single interval elsewhere was 24.888 ms. Across the first 179 consecutive stationary-camera pairs in the encoded clip, horizontal correlation measured 3 px steps for the train and 2–3 px for its reflection. These samples do not cover all GPUs or full-room vacuum load.
