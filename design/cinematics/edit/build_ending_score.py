"""Arrange the opening's four instrumental stems for the walk and the voiced ending."""
from pathlib import Path

import numpy as np
import soundfile as sf

CINEMATICS = Path(__file__).resolve().parents[1]
OUT = CINEMATICS.parents[1] / "assets/cinematics/ending"
STEMS = CINEMATICS / "opening_sound"


def build():
    tracks = []
    for instrument in ("bowed_low", "alto", "plucked", "high_bow"):
        path, = STEMS.glob(f"*_score_{instrument}.flac")
        samples, rate = sf.read(path, dtype="float32")
        assert rate == 48000 and samples.shape[1] == 2
        tracks.append(samples)
    bass, alto, strings, high = tracks

    # Wrap a quiet phrase across its pickup. This bed can follow a walk of any length.
    rate = 48000
    walk = (.79 * bass + .52 * alto + .60 * strings)[5*rate:21*rate].copy()
    overlap = rate
    t = np.linspace(0, np.pi / 2, overlap)[:, None]
    walk[-overlap:] = walk[-overlap:] * np.cos(t)**2 + walk[:overlap] * np.sin(t)**2
    sf.write(OUT / "homeward_walk.ogg", walk[overlap:], rate, subtype="VORBIS")

    # Align the opening ensemble's last cadence with the end of the fourth reading.
    pages = [sf.info(OUT / f"{i}.ogg").duration + .55 + 1.05 for i in range(1, 5)]
    length = round(sum(pages) * rate)
    end = round(63.3 * rate)
    section = slice(end - length, end)
    seconds = np.arange(length) / rate
    swell = np.interp(seconds, [0, pages[0], sum(pages[:2]), sum(pages[:3]), sum(pages) - 2, sum(pages)],
                      [.65, .95, 1.30, 1.55, 1.20, 0.])[:, None]
    music = (.78 * bass[section] + 1.32 * alto[section] + 1.70 * strings[section]
             + 2.05 * high[section]) * swell
    # Give each line room in the middle of the stereo field as the strings rise.
    mid = music.mean(axis=1, keepdims=True)
    music = .84 * mid + (music - mid)
    sf.write(OUT / "homeward_ending.ogg", music, rate, subtype="VORBIS")


if __name__ == "__main__":
    build()
