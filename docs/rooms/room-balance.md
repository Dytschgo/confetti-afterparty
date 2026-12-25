# Room sound after the second listening pass

[Play the individual effects and loops](new-sounds.md)

The music is about 7 to 9 dB louder between lines. Speech still lowers it to 30% of its playing level, up from 20%. No voice file, gain, trigger or subtitle changed.

## Listening levels

Each pair reads **before → after**. The full track column is the integrated loudness of each complete Ogg with its in-game gain at the default 75% volume, calculated without speech, fades, stage drums or the ballroom filter. The other two columns measure the first 12 seconds of the actual Music and Ambience buses, including arrival dialogue, fades and any room effects on those buses. The two hotel captures had no arrival speech. The Works mill plays on World.

| Room | Full track, LUFS | Music, dBFS RMS | Ambience, dBFS RMS |
| --- | ---: | ---: | ---: |
| Lobby | −33.8 → −25.0 | −34.9 → −26.1 | −56.7 → −47.6 |
| After Hours | −33.7 → −24.9 | −35.4 → −26.6 | −56.7 → −47.5 |
| Sunrise | −31.7 → −25.0 | −40.1 → −33.0 | −58.9 → −47.3 |
| Winter | −32.6 → −25.0 | −44.2 → −35.4 | −60.4 → −53.5 |
| Ocean | −32.6 → −25.0 | −39.0 → −31.1 | −59.5 → −49.2 |
| Neon | −33.0 → −25.0 | −39.9 → −31.2 | −59.6 → −49.3 |
| Orbital | −32.0 → −25.0 | −40.0 → −32.6 | −59.5 → −47.7 |
| Aurora | −31.6 → −25.0 | −41.6 → −34.2 | −59.9 → −48.6 |
| Foundry | −32.6 → −25.0 | −42.7 → −34.7 | −53.9 → −51.5 |
| Tidal | −31.5 → −25.0 | −38.6 → −31.5 | −47.2 → −46.6 |
| Express | −31.5 → −25.0 | −45.4 → −38.2 | −44.1 → −49.3 |
| Works | −32.6 → −25.0 | −37.8 → −30.0 | −56.7 → −47.6 |

The opening varies with the length of each introduction. Sunrise did measure −40.1 dBFS at entry. Its full recording measured −12.1 LUFS before applying the player gain, about 2 dB louder than the Lobby recording. An extra 5 dB throughout Sunrise would have made the open ballroom too loud. The music now stays audible behind the velvet and the new rail, with enough lift for the glass and organ to join when the portraits light up.

Express already had a separate bell and whistle. The station loop now leaves the rhythmic movement to the actual train. The four strikes remain distinct through the rising whistle. Orbital uses an iron recoil under the bell, and Aurora leaves space between the two broad ice sweeps. In the Works, the new first bolt and the louder workshop taps initially reached the limiter. After trimming the stacked hits, one pass peaked at −2.6 dBFS. A later pass with the brass slide reached the −1.8 dBFS limiter briefly on a later lock. The first workshop stayed below −4 dBFS.

## Listening verdicts

These are listening judgments out of ten on the passages captured here. The first number covers music and ambience, the second covers effects and voices.

| Room | Music | Effects | What stood out |
| --- | ---: | ---: | --- |
| Lobby | 8 | 8 | The piano fills the lobby. The hotel air is still fairly anonymous. The quiet opening sample had no dialogue, so the earlier effects score stands. |
| After Hours | 8 | 8 | The beat carries easily, though the room shares the hotel air. This pass covered the bed, so the prior effects score stands. |
| Sunrise | 9 | 9 | The rising glass is clear above the keyboard. The organ gives the end weight without covering the last chime. |
| Winter | 8 | 8 | The spray reads as a distant fall. The long introduction keeps both it and the music low. The earlier pump and press score stands. |
| Ocean | 9 | 8 | Pier water and distant gulls fit the moving rhythm. The sorter and dock cues were unchanged, so the prior effects score stands. |
| Neon | 9 | 9 | The quiet stands open into a much larger cheer. The drums and cannon stay distinct. |
| Orbital | 9 | 9 | The low machine and small tick sit well below the bronze strikes. The iron catch makes each downbeat clear. |
| Aurora | 9 | 9 | Wind, brittle cracks and the wider falling sound are easy to separate. |
| Foundry | 9 | 8 | The furnace comes through the gaps in the beat. The earlier pour score stands because this pass covered the introduction. |
| Tidal | 8 | 8 | The deeper tank is quiet and leaves space for the moving current. The whale warning against the full tide still merits a separate check. |
| Express | 8 | 9 | The music dips for a long stretch under the opening voices. The arrival bell, whistle and wheel rhythm remain distinct. |
| Works | 8 | 9 | A clear snap leads into the low lock. The nearby mill has character, though the background away from it still shares the hotel air. |

## Sound choices in the room scripts

- [Sunrise rail](../../game/scale/sunrise_show.gd) at line 152 and [pipe and glass levels](../../game/scale/sunrise_score.gd) at 152 and 167.
- [Aurora](../../game/scale/deliveries/aurora_show.gd) at 10–11 and 153–156. [Orbital](../../game/scale/deliveries/orbital_show.gd) at 10–11 and 468–469.
- [Works](../../game/factory/valley/valley_audio.gd) at 84, 215, 310–315 and 321–325. No lock input or timing changes.
- [Tour ambience](../../game/scale/encore.gd) at 4–7, 13 and 48, [tour setup](../../game/scale/tour_audio_director.gd) at 45 and 77, [hotel tone](../../game/sounds.gd) at 128, 145, 355 and 573, and [music](../../game/room_music.gd) at 42–44 and 140.

## How to repeat the listening pass

Use [room_mix.gd](../../verify/focused/room_mix.gd) with its documented silent Dummy driver, a new save and output folder per run, and `--beds` for rooms 0 through 11. It records Master, World, Music, Voice and Ambience. The selected scenes continue into the portrait sequence, stage drums, clock strike, sky fall, train or workshop locks. Compare the same number of audio samples from the start of each capture. The Dummy driver can run behind the scene clock on a loaded machine. These captures measure levels and audible separation, not frame timing.

In 200 ms windows where Voice exceeded −31.5 dBFS RMS, speech led the music by 17.5 to 24.9 dB after the change, down from 27.8 to 34.7 dB. No overlap was logged. The introductions in Winter and Express still leave the bed especially low until the last words. All eight new ambient loops were checked across their joins.
