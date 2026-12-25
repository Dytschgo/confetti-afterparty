# Hall sound review · 24 December

[Listen to the hall recordings](new-sounds.md)

I recorded 9 minutes 25 seconds across the 20 selected passes in Godot 4.6.3. The scene recorder ran the real rooms with a fresh save each time. It staged events early, sometimes during the welcome line, to hear what survives under speech. I listened to the events in the mix and checked individual buses. In these passes I heard no two voices talking together. The per-frame log also found no simultaneous Voice players above −50 dB. No dialogue or dialogue timing changed.

**How to read the levels.** Numbers are peak dBFS on World during the named moment unless a different bus is given. A window can include another effect, especially during a lock or a boss attack. RMS is the loudest 400 ms unless marked otherwise. These are measurements of the captured sound, not player volume settings. The five files for each pass were Master, World, Music, Voice and Ambience.

**Timing limit.** I checked cue starts against scene events and animation clocks. Dummy mixed in 4,096-sample steps, about 93 ms at 44.1 kHz. Even a second Works pass with a 10 ms output latency request had the same spacing. A cannon and its drum sometimes landed in adjacent blocks. The scene timings below can show a missed beat, but they cannot certify every audible hit within 60 ms of a displayed frame. I did not test speakers or capture video.

## What I heard

