"""Build the wayside figures, ruins and reef from the valley's material library.
Run from any directory with blender -b -P tools/valley/sculpt_living.py.
All dimensions below are metres in Blender's Z-up coordinates; figures face -Y.
"""

from collections import defaultdict
from math import cos, pi, sin, tau
from pathlib import Path
import random
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "assets/maps/valley/living"
VALLEY = ROOT / "scripts/valley"
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random()
materials = {}
parts = defaultdict(list)
pivots = {}
group = "Silhouette"


def linear(channel):
    channel /= 255
    return channel / 12.92 if channel < 0.04045 else ((channel + 0.055) / 1.055) ** 2.4


def tinted_texture(tree, shader, image, tint):
    # The glTF exporter maps this RGBA multiply to texture * baseColorFactor.
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = image
    mix = tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    mix.inputs[7].default_value = tint
    tree.links.new(tex.outputs["Color"], mix.inputs[6])
    tree.links.new(mix.outputs[2], shader.inputs["Base Color"])


def paint(name, rgb, texture=None, metal=0, emission=0):
    color = tuple(linear(int(rgb[i : i + 2], 16)) for i in (0, 2, 4)) + (1.0,)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bs = mat.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = color
    bs.inputs["Roughness"].default_value = 0.89 if not metal else 0.54
    bs.inputs["Metallic"].default_value = metal
    if emission:
        bs.inputs["Emission Color"].default_value = color
        bs.inputs["Emission Strength"].default_value = emission
    if texture:
        image = bpy.data.images.load(str(VALLEY / texture), check_existing=True)
        if max(image.size) > 512:
            image.scale(512, 512)
            image.pack()
        tinted_texture(mat.node_tree, bs, image, color)
    materials[name] = mat
    return name


rock = "crossings/rock_face_03_diff.jpg"
wood_tex = "crossings/weathered_planks_diff.jpg"
slate_tex = "look/keep/ashen_slate_wash.jpg"
sand = paint("Cut ochre", "ffdea7", rock)
red = paint("Ferric beds", "d09b79", rock)
stone = paint("River schist", "c5d2ce", slate_tex)
deep = paint("Wet foliation", "899da6", slate_tex)
lichen = paint("Lichen crust", "c0cc8a", "look/field/erratic_color.jpg")
oak = paint("Split oak", "ffe0b2", wood_tex)
bark = paint("Weathered bark", "e4dcc5", "look/keep/grove_branch_a.jpg")
iron = paint("Blackened iron", "41454a", metal=0.56)
bronze = paint("Dulled brass", "a98146", metal=0.58)
cord = paint("Flax binding", "9c8059")
snow = paint("Rime", "b8c8cb", "look/ground/frost_color.jpg")
ice = paint("Blue ice", "6895a0", metal=0.15)
frost = paint("Cut frost", "a4cacd", emission=0.16)
glow = paint("Honey lantern glass", "ffc572", emission=0.85)
leaf = paint("Winter olive", "616a41")
hide = paint("Oiled hide", "624832")
wool = paint("Wayfarer wool", "92948b")
shirt = paint("Undyed linen", "827763")
felt = paint("Oiled felt", "5c5147")
skin = paint("Weathered skin", "b58768")
ivory = paint("Winter pelt", "c6bca7")
mane = paint("Guard hairs", "a69b87")
horn = paint("Worn antler", "937858")
ebony = paint("Hoof and keratin", "3c3431")
eye = paint("Eye", "201f1a", metal=0.15)
raven = paint("Midnight plumage", "333d47")
wing = paint("Slate coverts", "47515b")
quill = paint("Flight feathers", "28303a")
moth = paint("Lamp silk", "e7cb93", emission=0.30)


def fiber_finish(names, fur=False):
    """A seamless value map for milled cloth or short, overlapping guard hairs."""
    size = 256
    y, x = np.mgrid[0:size, 0:size] / size
    if fur:
        direction = x + 0.036 * np.sin(tau * y) + 0.011 * np.sin(3 * tau * y)
        strands = np.sin(58 * tau * direction + 0.8 * np.sin(4 * tau * y))
        tips = np.maximum(0, np.sin(6 * tau * y + 5 * np.sin(7 * tau * x))) ** 2
        value = 0.78 + 0.10 * strands * tips + 0.064 * np.sin(4 * tau * direction + np.sin(3 * tau * y))
    else:
        weave = np.sin(42 * tau * x) * np.sin(37 * tau * y)
        value = 0.78 + 0.08 * weave + 0.063 * np.cos(4 * tau * x + np.sin(2 * tau * y))
    image = bpy.data.images.new("Guard hair" if fur else "Woven twill", width=size, height=size)
    rgba = np.ones((size, size, 4), dtype=np.float32)
    rgba[:, :, :3] = value[:, :, None]
    image.pixels.foreach_set(rgba.ravel())
    image.pack()
    for name in names:
        tree = materials[name].node_tree
        bs = tree.nodes.get("Principled BSDF")
        tinted_texture(tree, bs, image, tuple(bs.inputs["Base Color"].default_value))


fiber_finish([wool, shirt, felt])
fiber_finish([ivory, mane, raven, wing, quill], fur=True)


def surface(verts, faces, mat, smooth=False):
    parts[group].append((list(map(Vector, verts)), list(faces), mat, smooth))


def rings(layers, mat, smooth=False):
    n = len(layers[0])
    faces = [tuple(reversed(range(n)))]
    for i in range(len(layers) - 1):
        for j in range(n):
            a = i * n + j
            b = i * n + (j + 1) % n
            faces.append((a, b, b + n, a + n))
    faces.append(tuple(range((len(layers) - 1) * n, len(layers) * n)))
    surface([v for layer in layers for v in layer], faces, mat, smooth)


