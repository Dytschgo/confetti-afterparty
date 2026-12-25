# Night shift audio

Original game dialogue drafted with Gemini 4 Neon and recorded in English with ElevenLabs `eleven_v4` using the catalog voice Nick – Deep, Warm & Confident. The fan transient was generated with `eleven_text_to_sound_v2`. Godot plays these local MP3 files offline.

| Clip | Dialogue |
| --- | --- |
| `start.mp3` | One room, they said. Sure. |
| `dance.mp3` | What happened in here? |
| `vacuum.mp3` | Small vacuum. Big hotel. Great. |
| `skate.mp3` | A disco skate. Of course. |
| `remote.mp3` | Fan remote. Better work. |
| `fan.mp3` | There we go. Finally some help. |
| `ending.mp3` | Floor's clean. Nobody touch anything. |
| `bark_shoes.mp3` | It's in my shoes. |
| `bark_foil.mp3` | Who buys this much foil? |
| `bark_more.mp3` | Still finding more. |
| `bark_invoice.mp3` | Not on my invoice. |
| `bark_glitter.mp3` | Yeah, sure, leave the glitter. |
| `bark_moving.mp3` | Just keep moving. |
| `bark_confetti_tip.mp3` | They tip in confetti now. Cute. |
| `bark_cheap_gin.mp3` | Smells like cheap gin and bad decisions. |
| `bark_champagne.mp3` | Champagne budget. Zero common sense. |
| `bark_touch_up.mp3` | Management called this a light touch-up. |
| `bark_overtime.mp3` | Overtime doesn't cover whatever this sticky stuff is. |
| `bark_sparkle.mp3` | I'm billing them by the sparkle. |

The six clips from `bark_confetti_tip.mp3` through `bark_sparkle.mp3` are additional Neon lines recorded in ElevenLabs Creative Studio flow `GouMNeZnTDH1LtqTngyH`, with one take per line. They use voice ID `i7oCeRHIZbW2A6cmVWY9` and the direction `[dry, low, restrained, irritated, deadpan]`.

The fan layer is an electrical switch clack followed by a short mechanical whoosh and a paper rustle. The game mixes the original quiet procedural motor under it.

## Room reactions · 25 December 2026

Nick (`i7oCeRHIZbW2A6cmVWY9`), English Eleven v4, Creative Studio flow `0529kyuJFHVNgBLwUr9B`. Two takes per line. FFmpeg used the current voice-bank script’s two-pass settings targeting −20.5 LUFS and −2.5 dBTP. The peak limit keeps the soft consonants and breaths below clipping. Both are mono 44.1 kHz 128 kbps MP3.

| File | Prompt | Selected generation | Other take | Final LUFS / dBTP |
|---|---|---|---|---|
| `garden_bloom.mp3` | [softly, moved, almost to himself] Leave the petals. Just for a minute. | aWvHL23hVLATEeo7zwEP | Ieyx8SVWfuYrsmMEqb94 | −21.9 / −2.6 |
| `arena_encore.mp3` | [low, weary, deadpan] I just did that bit. | X4lHsWvuDRnAoYbByIOh | ZslHNaKoVTOeMcTS7Nt3 | −23.1 / −3.0 |

## Neon Arena first encore · 25 December 2026

Nick (`i7oCeRHIZbW2A6cmVWY9`), English Eleven v4, Creative Studio flow `S2iTTGyKaZLVCFmQMkWX`. The first cannon shot now queues this protest in place of `arena_encore.mp3`. David [answers](../narrator/PROVENANCE.md#neon-arena-first-encore--25-december-2026) once Nick has finished. Of two takes, the first put the sharper stress on “hell”.

| File | Prompt | Selected generation | Other take | Final LUFS / dBTP |
|---|---|---|---|---|
| `encore_protest.mp3` · 2.72 s | [low, indignant, snapping] What the hell? I just cleaned that! | eNkTjUC9E8j1TA1VAy6Y | FXjVMteF6NdOKApW8S4G | −21.11 / −4.56 |

The voice-bank script applied two-pass FFmpeg normalization targeting −20.5 LUFS and −2.5 dBTP. Mono 44.1 kHz MP3, 128 kbps, looping disabled.
