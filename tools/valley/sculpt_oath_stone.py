"""Rebuild the Roman inscription kit: Blender --background --python tools/valley/sculpt_oath_stone.py."""
from math import ceil, pi, sin, sqrt
from pathlib import Path
import string

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

ROOT = Path(__file__).resolve().parents[2]
FACE = -.150
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
font = bpy.data.fonts.load(str(ROOT / "design/cinematics/edit/fonts/Forum.ttf"))


def object_from_faces(name, vertices, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def outline(inset):
    # Square stone-dresser's corners are the intact outline before the later damage.
    x, y = 3.61 - inset, 1.24 - inset
    return [(-x+.056,-y), (x-.111,-y), (x,-y+.110), (x,y-.068),
            (x-.074,y), (-x+.127,y), (-x,y-.10), (-x,-y+.054)]


def carve_front(vertices, faces, rim):
    # Keep the leaf cuts in the stele's actual front surface. Their closed lips
    # constrain the triangulation, leaving flat stone between adjacent carvings.
    points = [Vector(vertices[i][:2]) for i in rim]
    heights = [FACE] * len(points)
    edges = [(i, (i+1) % len(rim)) for i in range(len(rim))]

    def groove(x0, y0, x1, y1, width, bow, depth, mirror_x, mirror_y):
        length = sqrt((x1-x0)**2 + (y1-y0)**2)
        nx, ny = -(y1-y0)/length, (x1-x0)/length
        last = []
        for j in range(13):
            t = j/12
            arc = sin(pi*t)
            cx = x0 + t*(x1-x0) + bow*nx*arc
            cy = y0 + t*(y1-y0) + bow*ny*arc
            present = []
            for side in ([0] if j in (0,12) else [-1,0,1]):
                off = width * arc**.78 * side
                index = len(points)
                points.append(Vector((mirror_x*(cx+nx*off), mirror_y*(cy+ny*off))))
                heights.append(FACE - (depth*arc**.66 if side == 0 else 0))
                present.append(index)
            if len(last) == 1:
                edges.extend((last[0],index) for index in present)
            elif last and len(present) == 1:
                edges.extend((index,present[0]) for index in last)
            else:
                edges.extend(zip(last,present))
            edges.extend(zip(present,present[1:]))
            last = present

    # Low, fan-shaped corner palmettes with a lancet centre and paired curled leaves.
    for sx, sy in [(-1,1),(1,1),(-1,-1),(1,-1)]:
        leaves = [(2.806,.647, 3.176,.879, .030,.018,.047),
                  (2.791,.659, 2.907,.906, .027,-.021,.042),
                  (2.773,.662, 2.739,.870, .022,-.021,.037),
                  (2.763,.654, 2.603,.789, .020,-.022,.032),
                  (2.808,.636, 3.173,.721, .024,-.020,.038),
                  (2.806,.623, 3.083,.600, .021,-.021,.032)]
        # The lower-left palmette has lost its last leaf.
        for leaf in leaves[:5 if (sx,sy)==(-1,-1) else 6]:
            groove(*leaf,sx,sy)
        groove(2.770,.626,2.658,.561,.013,.008,.021,sx,sy)

    coords, _, tris, source_ids, _, _ = delaunay_2d_cdt(points, edges, [], 1, .000001)
    indices = []
    for xy, sources in zip(coords,source_ids):
        src = sources[0] if sources else -1
        if 0 <= src < len(rim):
            indices.append(rim[src])
        else:
            indices.append(len(vertices))
            vertices.append((xy.x,xy.y,heights[src] if src >= 0 else FACE))
    faces.extend(tuple(indices[p] for p in tri) for tri in tris)


def edge_break(stele, side, across, width, bite, floor, skew):
    # A broken flake cuts across the lip and reveals a sloping fracture facet.
    tangents = {'top':(1,0),'bottom':(-1,0),'right':(0,-1),'left':(0,1)}
    anchors = {'top':(across,1.24),'bottom':(across,-1.24),
               'right':(3.61,across),'left':(-3.61,across)}
    tx,ty = tangents[side]
    nx,ny = ty,-tx
    ax,ay = anchors[side]
    local = [(-width*.73,-.60),(width*.75,-.60),(width*.57,-.018),
             (width*.23+skew,bite*.64),(-width*.11+skew,bite),(-width*.43,bite*.45)]
    cloud = []
    for x,n in local:
        cloud.append((ax+tx*x+nx*n, ay+ty*x+ny*n,.06))
        x = x*.72 + skew*.5
        n -= bite*.67
        cloud.append((ax+tx*x+nx*n, ay+ty*x+ny*n, floor + x*.10))
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in cloud]
    hull = bmesh.ops.convex_hull(bm,input=vs)
    bmesh.ops.delete(bm,geom=hull['geom_interior']+hull['geom_unused'],context='VERTS')
    mesh = bpy.data.meshes.new("FractureVolume")
    bm.to_mesh(mesh)
    bm.free()
    tool = bpy.data.objects.new("Flake",mesh)
    bpy.context.collection.objects.link(tool)
    modifier = stele.modifiers.new("Flaked edge","BOOLEAN")
    modifier.operation = 'DIFFERENCE'
    modifier.solver = 'EXACT'
    modifier.object = tool
    bpy.context.view_layer.objects.active = stele
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(tool,do_unlink=True)