| Room and moment | Verdict | Listening notes and measurements |
|---|---|---|
| Lobby desk and cart | Fixed | The desk gives a light ping at −15.5. The cart answers in smaller, higher bronze at −15.4 after 622 ms. Both have space to ring. The old pair sounded like plucked notes. |
| Lobby banner | Fixed | The lights step up at about −18. A short tear opens into a soft paper flutter at −9.6, RMS −38.2. It replaces a pickup blip and leaves the tune clear. |
| After Hours fan | Good | The relay catches and the whirr builds at −24.0 against Music −25.6. It dies away before “Finally, some help.” |
| After Hours runway and closing show | Fixed | Fourteen quick notes at −15.7, RMS −25.7 against Voice −21.7 RMS. The closing flourish came down from −7.7 to −13.4. It still sounds like a game reward, but no longer jumps out over the room. |
| After Hours lights | Fixed | The fan now takes its phase from the playing record. Across 36 sampled pulses the light clock and record differed by 10–11 ms. On entry I had seen a 117 ms discrepancy. |
| Sunrise entrance | Good, limited sample | Spacious keys at −24.0 on Music outside speech, Voice −2.6. The intake at −16.8 released almost immediately. This was an entrance reference only. |
| Winter thaw and springs | Fixed | A little glass glint and shallow water replace the motor-like wake. Thaw at −23.6 and the nearby spring at −15.9. The small splashes keep their shape. Neither loop had an audible gap over two joins. |
| Winter press | Good | Three ratchets at −16.0, −13.2 and −16.8, dispatched 0–15 ms after the pumps. The plunger follows at 0.20–0.24 s on the downstroke. The bottle finish reads clearly. |
| Winter falls and bloom | Fixed | The falls come up at −21.6 under speech and −14.7 close up, down from −4.1. The bloom at −11.4, RMS −23.7, still sounds a little more like wind than petals. |
| Ocean ropeway and gifts | Still weak at a distance | The ropeway is faint at the entrance, −36.7 under speech and −24.4 around the bale landing. The first gift has a hoist and paper at −17.5 then lands at −11.5. The second grab is −14.9, the third rush −17.6. The quieter crane helps, though the first two lifts still sound similar. |
| Ocean departure | Fixed | Low, reedy air with an echo that trails off across the water. The cargo signal is −23.6 under Voice −5.6. The first sailing call is −20.6, the long horn −14.0, RMS −24.7 against Music −33.2 RMS. The receding calls fall to −19.3 and −31.1. Both takes sit near 89 Hz and may lose weight on small speakers. |
| Neon encore and cannons | Fixed at the cue clock | The audience swells at −18.4 against Voice −3.0, with no distinct words. Toms count in. Skipping 115 ms of air puts the pop on the launch. Volleys reached −18.0 during speech and −11.9 in a gap, with Music kick −8.2. An earlier correction switched beats between shots, missing by as much as 228 ms under load. After keeping each pair on the same beat, the first 12 volley starts were within 6–20 ms of the music clock in the final take. The timing correction follows the record for the cannons and flying paper. Landing and tip deadlines use the original game clock. |
| Neon prizes | Fixed | The kart sweeps by at −10.4, multiball knocks at −10.2 and the spotlight boost comes in at −13.8. The knocks change pitch, though their rhythm is still predictable. |
| Foundry seals | Good | Three clear mechanical steps at −10.0, −12.1 and −6.5. Hollow metal first, then a brighter plate, then the key and steam. |
| Foundry pours | Fixed | First lift, flow and stop at −13.7, −17.7 under speech and −14.0. Second at −14.7, −7.7 and −9.6. The hoist and flow are quieter and the second pour changes pitch. The bubbling still sounds a little watery for molten glass. |
| Foundry glass sun | Still weak under speech | The heavy plate gave way to small glass clinks at −29.4, −29.0 and −18.2, 21–23 ms after the prize flags changed. The first two disappear easily under back-to-back commentary. |
| Orbital clock and falling paper | Fixed | Four tolls at −14.1, RMS −27.1 against welcome Voice −16.2 RMS. Mid-show clock −8.5. Intermittent paper at −8.6, RMS −35.9, replaces a metal clack every 1.15 s. The gaps give the music room. |
| Aurora, both sky falls | Fixed | Two openings at −23.7 and −20.1. A rising chime and paper rain peak at −10.2 in both falls over Music −20.3. The shutter click is gone. The second repeats much of the first pattern. |
| Tidal, both tides and gate | Still weak in the game | The old four-second motor sound repeats, Ambience reaches 0.0 on both passes and Master touches −1.8. The shutter peaks at −9.3. In a temporary first-tide audition the breaker washed in and drew back at −12.4 on Ambience against Music −20.4. Master peaked at −11.8 in that passage and the gate at −20.3 on World. |
| Tidal clam | Good | The lid rattles a little at −15.5 and −11.4 across the two runs. It starts 11 ms after interaction. The pearl chimes at −9.0 about 0.68 s into the opening. |
| Express arrival | Fixed | Four bronze strikes about 0.62 s apart at −19.5 and a breathy steam whistle at −19.4, previously around −30 and −28.2 under narration. Brake and door pulses at −17.3. The whistle still sounds across the platform and the line stays clear. |
| Confetti Works locks | Good after the first line | Each lock starts higher, at 1.00×, 1.12×, 1.26× and 1.50×. The three-tap groups peaked at −23.7 under welcome speech, then −2.5, −2.7 and −2.7. The closing windows reached −8.9, −6.2, −3.5 and −2.3 including the other mechanism sounds. The latch followed tap three by 123, 121, 122 and 114 ms at the player. The first lock is easy to miss if reached immediately. |
| Proprietor claw | Improved, still tight | The warning alone went from 0.0 peak and −21.2 RMS over 250 ms to −1.6 and −25.1. A short tearing hiss cuts through, but the score is dense. The cue started 10 ms after the attack signal. One Master sample touched −1.8 during the warning. |
| Proprietor slam and ring | Fixed | Slam −0.1, ring −3.3 on World and −3.5 on Master. The low rolling thump follows the slam by 456 ms. Both cues started within 11 ms of their animation signals. |
| Proprietor under fire | Improved, still tight | The gun and its tails now drop another 7 dB around the claw, slam and ring. The claw window peaked at −1.3 with shots. I could pick out the rip and the rolling thump more easily. Master samples touching −1.8 fell from nine to six across two held-fire takes. One World sample still reached full scale near the slam. I heard no sustained breakup. |
| Proprietor dry click and ending | Good | A single dry latch after two rounds at −3.1. Master touched −1.8 for one sample there, four samples over the full regular fight pass. Paper at −13.7, seal at −10.2. The two closing lines peak at −5.4 and −4.4 on Voice, one at a time. The music gives way to the Lobby. |

## Original handoff for Tidal

The Tidal owner has since connected these two clips. I used temporary substitutions in the original listening process. The original boat loop is loud enough to mask the room, so the level cap matters as much as the new file.

1. In [tidal_show.gd](../../game/scale/deliveries/tidal_show.gd), set `WAKE` to `preload("res://assets/audio/tidal/swell.wav")`. Immediately after `_loop = _speaker(&"Ambience")` set `_loop.max_db = -5.0`. Keep the separate `SURGE` attack, existing loop bounds, travel, 0.75 gain and speech duck.
2. In [crossing.gd](../../game/scale/maps/tidal/crossing.gd), set `GATE_SOUND` to `preload("res://assets/audio/tidal/sluice.wav")`. Keep the 0.7 gain at the start of gate movement. The second knock is about 1.36 s in, just before the 1.4 s stop. The clam has its own lid and pearl sounds.

