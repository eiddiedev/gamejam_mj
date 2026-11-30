"""Author the original metalwork and fossil joints around the three Tripo source bones.
Run with Blender: blender -b -P tools/valley/sculpt_relics.py. Coordinates are Y-up.
"""
from pathlib import Path
from math import sin, cos, pi, exp, sqrt
import math
import bpy
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / 'assets/maps/valley/relics'
TAU = 2*pi
V = Vector


def reset():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)


def pigment(name, color, metal, rough):
    m=bpy.data.materials.new(name)
    m.diffuse_color=(*color,1);m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=(*color,1);bs.inputs['Metallic'].default_value=metal
    bs.inputs['Roughness'].default_value=rough
    return m


def mesh(name,vertices,faces,mat,smooth=True):
    data=bpy.data.meshes.new(name)
    data.from_pydata([(x,-z,y) for x,y,z in vertices],[],faces)
    data.update()
    ob=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(ob)
    data.materials.append(mat)
    if smooth:
        for p in data.polygons:p.use_smooth=True
    return ob


def tube(name,pts,rad,mat,sides=20,flat=1,expand=0):
    pts=[V(p) for p in pts];vs=[];fs=[];last=None
    for i,p in enumerate(pts):
        t=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
        if last is None:
            a=t.cross(V((0,1,0)) if abs(t.y)<.91 else V((1,0,0))).normalized()
        else: a=(last - t*last.dot(t)).normalized()
        last=a;b=t.cross(a)
        for j in range(sides):
            ang=TAU*j/sides
            variation=1+expand*(sin(ang*3+.26*i)*.61+sin(ang*5-.15*i)*.30)
            vs.append(p+(a*cos(ang)+b*sin(ang)*flat)*rad[i]*variation)
    for k in range(len(pts)-1):
        for j in range(sides):
            a=k*sides+j;b=k*sides+(j+1)%sides
            fs.append((a,b,b+sides,a+sides))
    fs.append(tuple(reversed(range(sides))))
    fs.append(tuple(range((len(pts)-1)*sides,len(pts)*sides)))
    return mesh(name,vs,fs,mat)


def orb(name,center,scale,mat):
    x,y,z=center
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=12,location=(x,-z,y))
    ob=bpy.context.object;ob.name=name;ob.scale=(scale[0],scale[2],scale[1]);ob.data.materials.append(mat)
    for f in ob.data.polygons:f.use_smooth=True
    return ob


def shaft(name,a,b,r,mat,arc=0):
    a,b=V(a),V(b);vec=b-a;side=vec.cross(V((0,1,0))).normalized()
    path=[];radii=[]
    for i in range(26):
        t=i/25;path.append(a+vec*t+side*arc*sin(pi*t)+V((0,.07*sin(pi*t),0)))
        # Flared articular ends and a deltoid tuberosity on the shaft.
        radii.append(r*(.52+.46*exp(-((t-.11)/.15)**2)+.54*exp(-((t-.89)/.12)**2)+.10*exp(-((t-.4)/.08)**2))*max(.25,min(1,4.1*sin(pi*t)**.25)))
    tube(name,path,radii,mat,24,.81,.08)
    for t in [.08,.91]:
        c=a.lerp(b,t);orb(name+' condyle',c+side*r*.27,(r*.78,r*.63,r*.74),mat)


def export(name):
    # Merge the sculpt's disconnected submeshes by material to keep scene draw
    # calls low. Bone gaps, rivets and bevels retain their native geometry.
    grouped={}
    for obj in list(bpy.context.scene.objects):
        if obj.type=='MESH':grouped.setdefault(obj.data.materials[0],[]).append(obj)
    for mat,objs in grouped.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:o.select_set(True)
        bpy.context.view_layer.objects.active=objs[0]
        bpy.ops.object.join(); active=bpy.context.object
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        active.name=mat.name
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')),export_format='GLB',export_texcoords=True,
                              export_normals=True,export_materials='EXPORT',export_cameras=False,export_lights=False)


