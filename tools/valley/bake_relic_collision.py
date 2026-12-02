"""Bake static contact surfaces from the installed giant GLBs with Blender.

The MeshLibrary stores shapes in each model's local coordinates. Drop tiny
decorative islands before decimation so rivets and engraving do not snag feet.
"""

from pathlib import Path
import bpy
import bmesh

ROOT = Path(__file__).resolve().parents[2]
VALLEY = ROOT / "assets/maps/valley"
FILES = sorted((VALLEY / "giants").glob("giant_*.glb")) + [VALLEY / "living/giant_chain_anchor.glb"]
DEST = VALLEY / "giants/RelicContacts.tres"


def collision_faces(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    bm = bmesh.new()
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.data.copy()
            mesh.transform(obj.matrix_world)
            bm.from_mesh(mesh)
            bpy.data.meshes.remove(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.001)
    unseen = set(bm.verts)
    discard = []
    while unseen:
        stack = [unseen.pop()]
        island = []
        while stack:
            v = stack.pop()
            island.append(v)
            for edge in v.link_edges:
                other = edge.other_vert(v)
                if other in unseen:
                    unseen.remove(other)
                    stack.append(other)
        span = [max(v.co[i] for v in island) - min(v.co[i] for v in island) for i in range(3)]
        if max(span) < 0.24 or sorted(span)[1] < 0.035:
            discard.extend(island)
    bmesh.ops.delete(bm, geom=discard, context="VERTS")
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new("Contact surface")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Contact surface", mesh)
    bpy.context.collection.objects.link(obj)
    reducer = obj.modifiers.new("Foot-scale silhouette", "DECIMATE")
    triangle_count = len(mesh.polygons)
    budget = min(2400, max(680, round(triangle_count * 0.19)))
    reducer.ratio = min(1, budget / max(1, triangle_count))
    reduced = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    reduced.calc_loop_triangles()
    faces = []
    # The GLB fitting code widens both jar variants, then uniformly
    # scales to step height. Keep physics transforms uniformly scaled.
    width = 1.22 if path.stem.endswith("oil_jar") else 1
    for tri in reduced.loop_triangles:
        for idx in reversed(tri.vertices):
            p = reduced.vertices[idx].co
            faces.extend((width * p.x, p.z, -width * p.y))
    return ", ".join(format(v, ".5g") for v in faces)


sections = ['[gd_resource type="MeshLibrary" format=3]\n']
entries = []
for i, path in enumerate(FILES):
    sections.append(
        f'[sub_resource type="ConcavePolygonShape3D" id="{path.stem}"]\ndata = PackedVector3Array({collision_faces(path)})\n'
    )
    entries.append(
        f'item/{i}/name = "{path.name}"\nitem/{i}/shapes = [SubResource("{path.stem}"), Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0)]'
    )
DEST.write_text("\n".join(sections + ["[resource]", *entries]) + "\n")