## Voice pickup

The original Ocean welcome contradicted the liner in port. The follow-up recording for `tour_2.mp3` now says “Ocean Terminal. The last ship is waiting. Sadly, he's loading it.” The scores below describe the earlier mix.

## Scores out of 10

| Place | Music and room sound | Effects and voices |
|---|---|---|
| Lobby | 8.5 · The quiet room leaves a natural gap for the answer. | 8.5 · The two bells differ in size and the banner sounds like paper. |
| After Hours | 8.5 · The record carries the light pulse through the fan start. | 8 · Clear fan and line, slightly mechanical runway run. |
| Sunrise | 8 · Sparse keys suit the entrance. | 8 · Clear welcome, limited intake sample. Both scores are provisional. |
| Winter Garden | 8.5 · The springs and falls sound like different distances and volumes of water. | 8 · Good pump weight, bloom still windy. |
| Ocean Terminal | 8 · The long echo gives the quay depth, the ropeway fades too soon. | 7.5 · Strong departure, wrong welcome line. |
| Neon Arena | 8.5 · The crowd and countdown feed into a strong beat. | 8 · Good cannon attack and varied prizes, timing suffers when the mixer falls behind. |
| Foundry | 7.5 · Distinct lifts but a watery repeating pour. | 8 · Three convincing seals, glass can disappear under speech. |
| Orbital | 8 · Space between the tolls lets the track through. | 8 · Clear clock pattern, lighter paper still repeats. |
| Tidal Observatory | 6 · The current boat loop hits full scale. | 7 · The clam works, the shutter sounds too small. I would give both columns 8 in the audition. |
| Midnight Express | 8 · Convincing distance between the brakes and platform signals. | 8 · A proper whistle and bronze clapper, slightly distant under speech. |
| Aurora | 8.5 · Rain and chimes sit lightly above the music. | 8 · Both falls read clearly but share a pattern. |
| Confetti Works | 8 · The score leaves space for each lock after the welcome. | 8 · Clear pitch steps and delayed catches, quiet first tap. |
| Proprietor | 8 · Strong transition home, dense attack passage. | 8 · Readable ring, click and ending. Claw still competes under fire. |

## Verification and repeat listening

I regenerated the room preloads and checked the format, length, import sidecar and listening link for every new WAV. The shared changes are the generated [room preload list](../../ui/room_assets.gd), the [recorder exclusion](../../scripts/check_cases.py), the opt-in [Works recording path](../../game/factory/valley/valley_audio.gd) and a [fixture correction](../../verify/focused/foley.gd). Directly clearing the Lobby test floor left two $27 find tips unclaimed. Restoring the find flags after staging the last scrap keeps the exact $150 room-bonus assertion. All 90 foley checks passed.

The branch includes the local overnight/one-game commit d36a4fc0. All 39 distinct cases passed. There were 2,972 numbered checks across 38 cases plus the Express profile. The four required cases (old saves, goals, deliveries and live deliveries) accounted for 617 checks, and all 12 watch-list cases accounted for 296. The other cases covered room shows, sound, finds, mechanisms, prizes, sailing, Works and combat. Orbital strikes passed 141 checks but Godot warned of ObjectDB instances remaining on exit. I did not isolate that warning.

The [room recorder](../../verify/focused/room_mix.gd) uses the headless Dummy driver and writes five WAVs plus an event log outside the project. Give it two new absolute paths for each pass. Rooms run from 0 through 12, with 11 for the Works and 12 for the Proprietor. Use the room numbers in the [room guide](README.md). Add `--part=1` for the second load, Neon prizes, Ocean departure or the held-fire fight. Only add `--audition-tide` in room 9 to compare the proposed recordings with the current game.

```powershell
$take = Join-Path $env:TEMP ("confetti-mix-" + [guid]::NewGuid())
& "$env:LOCALAPPDATA/ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe" --headless --audio-driver Dummy --path . --script res://verify/focused/room_mix.gd -- --collection-06 "--save-dir=$take-save" "--out=$take" --room=5
```

The recorder samples up to 41 seconds of a delivery and stops after the selected sequence. A sound at the end of a recording can continue in play. The final Neon example covers the opening 12 volleys. I did not listen through both complete encores or every line variation.