def crown():
    bronze=pigment('Verdigris bronze',(.259,.155,.061),.76,.59)
    trim=pigment('Hammered edge',(.46,.27,.102),.76,.47)
    enamel=pigment('Champleve',(.047,.133,.107),.49,.44)
    rr=[(.873,.758),(.848,.726),(.866,.764),(.873,.779),(.881,.778),(.858,.774),(.881,.791),(.886,.814),(.843,.801),(.868,.773),(.873,.764),(.896,.732),(.860,.689),(.801,.648),(.768,.638),(.774,.644),(.795,.668),(.834,.721),(.886,.756),(.912,.754)]
    def pt(ang,height,thick):
        s=(ang%TAU)*20/TAU;j=int(s);t=s-j
        a,b=rr[j],rr[(j+1)%20];q=max(0,min(1,(height-1.59)/.17))
        r=(a[0]*(1-t)+b[0]*t)*(1-q)+(a[1]*(1-t)+b[1]*t)*q + thick
        return V((cos(ang)*r,height+sin(ang*2+.27)*.035,-.105+sin(ang)*r))
    pts=[];faces=[]
    for i in range(121):
        a=i*TAU/120
        for y,r in [(1.557,.036),(1.575,.061),(1.704,.056),(1.747,.053),(1.758,.039),(1.737,.010),(1.57,.009)]:
            pts.append(pt(a,y,r))
    for i in range(120):
        for j in range(7): faces.append((i*7+j,(i+1)*7+j,(i+1)*7+(j+1)%7,i*7+(j+1)%7))
    mesh('Fitted hammered band',pts,faces,bronze)
    for y in (1.585,1.724):
        ring=[pt(i*TAU/128,y,.067) for i in range(129)]
        tube('Rolled bead',ring,[.012]*len(ring),trim,10)
    for i in range(8):
        a=i*TAU/8;high=2.00+.10*cos(a*3)
        # A cast foliate finial tapers to a rounded spear and has a raised central vein.
        path=[pt(a,h,.059+.018*t) for t,h in [(0,1.70),(.2,1.78),(.5,1.84),(.75,high-.07),(1,high)]]
        tube('Crown finial',path,[.091,.109,.081,.038,.008],bronze,18,.40)
        tube('Finial spine',[v+V((cos(a)*.019,0,sin(a)*.019)) for v in path],[.025,.023,.017,.012,.005],trim,12,.52)
        p=pt(a,1.64,.08);orb('Bronze boss',p,(.044,.055,.044),trim)
        p+=V((cos(a)*.025,0,sin(a)*.025));orb('Inlaid rivet',p,(.029,.036,.029),enamel)
    export('corroded_circlet');reset()


def blade():
    iron=pigment('Oxidised blade',(.19,.144,.106),.7,.64)
    patina=pigment('Hammered bronze guard',(.31,.186,.07),.73,.62)
    leather=pigment('Dark hide binding',(.065,.039,.023),.06,.84)
    # Blade origin is at the guard, its positive Z axis points towards the tip.
    vs=[];fs=[];profiles=[]
    for i in range(70):
        t=i/69;z=t*7.6
        half=(.34+.065*exp(-((t-.09)/.11)**2)-.14*t)*max(.006,min(1,(1-t)*6.8))
        wave=.007*sin(z*4.2)+.008*sin(z*13.7)
        thick=.079*(1-t*.70)
        xs=[-1,-.69,-.29,-.18,0,.18,.29,.69,1];ys=[0,.76,1,.62,.55,.62,1,.76,0]
        row=[(half*x+wave,thick*y,z) for x,y in zip(xs,ys)]
        row+= [(half*x+wave,-thick*y,z) for x,y in reversed(list(zip(xs[1:-1],ys[1:-1])))]
        profiles.append(row)
    sides=len(profiles[0])
    for i,row in enumerate(profiles):
        vs.extend(row)
        if i:
            for j in range(sides):fs.append(((i-1)*sides+j,(i-1)*sides+(j+1)%sides,i*sides+(j+1)%sides,i*sides+j))
    # Exterior order follows +Z tangent.
    fs=[tuple(reversed(f)) for f in fs]
    mesh('Double edged fuller',vs,fs,iron,False)
    tube('Crossguard',[(x*.091,.045*sin(abs(x)/10*pi),-.035-.21*(abs(x)/10)**1.8) for x in range(-10,11)],
        [.055+.08*(1-abs(x)/11)+.066*exp(-((abs(x)-8.5)/1.3)**2) for x in range(-10,11)],patina,24,.61)
    tube('Tang core',[(0,0,-.03),(0,0,-.15),(0,0,-.56),(0,0,-.94),(0,0,-1.07)],[.14,.132,.115,.114,.13],leather,26,.83)
    spiral=[]
    for i in range(201):
        t=i/200;a=TAU*13*t;r=.123+.014*(1-t)
        spiral.append((r*cos(a),r*.80*sin(a),-.105-.90*t))
    tube('Wound grip',spiral,[.022]*len(spiral),leather,10)
    for z in (-.06,-.13,-.98,-1.03):
        ring=[(.14*cos(i*TAU/36),.115*sin(i*TAU/36),z) for i in range(37)]
        tube('Grip collar',ring,[.019]*37,patina,8)
    orb('Lobed pommel',(0,0,-1.18),(.225,.145,.218),patina)
    export('fallen_greatsword');reset()


