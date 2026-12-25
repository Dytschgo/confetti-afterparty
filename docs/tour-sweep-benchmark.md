# Grand Tour sweep benchmark

Run with Python 3.11+ on Windows from the project root against a matching standalone export. Close competing GPU jobs for timing. The benchmark uses an isolated executable copy, an external Godot probe, a private desktop and Dummy audio. The runner exits on a change in cursor clipping or the game taking focus. Do not move the mouse into another application that captures it during the test.

```powershell
python scripts/benchmark-tour.py $exe
python scripts/benchmark-tour.py $exe --low
python scripts/benchmark-tour.py $exe --shots
```

Each run prints its evidence folder. Keep the probe checksum, receipt, engine log and results together. The log identifies the actual GPU. Screenshots run separately because their readbacks disrupt timings. A run that reaches the timeout is incomplete. The stage starts with the key already claimed. After 36 warmup frames each room gets 300 uncapped rendered frames. One simulated 60 Hz tick per frame drives a fixed camera path on top of the stack, with held vacuum taps for 258 ticks followed by 42 release ticks. Stages 6–9 use the late-game build and secondary ability. These are controlled samples of gameplay and renderer work. They exclude normal player navigation, manual input feel, cold loading, audible output and presentation pacing. Stacks are tracked as per-column ID ranges. The renderer expands exposed layers and samples the collected IDs for up to 256 flight visuals.

## 12 December 2026 local Windows results

Build e127db0, RTX 5070 Ti, Godot 4.6.3 Compatibility. Baseline b9c79a6. All times below are milliseconds. N1 and N2 are separate Normal 1080p passes. GPU uses the viewport timestamp in N2. Low uses 720p. Pulse is the 95th percentile of the whole simulated game tick on suction frames, including UI and view uploads. Each room started with 45,072 of 48,000 field cells occupied. All four runs matched counts, coverage and crests and finished with no active flights.

| Room | Above 1.64 m (cells) | Collected | Baseline p95 | N1 p95 | N2 p95 | N2 GPU p95 | N2 pulse p95 | Low p95 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Sunrise Ballroom | 2,146 | 44,844 | 15.04 | 9.86 | 17.26 | 1.59 | 7.55 | 4.55 |
| Winter Garden | 3,808 | 128,652 | 10.21 | 5.93 | 17.00 | 1.29 | 3.76 | 3.90 |
| Ocean Terminal | 6,071 | 351,444 | 15.05 | 5.07 | 17.57 | 1.63 | 5.41 | 7.30 |
| Neon Arena | 8,557 | 745,500 | 11.87 | 5.50 | 17.36 | 1.41 | 7.05 | 5.00 |
| Orbital Pavilion | 17,400 | 1,043,700 | 12.26 | 19.85 | 15.60 | 1.55 | 5.55 | 5.48 |
| Aurora Grand Finale | 25,289 | 12,307,680 | 16.86 | 17.42 | 17.57 | 1.44 | 14.38 | 13.49 |
| Ember Foundry | 27,426 | 23,321,359 | 17.32 | 18.59 | 18.22 | 1.21 | 15.49 | 12.14 |
| Tidal Observatory | 27,570 | 10,444,896 | 10.80 | 17.99 | 17.28 | 1.24 | 9.76 | 13.85 |
| Midnight Express | 29,894 | 15,434,496 | 19.98 | 20.14 | 18.23 | 2.29 | 15.63 | 17.19 |

The 16.67 ms 60 FPS frame budget is exceeded in the late rooms. Variation across matched runs is too large to infer a frame-time improvement. Profile brush work and chunk rebuilds separately before adding more lights. Repeat on an RTX 5070 and an RTX 3060 before setting Steam hardware requirements. No cross-GPU extrapolation.

## Midnight Express motion

Use the matching package for the checkout. These three commands run serially. The last command is an intentional failure test.

```powershell
python scripts/benchmark-tour.py $exe --train
python scripts/benchmark-tour.py $exe --train --low
python scripts/benchmark-tour.py $exe --train --inject-drift
if ($LASTEXITCODE -ne 7) { throw 'The planted reflection error did not trip the expected check' }
```

