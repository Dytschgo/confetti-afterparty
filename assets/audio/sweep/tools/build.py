"""Original miniature instruments for the Grand Tour. Requires numpy, scipy, soundfile."""
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
RATE = 48000
# Second partial, inharmonic strike, decay, wind brightness and diffusion.
PALETTES = {
    "felt": (0.19, 4.08, 0.92, 2300, 0.09),
    "glass": (0.11, 3.01, 1.15, 4200, 0.16),
    "brass": (0.35, 2.45, 0.86, 3100, 0.13),
}
# Cues are pitched in Bb minor. The odd rooms shift to G minor on playback.
SCORES = {
    "flow": (0.33, [(0.018, 58, 1.0, 0.083, 0.0)]),
    "ready": (0.82, [(0.015, 65, 0.72, 0.14, -0.22), (0.11, 70, 0.85, 0.20, 0.21)]),
    "clear": (2.12, [(0.006, 46, 0.66, 0.42, 0.0), (0.05, 58, 0.84, 0.33, -0.2),
                     (0.15, 65, 0.67, 0.30, 0.22), (0.25, 68, 0.55, 0.31, -0.19),
                     (0.40, 70, 0.67, 0.44, 0.14), (0.41, 53, 0.29, 0.33, -0.08),
                     (0.71, 77, 0.23, 0.31, -0.26)]),
}


def render(cue, palette, rng):
    partial, bell, ring, air, space = PALETTES[palette]
    length, notes = SCORES[cue]
    clock = np.arange(round(RATE * length)) / RATE
    stereo = np.zeros((clock.size, 2))
    for start, key, gain, decay, pan in notes:
        t = np.maximum(0., clock - start)
        freq = 440 * 2 ** ((key - 69) / 12)
        phase = 2*np.pi * freq * (t + 0.00015*(1 - np.exp(-105*t)))
        # Pair a round tine with a shorter metallic strike and a soft key action.
        tine = np.sin(phase) + partial*np.sin(phase*2.002)*np.exp(-7*t)
        tine += 0.15*np.sin(phase*bell)*np.exp(-30*t)
        tine += 0.13*np.sin(phase*0.997)*np.sin(13*t)
        click = sosfilt(butter(2, [820, air], fs=RATE, btype="band", output="sos"),
                        rng.normal(size=t.size))
        strike = tine*np.exp(-t/(decay*ring)) + 0.62*click*np.exp(-95*t)
        stereo += np.outer(gain*strike*(1 - np.exp(-430*t)), np.sqrt([1-pan, 1+pan]))
    # A rising puff of paper ends on the accent. The channels have separate air.
    peak = notes[-1][0] if cue != "clear" else 0.40
    envelope = np.exp(-abs(clock-peak)/max(0.018, peak*0.43))
    wind = sosfilt(butter(2, [480, air], fs=RATE, btype="band", output="sos"),
                   rng.normal(size=stereo.shape), axis=0)
    stereo += wind * (0.19*envelope[:, None])
    dry = stereo.copy()
    for delay, amount in [(0.023, 1), (0.047, 0.75), (0.079, 0.52), (0.131, 0.22)]:
        k = round(delay*RATE)
        stereo[k:] += space*amount*dry[:-k, ::-1]
    stereo *= (np.minimum(1., clock/0.008) * np.minimum(1., clock[::-1]/(length*0.22)))[:, None]
    stereo *= 0.277/np.max(abs(stereo))
    path = ROOT / f"{palette}_{cue}.ogg"
    sf.write(path, stereo, RATE, subtype="VORBIS")
    decoded, rate = sf.read(path)
    assert rate == RATE and decoded.shape == stereo.shape
    assert np.max(abs(decoded)) < 0.32
    assert np.max(abs(decoded[[0, -1]])) < 0.004
    print(path.name, f"{20*np.log10(np.max(abs(decoded))):.2f} dBFS")


if __name__ == "__main__":
    for idx, palette in enumerate(PALETTES):
        for num, cue in enumerate(SCORES):
            render(cue, palette, np.random.default_rng(1200 + idx*10 + num))
