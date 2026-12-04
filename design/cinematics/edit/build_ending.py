"""Build the ending with the opening's letterpress type and a recorded English reading."""
import argparse
import json
from pathlib import Path

import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parents[3] / "assets/cinematics/ending"
CARDS = [
    ("At the northern stone, you set down your father's lantern. Eight watchfires burn behind you.",
     "你把父亲的提灯放在碑前。回头望去，八座烽火都亮着。"),
    ("The giant king's soul finds its way back to his bones. Beneath your palm, the stone beats once.",
     "巨王的魂回到了自己的骨血里。你把手贴在碑上，听见了一声心跳。"),
    ("At the pass, the king counts his people as they go by. He waits for the last, then follows.",
     "北隘的风雪里，巨王数着走过身边的族人。等最后一人走过，他才跟上去。"),
    ("At dawn you take the south road home. For the first time, you leave the lantern unlit.",
     "天亮了。你提着父亲的灯往南走，一路都没再点火。"),
]


def build_art():
    from PIL import Image
    from scipy.ndimage import distance_transform_edt
    from render_type import ink_card, noise

    placements = []
    for number, (english, chinese) in enumerate(CARDS, 1):
        layer, subtitle = ink_card([english.replace("'", "’")], [chinese], 74)
        layer.alpha_composite(subtitle)
        box = layer.getbbox()
        assert box[0] > 45 and box[2] < layer.width - 45
        plate = layer.crop(box)
        plate.save(OUT / f"{number}.webp", lossless=True)
        placements.append(box)

        # Thin strokes appear first, with the same three ink thresholds as the opening.
        w, h = plate.size
        grain = noise(np.random.default_rng(number), w // 16, h // 16, w, h)
        depth = distance_transform_edt(np.asarray(plate.getchannel("A")) > 60)
        start = np.clip(3.8 + grain * 1.15 + depth * .35, 1, 10)
        timings = np.stack([start, start + 1.8, start + 4.4], axis=-1)
        Image.fromarray(np.uint8(timings * (255 / 23))).save(OUT / f"{number}-timing.webp", lossless=True)

    (OUT / "placements.json").write_text(json.dumps(placements) + "\n")


def build_audio(model_path):
    import mlx.core as mx
    from mlx_audio.tts.utils import load_model

    # c1 is the approved opening take conditioned on Qwen3-TTS audition 02.
    lines = Path(__file__).resolve().parents[1] / "opening_sound/final/lines"
    reference = lines / "c1.wav"
    transcript = json.loads((lines / "timings.json").read_text())["clips"]["c1"]["text"]
    reference_audio, _ = sf.read(reference)
    reference_rms = np.sqrt(np.mean(reference_audio ** 2))
    model = load_model(model_path)
    for number, (english, _) in enumerate(CARDS, 1):
        mx.random.seed(2400 + number)
        reading, = model.generate(text=english, lang_code="english", ref_audio=str(reference),
                                  ref_text=transcript, max_tokens=360)
        rate = reading.sample_rate
        voice = np.array(reading.audio).flatten()
        voiced = np.flatnonzero(np.abs(voice) > .004)
        assert len(voiced) > rate / 2
        voice = voice[max(0, voiced[0] - rate // 12):voiced[-1] + rate // 6]
        rms = np.sqrt(np.mean(voice ** 2))
        voice *= min(reference_rms / rms, .92 / np.max(np.abs(voice)))
        if number == 2:
            # One heartbeat in the silence after the narrator feels the stone.
            tail = np.zeros(round(rate * 1.1))
            for onset, strength in ((.22, .29), (.42, .16)):
                t = np.arange(round(rate * .42)) / rate
                hit = np.sin(2 * np.pi * (55*t + 2*(1-np.exp(-11*t))))
                hit *= strength * (1 - np.exp(-95*t)) * np.exp(-13*t)
                begin = round(onset * rate)
                tail[begin:begin + len(t)] += hit
            voice = np.concatenate((voice, tail))
        sf.write(OUT / f"{number}.ogg", voice, rate, subtype="VORBIS")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audio-only", action="store_true")
    parser.add_argument("--model", default="mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    if not args.audio_only:
        build_art()
    build_audio(args.model)
