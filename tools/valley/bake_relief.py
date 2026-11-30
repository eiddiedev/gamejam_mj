"""Sculpt the continuous valley heightfield and surface masks from the approved atlas.

Run python3 tools/valley/bake_relief.py after changing valley_layout.json.
NumPy and SciPy are only needed for authoring. Godot loads the compressed resource.
"""
from base64 import b64encode
import json
from pathlib import Path
import zlib

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates
from scipy.spatial import cKDTree

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT / "scripts/valley/valley_layout.json"
BACKWATER = ROOT / "scripts/valley/keep_backwater.json"
OUTPUT = ROOT / "assets/maps/valley/RiverValleyField.tres"
WIDTH, DEPTH, PIXEL_STEP = 673, 513, 2.5
MIN_X, MIN_Y, METRES = -116.0, -97.0, 0.30
Y, X = np.indices((DEPTH, WIDTH), dtype=np.float64)
X = MIN_X + X * PIXEL_STEP
Y = MIN_Y + Y * PIXEL_STEP
POINTS = np.column_stack((X.ravel(), Y.ravel()))
FIELD_SHAPE = X.shape


def smooth(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, amount):
    return a + (b - a) * amount


def gaussian(x, y, rx, ry):
    return np.exp(-0.5 * (((X - x) / rx) ** 2 + ((Y - y) / ry) ** 2))


def noise(size_px, seed, warped_x=None, warped_y=None):
    # A deterministic smooth lattice; larger octaves describe broad shapes only.
    gx = (X if warped_x is None else warped_x) / size_px + 14
    gy = (Y if warped_y is None else warped_y) / size_px + 14
    nx, ny = int(np.ceil(gx.max())) + 7, int(np.ceil(gy.max())) + 7
    values = np.random.default_rng(seed).uniform(-1, 1, (ny, nx))
    return map_coordinates(values, [gy, gx], order=3, mode="reflect")


def samples(raw, spacing=1.5):
    pts = np.asarray(raw, dtype=np.float64)
    # Remove consecutive duplicates before computing arc-length parameterization.
    pts = pts[np.r_[True, np.linalg.norm(np.diff(pts[:, :2], axis=0), axis=1) > 0.001]]
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts[:, :2], axis=0), axis=1))]
    t = np.linspace(0, s[-1], int(np.ceil(s[-1] / spacing)) + 1)
    line = np.column_stack([np.interp(t, s, a) for a in pts.T])
    return t, line


def dist_field(line):
    distance, idx = cKDTree(line[:, :2]).query(POINTS, workers=-1)
    return distance.reshape(FIELD_SHAPE), idx.reshape(FIELD_SHAPE)


def water_y(y):
    return 2.4 + (543.0 - y) * 0.005


def rock_shelf(x, y, rx, ry, bend_x, bend_y, bands):
    r = np.sqrt(((X + bend_x - x) / rx) ** 2 + ((Y + bend_y - y) / ry) ** 2)
    out = np.zeros_like(X)
    for edge, width, rise in bands:
        out += rise * (1 - smooth(edge - width, edge + width, r))
    return out


