"""Pack the original letterpress plates and recover the approved ink timing for Godot."""
import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

EDIT = Path(__file__).resolve().parent
OUTPUT = EDIT.parents[2] / "assets/cinematics/chronicle"
WINDOW = 24


def arrival(frames, settled, paper, threshold):
    """Store fractional frame of first crossing, relative to paper and settled ink."""
    span = np.maximum(8., settled - paper)
    target = paper + span * threshold
    arrival_time = np.full(paper.shape, WINDOW - 1., dtype=np.float32)
    previous = paper
    for tick, current in enumerate(frames):
        rising = (previous < target) & (current >= target)
        fraction = np.clip((target - previous) / np.maximum(1., current - previous), 0., 1.)
        arrival_time = np.where(rising, np.minimum(arrival_time, tick - 1 + fraction), arrival_time)
        previous = current
    return np.uint8(np.clip(arrival_time / (WINDOW - 1), 0., 1.) * 255. + .5)


def build_card(key, boxes):
    cap = cv2.VideoCapture(str(EDIT / "conform" / (key + ".mp4")))
    images = []
    for _ in range(WINDOW):
        ok, frame = cap.read()
        if not ok:
            raise ValueError("Missing card frame: " + key)
        images.append(frame[:, :, 1].copy())
    cap.release()
    for language in ("en", "zh"):
        name = key + "-" + language
        x, y, right, bottom = boxes[name]
        frames = [img[y:bottom,x:right].astype(np.float32) for img in images]
        # Each RGB channel is a time, not a photographed glyph. The shader applies
        # these three crossings to the uncompressed artwork at the current master frame.
        channels = [arrival(frames, frames[-1], frames[0], t) for t in (.1, .5, .9)]
        Image.fromarray(np.stack(channels, axis=-1)).save(OUTPUT / (name+"-timing.webp"), lossless=True)


def build():
    OUTPUT.mkdir(parents=True,exist_ok=True)
    boxes = {}
    for path in sorted((EDIT / "layers").glob("*.png")):
        image = Image.open(path)
        box = image.getbbox()
        boxes[path.stem] = box
        image.crop(box).save(OUTPUT / (path.stem+".webp"),lossless=True)
    Image.open(EDIT.parent / "art/cards/plate.png").save(OUTPUT / "paper.webp",lossless=True)
    (OUTPUT / "placements.json").write_text(json.dumps(boxes,separators=(",",":")))
    for key in ("sequence","copy"):
        (OUTPUT / (key+".json")).write_bytes((EDIT / (key+".json")).read_bytes())
    for key in ("c1","c2","c3","c4"):
        build_card(key,boxes)


if __name__ == "__main__":
    build()
