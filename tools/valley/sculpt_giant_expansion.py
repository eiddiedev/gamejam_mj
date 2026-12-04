"""Sculpt 6 TRUE 15m Titan-scale Giant-clan War & Life relics matching the existing valley giant style.
Run with Blender: blender -b -P tools/valley/sculpt_giant_expansion.py

- Reuses the exact embedded colour + normal PBR material library from teammates' refined giant_*.glb
  assets (BlackIron, Iron, Bronze, Patina, Oak, SplitWood, Hide, Soot) so hue, surface grain,
  roughness, metallic response, and normal detail match seamlessly.
- ZERO embedded ground rocks/boulders — every relic sits cleanly on valley terrain with no rock clipping.
- True 15m Giant-clan scale (3.4m - 6.6m tall, 2x - 3.7x taller than the 1.8m Watcher) for unmistakable
  monumental silhouette and climbable/walk-in interactive gameplay.
"""

from math import cos, pi, sin, sqrt, tau
from pathlib import Path
import random

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
GIANTS = ROOT / "assets/maps/valley/giants"
SOURCE_GLBS = [
    GIANTS / "giant_cauldron.glb",
    GIANTS / "giant_millstone.glb",
    GIANTS / "giant_oar.glb",
    GIANTS / "giant_shield.glb",
    GIANTS / "giant_war_horn.glb",
]

rng = random.Random()
mat_library = {}