def stele():
    # Foot, exposed side, a rounded fillet and two narrow V-cut framing lines.
    profile = [(.15,-.65),(.060,-.62),(.032,-.55),(.018,-.43),(.012,-.30),
               (.000,-.245),(.004,-.178),(.033,-.126),(.065,-.103),(.091,-.100),
               (.111,-.107),(.129,-.143),(.149,-.167),(.174,-.159),(.187,-.128),
               (.205,-.116),(.223,-.120),(.240,-.154),(.263,-.173),(.278,-.151),
               (.289,FACE)]
    vertices, faces = [], []
    for inset,height in profile:
        vertices.extend((x,y,height) for x,y in outline(inset))
    n = len(outline(0))
    for k in range(len(profile)-1):
        for i in range(n):
            j = (i+1) % n
            faces.append((k*n+i,k*n+j,(k+1)*n+j,(k+1)*n+i))
    faces.append(tuple(reversed(range(n))))
    carve_front(vertices,faces,list(range(len(vertices)-n,len(vertices))))
    stone = object_from_faces("Stele",vertices,faces)
    # Long faces retain their original straight tooling between individual blows.
    # One fall took the upper-left corner; small splinters cluster next to it.
    # Up to the far shoulder the top rim survives unbroken. At the opposite
    # corner a second blow exposed the side, and a shallow flake split off.
    breaks = [('top',-3.35,.76,.53,-.57,.14),('left',.88,.45,.25,-.57,-.06),
              ('top',-2.962,.18,.074,-.28,-.022),('top',-2.802,.097,.043,-.27,.016),
              ('left',.67,.17,.078,-.37,.02),('left',-.46,.22,.11,-.39,.033),
              ('bottom',-3.16,.45,.17,-.46,.06),('bottom',.68,.22,.084,-.32,.031),
              ('bottom',3.43,.78,.50,-.64,-.10),('bottom',3.135,.24,.155,-.39,.027),
              ('right',-.80,.60,.34,-.53,.042),('right',-.50,.25,.13,-.41,-.034),
              ('right',-.355,.097,.052,-.32,.008)]
    for damage in breaks:
        edge_break(stone,*damage)

    # Weathering softens the intersection of two broken facets, but the
    # grooves in the surviving moulding still have the mason's sharp arrises.
    bm = bmesh.new()
    bm.from_mesh(stone.data)
    bm.normal_update()
    worn = []
    for edge in bm.edges:
        centre = (edge.verts[0].co + edge.verts[1].co) * .5
        if abs(centre.x) < 3.30 and abs(centre.y) < .98:
            continue
        if not edge.is_manifold or edge.calc_face_angle(0.) < .29:
            continue
        if any(min(abs(face.normal.x),abs(face.normal.y)) > .035 and
               abs(face.normal.z) < .96 for face in edge.link_faces):
            worn.append(edge)
    bmesh.ops.bevel(bm,geom=worn,offset=.010,segments=2,profile=.53,
                    affect='EDGES',clamp_overlap=True)
    bm.to_mesh(stone.data)
    bm.free()
    return stone


