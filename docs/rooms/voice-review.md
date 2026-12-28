# A quieter night shift · 25 December 2026

The same 52½ minutes of scripted room activity triggered **114 lines before and 50 after**. Each welcome and its answer count separately. Optional remarks now wait 65–90 seconds after speech ends. A room event gets first chance for nine seconds before random chatter can resume. The shuffle and recent-line exclusions still choose the remarks.

A welcome can have one answer after at least two seconds. Necessary Lobby instructions may speak sooner than optional chatter. After two close lines, even a tutorial waits for eight seconds of silence. Placement, boost, key, game and clear events that miss their turn still give their rewards. Their comments expire. The existing Works arrival and scripted victory exchange remain. The boss entrance and wings still belong to the music, as set by the existing voice switches.

## What changed in each place

Each column reads from before to after. A run means lines separated by less than eight seconds of silence. No two voices overlapped in the new passes.

| Place | Seconds | Spoken lines | Lines per minute | Longest run |
|---|---:|---:|---:|---:|
| Lobby | 180 | 10 → 7 | 3.33 → 2.33 | 3 → 2 |
| After Hours | 180 | 9 → 3 | 3.00 → 1.00 | 4 → 1 |
| Sunrise Ballroom | 270 | 9 → 3 | 2.00 → 0.67 | 2 → 1 |
| Winter Garden | 270 | 7 → 4 | 1.56 → 0.89 | 2 → 2 |
| Ocean Terminal | 270 | 11 → 4 | 2.44 → 0.89 | 2 → 2 |
| Neon Arena | 270 | 11 → 4 | 2.44 → 0.89 | 2 → 2 |
| Ember Foundry | 270 | 11 → 4 | 2.44 → 0.89 | 2 → 2 |
| Orbital Pavilion | 270 | 11 → 5 | 2.44 → 1.11 | 2 → 2 |
| Tidal Observatory | 270 | 11 → 4 | 2.44 → 0.89 | 2 → 2 |
| Midnight Express | 270 | 11 → 4 | 2.44 → 0.89 | 2 → 2 |
| Aurora Grand Finale | 270 | 8 → 4 | 1.78 → 0.89 | 2 → 2 |
| Confetti Works | 180 | 1 → 1 | 0.33 → 0.33 | 1 → 1 |
| Proprietor | 180 | 4 → 3 | 1.33 → 1.00 | 2 → 2 |

[Every line with its start and end](voice-timeline.csv) · [Repeatable test](../../verify/focused/voice_pace.gd)

I ran the actual voice directors and MP3 players on a scripted clock in 0.1-second steps. End times use each imported clip’s length. The baseline was taken on 5683d450. The hotel sequence includes the starter bag, first sale and vacuum, then the skate, remote and fan in the club. In the other halls I staged collection every two seconds, a boost, key and upgrade, three placements or prize wins where available, and the last sweep. Winter and Neon now have an extra event opportunity. The Works and fight use the actual story and combat callouts. These timings come from scripted events. Actual play will vary with the route and random choices. I also tested the two optional lines during a free turn and inside the quiet period.

## Listen to the new lines

- [Ocean Terminal · David](../../assets/audio/narrator/tour_2.mp3) says “Ocean Terminal. The last ship is waiting. Sadly, he's loading it.” This replaces the first-visit welcome and matches the liner at the quay. Voice peaked at −4.2 dBFS over the hoist and paper.
- [Winter Garden · Nick](../../assets/audio/night_shift/garden_bloom.mp3) says “Leave the petals. Just for a minute.” About 0.6 s after the tree blooms, the delivery softens almost to a whisper. Voice peaked at −4.9 dBFS over the water and bloom at −11.8.
- **Neon Arena in this recording session.** Nick’s original “I just did that bit” stayed silent during the measured run because the quiet interval was still active. In a separate eligible turn his voice peaked at −5.3 dBFS while the cannon effects peaked at −12.6. The game has since retired that take.

The two optional lines in this run used the cleaner subtitle lane and gain. Ocean used the narrator controls. Both ducked the mix. The three finished lines used **412 characters** including direction tags across six takes on Eleven v4. The exact voice IDs, takes and levels are in the [narrator notes](../../assets/audio/narrator/PROVENANCE.md) and [cleaner notes](../../assets/audio/night_shift/PROVENANCE.md).

**Neon Arena today.** The first cannon shot queues [Nick’s protest](../../assets/audio/night_shift/encore_protest.mp3) with a 0.6 s delay. If another line is playing, he waits for eight seconds of silence. [David explains the bonus](../../assets/audio/narrator/encore_bonus.mp3) at least two seconds after Nick finishes. Each speaker has a separate caption and gain. The exchange plays once per campaign.

## Effects heard again

I recorded the Master, World, Music, Voice and Ambience buses with the headless Dummy driver in six live scene passes. For Winter and Neon I advanced the silence clock before the event to hear the eligible line. I heard no overlap. The figures below are World peaks during each window, including any coincident effects.

- **Glass sun.** The first two glass chimes went from −29.4 and −29.0 to −22.7 and −22.8 dBFS behind Nick. The third stayed at −18.2. I could hear both chimes under the words. The first two are still deliberately small.
- **Foundry pours.** A [ten-second hot glass loop](../../assets/audio/forge/glass_flow.wav) from OpenAI Sound replaces the repeated water glug. I lowered the pitch four semitones and crossfaded the seam. Both pours now hiss, swell and crackle, with peaks of −7.5 and −8.3. The second runs slightly slower. Both use the same take.
- **First Works lock.** Taps under the arrival line went from −23.7 to −17.8 dBFS. The ending window reached −7.7. The taps and latch get 6 dB back only during speech. They are still softer than the later locks. The delayed latch remains in place.

## Checks

All 35 distinct cases passed. There were 2,996 numbered checks plus the standalone voice checks. They include old saves, goals, tutorial order, connected speech and gallery travel, the new 25-check pacing case, all twelve watch-list cases and all five whole-game parts. The whole-game parts passed 847 checks. Godot reported resources still active at shutdown on some accelerated runs. The pacing test now allows the last audio buffer to drain. Gallery voice, goals and the last whole-game segment also passed on the real clock without those warnings.

The Lobby still speaks more often during the tutorial. The Works has only one spoken arrival, and the two lines of the victory cutscene remain close together. I left those story choices in place. The Winter Garden remark remains optional.
