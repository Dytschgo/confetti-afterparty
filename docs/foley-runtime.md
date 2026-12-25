# Foley runtime

## First wave

The game preloads 19 committed procedural WAVs for 17 logical cues. The two extra WAVs are paper variants. `assets/audio/foley/manifest.json` records the source and loop preparation. The private review folder has a Godot import marker, a Git ignore rule for its contents and an explicit Windows export exclusion.

| Cue | Runtime event |
| --- | --- |
| `ui_focus` | Keyboard or pointer input moves focus to a different control in the interface. Automatic focus placement or restoration on a screen change is silent. |
| `ui_click` | Start, Resume, Settings, Photos, Low Graphics, opening Pause or an in-range shop action. Quit dispatches immediately before the existing shutdown. Sliders update continuously and stay silent. |
| `ui_back` | Back closes Settings, Photos, Shop, Pause or the ending, including their existing Escape and B shortcuts. |
| `ui_denied` | B away from a station, P before a room is cleared, E at an empty or busy cleanup station, or a blocked fan interaction. |
| `shop_vac_buy`, `shop_upgrade` | `Ledger.buy()` accepts the transaction and updates both cash and equipment. The vacuum confirmation keeps the existing story line and delay. The regular click and legacy reward tone are suppressed for both purchases. |
| `shop_denied` | A disabled card receives a pointer press or focused keyboard activation, or a purchase action fails the station or ledger check. A pointer press can move focus first. The activation emits only the denial and performs no transaction. |
| `vac_start`, `vac_idle` | The physics tick sees held left mouse with the vacuum equipped in play. These cues fire once per motor start even when the aim ray finds no floor. |
| `vac_loaded`, `vac_paper` | Only successful vacuum batches drive the envelope and rustles. The loaded layer uses pieces picked up in the last 250 ms with a 45 ms attack and a 200 ms full-scale release. Rustles rotate through three variants, scale with batch size, cap at one per 250 ms and vary pitch within ±7%. Hand pickup keeps its own paper sound. |
| `vac_stop` | Release, leaving play, changing rooms, unloading, starting the fan, photo capture or losing application focus ends the held motor. The wind-down fires once and both motor loops stop after a fade of up to 80 ms. If input is still held when cleaning can resume, the next eligible physics tick can start a fresh motor. |
| `door_locked`, `door_latch` | E at the locked lobby gate, and the pickup that crosses the gate's cleanup threshold, respectively. |
| `door_open`, `door_close` | An accepted crossing dispatches open as the room swap starts. Close follows at a fixed 750 ms, since the venue swaps immediately and has no moving door. A fresh crossing replaces the pending close, and leaving play cancels it. |
| `room_tone` | Entering play starts the current room's bed. A room change crossfades the two beds over 1.2 s. The two hotel rooms share an HVAC clip with different pitch and start offsets. On tour, Encore loads a dedicated [loop for each hall](rooms/new-sounds.md) on Ambience and leaves the hotel players out. Menus fade the bed down over 180 ms. |

The shared Volume setting scales the five mixer categories. One UI voice replaces its prior cue, and six world one-shot voices replace the oldest voice only when all six are busy. The motor, room beds and dialogue have dedicated players. Door and fan cues use source distance and room tone uses distance from the venue center. Dialogue ducks the added sustained layers with an 80 ms attack and a 350 ms recovery. The existing music crossfade, ducking and story VO player keep their timing. The unload payout sound still fires only for a positive amount returned when unloading completes.

Run `pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case audio` for the Dummy driver checks. The Foley case observes logical cue dispatch and player state. Its trial timings measure local time from injected source input to the dispatch signal. Audible sync, the captured master peak and listening approval of the procedural mix and private takes remain open.

## Second wave

The second wave adds nine original procedural WAVs totaling 225,036 bytes. [The manifest](../assets/audio/foley/manifest-wave-2.json) records filenames, durations, peak targets and source. `python assets/audio/foley/build_bank.py` checks the committed source WAVs silently. `--build` regenerates them from seeded synthesis. All nine use 24 kHz mono 16-bit PCM, with zero-valued endpoints and source peaks between −19 and −10 dBFS.

| Effect ID | Duration | Gameplay boundary |
| --- | --- | --- |
| `paper` | 155 / 175 / 195 ms | A successful hand pickup rotates the three paper textures with pitch variation within ±7%. |
| `full` | 235 ms | A pickup fills the bag. Further pickup attempts while full stay silent. |
| `unload` | 325 ms | The station accepts `Ledger.begin_unload()`. A slide leads to the coupling latch. |
| `money` | 290 ms | `Ledger.step_unload()` returns a positive payout after crediting cash and emptying the bag. A cancellation leaves the pending balance and emits no payout. |
| `fan` | 2,800 ms | The accepted fan switch plays one composite cue. The relay starts at 8 ms, the motor spools from 34 ms, air starts at 170 ms, and the rotor runs steady from 614 ms until its tail begins at 2,260 ms and ends at 2,760 ms. |

All five events use their existing call sites and share the six world players. The fan occupies one slot and can be replaced if all six are busy. Its distance gain ranges from 0.32 to 1.0 before the effect and Volume gains. Dialogue ducks the fan to 10% over 80 ms and releases over 350 ms. The motor and room layers retain 45% gain. See [silent mix probe](tour-mix.md). Leaving play or changing rooms fades it out within 80 ms. If a paused blast resumes, the gameplay continues without restarting the cue. The original fan uses the existing 2.8 s blast window and finishes before the cleaner's existing reaction. The older synchronized fan resource is retained for the legacy bank.

### Gameplay integration contract

| Ready effect ID | Pending call site |
| --- | --- |
| `relic_found` (300 ms) | Replace the generic `buy` effect in the branch that sets `ledger.relic = true`, beside the existing skate discovery message. Reopened saves and shop purchases should never enter this branch. |
| `photo_complete` (205 ms) | In `capture_photo_deferred`, dispatch after the after-photo file has been successfully renamed into place and the play camera has been restored. Skip before-photos, failed writes and older photos already present on disk. Keep the room-clear bonus independent of photo capture. |

The unload latch and payout cover the current station edges. A sustained unload loop, separate mechanical finish or cancel cue, high-bank dig and collapse cues, and a room-clear cue independent of the photo remain outside this bank. A future sustained unload layer needs an accepted start, successful commit, and explicit stop on cancellation, room exit and pause. The fan would need the current blast elapsed time on resume if audio should continue from the corresponding offset.

### Silent supplementary check

The existing `audio,fan` run imports assets headlessly and covers the first-wave events and gameplay fan transition. Run the supplementary check after that import with the same console executable. It checks all nine resource formats and peaks, hand variation, the full-bag edge, accepted dock and cancellation, exact-once payout, direct dispatch of the two unwired cues, and the fan's one-shot policy, attenuation, duck, fade and eviction.

```powershell
$godotFoley = Join-Path $env:LOCALAPPDATA 'ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe'
$foleyRun = New-Item -ItemType Directory -Path (Join-Path $PWD "evidence/foley-wave-two-$([guid]::NewGuid().ToString('N').Substring(0, 8))")
& $godotFoley --headless --audio-driver Dummy --path . --script res://verify/focused/foley_wave_two.gd -- "--save-dir=$($foleyRun.FullName)/save"
```

The [silent mix probe](tour-mix.md) measures source master peaks. Listening approval, audible timing and exported playback remain unverified.
