# C07 private media clock

Run with Python 3.11+ from the project root. This helper launches no game. The optional encode step requires ffmpeg and ffprobe on PATH. Nothing plays back.

```powershell
python -B scripts/whole-game/test_campaign_media.py -v
$folder = 'evidence/c07-example/normal/journey'
python -B scripts/whole-game/campaign-media.py $folder --clock-only
python -B scripts/whole-game/campaign-media.py $folder --sha256 $digest
python -B scripts/whole-game/campaign-media.py $folder --sha256 $digest --encode
```

Use a private C07 route folder with the new observer, host and scripts. Set $digest to the expected SHA-256 from a separately verified package. The clock-only option works on older recordings with capture.json and observer.json and cannot establish provenance. It reports signed drift and raw and corrected clock offsets at the last observed draw of each six-second bin, plus the peak absolute residual over all draws in that bin. Missing bins have no observations. Clock-only output is diagnostic even if limits fail.

The caller archives the exact launched capture.gd, observer.gd and each actor.gd beside the raw files. Use runpy.run_path on campaign-media.py. Call validate(target, route, preset) instead of run-extra.validate before writing receipt.json. Include its returned fields in the original receipt and run audit(target, digest) after writing it. Validation writes markers.json and timeline.json once. Audit reproduces both from the raw files and checks the scripts against the receipt. Preserve the original receipt and package digest separately. Local checksums detect mismatches and are not signatures. Run campaign-audit.py separately for gameplay and earnings.

## Timing and interpretation

- Physics ticks, chapter events and screenshots share the observer epoch. The shot timestamp precedes image readback. A chapter timestamp records intent and may precede the first frame showing the change. first_frame_at_or_after in timeline.json gives the corresponding zero-based source JPEG or null if the recording already stopped sampling.
- Every sample position counts stereo frames. Raw capture.json keeps all actual drained Master counts. Dummy may deliver several identical counts in a row. markers.json stores title, physics tick, observer-relative microseconds and the corresponding interpolated Master position. Chapter and frame times scale once by total stereo duration divided by observed wall duration. This does not resample or stretch the PCM. Reject any discarded PCM, missing frame, invalid dimensions, non-monotone data, absolute total drift above the larger of 200 ms or 0.5% of duration, or a corrected offset above 250 ms on any frame. Inspect raw offsets before making audio claims. Structural tests establish no listening result.
- The optional MP4 uses variable frame times on a 1 ms grid. Hold the first frame back to zero and repeat the last frame for the final millisecond if necessary. Equal-millisecond chapters share a metadata entry. The complete event list remains in chapters.json. Verify muxed video timestamps exactly and both stream durations to 50 ms before keeping the output.
- The ratio for each complete 60-tick interval is one simulated second divided by elapsed observer seconds. Pacing eligibility requires fixed simulation, at least one complete interval, an overall speed within 2%, and every full interval within 10%. A slow capture remains available as visual evidence with pacing_eligible false. Neither assisted pacing nor variable-rate capture measures player completion time or GPU performance. Synthetic tests use stub image headers and inspect the edit plan without invoking any media program.

## Visual coverage

Schema 2 adds a coverage block to timeline.json. Its times use the observer wall clock in microseconds, before mapping onto the Master stream and before MP4 millisecond rounding. The audit verifies archived schema 1 receipts against their original fields and calculates new coverage counts separately without rewriting them.

- Each chapter runs from its intent timestamp up to but excluding the next intent. The final chapter includes the endpoint. A JPEG at a boundary belongs to the later chapter. Identical timestamps leave earlier labels without their own samples, even if both labels are grouped in the movie. Each row lists the sample count, zero-based first_in_chapter or null, and next_draw_delay_us to the first sampled JPEG at or after the intent. That next draw may belong to a later chapter. The delay is null if no subsequent sample exists. A draw does not prove that the requested action was visible.
- Delays and image holds strictly above 250 ms are flagged. The first JPEG is held from zero until the second JPEG, so a shorter unsampled opening and shorter first interval can together produce a flagged hold. The final JPEG is held to observer shutdown. A single JPEG covers both ends. The raw opening and closing gaps are also reported. A hold describes sampling, not a detected game stall or identical image content.
- Review warnings and coverage_complete=false preserve the capture, receipt and encoding path. Read long_holds, missing_chapters and delayed_chapters separately. A late sample can count as both missing and delayed. The independent pacing_eligible flag alone cannot establish visual coverage. A JPEG listed in capture.json but absent from disk still invalidates the receipt.
- After encoding, one ffprobe pass requests only integer video packet timestamps. A separate metadata pass checks exact chapter labels and boundaries plus both stream durations. The tests mock both responses without launching a media process.