def engraved_landforms(layout):
    coarse = noise(123, 46)
    swell = noise(49, 23)
    broken = noise(21, 91)
    grit = noise(8.8, 30)
    wind = noise(68, 64, X * 0.73 + Y * 0.22, Y * 1.38)
    wx = coarse * 26 + swell * 12 + broken * 3.4
    wy = wind * 22 + swell * 14 + grit * 2
    level = water_y(Y)
    # Recesses between the mesa lobes retain colluvium rather than forming
    # concentric rings; bedding survives as shorter lips on the windward edge.
    mesa = rock_shelf(210, 384, 375, 186, wx, wy, [
        (1.15, .115, 3.1), (.96, .039, 4.8), (.83, .063, 2.9),
        (.66, .035, 3.5), (.45, .11, 2.0)])
    mesa += rock_shelf(526, 398, 199, 99, wx, wy, [
        (1.07, .11, 2.2), (.87, .049, 4.1), (.62, .065, 2.1)])
    mesa += rock_shelf(165, 219, 205, 63, wx, wy, [
        (1.05, .09, 2.2), (.81, .05, 4.1), (.49, .12, 3.5)])
    # Two eroded washes interrupt the exposed sandstone ledges.
    gully_y = 350 + 39 * np.sin((X + 42) / 139) + wx * .45
    mesa *= 1 - .61 * np.exp(-((Y - gully_y) / 19) ** 2)
    shade = gaussian(392, 450, 360, 250)
    grasslands = 2.6 + coarse * 1.45 + swell * .88 + broken * .28 + grit * .07
    # Rockier ridges rise staggered across the north in glacially-cut bands.
    snowline = 279 - .064 * (X - 730) + coarse * 28 + wind * 9
    north = 1 - smooth(snowline - 82, snowline + 57, Y)
    ridge = 11 + 9 * (1 - smooth(35, 238, Y)) + wind * 3.1 + broken * .82
    ridge += 9 * gaussian(572, 80, 123, 66) + 8 * gaussian(1323, 97, 145, 54)
    ridge += 5 * np.exp(-((Y - (94 - .075 * (X - 900) + wy)) / 22) ** 2)
    # Glacial basin around the stele and the lower north-bank escarpment.
    ridge -= 6 * gaussian(1125, 102, 88, 42)
    east_knolls = 3.4 * gaussian(1230, 432, 218, 118) + 5.5 * gaussian(1365, 298, 143, 110)
    south_wood = 3.0 * gaussian(165, 690, 108, 101) + 2.7 * gaussian(491, 690, 72, 96)
    h = level + grasslands + mesa + north * ridge + east_knolls + south_wood
    # Sediment has accumulated against the fallen pelvis and shins over time.
    # It rises only beyond the thorax; the burial is part of the actual ground.
    h += 2.65*gaussian(165,927,33,38) + 1.20*gaussian(198,888,17,25)
    h += .95*gaussian(140,844,21,29)
    # A low bank of alluvium cradles the occiput, then wells up under the
    # shoulder and elbow. The crown remains high enough to pick out from camp.
    h += 2.08*gaussian(237,759,24,18) + .62*gaussian(222,780,18,17)
    h += .73*gaussian(264,829,11,14) + 1.24*gaussian(276,858,12,26)
    h += .65*gaussian(281,881,10,14)
    h += .65*gaussian(148,743,18,13) + .47*gaussian(169,727,13,16)
    h += .69*gaussian(128,809,13,31)
    h += smooth(221,239,X)*(1.52*gaussian(247,799,18,12) + 1.03*gaussian(262,819,11,13))
    # Low, irregular hummocks and backwaters within the eastern river bend.
    wet_region = smooth(635, 1040, X + wx) * smooth(403, 646, Y + wy)
    backwater = gaussian(1105, 690, 286, 155) * wet_region
    marsh = level + 1.24 + .65 * swell + .27 * broken + .11 * grit
    h = mix(h, marsh, backwater * .94)
    h -= 1.42 * gaussian(1324, 728, 95, 43)
    h -= 1.2 * gaussian(1096, 816, 110, 28)
    # Northern edge is a mountain backcloth continuous with the walkable snowfield.
    outer_ridge = (1 - smooth(-80, 36, Y)) * (10 + 14 * np.abs(wind) + 7 * coarse + 3 * broken)
    h += outer_ridge + 4 * gaussian(62, 1049, 125, 142)
    # The rigid sword bears on one side along a shallow, flattened impression.
    # Lay a continuous contact along its underside, then blend into the wetbank.
    blade_t = np.clip((Y-734)/155,0,1)
    blade_offset = np.hypot(X-(165-53*blade_t),Y-(734+155*blade_t))
    blade_silt = 7.40-.44*blade_t + .06*broken
    h = mix(h,blade_silt,1-smooth(5.4,16.5,blade_offset))
    _, line = samples(layout["river"])
    distance, nearest = dist_field(line)
    radius = line[nearest, 2]
    margin = distance - radius
    # Smooth bank profiles, depositional shoreline flats and incised upstream banks.
    bank = level + .055 * margin + .0014 * np.maximum(margin, 0)**2
    riverbed = level - .12 - 2.0 * (1 - smooth(.0, 1.0, distance / radius)) - .25 * np.maximum(-margin, 0) / radius
    bank = np.where(margin < 0, riverbed, bank)
    bank += .10 * grit * smooth(-5, 9, margin)
    bank_join = smooth(-.5, 32 + 9 * swell, margin)
    h = mix(bank, h, bank_join)
    # A cutoff meander almost encircles the keep. Both mouths are joined
    # to the river. Existing roads form raised causeways across the approach.
    _, cut_channel = samples(json.loads(BACKWATER.read_text()))
    channel_dist, nearest_cut = dist_field(cut_channel)
    cut_width = cut_channel[nearest_cut,2]
    cut_margin = channel_dist-cut_width
    inner = level - .18 - 1.47*(1-smooth(.10,1,channel_dist/cut_width)) + .07*grit
    delta = np.maximum(0,cut_margin)
    cut_grade = np.where(cut_margin<0,inner,level+.052*delta+.0015*delta**2)
    h = mix(np.minimum(h,cut_grade),h,smooth(-1.0,26+4*swell,cut_margin))
    margin = np.minimum(margin,cut_margin)
    pool = 1-smooth(-1.0,16.0,cut_margin)
    sandstone = np.clip(smooth(.7, 8.7, mesa) * .88 + shade * .20, 0, 1)
    sandstone *= 1 - .75 * north
    snow = np.clip(north * (.89 + .08 * coarse) + .18 * (1 - smooth(28, 83, Y)), 0, 1)
    east = np.clip(.78 * wet_region + .22 * backwater + .22 * pool, 0, 1)
    east *= (1 - snow) * (1 - sandstone)
    return h, sandstone, east, snow, margin, pool, broken, grit


