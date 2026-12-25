# Silent mix and speech check

The source probe drives the game sound, music, cleaner and narrator controllers on the real Godot mixer with the Dummy audio backend. It refuses a windowed display, an audible driver or an existing destination. It does not open a save. Captured waveforms stay in the ignored evidence folder.

From an imported checkout on PowerShell 7, with Python, NumPy and FFmpeg available, run the following.

```powershell
. ./scripts/common.ps1
$folder = Join-Path $ProjectRoot "evidence/tour-mix-$(Get-Date -Format yyyyMMdd-HHmmss)"
$null = Run-GameProcess -Exe (Get-GameTool) -ArgsList @('--headless','--audio-driver','Dummy','--path',$ProjectRoot,'--script','res://verify/tour_mix.gd','--',$folder) -Log "$folder.log" -TimeoutSeconds 35
python verify/tour_mix.py $folder --require-balance
if ($LASTEXITCODE) { throw 'Mix check failed' }
```

The 17-second sequence at full volume combines a UI click, Lobby Vac purchase, loaded vacuum, paper rustle, tutorial narration, motor stop, door and music transition, cleaner reaction, stage fan and cash cue. The fan deliberately starts during the quiet dance-floor reaction to stress the mix. This overlap is synthetic. Normal progression usually separates those events.

The probe captures Master and its five child buses, saving stereo float pairs and a capture receipt. The companion checks sample clipping, FFmpeg 4× reconstructed peak, the sum of the child buses, dispatched cues and the music and motor gains before and during speech. It compares active voice RMS with all other sound combined in the same 50 ms windows, keeping windows within 20 dB of the strongest speech block per line. The strict gate requires at least 3 dB margin. It also decodes the source loops for both music tracks, room tone and both vacuum layers and rejects any end-to-start sample jump exceeding the 99th percentile of internal adjacent changes.

A full-volume Godot 4.6.3 check at 44.1 kHz recorded 753,664 stereo frames per bus with zero drops. The original fan overlap measured −5.982 dB. Reducing fan gain to 10% during dialogue brought the cleaner to +6.351 dB while the narrator sustained +5.022 dB over the vacuum. Music and loaded motor gains fell 13.979 and 6.936 dB respectively. The master reached −9.719 dBFS at both sampling rates, with zero clipped samples. All five loop steps passed. The old mix failed the strict margin check, and a temporary copy with a 1.05 amplitude sample tripped the peak and reconstruction checks.

The script exercises source controllers and sample joins. These readings do not establish loudspeaker intelligibility, subjective timbre, perceptual continuity, hardware latency, scene-event synchronization or exported playback. The scorecard's listening pass remains distinct.
