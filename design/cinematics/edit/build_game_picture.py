"""Encode the clean picture for Godot. Run from any directory with FFMPEG set if needed."""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

EDIT = Path(__file__).resolve().parent
ASSETS = EDIT.parents[2] / "assets" / "cinematics"
FFMPEG = os.environ.get("FFMPEG", "ffmpeg")
BASE = [FFMPEG, "-nostdin", "-hide_banner", "-loglevel", "error", "-threads", "3"]
SEQUENCE = json.loads((EDIT / "sequence.json").read_text())
FPS = SEQUENCE["fps"]
CUTS = SEQUENCE["cuts"]
AUDIO = EDIT.parent / "opening_sound" / "final"
SIZE = "1920x1200"
BLACK = bytes([16]) * (1920 * 1200) + bytes([128]) * (1920 * 1200 // 2)

def copy_shot(source, target, name, count):
    if name not in ("south", "road"):
        shutil.copyfileobj(source, target, length=1024*1024)
        return
    # Fade the actual decoded frames. A separate UI opacity can miss the cut
    # when the video decoder advances ahead of the game's playback clock.
    luma_size = 1920 * 1200
    for frame in range(count):
        data = source.read(len(BLACK))
        if len(data) != len(BLACK):
            raise ValueError(f"Incomplete {name} frame {frame}")
        t = frame / 39 if name == "south" else (count - 1 - frame) / 17
        if t >= 1:
            target.write(data)
            continue
        opacity = t * t * (3 - 2 * t)
        luma = bytes(round(16 + (v - 16) * opacity) for v in range(256))
        chroma = bytes(round(128 + (v - 128) * opacity) for v in range(256))
        target.write(data[:luma_size].translate(luma))
        target.write(data[luma_size:].translate(chroma))


def encode():
    # Titles and captions are drawn by Godot. Empty frames preserve the original
    # soundtrack clock through the cards and the transition to the live camera.
    with tempfile.TemporaryDirectory(dir=EDIT) as temp:
        picture = Path(temp) / "opening.ogv"
        inputs = []
        for stem in ("voice", "score-ambience-foley", "snowfront"):
            inputs.extend(["-i", str(AUDIO / (stem + ".flac"))])
        mix = ("[1:a]pan=stereo|c0=c0|c1=c0[v];"
               "[v][2:a][3:a]amix=inputs=3:normalize=0,"
               f"atrim=start_sample={int(CUTS['coinout'] * 48000 / FPS)},asetpts=PTS-STARTPTS[a]")
        cmd = BASE + ["-f","rawvideo","-pix_fmt","yuv420p","-video_size",SIZE,
                      "-framerate",str(FPS),"-i","pipe:0",*inputs,"-filter_complex",mix,
                      "-map","0:v","-map","[a]","-c:v","libtheora","-q:v","9",
                      "-c:a","libvorbis","-q:a","7",str(picture)]
        with subprocess.Popen(cmd, stdin=subprocess.PIPE) as encoder:
            items = list(CUTS.items())[1:]
            for i, (name, start) in enumerate(items):
                end = items[i + 1][1] if i + 1 < len(items) else SEQUENCE["end"]
                count = end - start
                if name in ("c1","c2","c3","c4","title"):
                    for _ in range(count):
                        encoder.stdin.write(BLACK)
                    continue
                basename = "fallen-weather" if name == "fallen" else name
                decode = BASE + ["-i", str(EDIT / "media" / (basename + ".mp4")),
                                 "-map","0:v","-frames:v",str(count),"-an",
                                 "-pix_fmt","yuv420p","-f","rawvideo","pipe:1"]
                with subprocess.Popen(decode, stdout=subprocess.PIPE) as source:
                    copy_shot(source.stdout, encoder.stdin, name, count)
                    if source.wait():
                        raise RuntimeError("Could not read " + name)
            encoder.stdin.close()
            if encoder.wait():
                raise RuntimeError("Could not encode the opening")
        coin = Path(temp) / "coin.ogv"
        coin_mix = ("[1:a]pan=stereo|c0=c0|c1=c0[v];"
                    "[v][2:a][3:a]amix=inputs=3:normalize=0,"
                    f"atrim=end_sample={int(CUTS['coinout'] * 48000 / FPS)}[a]")
        subprocess.run(BASE + ["-i", str(EDIT / "media/coin.mp4"), *inputs,
                               "-filter_complex",coin_mix,"-map","0:v","-map","[a]",
                               "-c:v","libtheora","-q:v","9","-c:a","libvorbis",
                               "-q:a","7", str(coin)], check=True)
        picture.replace(ASSETS / "vigil_opening.ogv")
        coin.replace(ASSETS / "vigil_loading.ogv")


if __name__ == "__main__":
    encode()
