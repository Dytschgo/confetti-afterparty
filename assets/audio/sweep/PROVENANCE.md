# Sweep score

Nine original stereo one-shots, synthesized locally for the Grand Tour. No recordings, sampled loops or external audio services enter this bank. The room beds remain separately credited in ../room_music/PROVENANCE.md. Rebuild with `python assets/audio/sweep/tools/build.py` using NumPy, SciPy and SoundFile. Encoded Ogg serial numbers can vary. Decoded assets peak between −11.62 and −10.89 dBFS.

The four flow thresholds play a rising minor figure over a felt, glass or brass attack. The charged chime takes priority over flow and the perfect-clear arpeggio over both. The alternating room beds use B-flat and G roots for the accents, selected after examining the pitch distribution of the local tracks. A rapid duck and slower recovery make space for speech. The three one-shot players have separate gains and pause drops tails without replay.

Run `godot --headless --audio-driver Dummy --script res://verify/sweep_sound.gd` for the silent scheduling and import checks. Music balance and action timing still need a listening pass.
