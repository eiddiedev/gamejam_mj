"""Rasterize the surveyed valley routes independently of the terrain mesh LOD.

Run with Python, NumPy and Pillow after editing the atlas or keep approach.
Red stores signed metres from the worn verge, green stores the intermittent
wheel/foot tracks, blue stores the scattered exposed stone along those tracks.
The ground shader and vegetation placer read the same red channel.
"""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
VALLEY = ROOT / "scripts/valley"
GROUND = VALLEY / "look/ground"
WIDTH, HEIGHT = 1448, 1086
DENSITY = 2
METRES = 0.30
TEXEL = METRES / DENSITY
HALF_WIDTHS = (2.15, 2.20, 1.58, 2.04, 1.59, 1.27, 1.66, 1.30, 1.16, 1.23, 1.54)
# The high road is geometry on the real bridge. Earth paint ends underneath
# each abutment, leaving the lower towpath independently visible below the arch.
DECKS = {1: ((661,584),(746,583)), 3: ((1117,423),(931,249))}


def smooth(lo, hi, x):
    t = np.clip((x-lo)/(hi-lo), 0, 1)
    return t*t*(3-2*t)


def deck_station(points, lengths, point):
    segment = np.diff(points, axis=0)
    t = np.clip(np.sum((point-points[:-1])*segment, axis=1) /
                np.sum(segment*segment, axis=1), 0, 1)
    closest = points[:-1] + t[:,None]*segment
    k = np.argmin(np.sum((closest-point)**2, axis=1))
    return lengths[k] + (lengths[k+1]-lengths[k])*t[k]


def rasterize(routes):
    shape = (HEIGHT*DENSITY, WIDTH*DENSITY)
    edge = np.full(shape,6.,np.float32)
    wear = np.zeros(shape,np.uint8)
    stone = np.zeros(shape,np.uint8)
    for number, raw in enumerate(routes):
        pts = np.asarray(raw,dtype=float)*METRES
        station = np.r_[0.,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]
        base = HALF_WIDTHS[number] if number<len(HALF_WIDTHS) else 1.04
        gaps = []
        if number in DECKS:
            s0,s1 = sorted(deck_station(pts,station,np.asarray(p)*METRES) for p in DECKS[number])
            gaps = [(s0+1.15,s1-1.15)]
        phase = (number+1)*1.761
        for i,(a,b) in enumerate(zip(pts[:-1],pts[1:])):
            length = station[i+1]-station[i]
            if length<.001:
                continue
            intervals = [(station[i],station[i+1])]
            for left,right in gaps:
                intervals = [(lo,hi) for start,end in intervals
                             for lo,hi in [(start,min(end,left)),(max(start,right),end)] if hi>lo]
            axis = (b-a)/length
            for lo,hi in intervals:
                start = a+axis*(lo-station[i])
                end = a+axis*(hi-station[i])
                x0,y0 = np.maximum(0,np.floor((np.minimum(start,end)-base-7.)/TEXEL).astype(int))
                x1,y1 = np.minimum((shape[1],shape[0]),np.ceil((np.maximum(start,end)+base+7.)/TEXEL).astype(int))
                if x1<=x0 or y1<=y0:
                    continue
                y,x = np.ogrid[y0:y1,x0:x1]
                dx,dy = (x+.5)*TEXEL-start[0], (y+.5)*TEXEL-start[1]
                travel = np.clip(dx*axis[0]+dy*axis[1],0,hi-lo)
                tx,ty = dx-travel*axis[0],dy-travel*axis[1]
                side = np.sign(tx*(-axis[1])+ty*axis[0])
                s = lo+travel
                width = base*(1.+.085*np.sin(.28*s+phase)+.059*np.sin(.69*s-phase))
                width += .14*np.sin(s*.95+side*1.92+phase)+.073*np.sin(s*2.07-side*.81)
                distance = np.hypot(tx,ty)
                candidate = distance-width
                dest = edge[y0:y1,x0:x1]
                selected = candidate<dest
                dest[selected] = candidate[selected]
                across = (tx*(-axis[1])+ty*axis[0])/width
                meander = .08*np.sin(s*.42+phase)
                outer = np.exp(-((across-.42-meander)/.17)**2)
                inner = np.exp(-((across+.35+meander*.7)/.20)**2)
                broken = .43+.28*np.sin(s*.31+phase)+.24*np.cos(s*.118-phase)
                usage = np.maximum(outer*broken,inner*(.94-broken))
                bedding = .48+.23*np.sin(s*.177+phase)+.19*np.sin(s*.44+across*2.6)
                bedding += .10*np.cos(s*.81-across*1.5)
                wear[y0:y1,x0:x1][selected] = np.uint8(np.clip(usage[selected],0,1)*255)
                stone[y0:y1,x0:x1][selected] = np.uint8(np.clip(bedding[selected],0,1)*255)
    red = np.rint((np.clip(edge,-4.,6.)+4.)*25.5).astype(np.uint8)
    return np.dstack((red,wear,stone))