# Authored grade controls. Distances are measured along the actual atlas road;
# each control anchors a trail elevation in metres, including the bridge joints.
GRADES = [
    [(412,820,4.6),(328,798,4.8),(294,690,6.4),(344,591,8.9),(402,499,13.2),(408,458,13.45)],
    [(402,499,13.2),(492,523,11.8),(565,559,7.2),(625,585,4.1),(661,584,3.595),
     (746,583,3.6),(800,586,4.4),(857,636,3.45),(958,685,3.65),(982,702,3.8),(1071,711,3.85)],
    [(1071,711,3.85),(1022,658,4.25),(1072,597,5.4)],
    [(1072,597,5.4),(1097,560,6.1),(1081,496,7.1),(1077,471,8.5),(1089,451,9.85),(1117,423,12.5),
     (1055,375,13.05),(985,321,14.65),(931,249,16.2),(924,209,16.95)],
    [(402,499,13.2),(295,447,14.9),(309,349,16.3),(435,285,15.6),(542,275,14.1),
     (643,295,11.5),(736,301,8.4),(809,283,10.3),(854,255,13.8),(931,249,16.2)],
    [(542,275,14.1),(466,217,17.2),(476,197,18.7),(391,136,20.6)],
    [(328,798,4.8),(278,879,3.9),(390,899,3.0),(515,834,2.15),(565,800,1.44),(594,796,1.10),
     (665,801,1.03),(700,818,1.08),(741,824,1.60),(815,792,2.6),(891,724,3.5),(982,702,3.8)],
    [(390,899,3.0),(459,905,1.5),(487,917,.98)],
    [(1081,496,7.1),(1071,475,7.35),(1066,456,6.65),(1078,438,5.2),(1083,416,3.685),(1080,373,3.9)],
    [(1080,373,3.90),(1104,348,4.6),(1144,352,6.65),(1162,388,9.15),(1150,403,10.9),(1117,423,12.5)],
    [(924,209,16.95),(957,166,18.4),(1012,136,20.1),(1129,111,20.6)],
]


def graded_routes(layout, h, grit):
    contributed = np.zeros_like(h)
    strength = np.zeros_like(h)
    influence = np.zeros_like(h)
    road = np.zeros_like(h)
    battered_edge = noise(35, 215)
    for number, raw in enumerate(layout["routes"]):
        s, line = samples(raw)
        controls = np.asarray(GRADES[number])
        indices = cKDTree(line[:, :2]).query(controls[:, :2])[1]
        indices, unique = np.unique(indices, return_index=True)
        control_s, heights = s[indices], controls[unique, 2]
        grade = PchipInterpolator(control_s, heights)(np.clip(s, control_s[0], control_s[-1]))
        # The deck has an independent upper level: earth is shaped on the
        # abutments only, so the lower towpath can run below the arch.
        keep = np.full(len(line), True)
        bridge_end = None
        if number in (1,3):
            ends = [(661,584),(746,583)] if number == 1 else [(1117,423),(931,249)]
            limits = np.sort(cKDTree(line[:,:2]).query(ends)[1])
            bridge_end = limits
            keep[(s > s[limits[0]] + 6) & (s < s[limits[1]] - 6)] = False
        distance, nearest = dist_field(line[keep])
        road_height = grade[keep][nearest]
        main = number < 4
        width, shoulder = (8.1, 28.0) if main else (5.6, 21.0)
        if number in (8,9): width, shoulder = 4.8, 14.0
        # Narrow the approach fill under the east arch to keep the two
        # elevations separate; broad cut/fill offsets elsewhere feel natural.
        if bridge_end is not None and number == 3:
            shoulder = 17.0
        if number not in (3, 8, 9):
            shoulder = shoulder + np.minimum(18, np.abs(h-road_height)*1.9) + battered_edge * 3.1
        fade = 1 - smooth(width, shoulder, distance)
        # Crossfall is a few centimetres per metre only within road width.
        crown = .035 * (1 - smooth(0, width, distance))
        contribution = fade / (1 + (distance / (width * .65))**5)
        contributed += (road_height + crown) * contribution
        strength += contribution
        influence = np.maximum(influence, fade)
        road = np.maximum(road, 1 - smooth(width * .42, width * 1.12, distance + .62 * grit))
    h = mix(h, contributed / np.maximum(strength, .000001), influence)
    return h, road


