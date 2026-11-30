"""Build the lookup from north-up atlas pixels to the illustrated minimap.

Each fixed landmark is measured as (game atlas x, y, illustration x, y).
The shared frame is 1448 × 1086. The art shows some vertical faces, so match
the point where a structure meets the ground. Run from any working directory.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.interpolate import RBFInterpolator


ROOT = Path(__file__).resolve().parents[2]
ATLAS_SIZE = np.array([1448, 1086])
LOOKUP_SIZE = (256, 192)
SITES = [
    # Keep the illustration within the original frame.
    (0, 0, 0, 0), (724, 0, 724, 0), (1448, 0, 1448, 0),
    (0, 543, 0, 543), (1448, 543, 1448, 543),
    (0, 1086, 0, 1086), (724, 1086, 724, 1086), (1448, 1086, 1448, 1086),
    # West and southern trails, stone ford, wreck, and giant.
    (233, 755, 237, 747), (194, 871, 167, 864),
    (324, 799, 321, 795), (293, 866, 274, 849),
    (409, 899, 395, 894), (487, 917, 447, 914),
    (585, 797, 552, 785), (649, 799, 617, 774),
    (710, 819, 683, 800), (805, 803, 786, 775),
    (860, 750, 843, 718), (432, 818, 419, 808),
    (413, 819, 403, 802),
    (301, 678, 291, 640), (347, 588, 327, 584),
    # Sandstone ring and its two paths to the river.
    (405, 422, 393, 408), (412, 456, 392, 433),
    (407, 481, 394, 476),
    (400, 502, 381, 502), (317, 334, 297, 329),
    (467, 281, 451, 277), (540, 570, 541, 546),
    (658, 583, 631, 568), (749, 583, 727, 565),
    (837, 622, 818, 611), (897, 656, 878, 651),
    # Wall, cliff path, isolated beacon, and snow-bowl stele.
    (384, 127, 327, 137), (481, 192, 476, 191),
    (526, 266, 520, 262), (720, 295, 708, 291),
    (834, 257, 813, 254), (927, 198, 915, 205),
    (1134, 102, 1140, 110), (1055, 179, 1050, 178),
    (800, 91, 793, 100), (1232, 170, 1222, 177),
    # High bridge and its approach, with points on both bends.
    (931, 249, 927, 246), (940, 299, 945, 298),
    (1008, 345, 997, 329), (1078, 380, 1071, 366),
    (1117, 405, 1105, 395), (1084, 460, 1060, 449),
    (1153, 374, 1152, 365), (1091, 350, 1091, 336),
    # Broken ring and the real foot of the ancient tree.
    (1095, 550, 1080, 531), (1186, 588, 1160, 606),
    (1243, 682, 1245, 659), (1067, 773, 1061, 735),
    (955, 697, 922, 679), (1022, 659, 1000, 639),
    (1071, 711, 1018, 681), (1148, 637, 1108, 629),
    (799, 680, 789, 665), (462, 1008, 419, 1000),
]


def main():
    sites = np.asarray(SITES, dtype=np.float64)
    positions = sites[:, :2] / ATLAS_SIZE
    shifts = (sites[:, 2:] - sites[:, :2]) / ATLAS_SIZE
    interpolate = RBFInterpolator(positions, shifts, smoothing=.00045)
    width, height = LOOKUP_SIZE
    x, y = np.meshgrid(np.linspace(0, 1, width), np.linspace(0, 1, height))
    query = np.stack((x, y), axis=-1).reshape(-1, 2)
    warped = (query + interpolate(query)).reshape(height, width, 2)
    # A negative Jacobian would reverse the map around a surveyed landmark.
    determinant = (
        np.diff(warped[:-1, :, 0], axis=1) * np.diff(warped[:, :-1, 1], axis=0)
        - np.diff(warped[:-1, :, 1], axis=1) * np.diff(warped[:, :-1, 0], axis=0)
    )
    assert determinant.min() > 0, "Map control points create a folded region"

    # Two 8-bit channels per coordinate retain sub-pixel precision with linear
    # filtering. This is an uncoloured data texture, including its alpha channel.
    encoded = np.round(np.clip(warped, 0, 1) * 65535).astype(np.uint16)
    rgba = np.empty((*encoded.shape[:2], 4), dtype=np.uint8)
    rgba[..., 0::2] = encoded >> 8
    rgba[..., 1::2] = encoded & 255
    Image.fromarray(rgba).save(ROOT / "assets/maps/valley/valley_minimap_registration.png")


if __name__ == "__main__":
    main()
