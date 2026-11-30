"""Draw four seamless ground plates for the valley shader, one in each channel.

Mid-grey is the local wash. A dark mark is an incision, a lighter one is a
raised edge. The 15 metre plate is sampled in world space. Pillow and NumPy
are authoring dependencies only.
"""
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image, ImageDraw

SIZE = 1024
INSET = 90
OUT = Path(__file__).resolve().parents[2] / 'scripts/valley/look/ground/field_pen.png'


def make_plate(habitat, seed):
    rng = Random(seed)
    paper = Image.new('L', (SIZE + 2 * INSET, SIZE + 2 * INSET), 128)
    draw = ImageDraw.Draw(paper)

    def stroke(points, value, width=1):
        draw.line(points, fill=value, width=width, joint='curve')

    def brush(y):
        return y + INSET

    # Scatter groups; repeat their overhanging strokes on the opposite edge.
    patches = []
    for _ in range(46 if habitat < 2 else 29):
        px, py = rng.randrange(SIZE), rng.randrange(SIZE)
        patches.append((px, py, rng.randrange(2**30)))
    for px, py, patch_seed in patches:
        for wrap_x in (-SIZE, 0, SIZE):
            for wrap_y in (-SIZE, 0, SIZE):
                x, y = brush(px+wrap_x), brush(py+wrap_y)
                if not (0 <= x < paper.width and 0 <= y < paper.height):
                    continue
                r = Random(patch_seed)
                # Brush direction is shared within a patch of litter, silt or wind.
                tilt = r.uniform(-.7, .7)
                for j in range(r.randrange(7, 23)):
                    u, v = r.gauss(0, 20), r.gauss(0, 8)
                    bx, by = x + u, y + v + u*tilt
                    if habitat == 0:
                        # Downed willow leaves, short blades and shadowed moss lips.
                        length, breadth = r.uniform(5, 15), r.uniform(1.5, 3)
                        if j % 3:
                            tip = (bx+tilt*length+r.uniform(-6, 5), by-length)
                            bend = ((tip[0]+bx)*.5, by-.53*length)
                            stroke([(bx,by),bend,tip],r.randrange(59, 106),2)
                            if j % 4 == 0:
                                stroke([(bx+2,by), (bend[0]+2,bend[1]),tip],167)
                        else:
                            points = [(bx,by),(bx+length*.3,by-breadth),
                                      (bx+length,by+tilt*length),(bx+length*.55,by+breadth)]
                            draw.polygon(points,fill=r.randrange(82,106))
                            stroke(points[:3],r.randrange(163,190))
                    elif habitat == 1:
                        # Bars of dark mud with reflected narrow rims and fallen rushes.
                        length = r.uniform(8,29)
                        h = r.uniform(1.,4.)
                        line = [(bx,by),(bx+length*.35,by-h),
                                (bx+length*.72,by-h*.7),(bx+length,by+tilt*length*.24)]
                        stroke(line,r.randrange(67,105),2)
                        if j % 3 == 0:
                            stroke([(a,b+2) for a,b in line[:-1]],r.randrange(147,177))
                    else:
                        # Broken sediment beds and long asymmetric wind lips.
                        span = r.uniform(12,39) if habitat == 2 else r.uniform(24,63)
                        rise = r.uniform(1.8,5.0)
                        line = [(bx,by),(bx+span*.25,by-rise*.7),(bx+span*.63,by-rise),
                                (bx+span,by+tilt*span*.16)]
                        if habitat == 2:
                            stroke(line,r.randrange(64,110),2)
                            if j%3 == 0:
                                stroke(line[1:3]+[(line[2][0]+2,line[2][1]+6)],105)
                            stroke([(a,b-1) for a,b in line[:3]],r.randrange(150,182))
                        else:
                            stroke(line, r.randrange(96,122), 3)
                            stroke([(a,b-2) for a,b in line[1:]],r.randrange(143,162), 2)

    plate = np.asarray(paper.crop((INSET,INSET,INSET+SIZE,INSET+SIZE)), dtype=np.float32)
    # A soft broken wash plus a little dry tooth; periodic Fourier smoothing
    # keeps the low-frequency paint continuous across the 3D texture seam.
    noise = np.random.default_rng(seed).normal(size=(SIZE,SIZE))
    f = np.fft.fftfreq(SIZE)
    freq2 = f[:,None]**2 + f[None,:]**2
    spectrum = np.fft.fft2(noise)
    broad = np.fft.ifft2(spectrum * np.exp(-freq2*11000.)).real
    mid = np.fft.ifft2(spectrum * np.exp(-freq2*420.)).real
    wash = np.clip(broad / broad.std(),-1.9,1.9)
    drag = np.maximum(0., mid / mid.std() - .55)
    values = plate + 12.5*wash - 4.5*np.minimum(drag,2.)
    return Image.fromarray(np.clip(values, 0, 255).astype('uint8'))


if __name__ == '__main__':
    channels = [make_plate(habitat, 2186+habitat*357) for habitat in range(4)]
    Image.merge('RGBA',channels).save(OUT,optimize=True)