def anatomy():
    bone=pigment('Fossilised bone',(.48,.427,.31),.0,.89)
    shaft('Western humerus',(-1.57,.42,.32),(-4.73,.43,-2.26),.22,bone,-.11)
    shaft('Eastern humerus',(.91,.49,.24),(2.55,.52,2.00),.24,bone,.11)
    for s in [-1,1]:
        tube('Clavicle',[(-.10,.68,.13),(s*.35,.71,.07),(s*.74,.69,.02),(s*(1.11 if s==1 else 1.59),.48,.28)],[.10,.11,.09,.16],bone,24,.58,.08)
    # The Tripo scan retains its irregular posterior and vertebral detail.
    # Seat missing cortical arches into it, keeping each intercostal gap open.
    along=V((-.38,0,.925)).normalized()
    cross=V((along.z,0,-along.x))
    for rib in range(10):
        t=rib/9
        centre=V((.13,.08,.42))+along*(t*4.57)
        width=1.42+.71*sin(pi*(t*.94+.03))-.30*t
        top=.95+.34*sin(pi*t)-.19*t
        for side in [-1,1]:
            rib_path=[];radii=[]
            for j in range(35):
                u=j/34
                phi=(3.10 - .09*max(0,rib-3) - .14*max(0,rib-6) + .045*sin(rib*1.9))*u
                lateral=.056+width*sin(phi)
                rise=top*(1-cos(phi))*.53+.09*sin(phi)
                rib_path.append(centre+cross*(side*lateral)+along*(.24*sin(phi)-.22*u+.085*sin(rib*1.2))+V((0,rise,0)))
                radii.append((.126+.032*sin(pi*t))*(.77+.28*sin(pi*u))*(1-.18*u))
            tube('Retained cortical arch',rib_path,radii,bone,22,.68,.087)
    sternum=[]
    for j in range(27):
        t=j/26
        centre=V((.13,1.02,.21))+along*(t*3.39)
        sternum.append(centre+V((.05*cos(t*pi),.24*sin(t*pi)-.041*t,0)))
    tube('Sternum keel',sternum,[.133+.072*sin(pi*i/26)-.070*(i/26)**3 for i in range(27)],bone,24,.60,.10)
    for i in range(6):
        t=i/5;p=V((.07+.53*t,.43+.08*sin(pi*t),.10-1.05*t))
        orb('Cervical centrum',p,(.19,.144,.12),bone)
        shaft('Vertebral process',p+V((-.19,0,.035)),p+V((.22,0,.07)),.067,bone)
    for i in range(4):
        t=i/3;p=V((-2.29-.26*t,.22-.05*t,5.03+.82*t))
        orb('Lumbar centrum',p,(.23,.17,.17),bone)
    for s in [-1,1]:
        p=V((-2.5,.15,5.71))
        points=[p+V((0,.02,0)),p+V((s*.38,.16,.02)),p+V((s*.72,.30,.23)),p+V((s*.81,.24,.56)),p+V((s*.63,.12,.82)),p+V((s*.37,.08,.69)),p+V((s*.33,.10,.33))]
        tube('Weathered ilium',points,[.16,.20,.27,.23,.17,.13,.15],bone,22,.68,.11)
        hip=p+V((s*.66,.13,.71))
        knee=p+V((s*1.28-.58,-.10,2.73))
        shaft('Femur',hip,knee,.225,bone,.09*s)
        shaft('Buried tibia',knee,p+V((s*1.15-.92,-.32,4.13)),.15,bone,-.08*s)
    export('axial_joints');reset()


def eroded_ribs():
    bone=pigment('Chalk ribs',(.57,.493,.361),0,.91)
    for i in range(7):
        length=2.95+1.28*sin((i+1)*.42) - (.85 if i==4 else 0)
        pts=[];r=[]
        for j in range(29):
            t=j/28
            phi=(1.91 + .23*sin(i*1.7))*t
            pts.append((i*1.13+.52*t+.14*sin(i*1.31+t*3)+.23*sin(1.29*i),-.46+length*sin(phi),
                        .63*sin(i*.85)-2.65*(1-cos(phi))+.13*sin(t*pi)))
            r.append((.32+.065*sin(i*.67))*(.14+(1-t)**.64))
        tube('Exposed rib',pts,r,bone,26,.69,.09)
    export('windworn_ribs');reset()


def crystals():
    glint=pigment('Rift malachite',(.064,.33,.33),.24,.36)
    for k,(x,z,h,w,lean) in enumerate([(0,0,2.06,.30,.38),(.48,.15,1.40,.26,.42),(-.43,.16,1.51,.24,-.56),(.19,-.34,.79,.23,.41),(-.19,.42,.58,.20,.33),(.75,-.24,.49,.14,.23)]):
        vs=[];fs=[]
        for j,(y,r) in enumerate([(-.23,w*.92),(.14,w),(h*.71,w*.77),(h,w*.13)]):
            for n in range(6):
                a=TAU*n/6+.21*k
                vs.append((x+lean*(y/h)+cos(a)*r,y+.03*sin(a*2+k),z+sin(a)*r))
        for j in range(3):
            for n in range(6):fs.append((j*6+n,(j+1)*6+n,(j+1)*6+(n+1)%6,j*6+(n+1)%6))
        fs.append(tuple(reversed(range(18,24))))
        mesh('Mineral intrusion',vs,fs,glint,False)
    export('rift_malachite');reset()


OUT.mkdir(parents=True,exist_ok=True)
reset();crown();blade();anatomy();eroded_ribs();crystals()