def load_teammate_material_library():
    """Import the exact refined materials (with packed colour + normal maps) from existing giant GLBs."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for src in SOURCE_GLBS:
        if not src.exists():
            continue
        before = set(bpy.data.materials)
        bpy.ops.import_scene.gltf(filepath=str(src))
        for m in list(bpy.data.materials):
            if m not in before:
                base_name = m.name.split(".")[0]
                if base_name not in mat_library:
                    m.name = base_name
                    m.use_fake_user = True
                    mat_library[base_name] = m
        for obj in list(bpy.context.scene.objects):
            bpy.data.objects.remove(obj, do_unlink=True)
        for mesh in list(bpy.data.meshes):
            if mesh.users == 0:
                bpy.data.meshes.remove(mesh)
    print("Loaded teammate material library:", sorted(mat_library.keys()))


def clear_scene():
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def get_mat(name):
    if name in mat_library:
        return mat_library[name]
    raise KeyError(f"Material {name} not found in teammate library: {list(mat_library.keys())}")


class SculptBuilder:
    """Procedural high-craft mesh builder with organic bevels, weathering, and box-projected UVs."""

    def __init__(self, seed_name, uniform_scale=1.0):
        rng.seed(seed_name)
        self.buckets = {}
        self.uniform_scale = uniform_scale

    def _add(self, mat_name, verts, faces, smooth=False):
        s = self.uniform_scale
        self.buckets.setdefault(mat_name, []).append(
            ([Vector(v) * s for v in verts], list(faces), smooth)
        )

    def rings(self, layers, mat_name, smooth=False, cap_start=True, cap_end=True):
        n = len(layers[0])
        verts = [Vector(v) for layer in layers for v in layer]
        faces = []
        if cap_start:
            faces.append(tuple(reversed(range(n))))
        for i in range(len(layers) - 1):
            for j in range(n):
                a = i * n + j
                b = i * n + (j + 1) % n
                faces.append((a, b, b + n, a + n))
        if cap_end:
            faces.append(tuple(range((len(layers) - 1) * n, len(layers) * n)))
        self._add(mat_name, verts, faces, smooth)

    def transformed_rings(self, layers, mat_name, xform, smooth=False, cap_start=True, cap_end=True):
        xlayers = [[xform @ Vector(v) for v in layer] for layer in layers]
        self.rings(xlayers, mat_name, smooth, cap_start, cap_end)

    def tube(self, points, radii, mat_name, sides=16, flat=1.0, expand=0.0, smooth=True, cap_start=True, cap_end=True):
        pts = [Vector(p) for p in points]
        layers = []
        side = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if t.length < 1e-6:
                t = Vector((0, 0, 1))
            if side is None:
                ref = Vector((1, 0, 0)) if abs(t.x) < 0.88 else Vector((0, 1, 0))
                side = t.cross(ref).normalized()
            else:
                side = (side - t * side.dot(t)).normalized()
            up = t.cross(side).normalized()
            r = radii[i]
            rx, ry = r if isinstance(r, tuple) else (r, r * flat)
            layer = []
            for j in range(sides):
                ang = tau * j / sides
                w = 1.0 + expand * (0.62 * sin(ang * 3 + 0.35 * i) + 0.32 * cos(ang * 5 - 0.22 * i))
                layer.append(p + (side * (rx * cos(ang)) + up * (ry * sin(ang))) * w)
            layers.append(layer)
        self.rings(layers, mat_name, smooth, cap_start, cap_end)

    def block(self, center, size, mat_name, bevel=0.04, rot=(0.0, 0.0, 0.0), jitter=0.0, smooth=False):
        w, d, h = (s * 0.5 for s in size)
        e = min(w * 0.32, d * 0.32, h * 0.32, bevel)
        cuts = [e * rng.uniform(0.75, 1.32) for _ in range(4)]
        xf = Matrix.Translation(Vector(center)) @ Euler(rot, "XYZ").to_matrix().to_4x4()
        layers = []
        for hz, inset in [(-h, e * 0.65), (-h + e, 0.0), (h - e, 0.0), (h, e * 0.78)]:
            a, b = w - inset, d - inset
            outline = [
                (-a + cuts[0], -b),
                (a - cuts[1], -b),
                (a, -b + cuts[1]),
                (a, b - cuts[2]),
                (a - cuts[2], b),
                (-a + cuts[3], b),
                (-a, b - cuts[3]),
                (-a, -b + cuts[0]),
            ]
            layer = []
            for u, v in outline:
                jx = rng.uniform(-jitter, jitter) if jitter else 0.0
                jy = rng.uniform(-jitter, jitter) if jitter else 0.0
                jz = rng.uniform(-jitter, jitter) if jitter else 0.0
                layer.append(xf @ Vector((u + jx, v + jy, hz + jz)))
            layers.append(layer)
        self.rings(layers, mat_name, smooth)

    def rivet(self, pos, radius, normal, mat_name="Bronze", segs=10):
        n = Vector(normal).normalized()
        ref = Vector((1, 0, 0)) if abs(n.x) < 0.85 else Vector((0, 1, 0))
        u = n.cross(ref).normalized()
        v = n.cross(u).normalized()
        c = Vector(pos)
        layers = []
        for h, sc in [(-0.008, 1.0), (radius * 0.35, 0.92), (radius * 0.62, 0.56), (radius * 0.72, 0.12)]:
            layers.append([c + n * h + (u * cos(tau * j / segs) + v * sin(tau * j / segs)) * (radius * sc) for j in range(segs)])
        self.rings(layers, mat_name, smooth=True)

    def build_and_export(self, filename, uv_scale=0.45):
        clear_scene()
        z_min = min(
            v.z
            for pieces in self.buckets.values()
            for verts, _, _ in pieces
            for v in verts
        )
        z_shift = Vector((0.0, 0.0, -z_min))

        all_v = []
        for mat_name, pieces in self.buckets.items():
            vs, fs, smooth_flags = [], [], []
            for verts, faces, sm in pieces:
                off = len(vs)
                shifted = [v + z_shift for v in verts]
                vs.extend(shifted)
                all_v.extend(shifted)
                fs.extend(tuple(i + off for i in f) for f in faces)
                smooth_flags.extend([sm] * len(faces))

            mesh = bpy.data.meshes.new(mat_name)
            mesh.from_pydata(vs, [], fs)
            mesh.materials.append(get_mat(mat_name))
            for poly, sm in zip(mesh.polygons, smooth_flags):
                poly.use_smooth = sm

            bm = bmesh.new()
            bm.from_mesh(mesh)
            bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
            bm.to_mesh(mesh)
            bm.free()
            mesh.update()

            uv_layer = mesh.uv_layers.new(name="UVMap")
            for poly in mesh.polygons:
                n = poly.normal
                ax = max(range(3), key=lambda k: abs(n[k]))
                for li in poly.loop_indices:
                    co = mesh.vertices[mesh.loops[li].vertex_index].co
                    if ax == 0:
                        uv = (co.y * uv_scale, co.z * uv_scale)
                    elif ax == 1:
                        uv = (co.x * uv_scale, co.z * uv_scale)
                    else:
                        uv = (co.x * uv_scale, co.y * uv_scale)
                    uv_layer.uv[li].vector = uv

            ob = bpy.data.objects.new(mat_name, mesh)
            bpy.context.collection.objects.link(ob)

        out_path = GIANTS / filename
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_animations=False,
            export_cameras=False,
            export_lights=False,
        )
        xs = [v.x for v in all_v]
        ys = [v.y for v in all_v]
        zs = [v.z for v in all_v]
        tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == "MESH")
        print(
            f"Exported {filename}: {tris} tris, {len(self.buckets)} mats, "
            f"size=({max(xs)-min(xs):.2f} x {max(ys)-min(ys):.2f} x {max(zs)-min(zs):.2f} m)"
        )


# ==============================================================================
# 1. TITAN SIEGE WAR DRUM (giant_war_drum.glb) — ~4.7 x 4.5 x 3.6 m (ZERO ROCKS!)
# ==============================================================================
def build_giant_war_drum():
    b = SculptBuilder("giant_war_drum", uniform_scale=1.65)
    tilt = Matrix.Translation((0.0, 0.0, 1.18)) @ Euler((0.44, 0.12, 0.18), "XYZ").to_matrix().to_4x4()

    stave_n = 20
    half_len = 0.74
    for i in range(stave_n):
        a0 = tau * (i + 0.03) / stave_n
        a1 = tau * (i + 0.97) / stave_n
        stave_layers = []
        for s in range(7):
            u = -1.0 + 2.0 * s / 6.0
            z = u * half_len
            belly = 1.24 + 0.14 * (1.0 - u * u)
            inner = belly - 0.14
            stave_layers.append([
                (inner * cos(a0), inner * sin(a0), z),
                (belly * cos(a0), belly * sin(a0), z),
                (belly * cos(a1), belly * sin(a1), z),
                (inner * cos(a1), inner * sin(a1), z),
            ])
        b.transformed_rings(stave_layers, "Oak" if i % 5 != 0 else "SplitWood", tilt, smooth=False)

    for hz, rad in [(-0.58, 1.31), (0.0, 1.40), (0.58, 1.31)]:
        hoop_layers = []
        for dz, dr in [(-0.075, 0.0), (-0.062, 0.048), (0.062, 0.048), (0.075, 0.0)]:
            hoop_layers.append([((rad + dr) * cos(tau * j / 36), (rad + dr) * sin(tau * j / 36), hz + dz) for j in range(36)])
        b.transformed_rings(hoop_layers, "BlackIron", tilt, smooth=True, cap_start=False, cap_end=False)
        for j in range(16):
            ang = tau * j / 16.0
            p = tilt @ Vector(((rad + 0.046) * cos(ang), (rad + 0.046) * sin(ang), hz))
            n = (tilt.to_3x3() @ Vector((cos(ang), sin(ang), 0.0))).normalized()
            b.rivet(p, 0.048, n, "Bronze" if j % 2 == 0 else "Patina", 8)

    for end_sign in [-1.0, 1.0]:
        ez = end_sign * (half_len + 0.02)
        head_layers = []
        for frac, sag in [(1.0, -0.02), (0.82, 0.015), (0.48, 0.03), (0.14, 0.035)]:
            r = 1.25 * frac
            head_layers.append([
                (r * cos(tau * j / 28), r * sin(tau * j / 28), ez + end_sign * (sag + 0.012 * sin(j * 2.7)))
                for j in range(28)
            ])
        b.transformed_rings(head_layers, "Hide", tilt, smooth=True)
        rim_pts = [tilt @ Vector((1.27 * cos(tau * j / 32), 1.27 * sin(tau * j / 32), ez - end_sign * 0.03)) for j in range(33)]
        b.tube(rim_pts, [0.055] * 33, "Bronze", sides=10, smooth=True)
        if end_sign > 0:
            boss_layers = []
            for rr, dh in [(0.36, 0.0), (0.33, 0.04), (0.19, 0.095), (0.04, 0.13)]:
                boss_layers.append([(rr * cos(tau * j / 18), rr * sin(tau * j / 18), ez + 0.03 + dh) for j in range(18)])
            b.transformed_rings(boss_layers, "Bronze", tilt, smooth=True)
            for rot_z in [0.0, pi * 0.5]:
                p0 = tilt @ Vector((0.38 * cos(rot_z), 0.38 * sin(rot_z), ez + 0.04))
                p1 = tilt @ Vector((-0.38 * cos(rot_z), -0.38 * sin(rot_z), ez + 0.04))
                b.tube([p0, (p0 + p1) * 0.5 + tilt.to_3x3() @ Vector((0, 0, 0.08)), p1], [0.032, 0.042, 0.032], "Patina", 8)

    lace_pts = []
    for j in range(17):
        ang = tau * j / 16.0
        zz = 0.64 if j % 2 == 0 else -0.64
        lace_pts.append(tilt @ Vector((1.35 * cos(ang), 1.35 * sin(ang), zz)))
    b.tube(lace_pts, [0.032] * len(lace_pts), "Hide", sides=8, smooth=True)

    # Heavy oak siege-cradle sled runners + iron strapping (clean ground contact, ZERO rocks!)
    for sx in [-1.14, 1.14]:
        b.block((sx, 0.0, 0.24), (0.36, 2.35, 0.38), "Oak", 0.05, (0.0, 0.0, 0.06 * sx))
        b.tube([(sx, -0.82, 0.20), (sx * 0.90, -0.38, 0.96)], [0.15, 0.13], "SplitWood", 8, smooth=False)
        b.tube([(sx, 0.88, 0.20), (sx * 0.90, 0.35, 0.88)], [0.15, 0.13], "SplitWood", 8, smooth=False)
        for sy in [-0.88, 0.88]:
            b.block((sx, sy, 0.38), (0.42, 0.28, 0.14), "BlackIron", 0.03)
    # Cross-tie beams joining the two sleds
    for sy in [-0.72, 0.72]:
        b.block((0.0, sy, 0.22), (2.28, 0.24, 0.22), "Oak", 0.04)

    # Colossal leaning war-mallet (taller than the player!)
    m_pts = [Vector((-1.52, -1.18, 0.06)), Vector((-0.90, -0.66, 0.82)), Vector((-0.26, -0.14, 1.62))]
    b.tube(m_pts, [0.09, 0.10, 0.115], "Oak", 10, smooth=True)
    b.tube([Vector((-0.38, -0.22, 1.48)), Vector((-0.16, -0.04, 1.74))], [0.24, 0.26], "Hide", 14, smooth=True)
    b.tube([Vector((-0.27, -0.13, 1.61)), Vector((-0.26, -0.12, 1.62))], [0.28, 0.28], "Bronze", 14, smooth=True)

    b.build_and_export("giant_war_drum.glb")


# ==============================================================================
# 2. TITAN BROKEN SPEAR (giant_broken_spear.glb) — ~3.8 x 4.4 x 6.4 m (ZERO ROCKS!)
# ==============================================================================
def build_giant_broken_spear():
    b = SculptBuilder("giant_broken_spear", uniform_scale=1.78)
    # Plunged straight into valley earth at dramatic 30 deg diagonal angle (ZERO bedrock chunks!)
    spear_xf = Matrix.Translation((0.0, 0.0, 0.0)) @ Euler((0.36, -0.26, 0.42), "XYZ").to_matrix().to_4x4()

    # Broad forged Iron leaf spearhead rising boldly straight out of the earth (z = 0.0 .. 1.85)
    blade_layers = []
    blade_profile = [
        (0.00, 0.28, 0.068),
        (0.42, 0.50, 0.098),
        (0.88, 0.56, 0.112),
        (1.32, 0.44, 0.098),
        (1.66, 0.24, 0.082),
        (1.86, 0.18, 0.080),
    ]
    xs = [-1.0, -0.62, -0.22, 0.0, 0.22, 0.62, 1.0]
    ys = [0.0, 0.65, 1.0, 0.72, 1.0, 0.65, 0.0]
    for z, hw, th in blade_profile:
        row = [(hw * x, th * y, z) for x, y in zip(xs, ys)]
        row += [(hw * x, -th * y, z) for x, y in reversed(list(zip(xs[1:-1], ys[1:-1])))]
        blade_layers.append(row)
    b.transformed_rings(blade_layers, "Iron", spear_xf, smooth=False)

    # Raised bronze medial fuller ridge & winged spear-lugs
    ridge_pts = [spear_xf @ Vector((0.0, 0.0, z)) for z in [0.04, 0.68, 1.32, 1.84]]
    b.tube(ridge_pts, [0.055, 0.095, 0.088, 0.10], "Bronze", sides=10, flat=0.75, smooth=True)
    for side in [-1.0, 1.0]:
        lug = [
            spear_xf @ Vector((side * 0.18, 0.0, 1.86)),
            spear_xf @ Vector((side * 0.56, 0.0, 1.98)),
            spear_xf @ Vector((side * 0.82, 0.0, 2.20)),
        ]
        b.tube(lug, [0.09, 0.075, 0.022], "BlackIron", sides=8, flat=0.65, smooth=False)

    # Heavy riveted socket collar
    sock_pts = [spear_xf @ Vector((0.0, 0.0, z)) for z in [1.82, 2.10, 2.40, 2.55]]
    b.tube(sock_pts, [0.185, 0.215, 0.205, 0.188], "BlackIron", sides=18, smooth=True)
    for hz in [1.98, 2.22, 2.44]:
        ring_pts = [spear_xf @ Vector((0.225 * cos(tau * j / 20), 0.225 * sin(tau * j / 20), hz)) for j in range(21)]
        b.tube(ring_pts, [0.032] * 21, "Bronze" if hz != 2.22 else "Patina", 8, smooth=True)
        for j in range(6):
            ang = tau * j / 6.0 + 0.3
            p = spear_xf @ Vector((0.212 * cos(ang), 0.212 * sin(ang), hz + 0.06))
            n = (spear_xf.to_3x3() @ Vector((cos(ang), sin(ang), 0.0))).normalized()
            b.rivet(p, 0.040, n, "Bronze", 8)

    # Towering oak spear-shaft rising to a dramatic splintered break (~6.4m total height!)
    shaft_pts = [spear_xf @ Vector((0.0, 0.0, z)) for z in [2.48, 2.95, 3.42, 3.78]]
    b.tube(shaft_pts, [0.168, 0.162, 0.156, 0.150], "Oak", sides=16, expand=0.04, smooth=True)
    for k in range(7):
        ang = tau * k / 7.0 + rng.uniform(-0.12, 0.12)
        h_extra = rng.uniform(0.26, 0.65)
        p0 = spear_xf @ Vector((0.105 * cos(ang), 0.105 * sin(ang), 3.70))
        p1 = spear_xf @ Vector((0.125 * cos(ang), 0.125 * sin(ang), 3.78 + h_extra * 0.55))
        p2 = spear_xf @ Vector((0.095 * cos(ang), 0.095 * sin(ang), 3.78 + h_extra))
        b.tube([p0, p1, p2], [0.066, 0.046, 0.010], "SplitWood", 6, smooth=False)

    # Spiral hide grip wrapping on lower shaft
    spiral = []
    for i in range(65):
        t = i / 64.0
        ang = tau * 5.0 * t
        r = 0.178
        spiral.append(spear_xf @ Vector((r * cos(ang), r * sin(ang), 2.58 + 0.82 * t)))
    b.tube(spiral, [0.028] * len(spiral), "Hide", 8, smooth=True)

    # Torn giant battle-pennant hanging high from a spear-lug
    flag_pts = [
        spear_xf @ Vector((0.62, 0.0, 2.06)),
        spear_xf @ Vector((0.86, -0.22, 1.52)),
        spear_xf @ Vector((0.80, -0.34, 0.96)),
    ]
    b.tube(flag_pts, [(0.18, 0.028), (0.22, 0.024), (0.05, 0.016)], "Hide", 8, smooth=True)

    # Snapped lower spear butt-section lying cleanly flat on ground beside the blade
    butt_pts = [Vector((-1.15, -0.78, 0.14)), Vector((-0.25, -1.06, 0.15)), Vector((0.68, -1.20, 0.14))]
    b.tube(butt_pts, [0.145, 0.152, 0.138], "Oak", 14, expand=0.04, smooth=True)
    b.tube([Vector((0.66, -1.20, 0.14)), Vector((1.16, -1.28, 0.12))], [0.142, 0.024], "Bronze", 12, smooth=True)

    b.build_and_export("giant_broken_spear.glb")


# ==============================================================================
# 3. TITAN MARCHING IRON BOOT (giant_stone_boot.glb) — ~3.2 x 5.4 x 4.4 m (ZERO ROCKS!)
# ==============================================================================
def build_giant_stone_boot():
    b = SculptBuilder("giant_stone_boot", uniform_scale=1.88)
    sole_layers = []
    sole_outline = [
        (-0.78, -1.48), (-0.86, -0.72), (-0.72, 0.15), (-0.82, 0.92),
        (-0.56, 1.54), (0.0, 1.72), (0.56, 1.54), (0.82, 0.92),
        (0.72, 0.15), (0.86, -0.72), (0.78, -1.48), (0.0, -1.66),
    ]
    for hz, sc in [(0.0, 1.02), (0.14, 1.04), (0.34, 1.0), (0.42, 0.94)]:
        sole_layers.append([(u * sc, v * sc, hz) for u, v in sole_outline])
    b.rings(sole_layers, "BlackIron", smooth=False)

    b.block((0.0, -1.10, 0.26), (1.42, 1.05, 0.42), "BlackIron", 0.08)
    for u, v in sole_outline[::2]:
        b.rivet((u * 1.02, v * 1.02, 0.22), 0.055, (u, v, 0.0), "Bronze", 8)

    toe_layers = []
    for k, (yc, rx, rz, z0) in enumerate([
        (0.45, 0.78, 0.62, 0.36),
        (0.88, 0.74, 0.56, 0.36),
        (1.26, 0.62, 0.44, 0.35),
        (1.54, 0.42, 0.28, 0.34),
        (1.70, 0.16, 0.12, 0.32),
    ]):
        row = []
        for j in range(18):
            ang = pi * j / 17.0
            row.append((rx * cos(ang), yc + 0.08 * sin(ang), z0 + rz * sin(ang)))
        row.append((-rx * 0.92, yc, z0))
        toe_layers.append(row)
    b.rings(toe_layers, "Iron", smooth=True)
    toe_rib = [(0.0, 0.38, 1.01), (0.0, 0.88, 0.94), (0.0, 1.32, 0.78), (0.0, 1.66, 0.48)]
    b.tube(toe_rib, [0.06, 0.055, 0.05, 0.035], "Bronze", 10, smooth=True)

    shaft_layers = []
    shaft_profile = [
        (0.36, -0.52, 0.78, 1.02),
        (0.72, -0.58, 0.76, 0.94),
        (1.12, -0.66, 0.78, 0.88),
        (1.56, -0.72, 0.84, 0.90),
        (1.94, -0.76, 0.92, 0.96),
        (2.18, -0.78, 0.96, 1.00),
    ]
    for hz, cy, rx, ry in shaft_profile:
        row = []
        for j in range(24):
            a = tau * j / 24.0
            crease = 1.0 + 0.045 * sin(a * 5 + hz * 3.2) + 0.025 * cos(a * 3 - hz * 2.0)
            slump_y = -0.06 * max(0.0, hz - 1.1)
            row.append((rx * cos(a) * crease, cy + slump_y + ry * sin(a) * crease, hz + 0.06 * cos(a) * max(0.0, hz - 1.5)))
        shaft_layers.append(row)
    b.rings(shaft_layers, "Hide", smooth=True, cap_end=False)

    # Folded hollow boot-cuff towering 4.4m overhead
    cuff_layers = []
    for hz, rx, ry in [
        (1.68, 0.88, 0.90),
        (1.66, 1.04, 1.06),
        (1.94, 1.08, 1.10),
        (2.26, 1.02, 1.06),
        (2.22, 0.82, 0.86),
        (1.32, 0.66, 0.70),
    ]:
        cuff_layers.append([
            (rx * cos(tau * j / 24), -0.82 + ry * sin(tau * j / 24), hz + 0.04 * sin(j * 1.4))
            for j in range(24)
        ])
    b.rings(cuff_layers, "Hide", smooth=True, cap_start=False, cap_end=True)
    rim_ring = [Vector((0.92 * cos(tau * j / 24), -0.82 + 0.96 * sin(tau * j / 24), 2.24 + 0.04 * sin(j * 1.4))) for j in range(25)]
    b.tube(rim_ring, [0.042] * 25, "Bronze", 8, smooth=True)
    well_layers = [
        [(0.76 * cos(tau * j / 20), -0.82 + 0.80 * sin(tau * j / 20), 2.02) for j in range(20)],
        [(0.60 * cos(tau * j / 20), -0.72 + 0.64 * sin(tau * j / 20), 1.10) for j in range(20)],
    ]
    b.rings(well_layers, "Soot", smooth=True, cap_start=False, cap_end=True)

    # Twin oversized shin-straps & Bronze buckles
    for hz in [0.92, 1.40]:
        strap = [((0.83 if hz < 1.1 else 0.88) * cos(tau * j / 24), -0.64 + 0.94 * sin(tau * j / 24), hz) for j in range(25)]
        b.tube(strap, [0.055] * 25, "BlackIron", 8, flat=0.55, smooth=True)
        b.block((0.86, -0.42, hz), (0.14, 0.34, 0.26), "Bronze", 0.03, (0.0, 0.0, -0.22))
        b.block((0.92, -0.42, hz), (0.06, 0.16, 0.14), "Patina", 0.015, (0.0, 0.0, -0.22))

    b.block((0.0, 0.24, 1.18), (0.68, 0.16, 0.92), "Iron", 0.05, (-0.18, 0.0, 0.0))
    spur_pts = [(-0.74, -0.95, 0.42), (-0.84, -1.55, 0.44), (0.0, -1.86, 0.46), (0.84, -1.55, 0.44), (0.74, -0.95, 0.42)]
    b.tube(spur_pts, [0.055, 0.058, 0.065, 0.058, 0.055], "Bronze", 10, smooth=True)

    # ZERO ground rocks! Sole sits cleanly on terrain!
    b.build_and_export("giant_stone_boot.glb")


# ==============================================================================
# 4. TITAN NOMAD PAVILION TENT (giant_tent_frame.glb) — ~6.6 x 5.8 x 4.8 m (WALK-IN, ZERO ROCKS!)
# ==============================================================================
def build_giant_tent_frame():
    b = SculptBuilder("giant_tent_frame", uniform_scale=1.60)
    for ix, x in enumerate([-1.45, 0.0, 1.45]):
        peak_z = 2.75 if ix == 1 else (2.48 if ix == 0 else 2.24)
        lean_x = 0.0 if ix != 2 else 0.16
        for side in [-1.0, 1.0]:
            rib_pts = [
                (x + lean_x * 0.2, side * 1.88, 0.0),
                (x + lean_x * 0.5, side * 1.54, peak_z * 0.48),
                (x + lean_x * 0.8, side * 0.78, peak_z * 0.86),
                (x + lean_x, side * 0.04, peak_z),
                (x + lean_x * 1.05, -side * 0.32, peak_z + 0.34),
            ]
            b.tube(rib_pts, [0.16, 0.15, 0.135, 0.12, 0.085], "Oak" if ix != 2 else "SplitWood", 10, expand=0.04, smooth=True)
        b.block((x + lean_x, 0.0, peak_z - 0.04), (0.34, 0.42, 0.32), "BlackIron", 0.04)
        for dy in [-0.14, 0.14]:
            b.rivet((x + lean_x + 0.17, dy, peak_z - 0.04), 0.042, (1, 0, 0), "Bronze", 8)
            b.rivet((x + lean_x - 0.17, dy, peak_z - 0.04), 0.042, (-1, 0, 0), "Bronze", 8)

    ridge = [(-2.05, 0.0, 2.40), (-1.45, 0.0, 2.46), (0.0, 0.0, 2.70), (1.60, 0.0, 2.20), (2.15, 0.04, 1.96)]
    b.tube(ridge, [0.095, 0.135, 0.145, 0.13, 0.06], "Oak", 10, smooth=True)
    for side in [-1.0, 1.0]:
        purlin = [(-1.82, side * 1.28, 1.44), (0.0, side * 1.32, 1.56), (1.66, side * 1.26, 1.28)]
        b.tube(purlin, [0.09, 0.105, 0.075], "SplitWood", 8, smooth=True)

    # Thick draped weathered Hide canopy overhead (leaves huge 4.2m walk-in front & interior!)
    rows = 12
    cols = 14
    canopy_top = []
    canopy_bot = []
    for r in range(rows):
        u = r / (rows - 1)
        x = -1.68 + 3.22 * u
        ridge_z = 2.46 + 0.24 * sin(pi * u) - 0.22 * u
        row_t = []
        row_b = []
        for c in range(cols):
            v = c / (cols - 1)
            y = 0.72 - 2.48 * v
            arch = max(0.0, 1.0 - (y / 1.88) ** 2)
            z = ridge_z * (0.28 + 0.72 * sqrt(arch)) + 0.09 * sin(u * 11.0 + v * 5.0)
            if v == 0:
                z -= 0.14 * abs(sin(u * 9.0))
            p = Vector((x, y, max(0.10, z)))
            row_t.append(p + Vector((0, 0, 0.045)))
            row_b.append(p - Vector((0, 0, 0.035)))
        canopy_top.append(row_t)
        canopy_bot.append(row_b)

    verts = []
    faces = []
    for grid in (canopy_top, canopy_bot):
        for row in grid:
            verts.extend(row)
    stride = rows * cols
    for r in range(rows - 1):
        for c in range(cols - 1):
            a = r * cols + c
            b_i = a + 1
            d = (r + 1) * cols + c
            e = d + 1
            faces.append((a, d, e, b_i))
            faces.append((a + stride, b_i + stride, e + stride, d + stride))
    b._add("Hide", verts, faces, smooth=True)

    # Driven heavy BlackIron-capped oak tent stakes & taut guy-ropes (ZERO boulders!)
    for sx, sy in [(-1.82, -2.04), (0.05, -2.14), (1.72, -1.96), (-1.78, 2.00), (1.65, 1.94)]:
        b.tube([(sx, sy, 0.0), (sx * 1.06, sy * 1.06, 0.52)], [0.095, 0.075], "Oak", 8, smooth=False)
        b.block((sx * 1.06, sy * 1.06, 0.50), (0.18, 0.18, 0.14), "BlackIron", 0.025)
        top_pt = (sx * 0.80, sy * 0.64, 1.44)
        b.tube([(sx * 1.03, sy * 1.03, 0.36), top_pt], [0.036, 0.032], "Hide", 6, smooth=True)

    # Clean low bronze-ringed charred ash hearth pit at center (walk-in campfire target, ZERO rocks!)
    ash_layers = [
        [(0.64 * cos(tau * j / 20), 0.28 + 0.64 * sin(tau * j / 20), 0.0) for j in range(20)],
        [(0.58 * cos(tau * j / 20), 0.28 + 0.58 * sin(tau * j / 20), 0.10) for j in range(20)],
    ]
    b.rings(ash_layers, "Soot", smooth=True)
    ring_pts = [Vector((0.64 * cos(tau * j / 24), 0.28 + 0.64 * sin(tau * j / 24), 0.12)) for j in range(25)]
    b.tube(ring_pts, [0.075] * 25, "BlackIron", 10, smooth=True)
    # Crossed charred firewood logs waiting to be kindled
    b.tube([(-0.40, 0.05, 0.14), (0.42, 0.52, 0.22)], [0.08, 0.07], "SplitWood", 8, smooth=False)
    b.tube([(0.38, 0.04, 0.14), (-0.36, 0.54, 0.22)], [0.08, 0.07], "SplitWood", 8, smooth=False)

    b.build_and_export("giant_tent_frame.glb")


# ==============================================================================
# 5. TITAN FORGING ANVIL (giant_anvil.glb) — ~4.8 x 2.9 x 3.4 m (ZERO ROCKS!)
# ==============================================================================
def build_giant_anvil():
    b = SculptBuilder("giant_anvil", uniform_scale=1.74)
    stump_layers = []
    for hz, rad in [(0.0, 1.00), (0.18, 0.94), (0.62, 0.87), (0.98, 0.84)]:
        row = []
        for j in range(18):
            a = tau * j / 18.0
            flute = 1.0 + 0.055 * sin(a * 6 + hz * 2.0) + 0.025 * cos(a * 9)
            row.append((rad * cos(a) * flute, rad * 0.84 * sin(a) * flute, hz))
        stump_layers.append(row)
    b.rings(stump_layers, "Oak", smooth=False)
    for hz in [0.24, 0.78]:
        band = [((0.92 if hz < 0.5 else 0.86) * cos(tau * j / 24), (0.78 if hz < 0.5 else 0.73) * sin(tau * j / 24), hz) for j in range(25)]
        b.tube(band, [0.048] * 25, "BlackIron", 8, smooth=True)
        for j in range(8):
            ang = tau * j / 8.0
            b.rivet(((0.95 if hz < 0.5 else 0.89) * cos(ang), (0.81 if hz < 0.5 else 0.76) * sin(ang), hz), 0.038, (cos(ang), sin(ang), 0.0), "Bronze", 8)

    b.block((0.0, 0.0, 1.10), (1.44, 0.88, 0.24), "BlackIron", 0.05)
    b.block((0.0, 0.0, 1.38), (1.04, 0.64, 0.42), "BlackIron", 0.06)
    b.block((0.08, 0.0, 1.72), (1.72, 0.90, 0.36), "Iron", 0.05)
    horn_pts = [(-0.68, 0.0, 1.72), (-1.14, 0.0, 1.74), (-1.56, 0.0, 1.73), (-1.88, 0.0, 1.70)]
    b.tube(horn_pts, [(0.35, 0.27), (0.25, 0.21), (0.14, 0.13), (0.04, 0.04)], "Iron", 14, smooth=True)
    b.block((0.68, 0.0, 1.90), (0.22, 0.22, 0.06), "Soot", 0.01)
    for sy in [-0.34, 0.34]:
        b.block((0.0, sy, 1.38), (0.68, 0.06, 0.28), "Bronze", 0.02)
        b.block((0.0, sy * 1.06, 1.38), (0.46, 0.04, 0.15), "Patina", 0.01)
    # Colossal leaning blacksmith hammer (2.4m tall, ZERO ground rocks!)
    b.tube([(0.92, -0.78, 0.04), (0.78, -0.44, 1.18)], [0.078, 0.088], "SplitWood", 10, smooth=True)
    b.block((0.76, -0.38, 1.28), (0.62, 0.30, 0.32), "BlackIron", 0.04, (0.2, 0.3, -0.4))

    b.build_and_export("giant_anvil.glb")


# ==============================================================================
# 6. TITAN CLIMBABLE CART WHEEL (giant_cart_wheel.glb) — ~5.0m dia, 32 deg walkable ramp (ZERO ROCKS!)
# ==============================================================================
def build_giant_cart_wheel():
    b = SculptBuilder("giant_cart_wheel", uniform_scale=1.0)
    # Tilted at 32 deg (0.56 rad < 45 deg floor_max_angle) so the Watcher smoothly walks/climbs
    # right up the broad wagon-plank spine & hub onto the 2.75m-high upper rim lookout deck!
    wxf = Matrix.Translation((0.0, 0.0, 1.40)) @ Euler((0.56, 0.0, 0.0), "XYZ").to_matrix().to_4x4()

    rim_r = 2.34
    rim_layers = []
    for dr, dz in [(-0.22, -0.16), (0.20, -0.16), (0.20, 0.16), (-0.22, 0.16)]:
        row = [wxf @ Vector(((rim_r + dr) * cos(tau * j / 36), (rim_r + dr) * sin(tau * j / 36), dz)) for j in range(36)]
        rim_layers.append(row)
    rim_layers.append(rim_layers[0])
    b.rings(rim_layers, "Oak", smooth=False, cap_start=False, cap_end=False)

    tire_layers = []
    for dr, dz in [(0.19, -0.18), (0.26, -0.17), (0.26, 0.17), (0.19, 0.18)]:
        tire_layers.append([wxf @ Vector(((rim_r + dr) * cos(tau * j / 40), (rim_r + dr) * sin(tau * j / 40), dz)) for j in range(40)])
    tire_layers.append(tire_layers[0])
    b.rings(tire_layers, "BlackIron", smooth=True, cap_start=False, cap_end=False)

    for j in range(16):
        ang = tau * j / 16.0
        p = wxf @ Vector(((rim_r + 0.26) * cos(ang), (rim_r + 0.26) * sin(ang), 0.0))
        n = (wxf.to_3x3() @ Vector((cos(ang), sin(ang), 0.0))).normalized()
        b.rivet(p, 0.075, n, "Bronze" if j % 2 == 0 else "Patina", 8)

    # 10 broad oak spokes (sides remain open to show classic giant wagon wheel silhouette!)
    for j in range(10):
        ang = tau * j / 10.0
        broken = (j == 1)
        end_r = 1.25 if broken else rim_r - 0.08
        p0 = wxf @ Vector((0.52 * cos(ang), 0.52 * sin(ang), 0.0))
        p1 = wxf @ Vector((end_r * cos(ang), end_r * sin(ang), 0.0))
        b.tube([p0, p0.lerp(p1, 0.5), p1], [(0.15, 0.11), (0.13, 0.10), (0.06, 0.05) if broken else (0.14, 0.10)], "SplitWood" if broken else "Oak", 8, smooth=False)

    # Continuous walkable broken wagon-bed timber planks spanning lower rim -> hub -> upper rim
    # (1.15m wide ramp spine so player capsule NEVER falls through spoke gaps while climbing!)
    for px, w_pl, mat_pl in [(-0.38, 0.36, "Oak"), (0.0, 0.40, "SplitWood"), (0.38, 0.36, "Oak")]:
        pl_layers = []
        for y in [-2.68, -2.25, -1.10, 0.0, 1.10, 2.25, 2.48]:
            z_off = 0.22 if abs(y) < 0.72 else 0.17
            pl_layers.append([
                wxf @ Vector((px - w_pl * 0.48, y, z_off - 0.09)),
                wxf @ Vector((px + w_pl * 0.48, y, z_off - 0.09)),
                wxf @ Vector((px + w_pl * 0.48, y, z_off + 0.07)),
                wxf @ Vector((px - w_pl * 0.48, y, z_off + 0.07)),
            ])
        b.rings(pl_layers, mat_pl, smooth=False)
    # Cross-cleat tread ribs along the plank ramp for clear visual climb affordance
    for cy in [-2.05, -1.35, -0.65, 0.72, 1.42, 2.02]:
        c_layers = []
        for dy in [-0.08, 0.08]:
            c_layers.append([
                wxf @ Vector((-0.56, cy + dy, 0.21)),
                wxf @ Vector((0.56, cy + dy, 0.21)),
                wxf @ Vector((0.56, cy + dy, 0.28)),
                wxf @ Vector((-0.56, cy + dy, 0.28)),
            ])
        b.rings(c_layers, "BlackIron", smooth=False)

    # Flat level timber lookout landing perched at the upper rim (+Y in Blender -> -Z in Godot)
    deck_top = wxf @ Vector((0.0, 2.15, 0.24))
    b.block((deck_top.x, deck_top.y, deck_top.z + 0.04), (1.35, 1.15, 0.18), "Oak", 0.04)
    b.block((deck_top.x, deck_top.y, deck_top.z + 0.14), (1.28, 0.14, 0.08), "BlackIron", 0.02)

    # Massive banded wheel hub + bronze binding hoops (seated slightly lower than plank deck)
    hub_pts = [wxf @ Vector((0.0, 0.0, z)) for z in [-0.68, -0.42, 0.0, 0.24]]
    b.tube(hub_pts, [0.42, 0.56, 0.62, 0.54], "Oak", 18, smooth=True)
    for hz in [-0.46, 0.16]:
        ring = [wxf @ Vector((0.58 * cos(tau * j / 24), 0.58 * sin(tau * j / 24), hz)) for j in range(25)]
        b.tube(ring, [0.062] * 25, "Bronze", 8, smooth=True)
    # Snapped oak axle prop grounding the wheel back cleanly (ZERO rocks!)
    axle_top = wxf @ Vector((0.0, 0.0, -0.58))
    axle_bot = Vector((0.0, 1.35, 0.05))
    b.tube([axle_top, axle_top.lerp(axle_bot, 0.55), axle_bot], [0.28, 0.26, 0.18], "SplitWood", 12, smooth=False)

    b.build_and_export("giant_cart_wheel.glb")


if __name__ == "__main__":
    load_teammate_material_library()
    build_giant_war_drum()
    build_giant_broken_spear()
    build_giant_stone_boot()
    build_giant_tent_frame()
    build_giant_anvil()
    build_giant_cart_wheel()
    print("ALL 6 TITAN-SCALE ZERO-ROCK GIANT GLBS BUILT SUCCESSFULLY.")