def outlines_for(letter):
    curve = bpy.data.curves.new("Roman capital", "FONT")
    curve.font = font
    curve.body = letter
    curve.resolution_u = 7
    curve.fill_mode = 'BOTH'
    obj = bpy.data.objects.new("Font outlines",curve)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    source = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    bm.from_mesh(source.to_mesh())
    source.to_mesh_clear()
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.00001)
    verts = [v for v in bm.verts if any(edge.is_boundary for edge in v.link_edges)]
    xs,ys = [v.co.x for v in verts],[v.co.y for v in verts]
    mx,my = (max(xs)+min(xs))*.5,(max(ys)+min(ys))*.5
    scale_y = 1./(max(ys)-min(ys))
    scale_x = min(.92/(max(xs)-min(xs)),scale_y)
    points, constraints = [], []
    for edge in bm.edges:
        if not edge.is_boundary:
            continue
        a,b = [Vector(((v.co.x-mx)*scale_x,(v.co.y-my)*scale_y)) for v in edge.verts]
        samples = max(1,ceil((b-a).length/.023))
        start = len(points)
        points.extend(a.lerp(b,k/samples) for k in range(samples))
        points.append(b)
        constraints.extend((start+i,start+i+1) for i in range(samples))
    bm.free()
    bpy.data.objects.remove(obj,do_unlink=True)
    return points, constraints


def carve_glyph(letter):
    # The medial ridge of a V-gouge follows the changing width of every stroke,
    # including the two arms of a serif. Sample it from the circumcentres of
    # the constrained outline triangulation and lower it into the limestone.
    points, edges = outlines_for(letter)
    boundary, _, tris, _, _, _ = delaunay_2d_cdt(points,edges,[],1,.000002)
    edge_ends = np.array([(tuple(points[i]),tuple(points[j])) for i,j in edges])
    starts, ends = edge_ends[:,0,:], edge_ends[:,1,:]
    along = ends-starts
    lengths = np.maximum(1e-14,np.einsum('ij,ij->i',along,along))

    def inside(p):
        x,y = p
        cross = (starts[:,1]>y) != (ends[:,1]>y)
        x_at_y = starts[cross,0]+(y-starts[cross,1])*along[cross,0]/along[cross,1]
        return np.count_nonzero(x_at_y>x)%2==1

    def depth(p):
        diff = np.array(p)-starts
        t = np.clip(np.einsum('ij,ij->i',diff,along)/lengths,0,1)
        nearest = diff-along*t[:,None]
        return sqrt(np.einsum('ij,ij->i',nearest,nearest).min())

    known = set()
    for i,j,k in tris:
        a,b,c = boundary[i],boundary[j],boundary[k]
        u,v = b-a,c-a
        det = 2*u.cross(v)
        if abs(det) < 1e-8: continue
        center = a+Vector(((v.y*u.length_squared-u.y*v.length_squared)/det,
                           (u.x*v.length_squared-v.x*u.length_squared)/det))
        key = (round(center.x/.010),round(center.y/.010))
        if key in known or not inside(center) or depth(center)<.006:
            continue
        known.add(key)
        points.append(center)

    coords, _, tris, _, _, _ = delaunay_2d_cdt(points,edges,[],1,.000002)
    cut = []
    for tri in tris:
        a,b,c = (coords[i] for i in tri)
        if inside((a+b+c)/3):
            cut.append(tuple(tri))
    vertices = [(p.x,p.y,-min(.102,depth(p)*1.12)) for p in coords]
    return object_from_faces("Rune"+letter,vertices,cut)


stele()
for ch in string.ascii_uppercase:
    carve_glyph(ch)
target = ROOT / 'assets/ui/forge/oath_stone.glb'
bpy.ops.export_scene.gltf(filepath=str(target),export_format='GLB',export_yup=True,export_materials='NONE')
print('Carved',target)
