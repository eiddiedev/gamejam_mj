"""Render the two blind-test dash takes from the opening's cloth foley."""

import array
import math
from pathlib import Path
import random
import shutil
import subprocess
import sys
import tempfile
import wave


ROOT = Path(__file__).resolve().parents[2]
FOLEY = ROOT / "design/cinematics/opening_sound"
RATE = 44100


def cloth_excerpt(stem, start, duration, frames):
    with tempfile.TemporaryDirectory() as tmp:
        wav = Path(tmp) / "cloth.wav"
        if shutil.which("afconvert"):
            command = ["afconvert", "-f", "WAVE", "-d", "LEI16", "-c", "1", FOLEY / stem, wav]
        else:
            command = ["ffmpeg", "-loglevel", "error", "-i", FOLEY / stem, "-ac", "1", "-c:a", "pcm_s16le", wav]
        subprocess.run(command, check=True)
        with wave.open(str(wav), "rb") as source:
            rate = source.getframerate()
            source.setpos(round(start * rate))
            cloth = array.array("h", source.readframes(round(duration * rate) + 2))
    if sys.byteorder != "little":
        cloth.byteswap()
    samples = []
    for i in range(frames):
        pos = i * duration * rate / frames
        index = int(pos)
        samples.append(cloth[index] + (cloth[index + 1] - cloth[index]) * (pos - index))
    return samples


def sweep(samples, start_hz, end_hz, q):
    """Broad band of air that darkens as the motion passes the listener."""
    x1 = x2 = y1 = y2 = 0.
    filtered = []
    for i, x in enumerate(samples):
        phase = i / (len(samples) - 1)
        hz = start_hz + (end_hz - start_hz) * phase * phase * (3. - 2. * phase)
        omega = math.tau * hz / RATE
        alpha = math.sin(omega) / (2. * q)
        y = (alpha * (x - x2) + 2. * math.cos(omega) * y1 - (1. - alpha) * y2) / (1. + alpha)
        x2, x1, y2, y1 = x1, x, y1, y
        filtered.append(y)
    return filtered


def rms(samples):
    return math.sqrt(sum(x * x for x in samples) / len(samples))


def render(name, stem, start, span, seconds, high_hz, low_hz, seed):
    frames = round(RATE * seconds)
    cloth = sweep(cloth_excerpt(stem, start, span, frames), 2150, 1100, .7)
    rng = random.Random(seed)
    wind = [rng.uniform(-1., 1.) for _ in range(frames)]
    wind = sweep(sweep(wind, high_hz, low_hz, .86), high_hz, low_hz, .65)
    cloth_gain, air_gain = .34 / rms(cloth), .82 / rms(wind)
    peak_at = .28
    samples = []
    for i in range(frames):
        phase = i / (frames - 1)
        ramp = phase / peak_at if phase < peak_at else (1. - phase) / (1. - peak_at)
        envelope = math.sin(.5 * math.pi * ramp) ** 2
        samples.append(envelope * (cloth[i] * cloth_gain + wind[i] * air_gain))
    gain = min(.14 / rms(samples), .68 / max(map(abs, samples)))
    pcm = array.array("h", (round(x * gain * 32767) for x in samples))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(ROOT / "audio" / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, frames, "NONE", "not compressed"))
        out.writeframes(pcm.tobytes())


if __name__ == "__main__":
    render("dash", "21_watchmen_cloak_in_wind.flac", 20.79, .176, .152, 2050, 820, 451)
    render("dash_alt", "05b_sleeve_at_the_post.flac", 15.65, .143, .130, 3000, 1150, 733)