The first two run at a 60 FPS cap on a private Windows desktop. Each pose has 30 warmup frames and 9.3 seconds of observation. Standing, lateral camera motion and moving vacuum sweeps must each travel at least three carriage pitches and cross at least three wraps. The motion probe compares position deltas with elapsed simulation time, checks the two bound Normal floor materials, and rejects a lost or repeated paper count. Low has no reflection materials. The negative control offsets a Normal reflection and requires both exit code 7 and the specific engine log message. It intentionally produces only a partial trace.

Under evidence/train-*, keep the receipt, probe hash, engine log, train.json summary and trace.json frames together. The optional --shots captures each final pose outside its sample. A frame's input_tick is the scheduled 60 Hz sweep tick, or -1 for no pulse. Inspect ms with wrap, pulse_ms and drift before attributing a hitch to a moving object. Finite positive movement with zero reflection drift proves transform continuity, while frame timing also depends on rendering and scheduling. Private desktop samples do not establish active monitor presentation. Use the default fixed-input sweep to compare actual removals, since the real-time train camera and suction follow wall-clock time.

### Frame phases

Add `--uncapped` to either train command for a separate pass with the FPS cap removed. Both use VSync off. Keep matching resolution, camera poses and export hash. Each train receipt records the FPS cap and two-second machine CPU samples on either side of the test. Reject speed comparisons if any quiet-host requirement in tour-climb.md is missed. The runner fails if a pose reaches 20,000 frames before its observation period ends.

Trace entries partition the time between frame_post_draw samples. The probe and scripted input take probe_ms and sim_ms. The interval until process_frame is wait_process_ms and can include engine physics, presentation, scheduling and frame limiting. The interval from process_frame to frame_pre_draw is update_ms. The remainder to frame_post_draw is submit_ms. The five fields must sum to the wall interval within 0.002 ms. The separate render_cpu_ms and gpu_ms counters can overlap these phases and report late. Never sum them into the interval. Use wrap and input_tick to distinguish train crossings from vacuum pulses.

## Decomposing 100M sweeps

Run this separately from rendering, on an imported project. Each invocation needs an unused directory.

```powershell
$save = Join-Path $PWD "evidence/pulse-$([guid]::NewGuid())"
& "$env:LOCALAPPDATA/ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe" --headless --audio-driver Dummy --quit-after 1800 --script res://verify/focused/pulse_profile.gd -- "--save-dir=$save"
```

The 300-frame diagnostic pins packet data and pickup totals. At 80b474e, evidence/express-100m/pulse-final.log recorded the following SHA-256 values.

- Aurora Grand Finale removed 12,307,680. Digest `d81b55e769e26490fd9fe540cdfffa4b285ba429881c1b0442780834798459a0`.
- Midnight Express removed 15,434,496. Digest `4f24ffde68424468999778214bf82e0a7f27dda31be623e7597d3df2507b018e`.

Packet rebuilding was the largest measured CPU phase in both. Three loop variations failed to improve both traces and were discarded. Diagnostic overhead is included. Dummy submissions cannot estimate GPU upload cost. Before accepting a future optimization, compare both digests, multiple serial timings and the exported nine-room sweep.

### Directed Aurora surge

At c26a766 the reticle takes priority and charged pulses widen the active brush by 0.65 m. This changes which columns are exposed in the 300-frame replay. Both serial and parallel packet builders produced `e0cd9ecb22a5aaf7d195e91ac65113fe39b454be86fed4bd9ec4ce7eb21cd86d`, 7,207 submissions and 39,710,464 bytes for Aurora. This adds 2,070,400 submitted bytes to the earlier trace. The removal totals and Midnight Express digest above remain unchanged. Use the new Aurora signature for future performance comparisons.

### Directed Piston

The Night piston now aims at the reticle before trying a nearby scrap. The first target is checked separately from the packet hash. At 300 ticks the serial and parallel builders matched at `3427fa2ea8b7b8830d2d176f5f0dbbbf9c9b6c703e341f10890f47a2cc9e7eeb`, 7,047 submissions and 53,522,240 bytes for Midnight Express. Both still collect 15,434,496. The directed Aurora signature above is unchanged.