def loft(center, profile, mat, n=16, folds=0, smooth=False):
    x, y, z = center
    layers = []
    for h, rx, ry in profile:
        layer = []
        for j in range(n):
            a = tau * j / n
            drape = 1 + folds * (0.7 * cos(7 * a + 0.7 * h) + 0.3 * cos(11 * a - h))
            layer.append((x + rx * cos(a) * drape, y + ry * sin(a) * drape, z + h))
        layers.append(layer)
    rings(layers, mat, smooth)


def stem(points, radii, mat, n=9, flat=1, smooth=True):
    pts = list(map(Vector, points))
    layers = []
    side = None
    for i, p in enumerate(pts):
        direction = (pts[min(len(pts) - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
        if side is None:
            side = Vector((1, 0, 0)) if abs(direction.x) < 0.9 else Vector((0, 1, 0))
        side = (side - direction * side.dot(direction)).normalized()
        up = direction.cross(side)
        rx, ry = radii[i] if isinstance(radii[i], tuple) else (radii[i], radii[i] * flat)
        layers.append([p + side * (rx * cos(tau * j / n)) + up * (ry * sin(tau * j / n)) for j in range(n)])
    rings(layers, mat, smooth)


def ellipsoid(center, radii, mat, n=16):
    rx, ry, rz = radii
    angles = [-1.56, -1.18, -0.72, -0.32, 0, 0.4, 0.85, 1.24, 1.56]
    loft(center, [(rz * sin(a), rx * cos(a), ry * cos(a)) for a in angles], mat, n, smooth=True)


def block(center, size, mat, bevel=0.05, yaw=0):
    x, y, z = center
    w, d, h = (s * 0.5 for s in size)
    e = min(w * 0.32, d * 0.32, h * 0.32, bevel)
    cut = [e * rng.uniform(0.7, 1.4) for _ in range(4)]
    layers = []
    for height, inset in [(-h, e * 0.65), (-h + e, 0), (h - e, 0), (h, e * 0.8)]:
        a, b = w - inset, d - inset
        outline = [
            (-a + cut[0], -b),
            (a - cut[1], -b),
            (a, -b + cut[1]),
            (a, b - cut[2]),
            (a - cut[2], b),
            (-a + cut[3], b),
            (-a, b - cut[3]),
            (-a, -b + cut[0]),
        ]
        layers.append(
            [
                (x + u * cos(yaw) - v * sin(yaw), y + u * sin(yaw) + v * cos(yaw), z + height)
                for u, v in outline
            ]
        )
    rings(layers, mat)


def rock_shelf(x, y, rx, ry, z0, top, mat, n=12, level=False):
    angles = [tau * (j + rng.uniform(-0.13, 0.13)) / n for j in range(n)]
    outline = [(rx * cos(a) * rng.uniform(0.90, 1.03), ry * sin(a) * rng.uniform(0.90, 1.03)) for a in angles]
    crown = [0 if level else rng.uniform(-0.10, 0.05) * (top - z0) for _ in angles]
    layers = []
    for fraction, scale in [(0, 0.84), (0.20, 1), (0.78, 0.96), (1, 0.81)]:
        layers.append(
            [
                (
                    x + u * scale + 0.06 * rx * (1 - fraction),
                    y + v * scale,
                    z0 + (top - z0) * fraction + crown[j] * fraction,
                )
                for j, (u, v) in enumerate(outline)
            ]
        )
    rings(layers, mat)
    return layers


def feather(start, end, width, mat, bulge=0.025):
    a, b = Vector(start), Vector(end)
    across = (b - a).cross(Vector((0, 0, 1))).normalized()
    verts = []
    for t, w in [(0, 0.14), (0.30, 0.87), (0.57, 1), (0.82, 0.65), (1, 0.025)]:
        c = a.lerp(b, t)
        verts.extend([c - across * (width * w), c + Vector((0, 0, bulge * w)), c + across * (width * w)])
    faces = []
    for i in range(4):
        u = i * 3
        faces.extend([(u, u + 1, u + 4, u + 3), (u + 1, u + 2, u + 5, u + 4)])
    # Closed thin vanes retain an underside during flight.
    surface(
        verts + [v - Vector((0, 0, 0.009)) for v in verts],
        faces
        + [tuple(i + 15 for i in reversed(f)) for f in faces]
        + [
            (a, b, b + 15, a + 15)
            for a, b in [(0, 1), (1, 2), (14, 13), (13, 12)]
            + [(i + 3, i) for i in range(0, 12, 3)]
            + [(i, i + 3) for i in range(2, 14, 3)]
        ],
        mat,
    )


def build_mesh(name, pieces):
    vs, fs, mats, styles = [], [], [], []
    slots = []
    origin = Vector(pivots.get(name, (0, 0, 0)))
    for verts, faces, mat, smooth in pieces:
        if mat not in slots:
            slots.append(mat)
        start = len(vs)
        vs.extend(v - origin for v in verts)
        fs.extend(tuple(i + start for i in face) for face in faces)
        mats.extend([slots.index(mat)] * len(faces))
        styles.extend([smooth] * len(faces))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vs, [], fs)
    for mat in slots:
        mesh.materials.append(materials[mat])
    for f, index, smooth in zip(mesh.polygons, mats, styles):
        f.material_index = index
        f.use_smooth = smooth
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    uv = mesh.uv_layers.new()
    for f in mesh.polygons:
        normal = f.normal
        axis = max(range(3), key=lambda i: abs(normal[i]))
        for loop_index in f.loop_indices:
            v = mesh.vertices[mesh.loops[loop_index].vertex_index].co + origin
            # World-density planar mapping; each face retains the scan's scale.
            coords = [(v.y, v.z), (v.x, v.z), (v.x, v.y)][axis]
            uv.uv[loop_index].vector = (coords[0] * 0.63, coords[1] * 0.63)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    ob.location = origin


def export(name, sculpt):
    global group
    for ob in list(bpy.context.scene.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    parts.clear()
    pivots.clear()
    group = "Silhouette"
    rng.seed(name)
    sculpt()
    for label, pieces in parts.items():
        build_mesh(label, pieces)
    if name == "valley_stag":
        # Interaction target on the forehead, parented to the animated head.
        # Its local point keeps the watcher's hand aligned as the stag bows.
        forehead = bpy.data.objects.new("Forehead", None)
        bpy.context.collection.objects.link(forehead)
        forehead.parent = bpy.data.objects["Head"]
        forehead.location = (0, -0.42, 0.38)
    bpy.ops.export_scene.gltf(
        filepath=str(OUTPUT / (name + ".glb")),
        export_format="GLB",
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )


def arch():
    global group
    spring = 1.69
    for side in [-1, 1]:
        x = side * 1.65
        block((x, 0, 0.03), (1.14, 1.28, 0.92), red, 0.11)
        for i in range(3):
            block(
                (x + rng.uniform(-0.023, 0.023), 0, 0.63 + i * 0.40),
                (1.0, 1.13, 0.404),
                sand if i % 2 else red,
                0.07,
            )
        block((x, 0, 1.61), (1.13, 1.28, 0.22), sand, 0.04)
    for i in range(11):
        a, b = pi * (i + 0.012) / 11, pi * (i + 0.988) / 11
        inner, outer = 1.17, 2.11 + (0.15 if i == 5 else rng.uniform(-0.04, 0.04))
        depth = 0.69 if i == 5 else 0.56 + rng.uniform(-0.03, 0.03)
        layers = [
            [
                (r * cos(t), dy, spring + r * sin(t))
                for r, t in [(inner, a), (outer, a), (outer, b), (inner, b)]
            ]
            for dy in [-depth, depth]
        ]
        rings(layers, sand if i % 3 or i == 5 else red)
    # Chipped haunches and springer ledges frame the arch ring.
    for side in [-1, 1]:
        block((side * 2.12, 0.12, 1.91), (0.52, 0.96, 0.45), red, 0.07)
        block((side * 2.01, 0.12, 2.28), (0.41, 0.90, 0.31), sand, 0.06)
        block((side * 2.14, 0.11, 1.49), (0.62, 1.03, 0.43), red, 0.07)
    for h, w in [(3.34, 0.15), (3.41, 0.10), (3.47, 0.055)]:
        block((0, -0.701, h), (w, 0.022, 0.026), red, 0.005)
    for x, y, w, d, h in [
        (-2.13, 0.41, 0.95, 0.92, 0.60),
        (-2.56, 0.76, 0.74, 0.68, 0.28),
        (2.34, -0.52, 0.68, 0.69, 0.40),
    ]:
        block((x, y, h * 0.41), (w, d, h), red, 0.09, 0.21 * x)
    group = "StonePassage-colonly"
    for x in [-1.66, 1.66]:
        block((x, 0, 0.63), (1.01, 1.15, 2.15), sand)
    for side in [-1, 1]:
        block((side * 2.12, 0.12, 1.82), (0.50, 0.92, 1.07), red)
    for i in range(11):
        a, b = pi * i / 11, pi * (i + 1) / 11
        rings(
            [
                [
                    (r * cos(t), dy, spring + r * sin(t))
                    for r, t in [(1.17, a), (2.11, a), (2.11, b), (1.17, b)]
                ]
                for dy in [-0.56, 0.56]
            ],
            sand,
        )


def house():
    global group
    # The riverside gable has a window, an open front and two broken return walls.
    pitch = 0.345
    # Extend the bottom course into the bank across the surveyed slopes.
    for i, half_width in enumerate([2.22] * 6 + [1.80, 1.40, 1.00, 0.57]):
        n = max(2, round(half_width * 2 / 0.76))
        edges = (
            [-half_width]
            + [-half_width + half_width * 2 * j / n + rng.uniform(-0.14, 0.14) for j in range(1, n)]
            + [half_width]
        )
        for left, right in zip(edges, edges[1:]):
            spans = [(left, right)]
            if i in (3, 4, 5):
                spans = [(left, min(right, -0.54)), (max(left, 0.54), right)]
            footing = 0.52 if i == 0 else 0.0
            for a, b in spans:
                if b - a > 0.08:
                    block(
                        ((a + b) / 2, 1.10, 0.12 + i * pitch - footing / 2),
                        (b - a - 0.008, 0.59 + rng.uniform(-0.025, 0.045), pitch + 0.014 + footing),
                        stone if rng.random() > 0.27 else deep,
                        0.042,
                    )
    block((0, 1.07, 2.16), (1.51, 0.70, 0.29), deep, 0.05)
    block((0, 1.07, 0.93), (1.30, 0.70, 0.14), stone, 0.035)
    for side, heights in [(-1, [5, 4, 3, 2, 2, 1]), (1, [4, 3, 2, 1])]:
        for j, height in enumerate(heights):
            for i in range(height):
                footing = 0.52 if i == 0 else 0.0
                block(
                    (side * 1.99, 0.55 - j * 0.48, 0.12 + pitch * i - footing / 2),
                    (0.50 + rng.uniform(-0.03, 0.03), 0.48, pitch + 0.012 + footing),
                    deep if (i + j) % 4 == 0 else stone,
                    0.047,
                )
    for x in [-1.52, -0.91, 0.91, 1.52]:
        z = 3.48 - abs(x) * 0.73
        stem(
            [(x, 1.34, z), (x, 0.65, z - 0.04), (x, 0.31 + rng.uniform(-0.20, 0.12), z - 0.12)],
            [0.097, 0.096, 0.07],
            oak,
            6,
            smooth=False,
        )
    for x, y in [(1.03, -1.0), (0.64, -1.23), (-1.53, -2.22)]:
        block((x, y, -0.125), (0.62, 0.36, 0.54), deep, 0.035, rng.uniform(-0.8, 0.8))
    group = "RuinedMasonry-colonly"
    for x in [-1.36, 1.36]:
        block((x, 1.10, 0.70), (1.65, 0.61, 2.58), stone)
    block((0, 1.10, 0.17), (1.12, 0.60, 1.53), stone)
    block((0, 1.10, 2.19), (2.77, 0.62, 0.36), stone)
    rings([[(-1.8, y, 2.23), (1.8, y, 2.23), (0.5, y, 3.38), (-0.5, y, 3.38)] for y in [0.81, 1.4]], stone)
    for s, heights in [(-1, [5, 4, 3, 2, 2, 1]), (1, [4, 3, 2, 1])]:
        for j, h in enumerate(heights):
            top = 0.12 + (h - 0.5) * pitch
            block((s * 1.99, 0.55 - j * 0.48, (top - 0.58) / 2), (0.5, 0.50, top + 0.58), stone)


def chest(x, y, z, scale):
    s = scale
    block((x, y, z + 0.15 * s), (0.76 * s, 0.50 * s, 0.30 * s), oak, 0.035 * s)
    loft(
        (x, y, z),
        [(0.29 * s, 0.38 * s, 0.25 * s), (0.39 * s, 0.35 * s, 0.23 * s), (0.44 * s, 0.30 * s, 0.19 * s)],
        oak,
        8,
    )
    for side in [-1, 1]:
        block((x + 0.25 * s * side, y, z + 0.213 * s), (0.058 * s, 0.506 * s, 0.42 * s), iron, 0.017 * s)
    block((x, y - 0.256 * s, z + 0.28 * s), (0.13 * s, 0.036 * s, 0.12 * s), bronze, 0.015 * s)


def reef():
    global group
    for i, (x, y, rx, ry, top) in enumerate(
        [(-1.65, 0, 1.16, 0.99, 0.64), (0, 0.13, 1.20, 1.03, 1.25), (1.72, 0, 1.24, 1.14, 1.86)]
    ):
        outline = rock_shelf(x, y, rx, ry, -0.48, top, stone, 14, True)
        # Use the very same top contour for the walk surface and its edge bevel.
        group = "Footholds-colonly"
        rings(outline, stone)
        group = "Silhouette"
        for j in range(2 + i):
            lo = 0.10 + j * 0.38
            if lo < top - 0.18:
                rock_shelf(x - 0.06, y + 0.035, rx * 1.03, ry * 1.02, lo - 0.09, lo + 0.10, deep, 13, True)
    group = "ReefCache"
    pivots[group] = (1.72, 0, 1.86)
    chest(1.72, 0, 1.86, 1)


def briar(x, y, z, size, angle):
    # The leader and its forks share actual junctions; thorns taper from the stem.
    direction = Vector((cos(angle), sin(angle), 0))
    lateral = Vector((-direction.y, direction.x, 0))
    base = Vector((x, y, z))
    pts = [
        base,
        base + (direction * 0.25 + Vector((0, 0, 0.27))) * size,
        base + (direction * 0.48 + Vector((0, 0, 0.49))) * size,
        base + (direction * 0.71 + Vector((0, 0, 0.55))) * size,
    ]
    stem(pts, [s * size for s in [0.051, 0.035, 0.018, 0.003]], bark, 6)
    for i in [1, 2]:
        end = pts[i] + (lateral * (0.20 if i == 1 else -0.23) + Vector((0, 0, 0.26))) * size
        stem([pts[i], end], [0.025 * size, 0.004 * size], bark, 6)
        feather(end - (end - pts[i]) * 0.35, end + direction * 0.14 * size, 0.046 * size, leaf, 0.008)
        stem(
            [pts[i], pts[i] + (-direction * 0.06 + Vector((0, 0, 0.10))) * size],
            [0.018 * size, 0.002],
            cord,
            5,
        )


def outcrop():
    global group
    for x, y, rx, ry, h in [
        (0, 0, 1.46, 1.06, 1.35),
        (1.47, 0.27, 1.04, 0.80, 0.73),
        (-1.14, -0.23, 0.97, 0.70, 0.95),
        (0.58, -0.85, 0.64, 0.55, 0.41),
        (-1.64, 0.65, 0.68, 0.59, 0.53),
    ]:
        layers = rock_shelf(x, y, rx, ry, -0.36, h, stone, 11)
        group = "Erratics-colonly"
        rings(layers, stone)
        group = "Silhouette"
        # Shallow, broken lichen shelves cling to the actual top facets.
        top = layers[-1]
        for i in (1, 5, 8):
            c = Vector((x, y, sum(p[2] for p in top) / len(top)))
            a, b = Vector(top[i]), Vector(top[(i + 1) % len(top)])
            lift = Vector((0, 0, 0.018))
            surface(
                [c.lerp(a, 0.29) + lift, a + lift, b + lift, c.lerp(b, 0.52) + lift], [(0, 1, 2, 3)], lichen
            )
    for j in range(14):
        a = rng.uniform(0, tau)
        briar(rng.uniform(-0.8, 0.8), 0.60 + 0.16 * sin(j), 0.82, rng.uniform(0.63, 1.38), a)


def cairn():
    global group
    for i, (rx, ry, z, h) in enumerate(
        [
            (0.94, 0.8, -0.35, 0.53),
            (0.77, 0.63, 0.43, 1.02),
            (0.58, 0.46, 0.92, 1.36),
            (0.35, 0.32, 1.30, 1.57),
        ]
    ):
        layers = rock_shelf(-0.89 + i * 0.026, 0.03, rx, ry, z, h, deep if i % 2 == 0 else stone, 10)
        group = "CairnAndSpars-colonly"
        rings(layers, stone)
        group = "Silhouette"
        top = layers[-1]
        rings([top, [(x * 0.94 - 0.05, y * 0.97, z + 0.045) for x, y, z in top]], snow)
    for x in [0.32, 1.22, 2.12]:
        for sign in [-1, 1]:
            pts = [
                (x, -sign * 0.46, -0.20),
                (x + 0.02, 0, 0.72),
                (x + 0.09, sign * 0.32, 1.35),
                (x + 0.14, sign * 0.50, 1.67),
            ]
            stem(pts, [0.105, 0.11, 0.086, 0.003], oak, 8, smooth=False)
            group = "CairnAndSpars-colonly"
            stem(pts, [0.10, 0.10, 0.080, 0.005], oak, 6, smooth=False)
            group = "Silhouette"
        for z in [0.67, 0.74, 0.81]:
            loft((x + 0.02, 0, z), [(0, 0.152, 0.13), (0.037, 0.151, 0.13)], cord, 10)
    stem([(0.08, 0, 0.68), (1.18, 0, 0.74), (2.39, 0.02, 0.75)], [0.13, 0.12, 0.089], bark, 10)


def crystals():
    rock_shelf(0, 0, 0.89, 0.76, -0.20, 0.27, deep)
    for x, y, r, h, lean in [
        (0, 0.06, 0.27, 1.87, 0.19),
        (-0.43, 0.11, 0.18, 1.10, -0.30),
        (0.43, 0.15, 0.20, 1.30, 0.31),
        (0.19, -0.32, 0.17, 0.91, 0.19),
        (-0.32, -0.29, 0.13, 0.65, -0.18),
        (0.57, -0.20, 0.11, 0.55, 0.24),
    ]:
        layers = []
        turn = rng.uniform(0, tau)
        for t, k in [(0, 0.70), (0.18, 1), (0.78, 0.90), (1, 0.035)]:
            layers.append(
                [
                    (
                        x + lean * t + r * k * cos(turn + tau * j / 6),
                        y + 0.13 * t + r * k * sin(turn + tau * j / 6),
                        0.13 + h * t,
                    )
                    for j in range(6)
                ]
            )
        rings(layers, ice)
        for j in (1, 4):
            verts = [layers[k][n] for k, n in [(1, j), (1, (j + 1) % 6), (2, (j + 1) % 6), (2, j)]]
            centre = sum(map(Vector, verts), Vector()) * 0.25
            surface(
                [
                    Vector(v).lerp(centre, 0.08)
                    + Vector(
                        (cos(turn + tau * (j + 0.5) / 6) * 0.004, sin(turn + tau * (j + 0.5) / 6) * 0.004, 0)
                    )
                    for v in verts
                ],
                [(0, 1, 2, 3)],
                frost,
            )


def crate():
    half_x, half_y = 0.73, 0.52
    # End grain, recessed staves and hardware around a shut lid.
    for j in range(5):
        x = -0.584 + j * 0.292
        block((x, 0, 0.96), (0.286, 1.06, 0.115), oak, 0.015)
    for i in range(4):
        z = 0.145 + i * 0.216
        for s in [-1, 1]:
            block((0, s * (half_y - 0.025), z), (1.44, 0.09, 0.211), oak, 0.019)
            block((s * (half_x - 0.025), 0, z), (0.09, 0.94, 0.211), oak, 0.019)
    for x in [-0.49, 0.49]:
        for s in [-1, 1]:
            block((x, s * 0.54, 0.51), (0.078, 0.035, 0.97), iron, 0.011)
            for h in [0.13, 0.83]:
                ellipsoid((x, s * 0.562, h), (0.022, 0.010, 0.022), bronze, 8)
        block((x, 0, 1.024), (0.080, 1.096, 0.028), iron, 0.009)
    block((0, -0.565, 0.87), (0.16, 0.07, 0.18), bronze, 0.02)
    for side in [-1, 1]:
        pts = [
            (side * 0.74, 0.31, 0.04),
            (side * 0.75, -0.08, 0.42),
            (side * 0.74, -0.19, 0.78),
            (side * 0.66, -0.18, 1.06),
            (side * 0.31, 0.12, 1.07),
            (side * 0.10, 0.04, 1.055),
        ]
        stem(pts, [0.038, 0.032, 0.030, 0.026, 0.019, 0.004], bark, 7)
        for i in [1, 4]:
            a = Vector(pts[i])
            stem([a, a + Vector((0.07, -0.09, 0.09))], [0.024, 0.002], cord, 5)
        feather(pts[4], (side * 0.12, 0.27, 1.08), 0.055, leaf, 0.009)


def traveller():
    for s in [-1, 1]:
        x = s * 0.125
        loft(
            (x, 0, 0),
            [(0.025, 0.096, 0.12), (0.19, 0.10, 0.105), (0.46, 0.088, 0.084), (0.64, 0.11, 0.10)],
            hide,
        )
        loft(
            (x, -0.066, 0),
            [(0.003, 0.105, 0.167), (0.05, 0.108, 0.172), (0.112, 0.09, 0.15), (0.155, 0.074, 0.102)],
            felt,
        )
        loft((x, 0, 0.31), [(0, 0.094, 0.098), (0.038, 0.10, 0.102)], hide)
    loft(
        (0, 0, 0),
        [
            (0.43, 0.251, 0.172),
            (0.51, 0.263, 0.175),
            (0.93, 0.204, 0.151),
            (1.20, 0.257, 0.165),
            (1.36, 0.201, 0.125),
        ],
        shirt,
        28,
        0.09,
        True,
    )
    loft((0, 0, 0), [(0.89, 0.220, 0.166), (0.96, 0.218, 0.169)], hide, 24)
    block((0, -0.169, 0.921), (0.089, 0.028, 0.061), bronze, 0.009)
    # An open mantle with fluted drape, a front slit and an uneven travelling hem.
    layers = []
    for z, rx, ry in [
        (0.51, 0.353, 0.226),
        (0.74, 0.331, 0.220),
        (1.14, 0.292, 0.190),
        (1.34, 0.292, 0.178),
        (1.43, 0.134, 0.120),
    ]:
        row = []
        for j in range(35):
            a = -1.28 + j * (tau - 0.54) / 34
            f = 1 + (0.055 * cos(9 * a + z) + 0.035 * sin(6 * a - z))
            row.append(
                (
                    rx * f * cos(a),
                    ry * f * sin(a),
                    z + (0.06 * sin(3 * a) + 0.13 * max(0, -sin(a))) * max(0, 1.36 - z),
                )
            )
        layers.append(row)
    outer = [v for row in layers for v in row]
    inside = [(x * 0.977, y * 0.977, z + 0.003) for x, y, z in outer]
    faces = [
        (i * 35 + j, i * 35 + j + 1, (i + 1) * 35 + j + 1, (i + 1) * 35 + j)
        for i in range(4)
        for j in range(34)
    ]
    offset = len(outer)
    border = list(range(35)) + [i * 35 + 34 for i in range(1, 5)] + list(range(173, 139, -1)) + [105, 70, 35]
    surface(
        outer + inside,
        faces
        + [tuple(i + offset for i in reversed(f)) for f in faces]
        + [(a, b, b + offset, a + offset) for a, b in zip(border, border[1:] + border[:1])],
        wool,
        True,
    )
    loft(
        (0, 0, 0),
        [(1.25, 0.31, 0.19), (1.31, 0.30, 0.19), (1.43, 0.16, 0.12), (1.46, 0.13, 0.11)],
        wool,
        28,
        0.06,
        True,
    )
    for s in [-1, 1]:
        wrist = (s * 0.313, -0.115, 0.91 if s == -1 else 0.98)
        stem([(s * 0.203, 0, 1.30), (s * 0.285, -0.012, 1.10), wrist], [0.12, 0.091, 0.063], wool)
        ellipsoid(wrist, (0.063, 0.052, 0.077), hide)
    stem(
        [(-0.20, -0.115, 1.39), (-0.04, -0.194, 1.22), (0.17, -0.19, 0.99), (0.246, -0.14, 0.85)],
        [0.025, 0.027, 0.027, 0.024],
        hide,
        8,
        flat=0.48,
    )
    block((0.24, -0.12, 0.80), (0.21, 0.13, 0.20), hide, 0.041, -0.26)
    block((0.24, -0.18, 0.835), (0.18, 0.035, 0.088), felt, 0.018, -0.26)
    loft((0, 0, 0), [(1.35, 0.119, 0.10), (1.44, 0.107, 0.092), (1.52, 0.098, 0.09)], shirt)
    ellipsoid((0, -0.009, 1.558), (0.139, 0.124, 0.170), skin, 20)
    for s in [-1, 1]:
        ellipsoid((s * 0.129, -0.01, 1.55), (0.029, 0.030, 0.045), skin)
        ellipsoid((s * 0.053, -0.119, 1.581), (0.020, 0.009, 0.010), eye, 10)
        stem(
            [(s * 0.018, -0.128, 1.605), (s * 0.062, -0.121, 1.610), (s * 0.091, -0.099, 1.603)],
            [0.008, 0.012, 0.005],
            felt,
            7,
        )
    stem([(0, -0.112, 1.60), (0, -0.142, 1.553), (0, -0.153, 1.539)], [0.016, 0.022, 0.012], skin)
    loft(
        (0, -0.041, 0),
        [(1.404, 0.052, 0.045), (1.447, 0.097, 0.073), (1.50, 0.11, 0.092)],
        felt,
        18,
        0.08,
        True,
    )
    hat = []
    for z, rx, ry, shift in [
        (1.645, 0.14, 0.13, 0),
        (1.659, 0.32, 0.261, 0),
        (1.688, 0.313, 0.259, 0),
        (1.722, 0.177, 0.153, 0),
        (1.82, 0.141, 0.121, 0.016),
        (1.891, 0.085, 0.075, 0.055),
        (1.881, 0.040, 0.042, 0.102),
    ]:
        layer = []
        for j in range(32):
            a = tau * j / 32
            curl = (0.023 * sin(2 * a - 0.3) + 0.013 * cos(3 * a)) * (rx / 0.32) ** 2
            layer.append((shift + rx * cos(a), ry * sin(a), z + curl))
        hat.append(layer)
    rings(hat, felt, True)
    ellipsoid((-0.058, -0.148, 1.371), (0.029, 0.016, 0.030), bronze, 12)
    for j in range(22):
        a = -1.22 + j * (tau - 0.67) / 21
        hem = 0.51 + (0.06 * sin(3 * a) + 0.13 * max(0, -sin(a))) * 0.85
        r = 1 + 0.053 * cos(9 * a + 0.52) + 0.035 * sin(6 * a - 0.52)
        centre = (0.354 * r * cos(a), 0.228 * r * sin(a), hem + 0.066)
        ellipsoid(centre, (0.007, 0.007, 0.010), cord, 7)
    loft((0, 0, 0), [(1.72, 0.176, 0.154), (1.751, 0.167, 0.146)], hide, 26)
    block((-0.10, -0.126, 1.738), (0.049, 0.024, 0.030), bronze, 0.006, -0.5)
    x, y = -0.314, -0.115
    stem(
        [
            (x - 0.065, y, 0.759),
            (x - 0.055, y, 0.849),
            (x, y, 0.902),
            (x + 0.056, y, 0.85),
            (x + 0.065, y, 0.759),
        ],
        [0.009] * 5,
        iron,
        7,
    )
    loft(
        (x, y, 0),
        [(0.553, 0.066, 0.066), (0.584, 0.085, 0.085), (0.735, 0.075, 0.075), (0.766, 0.038, 0.038)],
        glow,
        8,
    )
    for j in range(4):
        a = tau * j / 4
        stem(
            [(x + 0.08 * cos(a), y + 0.08 * sin(a), 0.571), (x + 0.074 * cos(a), y + 0.074 * sin(a), 0.735)],
            [0.009, 0.009],
            iron,
            6,
        )
    for z in [0.548, 0.726]:
        loft((x, y, z), [(0, 0.089, 0.089), (0.032, 0.086, 0.086), (0.056, 0.051, 0.051)], bronze, 8)


def stag():
    global group
    # One tapered chest and flank. The raised withers lead into the mane.
    stem(
        [
            (0, 0.70, 1.01),
            (0, 0.54, 1.03),
            (0, 0.29, 1.04),
            (0, -0.06, 1.08),
            (0, -0.37, 1.11),
            (0, -0.54, 1.20),
        ],
        [(0.085, 0.14), (0.224, 0.304), (0.24, 0.293), (0.237, 0.31), (0.249, 0.345), (0.168, 0.242)],
        ivory,
        24,
    )
    # The head and upper neck pivot at the base of the neck.  The interaction
    # can lower and incline this whole group while keeping its feet planted.
    group = "Head"
    pivots[group] = (0, -0.58, 1.40)
    stem(
        [(0, -0.39, 1.14), (0, -0.53, 1.33), (0, -0.63, 1.51), (0, -0.76, 1.69)],
        [(0.204, 0.235), (0.183, 0.227), (0.137, 0.166), (0.105, 0.120)],
        ivory,
        20,
    )
    for j in range(9):
        s = (j - 4) / 4
        stem(
            [
                (s * 0.111, -0.67 + 0.04 * abs(s), 1.51),
                (s * 0.136, -0.67, 1.34),
                (s * 0.115, -0.65, 1.20 + 0.10 * abs(s)),
            ],
            [0.032, 0.036, 0.003],
            mane,
            7,
        )
    stem(
        [(0, -0.68, 1.70), (0, -0.77, 1.75), (0, -0.90, 1.73), (0, -1.01, 1.68), (0, -1.10, 1.67)],
        [(0.10, 0.125), (0.145, 0.148), (0.123, 0.112), (0.078, 0.087), (0.064, 0.059)],
        ivory,
        18,
    )
    ellipsoid((0, -1.104, 1.685), (0.065, 0.039, 0.038), ebony, 14)
    group = "Silhouette"
    stem(
        [(0, 0.57, 1.16), (0, 0.72, 1.11), (0, 0.78, 0.97), (0, 0.80, 0.89)],
        [0.062, 0.077, 0.048, 0.008],
        ivory,
        12,
    )
    for s in [-1, 1]:
        group = "Head"
        ellipsoid((s * 0.118, -0.879, 1.758), (0.022, 0.030, 0.021), eye)
        stem(
            [(s * 0.126, -0.84, 1.792), (s * 0.11, -0.885, 1.795), (s * 0.094, -0.91, 1.787)],
            [0.009, 0.013, 0.006],
            mane,
            7,
        )
        ear = [(s * 0.089, -0.70, 1.81), (s * 0.194, -0.65, 1.885), (s * 0.28, -0.60, 1.955)]
        stem(ear, [0.037, (0.049, 0.078), 0.005], ivory, 12)
        stem(
            [(s * 0.133, -0.708, 1.85), (s * 0.195, -0.682, 1.895), (s * 0.25, -0.628, 1.935)],
            [0.012, 0.032, 0.002],
            mane,
            8,
        )
        x = s * 0.17
        for hind in [False, True]:
            y = (0.44 if hind else -0.38) + s * (0.06 if hind else 0.037)
            # Each leg is its own mesh, rooted at the hip.  The game animates
            # these four pivots in alternating pairs while the stag runs.
            group = ("LegHind" if hind else "LegFront") + ("Right" if s > 0 else "Left")
            pivots[group] = (x, y, 1.10)
            pts = [
                (x, y, 1.10),
                (x * 1.03, y + (-0.13 if hind else 0.035), 0.81),
                (x * 1.06, y + (0.14 if hind else 0.014), 0.51),
                (x * 1.06, y + (0.085 if hind else -0.004), 0.16),
                (x * 1.07, y + (0.043 if hind else -0.04), 0.095),
            ]
            stem(
                pts,
                [(0.117, 0.142) if hind else (0.091, 0.112), (0.087, 0.102), (0.047, 0.053), 0.031, 0.040],
                ivory,
                12,
            )
            px, py, _ = pts[-1]
            for split in [-1, 1]:
                loft(
                    (px + split * 0.023, py - 0.026, 0),
                    [(0.002, 0.027, 0.059), (0.04, 0.03, 0.063), (0.092, 0.021, 0.034)],
                    ebony,
                    10,
                )
        group = "Head"
        ant = [
            (s * 0.089, -0.731, 1.83),
            (s * 0.144, -0.677, 1.99),
            (s * 0.265, -0.49, 2.10),
            (s * 0.397, -0.24, 2.19),
            (s * 0.46, 0.024, 2.30),
            (s * 0.52, 0.19, 2.40 + s * 0.025),
        ]
        stem(ant, [0.044, 0.049, 0.045, 0.040, 0.025, 0.003], horn, 10)
        for k, end in [
            (1, (s * 0.24, -0.86, 2.20)),
            (2, (s * 0.33, -0.54, 2.34)),
            (3, (s * 0.48, -0.28, 2.45)),
            (4, (s * 0.54, 0.025, 2.52)),
        ]:
            base = Vector(ant[k])
            tip = Vector(end)
            stem(
                [base, base.lerp(tip, 0.52) + Vector((s * 0.018, -0.021, 0)), tip],
                [0.034, 0.022, 0.002],
                horn,
                9,
            )
    group = "Silhouette"


def bird():
    global group
    stem(
        [(0, 0.365, 0.36), (0, 0.19, 0.38), (0, -0.04, 0.41), (0, -0.21, 0.51), (0, -0.24, 0.58)],
        [(0.047, 0.067), (0.130, 0.125), (0.143, 0.166), (0.108, 0.132), (0.093, 0.096)],
        raven,
        18,
    )
    ellipsoid((0, -0.255, 0.576), (0.111, 0.127, 0.115), raven, 18)
    stem(
        [(0, -0.32, 0.577), (0, -0.395, 0.576), (0, -0.480, 0.56), (0, -0.534, 0.542)],
        [(0.069, 0.048), (0.051, 0.036), (0.022, 0.021), (0.003, 0.004)],
        quill,
        10,
    )
    for s in [-1, 1]:
        ellipsoid((s * 0.095, -0.303, 0.60), (0.013, 0.018, 0.016), eye)
        ellipsoid((s * 0.106, -0.310, 0.606), (0.003, 0.004, 0.004), cord, 8)
        stem(
            [(s * 0.076, 0.015, 0.31), (s * 0.078, 0.039, 0.185), (s * 0.101, -0.019, 0.041)],
            [0.026, 0.021, 0.013],
            ebony,
            8,
        )
        for j in [-1, 0, 1]:
            stem(
                [
                    (s * 0.101, -0.019, 0.041),
                    (s * 0.101 + j * 0.032, -0.085, 0.025),
                    (s * 0.101 + j * 0.051, -0.133, 0.006),
                ],
                [0.014, 0.010, 0.002],
                ebony,
                7,
            )
        stem(
            [(s * 0.101, -0.015, 0.03), (s * 0.098, 0.046, 0.017), (s * 0.098, 0.074, 0.006)],
            [0.011, 0.008, 0.002],
            ebony,
            7,
        )
    for j in range(-3, 4):
        x = 0.025 * j
        stem(
            [(x, -0.294, 0.518), (x * 1.12, -0.304, 0.472), (x * 1.18, -0.307, 0.416 + 0.009 * abs(j))],
            [0.022, 0.019, 0.002],
            wing if abs(j) % 2 else raven,
            7,
        )
    for i in range(-3, 4):
        feather((i * 0.015, 0.18, 0.42), (i * 0.033, 0.58 - 0.037 * abs(i), 0.265), 0.038, quill)
    for s, label in [(-1, "WingLeft"), (1, "WingRight")]:
        group = label
        pivots[group] = (s * 0.093, -0.10, 0.48)
        # Shingled flight feathers share a shoulder pivot with the shorter coverts.
        for j in range(8):
            t = j / 7
            feather(
                (s * (0.11 + 0.125 * t), -0.113 + 0.091 * t, 0.478 - 0.018 * t),
                (s * (0.28 + 0.30 * t), 0.395 - 0.31 * t, 0.341 + 0.038 * t),
                0.051,
                quill,
                0.016,
            )
        for j in range(6):
            t = j / 5
            feather(
                (s * 0.105, -0.136 + 0.045 * t, 0.507),
                (s * (0.23 + 0.225 * t), 0.23 - 0.19 * t, 0.414),
                0.060,
                wing if j % 3 == 0 else raven,
                0.023,
            )
        for j in [1, 3, 5, 7]:
            t = j / 7
            stem(
                [
                    (s * (0.16 + 0.13 * t), 0.007 + 0.027 * t, 0.462),
                    (s * (0.258 + 0.25 * t), 0.313 - 0.24 * t, 0.374 + 0.03 * t),
                ],
                [0.004, 0.0015],
                wing,
                5,
            )
        stem(
            [(s * 0.088, -0.142, 0.479), (s * 0.163, -0.107, 0.486), (s * 0.254, -0.049, 0.468)],
            [0.064, 0.07, 0.045],
            raven,
            10,
            flat=0.72,
        )


def moths():
    # Five individual moths drift around one pivot; broad forewings read at field zoom.
    for x, y, z, s, a in [
        (0, 0, 1.05, 1, 0.32),
        (0.42, 0.06, 1.29, 0.55, -0.75),
        (-0.37, -0.16, 1.17, 0.66, 0.97),
        (0.16, -0.34, 0.83, 0.60, -0.45),
        (-0.25, 0.27, 1.48, 0.47, -1.4),
    ]:

        def point(u, v, h):
            return (x + s * (u * cos(a) - v * sin(a)), y + s * (u * sin(a) + v * cos(a)), z + s * h)

        stem(
            [point(0, -0.08, 0.02), point(0, 0, 0.01), point(0, 0.12, -0.018)],
            [0.027 * s, 0.035 * s, 0.010 * s],
            glow,
            10,
        )
        for sign in [-1, 1]:
            for rear, mat in [(True, cord), (False, moth)]:
                outline = (
                    [
                        (0, -0.01, 0.015),
                        (0.14, -0.005, 0.10),
                        (0.204, 0.06, 0.12),
                        (0.12, 0.149, 0.051),
                        (0.041, 0.12, 0.01),
                    ]
                    if rear
                    else [
                        (0, -0.046, 0.01),
                        (0.17, -0.146, 0.128),
                        (0.285, -0.15, 0.206),
                        (0.256, -0.033, 0.174),
                        (0.109, 0.061, 0.07),
                    ]
                )
                top = [Vector(point(sign * u, v, h)) for u, v, h in outline]
                rings([[p - Vector((0, 0, 0.009 * s)) for p in top], top], mat)
            for tip in [(sign * 0.24, -0.12, 0.177), (sign * 0.21, -0.07, 0.142)]:
                stem([point(sign * 0.035, -0.056, 0.034), point(*tip)], [0.008 * s, 0.003 * s], cord, 6)
            stem(
                [
                    point(sign * 0.012, -0.062, 0.024),
                    point(sign * 0.044, -0.109, 0.05),
                    point(sign * 0.067, -0.125, 0.071),
                ],
                [0.006 * s, 0.004 * s, 0.001 * s],
                bronze,
                5,
            )


SCULPTS = [
    ("sandstone_quarry_arch", arch),
    ("canal_village_ruin", house),
    ("river_reef_platform", reef),
    ("moss_thorn_outcrop", outcrop),
    ("frost_cairn_chevaux", cairn),
    ("frost_crystal_cluster", crystals),
    ("vine_supply_crate", crate),
    ("npc_friendly", traveller),
    ("valley_stag", stag),
    ("watch_raven", bird),
    ("lantern_wisp", moths),
]
requested = set(sys.argv[sys.argv.index("--") + 1 :]) if "--" in sys.argv else set()
for filename, sculpt in SCULPTS:
    if requested and filename not in requested:
        continue
    export(filename, sculpt)
