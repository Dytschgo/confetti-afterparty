# Night shift tutorial narration

Gemini 4 Neon drafted the tutorial for Confetti Afterparty. The recorded version uses a deep, older British nature-documentary delivery with quiet delight at the cleaner's predicament. ElevenLabs recorded one English take per cue using `eleven_v4` and the professional catalog voice David, Deep Documentary Narrator (`jvcMcno3QtjOzGtfpjoI`).

The recordings came from Creative Studio flow `ocKXXoZsgUky5iY58iMY`. The game plays them offline through the Voice bus. FFmpeg applied fixed gain and encoded mono 44.1 kHz MP3 at 128 kbps. Final files measured within 0.06 LUFS of one another at about −30.5 LUFS. Godot imports all clips with looping disabled.

| Clip | Trigger | Recording prompt | Generation | Gain |
| --- | --- | --- | --- | --- |
| `hand_pickup.mp3` | After Nick's opening line, while hand pickup is still new | [warm, quietly delighted] Here we observe the night-shift cleaner. Aim at a piece of confetti and hold left click. A promising start. | `anT6g857cTdgauXYPlvY` | −6.68 dB |
| `station_unload.mp3` | First full hand bag or station approach with paper before the first cash-in | [measured, amused] Press E at the cleanup station to turn that bag into cash. A rare reward in this habitat. | `eP0Xqccs4VmCDcTH9YaR` | −8.51 dB |
| `buy_vacuum.mp3` | First unload that reaches the $108 purchase price | [with growing delight] One hundred and eight dollars. A remarkable adaptation becomes possible. Press B at the station to buy the Lobby Vac. | `nM2zaMwIe6Y8RDk3n08s` | −10.16 dB |
| `vacuum_sweep.mp3` | On returning to play after buying the Lobby Vac, before Nick's reaction | [warm, dry amusement] The Lobby Vac in its natural habitat. Hold left click and sweep wide. Oh, splendid. It may even help. | `SFF9gS6Lffxc3N4PP7pR` | −8.28 dB |
| `dance_aside.mp3` | After Nick's first reaction to The After Hours | [quiet delight, dry humour] Behold, The After Hours. A truly magnificent mess. For those of us who needn't clean it. | `DkDwX2uba44Gq3OPK2CH` | −6.22 dB |

Run `pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case audio` to refresh imports and verify the dialogue assets and scheduling. In play, Tab skips the active narrator cue. The volume slider controls both voices.

## Grand Tour introductions

Same David voice, English Eleven v4, one take per venue. Mono loudness normalized to −29 LUFS, −3 dBTP ceiling. Narrator and cleaner gains are independent under master volume.

- tour_0.mp3 · 7tRp0bbxagGN9qWMWXu3 · [quiet delight, dry humour] The Sunrise Ballroom. One million pieces. Our cleaner, alas, has only one pair of hands.
- tour_1.mp3 · 1NAACoRoZcMbvAJeFRTy · [quiet delight, dry humour] In the Winter Garden, the confetti is evergreen. His patience is deciduous.
- tour_2.mp3 · jdJaOUxUtcXqcIN5fnxl · [quiet delight, dry humour] Ocean Terminal. The last ship is waiting. Sadly, he's loading it.
- tour_3.mp3 · EyUVBkRS0I3lLKEn5a9p · [quiet delight, dry humour] The Neon Arena. A capacity crowd has left him a little something.
- tour_4.mp3 · QT8rabhOew3MiMoRwFY2 · [quiet delight, dry humour] The Orbital Pavilion. Even here, he cannot escape the night shift.
- tour_5.mp3 · mQeza53krsokU6CDRz7j · [quiet delight, dry humour] The Aurora Grand Finale. He seems to think that means he can go home.
- tour_6.mp3 · 8bctJp9YZsfx56nVVjrC · [quiet delight, dry humour] The Ember Foundry. Watch closely as his last shred of patience evaporates.
- tour_7.mp3 · FFgTad3i2dKvsaU8eZDL · [quiet delight, dry humour] The Tidal Observatory. The tide goes out. The overtime rolls in.
- tour_8.mp3 · e1C3ynrQJrqIw61BEzGC · [quiet delight, dry humour] Midnight Express. A hundred million pieces. And there goes his train.

## Ocean welcome pickup · 25 December 2026

David (`jvcMcno3QtjOzGtfpjoI`), English Eleven v4, Creative Studio flow `0529kyuJFHVNgBLwUr9B`. The line above replaces the earlier welcome because the liner is waiting at the quay. Two takes, one kept. The other generation was `N6inHjlfHMKt022fMNWx`. The two-pass FFmpeg settings from the current voice-bank script target −20 LUFS and −2.5 dBTP, matching the previous shipped Ocean clip at −20 LUFS. The original introduction notes describe an earlier, quieter master. Final mono 44.1 kHz 128 kbps MP3 measured −20.5 LUFS and −3.7 dBTP.

## Neon Arena first encore · 25 December 2026

David (`jvcMcno3QtjOzGtfpjoI`), English Eleven v4, Creative Studio flow `S2iTTGyKaZLVCFmQMkWX`. The reply follows [Nick’s protest](../night_shift/PROVENANCE.md#neon-arena-first-encore--25-december-2026) after the usual two-second answer gap. Of two takes, the second gave “bonus” the more amused delivery.

| File | Prompt | Selected generation | Other take | Final LUFS / dBTP |
|---|---|---|---|---|
| `encore_bonus.mp3` · 5.12 s | [quiet delight, dry humour] The crowd wants an encore. Sweep up their confetti and you get a bonus. | 4RghW0EsV3nKizZrC4Fz | MaUi9cexCnKLEg0nCrlZ | −20.38 / −2.93 |

The voice-bank script applied two-pass FFmpeg normalization targeting −20 LUFS and −2.5 dBTP. Mono 44.1 kHz MP3, 128 kbps, looping disabled.
