"""Render the valley's field score and footsteps from the recordings in audio/valley/CREDITS.txt."""
import argparse
from functools import lru_cache
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

OUT = Path(__file__).resolve().parents[2] / "audio" / "valley"
RATE = 32000
BEAT = 60 / 80
BARS = 16

# The harp names middle C as C4. The flute and cello libraries call it C3.
BANKS = {
    "harp": ("Strings/Harp/KSHarp_{}_mf.wav", {45:"A2", 48:"C3", 52:"E3", 62:"D4", 65:"F4"}),
    "flute": ("Woodwinds/Flute/susNV/LDFlute_susNV_{}_v1_1.wav", {69:"A3", 72:"C4", 76:"E4"}),
    "cello": ("Strings/Cello Section/susvib/susvib_{}_v1_1.wav", {36:"C1", 47:"B1", 50:"D2", 60:"C3", 64:"E3"}),
    "short": ("Strings/Cello Section/spic/spic_{}_v1_RR{}.wav", {50:"D2", 57:"A2", 60:"C3"}),
}
STEPS = {
    "grass": ("footsteps/grass/{}.ogg", ["0","3","5"], 5800),
    "earth": ("footsteps/gravel/{}.ogg", ["0","2","4"], 2700),
    "sand": ("Fantozzi-footsteps/flac/Fantozzi-Sand{}.flac", ["L1","R1","L2"], 5500),
    "stone": ("Fantozzi-footsteps/flac/Fantozzi-Stone{}.flac", ["L1","R1","R2"], 7600),
    "wood": ("kdd/wood{}.ogg", ["01","02","03"], 6000),
    "water": ("footsteps/water/{}.ogg", ["0","2","4"], 7800),
    "snow": ("qubodup-snow_steps_dry/snow_step_dry-{}.flac", ["01","02","03"], 6600),
}


@lru_cache(None)
def recording(path):
    audio, source_rate = sf.read(path, always_2d=True)
    divisor = np.gcd(RATE, source_rate)
    return resample_poly(audio, RATE // divisor, source_rate // divisor, axis=0)


def write_steps(source):
    for surface, (pattern, numbers, cutoff) in STEPS.items():
        for take, number in enumerate(numbers, start=1):
            audio = recording(source / pattern.format(number)).mean(axis=1)
            audio = sosfilt(butter(2, [45, cutoff], fs=RATE, btype="bandpass", output="sos"), audio)
            # Keep the sole roll and material tail; remove recording-room silence before contact.
            active = np.flatnonzero(abs(audio) > abs(audio).max() * .018)
            audio = audio[max(0, active[0] - 160):active[-1] + 640].copy()
            audio[:64] *= np.linspace(0, 1, 64)
            audio[-320:] *= np.linspace(1, 0, 320)
            rms = np.sqrt(np.mean(audio ** 2))
            audio *= min(.56 / abs(audio).max(), .066 / rms)
            sf.write(OUT / f"{surface}_{take}.wav", audio, RATE)


def instrument(source, name, pitch, beats, take):
    if name == "drum":
        path = f"VSCO 1 Percussion/drums/bass/bdrum2_pp_{take}.wav"
        ratio = 1.
    else:
        pattern, keys = BANKS[name]
        root = min(keys, key=lambda key: abs(key - pitch))
        path = pattern.format(keys[root], take)
        ratio = 2 ** ((pitch - root) / 12)
    audio = recording(source / path)
    tail = {"harp":.74, "flute":.16, "cello":.23, "short":.18, "drum":.32}[name]
    length = min(int(len(audio) / ratio), round((beats * BEAT + tail) * RATE))
    positions = np.arange(length) * ratio
    wave = np.column_stack([np.interp(positions, np.arange(len(audio)), ch) for ch in audio.T])
    # Retain the real pick, breath and bow attack and let the sampled room decay.
    release = min(round(tail * RATE), length)
    wave[-release:] *= np.cos(np.linspace(0, np.pi / 2, release))[:, None] ** 2
    peak = np.max(np.abs(audio))
    return wave / peak


def score(source, night):
    rng = np.random.default_rng(728 if night else 412)
    frames = round(BARS * 4 * BEAT * RATE)
    mix = np.zeros((frames, 2))
    take = 0

    def note(at, name, pitch, duration, level, pan=0):
        nonlocal take
        wave = instrument(source, name, pitch, duration, 1 + take % 2)
        if name in ("short", "drum"):
            take += 1
        # Players breathe around the beat. Keep the beginnings of bars locked across both parts.
        delay = rng.uniform(-.016, .017) if at % 4 else 0
        start = round((at * BEAT + delay) * RATE) % frames
        wave *= rng.uniform(.94, 1.04) * level
        wave = wave * np.sqrt([1 - pan, 1 + pan])
        count = min(frames - start, len(wave))
        mix[start:start + count] += wave[:count]
        mix[:len(wave) - count] += wave[count:]

    harmony = [(50,57,64,65), (48,55,62,64), (46,53,60,62), (45,52,59,64),
               (50,57,62,65), (53,60,65,69), (48,55,62,67), (45,52,57,64)]
    melody = [[(0,69,1.4),(2,74,1.6)],[(.5,72,1.1),(2,67,1.5)],[(0,65,2.6)],[],
              [(0,74,2.1),(2.8,77,.72)],[(.5,76,.95),(2,72,1.6)],[(0,67,2.7)],[],
              [(0,65,1.45),(2,69,1.4)],[(.5,67,1.1),(2,64,1.5)],[(0,62,2.65)],[],
              [(0,74,2.4)],[(0,72,1.25),(1.8,69,1.4)],[(0,67,1.45),(2,64,1.1)],[(0,62,2.2)]]
    for bar in range(BARS):
        pos = bar * 4
        root, fifth, upper, top = harmony[bar % 8]
        if night:
            note(pos, "cello", root - 12, 3.7, .42, -.18)
            # Small groups of bowed eighth notes leave space for the weapon and the drum.
            for j, (offset, pitch) in enumerate([(0,root),(.5,fifth),(1.5,root),(2,upper),(3,fifth)]):
                note(pos + offset, "short", pitch, .44, .50 if j in (0,3) else .30, .16)
            for offset in ([0,1.5,3,3.5] if bar % 4 == 3 else [0,2]):
                note(pos + offset, "drum", 0, .8, .63 if offset == 0 else .36)
            if bar % 4 in (1, 2):
                note(pos + .5, "cello", top, 2.45, .28, -.32)
        else:
            note(pos, "cello", root, 3.5, .28, -.30)
            for offset, pitch in zip([0,1,1.75,2.85], [root,fifth,upper,top]):
                note(pos + offset, "harp", pitch, 1.6, .64, .25)
            for offset, pitch, duration in melody[bar]:
                note(pos + offset, "flute", pitch, duration, .35, -.08)
    return mix * min(.72 / abs(mix).max(), .115 / np.sqrt(np.mean(mix ** 2)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Extracted sample libraries")
    source = parser.parse_args().source
    write_steps(source)
    for night, name in [(False, "field_day"), (True, "field_night")]:
        sf.write(OUT / f"{name}.ogg", score(source, night), RATE, subtype="VORBIS")
