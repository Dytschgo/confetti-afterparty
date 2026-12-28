# Rooftop Circuit race audio

The eleven mono effects in `assets/audio/circuit` come from ten original recordings generated with Codex Sound. The race plays these local recordings through Godot's World bus. It works offline.

| File | Recorded sound and edit |
| --- | --- |
| block.wav | Mid-rev intake growl, trimmed and crossfaded into a 4.18 s loop |
| headers.wav | Sustained high-revving V10 exhaust, 4.26 s loop shared with the five rivals |
| scrub.wav | Rubber sliding on asphalt, 1.80 s loop from the sustained squeal |
| shift.wav | Single gearbox engagement, trimmed to 148 ms |
| overrun.wav | Short cluster of exhaust pops with the lead-in removed |
| grid.wav and green.wav | Short lower and longer higher edits of one start-light pulse |
| road.wav | Air rushing past the helmet, crossfaded into a 4.23 s loop |
| valve.wav | Compressed air release on boost with a short, tapered tail |
| chassis.wav | Suspension thump and clack for takeoff, landings, contact and wall scrapes |
| latch.wav | Mechanical snap when the driver picks up a can |

FFmpeg trimmed and levelled the takes and converted them to 32 kHz mono PCM. Keep all eleven imports lossless and enable forward looping on the intake, exhaust, road and tyre recordings. The first three loops used 100 ms crossfades and the road used 150 ms. The prize kart outside the race keeps its original sound.

The [race mixer](../game/scale/activities/neon/kart_audio.gd) fades from intake to exhaust as the driver builds revs. The V10 recording already captures high revs. It plays near its recorded pitch around 13,000 rpm and reaches 1.09× at redline. The original mix reached 1.67×. The five rivals use quieter, panned copies with a small pitch shift as they approach and recede. The arcade keeps the victory sound after the race ends.

The [audio test](../verify/focused/kart_audio.gd) drives the race through a shift, throttle lift, braking, a pass, boost, a mute, a finish and a retry. It also triggers contact, a jump, landing and a pickup. It asserts that every active sound belongs to the Circuit folder, compares the imported PCM and sample rate against the source WAVs, and checks the pitch and level limits.

To check gameplay and record the World bus, run these commands from the project root in PowerShell 7.

```powershell
./scripts/verify-focused.ps1 -Case kart-audio,works-neon,collection-activities
. ./scripts/common.ps1
& (Get-GameTool) --headless --script res://verify/focused/kart_audio.gd -- --demo
```

The optional demo overwrites `evidence/circuit-drive.wav`. Pass `--demo-name=another-take` after `--demo` to save a separate WAV under `evidence`. The recording follows the lights, acceleration, lift, braking and boost in the actual simulation, then triggers the results fade. Its length varies slightly with audio driver timing. It isolates the World bus so that the hall music and narration stay out of the clip.