def gravel_plate():
    """A tile of eroded soil, broken slate faces, and their recessed edges."""
    size = 768
    rng = np.random.default_rng(7287)
    y, x = np.mgrid[0:size, 0:size]

    def noise(px, py, count):
        grid = rng.random((count, count))
        gx, gy = px * count / size, py * count / size
        ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
        u, v = gx - ix, gy - iy
        u, v = u*u*(3-2*u), v*v*(3-2*v)
        lower = grid[iy % count, ix % count] * (1-u) + grid[iy % count, (ix+1) % count] * u
        upper = grid[(iy+1) % count, ix % count] * (1-u) + grid[(iy+1) % count, (ix+1) % count] * u
        return lower * (1-v) + upper * v

    # Bare silt peels away in interlocking patches about 30–100 cm across.
    # A few much smaller sharp edges remain inside each broad mass.
    px = x + (noise(x, y, 8)-.5)*43
    py = y + (noise(x, y, 7)-.5)*39
    field = .50*noise(px, py, 10) + .35*noise(px, py, 23) + .15*noise(px, py, 49)
    soil = Image.open(GROUND / "earth_color.jpg").convert("L").resize((size, size), Image.Resampling.LANCZOS)
    fine = np.asarray(soil, dtype=float) / 255
    clay = np.clip(.12 + .53*field + .31*smooth(.44,.55,field) + .09*fine, 0, 1)

    faces = Image.new("L", (size, size))
    sides = Image.new("L", (size, size))
    face_brush = ImageDraw.Draw(faces)
    side_brush = ImageDraw.Draw(sides)
    for i in range(60):
        # Deposits of a few related stones leave room between clusters. Each
        # faceted profile wraps at the edge of the texture without a seam.
        cx, cy = rng.uniform(0, size, 2)
        strike = rng.uniform(0, np.pi)
        for j in range(rng.integers(2, 7)):
            radius = rng.uniform(7,18) if j < 2 else rng.uniform(2.5,9)
            x0, y0 = (np.array([cx,cy]) + rng.normal(0, 20, 2)) % size
            angle = strike + rng.uniform(-.72, .72)
            cos_a, sin_a = np.cos(angle), np.sin(angle)
            count = rng.integers(5,9)
            shape = []
            for k in range(count):
                a = (k+rng.uniform(-.24,.24))*2*np.pi/count
                u = radius*np.cos(a)*rng.uniform(.80,1.15)
                v = radius*.52*np.sin(a)*rng.uniform(.69,1.22)
                shape.append((u*cos_a-v*sin_a, u*sin_a+v*cos_a))
            color = int(rng.uniform(129,231))
            for ox in (-size, 0, size):
                for oy in (-size, 0, size):
                    if not (-26 < x0+ox < size+26 and -26 < y0+oy < size+26):
                        continue
                    rock = [(x0+ox+u, y0+oy+v) for u,v in shape]
                    side_brush.polygon([(u+1.2,v+2) for u,v in rock], fill=225)
                    face_brush.polygon(rock, fill=color)
                    face_brush.polygon([rock[0],rock[1],rock[2],
                                        (x0+ox+.23*radius*cos_a,y0+oy+.23*radius*sin_a)],
                                        fill=min(244,color+24))
                    face_brush.line(rock[2:4], fill=248, width=1)
    return np.dstack((np.uint8(clay*255), np.asarray(faces.filter(ImageFilter.GaussianBlur(.53))),
                      np.asarray(sides.filter(ImageFilter.GaussianBlur(.48)))))


if __name__=="__main__":
    survey=json.loads((VALLEY/"valley_layout.json").read_text())["routes"]
    approach=VALLEY/"keep_approach.json"
    survey += json.loads(approach.read_text())["routes"]
    survey += json.loads((VALLEY/"vigil_approaches.json").read_text())["routes"]
    Image.fromarray(rasterize(survey)).save(GROUND/"trail_survey.png",optimize=True)
    Image.fromarray(gravel_plate()).save(GROUND/"trail_gravel.png",optimize=True)
    print(f"Baked {len(survey)} routes at {TEXEL:.2f} m/texel")
