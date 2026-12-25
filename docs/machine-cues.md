# Motor and ability sounds

Each paid motor has a short musical confirmation. Eleven notes climb the E major pentatonic scale from E4 to E6. The first three reuse a small spring and steel stamp. Later purchases add a second rotor, a bell, and details tied to the fitted machine. The Void purchase folds down through the low end before a second high reply. Long sweeps and Shockwaves use their own existing layers.

Overdrive opens with a cylinder stroke, then rises. Magnet converges from two opposing pitches and releases falling glass notes. Four versions of each follow the tier active when the player presses C or X. A rejected or repeated press during a cooldown produces no new cue.

## Source

Run `python -B scripts/audio/machine_bank.py` with NumPy and SciPy to rebuild the 19 mono 32 kHz, 16-bit WAVs under `assets/audio/machine`. All waveforms and seeded noise are synthesized locally. No samples, voices, online services or runtime synthesis are required. Keep the committed import options with compression, normalization, trimming and looping off.

## Mix and verification

A dedicated UI voice holds the most recent paid motor note through focus changes. Overdrive and Magnet have independent World voices so adjacent presses can sound together. Speech reduces their levels to 24% and the existing speech envelope controls release. Muting discards the current cues. Pausing stops both World voices.

Use `machine-bank`, `hotel-machine`, `connected-effects` and `connected-mix` for dispatch and stream checks. In the private Windows capture, compare the first two rapid purchases, Motor IV through XI, and combined Overdrive and Magnet with Q and speech. Check the mix in context before judging loudness, note separation or listening fatigue.