def sculpt_camp(h, center, radius, shore, y):
    d = ((X-center[0])/radius[0])**2 + ((Y-center[1])/radius[1])**2
    return mix(h, y + .055 * shore, 1 - smooth(.25, 1, np.sqrt(d)))


def priming():
    layout = json.loads(LAYOUT.read_text())
    h, sand, east, snow, bank, pool, broken, grit = engraved_landforms(layout)
    # The arcaded court and the twin gate stand on intentional level building pads.
    court = np.sqrt(((X-405)/98)**2 + ((Y-422)/69)**2)
    hall = np.sqrt(((X-927)/75)**2 + ((Y-186)/49)**2)
    h = mix(h, 13.45 + broken*.06, 1-smooth(.94,1.37,court))
    h = mix(h, 17.45 + (186-Y)*.012 + broken*.05, 1-smooth(.85,1.38,hall))
    for center,radius,height in [
            ((412,820),(51,34),4.6),((408,458),(68,63),13.45),
            ((1071,711),(64,46),3.85),((924,209),(38,34),16.95),
            ((1129,111),(38,32),20.6),((391,136),(31,28),20.6)]:
        h = sculpt_camp(h, center, radius, broken, height)
    h, road = graded_routes(layout, h, grit)
    # Use the trail endpoint as the survey datum for the isolated signal tower.
    # Keep its plinth and stair landing coplanar, then roll into the snow slope.
    benchmark = map_coordinates(h, [[(136-MIN_Y)/PIXEL_STEP], [(391-MIN_X)/PIXEL_STEP]], order=1)[0]
    beacon_radius = np.hypot(X-383, Y-126)
    h = mix(h, benchmark, 1-smooth(18.0,35.0,beacon_radius))
    # Stranded gravel bars in the old military ford sit a few centimetres
    # below the surface. Paths up the banks remain dry and read as a ramp.
    slope_z, slope_x = np.gradient(h, PIXEL_STEP*METRES)
    slope = np.hypot(slope_x, slope_z)
    rock = np.clip(smooth(.30,1.45,slope) * .83 + snow*.25 + sand*.23 + np.maximum(0,broken)*.16, 0, 1)
    rock *= 1 - road * .50
    wet = np.maximum(1 - smooth(-1,14,bank + 2*broken), pool*.91)
    wet = np.maximum(wet, (1-smooth(-.2,1.2,h-water_y(Y))) * east * .85)
    maps = np.stack([sand,east,snow,road,wet,rock],axis=-1)
    # Quantisation is 1 mm in world units; retain signed values for submerged beds.
    heights = np.round(h*1000).astype('<i4')
    masks = np.rint(np.clip(maps,0,1)*255).astype(np.uint8)
    def packed(array):
        encoded = b64encode(zlib.compress(array.tobytes(order='C'), 9)).decode('ascii')
        return 'PackedByteArray("' + encoded + '")'
    content = [
        '[gd_resource type="Resource" format=3]', '', '[resource]',
        f'metadata/width = {WIDTH}', f'metadata/depth = {DEPTH}', f'metadata/step = {PIXEL_STEP}',
        f'metadata/atlas_origin = Vector2({MIN_X}, {MIN_Y})',
        'metadata/elevation_mm = ' + packed(heights), 'metadata/material_weights = ' + packed(masks), '']
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text('\n'.join(content))
    print(f'{WIDTH} × {DEPTH} samples, {h.min():.1f} … {h.max():.1f} m, {OUTPUT.stat().st_size:,} bytes')


if __name__ == '__main__':
    priming()
