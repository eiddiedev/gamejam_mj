"""Pose and bake the game's skinned field watcher, then tailor separate laid-down
wool, fur collar and mittens to each body. Collections instance around local 0."""
import bpy,bmesh,math,random,sys,json
import numpy as np
from pathlib import Path
from mathutils import Matrix,Vector,Quaternion
from mathutils.bvhtree import BVHTree
p=Path(__file__).resolve().parent;root=p.parents[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(root/'scripts/valley/watcher/field_watcher.glb'))
sc=bpy.context.scene
rig=next(o for o in sc.objects if o.type=='ARMATURE');mesh=next(o for o in sc.objects if o.type=='MESH' and o.name.startswith('Field Watcher'))
rig.animation_data_clear();mesh.animation_data_clear()
# Imported lamp bones and their hanging lantern would otherwise pass through the ground.
def clear_lamp():
 ix=mesh.vertex_groups['Lamp'].index
 ids=[v.index for v in mesh.data.vertices if any(g.group==ix and g.weight>.04 for g in v.groups)]
 bm=bmesh.new();bm.from_mesh(mesh.data);bm.verts.ensure_lookup_table()
 bmesh.ops.delete(bm,geom=[bm.verts[i] for i in ids],context='VERTS');bm.to_mesh(mesh.data);bm.free()
clear_lamp()
def rec(k):return tuple(v/255 for v in k)
def mat(name,hue,rough=.85,grain=190.,strength=.22,metal=0):
 m=bpy.data.materials.new(name);m.diffuse_color=(*hue,1);m.use_nodes=True
 n=m.node_tree.nodes;l=m.node_tree.links;bs=n.get('Principled BSDF')
 bs.inputs['Base Color'].default_value=(*hue,1);bs.inputs['Roughness'].default_value=rough;bs.inputs['Metallic'].default_value=metal
 co=n.new('ShaderNodeTexCoord');t=n.new('ShaderNodeTexNoise');t.inputs['Scale'].default_value=grain;t.inputs['Detail'].default_value=2.6;l.new(co.outputs['Object'],t.inputs['Vector'])
 bu=n.new('ShaderNodeBump');bu.inputs['Strength'].default_value=strength;bu.inputs['Distance'].default_value=.0021;l.new(t.outputs['Fac'],bu.inputs['Height']);l.new(bu.outputs[0],bs.inputs['Normal'])
 return m
mantles=[mat('Indigo-black napped patrol wool',(.062,.080,.100),.97,620,.37),mat('Bluegrey patched mountain serge',(.079,.098,.118),.98,510,.32)]
fur=[mat('Fox collar, brindle roots',(.046,.049,.049),.98,801),mat('Fox collar, grey tips',(.099,.101,.095),.98,720),mat('Guard hairs caught in frost',(.145,.144,.131),.96,650)]
mit=mat('Oil-dark elk hide',(.081,.052,.036),.79,410,.28)
cuff=mat('Split leather suede cuff',(.112,.078,.055),.91,215,.25);seam=mat('Waxed flax on glove',(.255,.179,.113),.95,390,.17)
iron=mat('Cold iron, black scale',(.095,.103,.102),.61,171,.25,.68);rim=mat('Old rubbed iron lip',(.15,.164,.17),.51,290,.19,.65)
ash=mat('Shaft in smoked ash',(.073,.048,.026),.87,185,.26);rope=mat('Blackened leather binding',(.044,.038,.030),.83,550,.17)
sourcecolls={};
for key in ['FallenNear','FallenStairs','GateSoldier']:
 c=bpy.data.collections.new(key);c.instance_offset=(0,0,0);sc.collection.children.link(c);sourcecolls[key]=c
ACTIVE=None
def geo(name,vertices,faces,mats,smooth=True):
 me=bpy.data.meshes.new(name);me.from_pydata(vertices,[],faces);me.update()
 for m in mats:me.materials.append(m)
 if smooth:
  me.polygons.foreach_set('use_smooth',np.ones(len(me.polygons),dtype=bool))
 o=bpy.data.objects.new(name,me);ACTIVE.objects.link(o);return o
def tube(name,pts,radii,material,ring=8):
 v=[];f=[];last=None
 for i,(q,r) in enumerate(zip(pts,radii)):
  q=Vector(q);axis=(Vector(pts[min(len(pts)-1,i+1)])-Vector(pts[max(0,i-1)])).normalized()
  s=axis.cross(Vector((0,0,1)))
  if s.length<.01:s=axis.cross(Vector((1,0,0)))
  s.normalize();t=axis.cross(s).normalized()
  if last is not None and s.dot(last)<0:s.negate();t.negate()
  last=s
  ra,rb=r if isinstance(r,(list,tuple)) else (r,r)
  for j in range(ring):
   a=math.tau*j/ring;v.append(tuple(q+s*(ra*math.cos(a))+t*(rb*math.sin(a))))
  if i:
   for j in range(ring):f.append(((i-1)*ring+j,(i-1)*ring+(j+1)%ring,i*ring+(j+1)%ring,i*ring+j))
 f.extend([tuple(reversed(range(ring))),tuple(range((len(pts)-1)*ring,len(pts)*ring))])
 return geo(name,v,f,[material])
def posed(target,direction):
 pb=rig.pose.bones[target];origin=pb.bone.matrix_local.copy()
 if pb.parent:origin=pb.parent.matrix@pb.parent.bone.matrix_local.inverted()@origin
 dest=origin.to_quaternion().inverted()@Vector(direction).normalized()
 pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Vector((0,1,0)).rotation_difference(dest);bpy.context.view_layer.update()
def reset():
 for pb in rig.pose.bones:pb.matrix_basis=Matrix.Identity(4)
 bpy.context.view_layer.update()
cyclic=Matrix(((0.,0.,1.,0.),(1.,0.,0.,0.),(0.,1.,0.,0.),(0.,0.,0.,1.)))
def aim_fallen(name,dir):
 # Convert placement-space directions through the supine-to-prone axis exchange.
 posed(name,(dir[1],dir[2],dir[0]))
def actor(which):
 global ACTIVE
 ACTIVE=sourcecolls[which];reset();original_mesh=adapt_binding(mesh,which);prone=which!='GateSoldier';near=which=='FallenNear'
 if prone:
  roll=0. if near else -1.085
  basis=Matrix.Rotation(roll,4,'X')@cyclic
  if near:
   dirs={'Arm.R':(.83,-.50,-.13),'Fore.R':(.95,-.25,-.17),'Hand.R':(.94,-.24,-.08),
         'Arm.L':(.38,.79,-.41),'Fore.L':(.69,-.69,-.23),'Hand.L':(-.73,-.51,-.35),
         'Thigh.R':(-.99,-.1,-.06),'Calf.R':(-.97,-.18,.07),'Foot.R':(-.88,-.48,.04),
         'Thigh.L':(-.95,.30,-.025),'Calf.L':(-.98,.01,.10),'Foot.L':(-.70,.70,.035)}
  else:
   dirs={'Arm.R':(.05,-.515,-.857),'Fore.R':(.30,-.50,-.81),'Hand.R':(.34,-.686,-.644),
         'Arm.L':(-.76,.54,-.13),'Fore.L':(.64,.39,.52),'Hand.L':(.78,-.57,.03),
         'Thigh.R':(-.68,-.57,.24),'Calf.R':(.24,.88,-.26),'Foot.R':(-.15,.91,.21),
         'Thigh.L':(-.75,.47,.28),'Calf.L':(-.49,-.86,.02),'Foot.L':(-.9,-.08,.3)}
  for n,d in dirs.items():posed(n,basis.to_3x3().inverted()@Vector(d))
  if near:
   rig.pose.bones['Arm.R'].scale.y=1.06;rig.pose.bones['Fore.R'].scale.y=1.11
  for b,t in [('Neck',.37 if near else .64),('Head',.57 if near else .84)]:
   pb=rig.pose.bones[b];pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Quaternion((0,1,0),t)
  bpy.context.view_layer.update()
  placement=Matrix.Translation((-1.23 if near else -1.24,0,.167 if near else .150))@basis
 else:
  # Weight on one foot. The near hand closes onto a vertical watch spear.
  dirs={'Arm.R':(-.53,-.13,-.83),'Fore.R':(.10,-.91,.41),'Hand.R':(.05,-.62,.66),
        'Arm.L':(.60,.08,-.80),'Fore.L':(-.22,-.57,-.79),'Hand.L':(-.22,-.10,-.97),
        'Thigh.R':(-.12,.19,-.97),'Calf.R':(-.025,-.10,-.99),'Thigh.L':(.18,-.12,-.96),'Calf.L':(.1,-.07,-.99)}
  for n,d in dirs.items():posed(n,d)
  placement=Matrix.Identity(4)
 dg=bpy.context.evaluated_depsgraph_get();ev=mesh.evaluated_get(dg)
 me=bpy.data.meshes.new_from_object(ev,preserve_all_data_layers=True,depsgraph=dg)
 me.name=which+' · baked tailored field uniform';me.transform(placement)
 verts=np.empty(len(me.vertices)*3,dtype='f');me.vertices.foreach_get('co',verts);verts=verts.reshape(-1,3)
 if prone:
  # Compression where the linen and coat meet the ground. Feather the lower
  # contour without making the face, boots or the wool back flat.
  prepare_supports(verts,near)
  verts[:,2]=seated_z(verts[:,0],verts[:,1],verts[:,2],near)
  me.vertices.foreach_set('co',verts.reshape(-1));me.update()
 else:
  dz=float(verts[:,2].min());verts[:,2]-=dz;me.vertices.foreach_set('co',verts.reshape(-1));me.update();placement=Matrix.Translation((0,0,-dz))@placement
 o=bpy.data.objects.new(which+' | field watcher in game wool and leather',me);ACTIVE.objects.link(o)
 # Preserve UV / vertex color treatment and all stitching of the original asset.
 # Only suppress the unnecessary lamp geometry, already cut using its own weights.
 coords=np.empty(len(me.vertices)*3,dtype='f');me.vertices.foreach_get('co',coords);coords=coords.reshape(-1,3)
 tree=BVHTree.FromPolygons([Vector(row) for row in coords],[poly.vertices[:] for poly in me.polygons])
 def top(x,y):
  hit=tree.ray_cast(Vector((x,y,2.4)),Vector((0,0,-1)),3.7)[0]
  return hit.z if hit is not None else .018
 if prone:
  mantle(which,top)
  add_worn_soles(mesh.data,placement,near)
  wrist=smooth_ground_point(placement@rig.pose.bones['Hand.R'].head,near);elbow=smooth_ground_point(placement@rig.pose.bones['Fore.R'].head,near)
  fore=(wrist-elbow).normalized()
  direction=Vector((.97,-.25,-.05)) if near else Vector((.34,-.686,-.644))
  before=set(ACTIVE.objects)
  glove(which,wrist,direction,fore)
  for glove_piece in set(ACTIVE.objects)-before:
   if glove_piece.type!='MESH':continue
   for vertex in glove_piece.data.vertices:
    floor_glove=0. if near else -.174*min(1.,max(0.,(-.205-vertex.co.y)/.208))
    relative=vertex.co.z-floor_glove
    if relative<.010:
     vertex.co.z=floor_glove+.0005+.0095*math.exp(max(-18,(relative-.010)/.0095))
   glove_piece.data.update()
  if near:
   hm=placement@rig.pose.bones['Head'].matrix@rig.data.bones['Head'].matrix_local.inverted()
   heavy_cowl(lambda q:smooth_ground_point(hm@q,True))
  else:
   hm=placement@rig.pose.bones['Head'].matrix@rig.data.bones['Head'].matrix_local.inverted()
   dark_cap(lambda q:smooth_ground_point(hm@q,False))
 else:
  wrist=placement@rig.pose.bones['Hand.R'].head
  add_gate_kit(top,wrist)
 working=mesh.data;mesh.data=original_mesh;bpy.data.meshes.remove(working)
 return o
def mantle(which,top):
 near=which=='FallenNear';rng=random.Random(31 if near else 114)
 nx,ny=78,76;pts=np.zeros((nx,ny,3),dtype=float);core=np.empty((nx,ny),float);fib=np.empty((nx,ny),float)
 for i in range(nx):
  t=i/(nx-1);sx=(.25 if near else .22)-(1.07 if near else .55)*t
  width=.232+.148*math.sin(math.pi*min(1,t*1.75))+.133*t
  for j in range(ny):
   v=2*j/(ny-1)-1;wave=math.sin(v*15.6+2*t+math.sin(t*5)*1.4)
   x=sx+.024*math.sin(v*7.2+t*2)*(t**2)+.054*v*v*(1-t)+.075*math.cos(v*3.8)*(t**6)
   y=v*width+.042*math.sin(t*3.4)+.010*math.sin(v*15+t*9)*t
   core[i,j]=max(.006,top(x,y));pts[i,j,:2]=[x,y]
   fib[i,j]=(.017+.014*t)*wave*(.40+.60*math.sin((j+.2)/ny*math.pi))+.005*math.cos(v*26+t*3.4)
 unsmoothed=core.copy()
 for _ in range(4):
  slab=np.pad(core,1,mode='edge')
  core=(2*slab[1:-1,1:-1]+slab[:-2,1:-1]+slab[2:,1:-1]+slab[1:-1,:-2]+slab[1:-1,2:])/6.
 pts[:,:,2]=np.maximum(.003,np.maximum(unsmoothed+.006,core+.018)+fib*.50+np.abs(fib)*.43)
 face=[(i*ny+j,i*ny+j+1,(i+1)*ny+j+1,(i+1)*ny+j) for i in range(nx-1) for j in range(ny-1)]
 ob=geo('Wind laid the creased patrol blanket over his shoulders',pts.reshape((-1,3)).tolist(),face,[mantles[0 if near else 1]])
 sv=ob.modifiers.new('Folded blanket has a turned seam','SOLIDIFY');sv.thickness=.006;sv.offset=-1
 nap_and_darns(pts,near)
 if not near:
  lamellae(pts);return
 # Two visible edge hems and an old repaired seam sewn into one end.
 for j in [1,ny-2]:
  tube('Waxed woven selvedge',pts[:,j,:]+np.array([0,0,.003]),[.0027]*nx,fur[0],5)
 tube('Crosswise remended wool hem',pts[nx-2,:,:]+np.array([0,0,.003]),[.0027]*ny,mantles[1 if near else 0],5)
 # Fox mantle: shaped packet of fur on the shoulder seam rather than a chain of spheres.
 verts=[];faces=[];midx=[]
 for k in range(5):
  for j in range(61):
   v=j/60.*2-1;ij=round((v*.84+1)*.5*(ny-1));ix=8+2*k; x,y,z=pts[ix,ij];z+=.008+.015*math.sin((k+1)*math.pi/6)+.004*math.sin(v*15)
   verts.append((x,y,z))
   if k and j:faces.append(((k-1)*61+j-1,(k-1)*61+j,k*61+j,k*61+j-1));midx.append(0)
 # Fine clumps follow gravity, nap runs back toward the damp cloak.
 for i in range(3600):
  v=rng.uniform(-1.,1.);jj=int((v*.84+1)*.5*(ny-1));ii=rng.randint(8,15);aa=rng.random();bb=rng.random();x,y,z=(1-aa)*(1-bb)*pts[ii,jj]+aa*(1-bb)*pts[ii+1,jj]+(1-aa)*bb*pts[ii,jj+1]+aa*bb*pts[ii+1,jj+1];z+=.023+.009*math.sin((ii-7)*math.pi/10)
  j=len(verts);sz=rng.uniform(.0011,.0027);ln=rng.uniform(.009,.029)
  verts.extend([(x+sz,y-sz,z),(x+sz,y+sz,z+.001),(x-.002,y+sz,z+.0025),(x-ln,y+(v*.005+rng.uniform(-.007,.007)),z+.008-rng.uniform(0,.014))])
  faces.extend([(j,j+1,j+3),(j+1,j+2,j+3),(j+2,j,j+3)]);c=rng.choices([0,1,2],[.43,.48,.09])[0];midx.extend([c]*3)
 fo=geo('Patched pelt at the nape | live frost-tipped strands',verts,faces,fur)
 for poly,idx in zip(fo.data.polygons,midx):poly.material_index=idx
def glove(which,wrist,d,fore):
 d.normalize();q=wrist.copy();side=Vector((-d.y,d.x,0)).normalized();up=d.cross(side).normalized()
 def pt(t,u=0,v=0):return q+min(0.,t)*fore+max(0.,t)*d+u*side+v*up
 # A broad hide fire glove with hem ridge, four curled, joined fingers and a gusseted thumb.
 stations=[(-.095,.054,.041),(-.086,.055,.042),(-.072,.049,.034),(-.028,.041,.027),(.009,.041,.028),(.041,.049,.027),(.074,.048,.025),(.097,.040,.023)]
 tube('Lined split-cuff leather fire glove', [pt(t) for t,_,_ in stations],[(a,b) for _,a,b in stations],mit,14)
 for t in [-.088,-.077]:
  outline=[pt(t,.0525*math.cos(a),.0395*math.sin(a)) for a in np.linspace(0,math.tau,40)]
  tube('Rolled wrist binding',outline,[.0026]*len(outline),cuff,5)
 for i,ln in enumerate([.047,.056,.049,.035]):
  off=(1.5-i)*.019;rad=.012 if i!=3 else .010;spread=(1.1-i*.69)*.004
  vals=[pt(.078,off,.002),pt(.094,off+spread,.002),pt(.11,off+spread*1.8,.001),pt(.086+ln,off+spread*2.2,-.005),pt(.094+ln,off+spread*2.3,-.006)]
  tube('Elkhide, articulated fingertip '+str(i+1),vals,[(rad*1.05,.016),(rad,.014),(rad*.91,.012),(rad*.75,.009),(.003,.004)],mit,9)
  tube('Finger dart stitching', [v+up*b for v,b in zip(vals,[.015,.015,.013,.009,.003])],[.0009]*len(vals),seam,4)
 vals=[pt(.013,-.033),pt(.029,-.057,-.003),pt(.062,-.071,-.006),pt(.080,-.071,-.011)]
 tube('Folded thumb and separate gusset',vals,[(.023,.019),(.019,.017),(.014,.013),(.006,.007)],mit,9)
 for k in range(6):
  t=-.067+k*.0097
  rs=[pt(t+.0034*math.sin(a*2+k*.71),.043*math.cos(a),.030*math.sin(a)) for a in np.linspace(-.05,math.pi+.13,16)]
  tube('Compressed elbow hide puckering at wrist',rs,[.0008+.0016*math.sin(math.pi*i/15) for i in range(16)],cuff,5)
 for i in range(13):
  a=i/13.;t=.005+.063*a
  tube('Flax repair', [pt(t,-.032,.017),pt(t+.002,-.031,.019),pt(t+.0035,-.030,.019)],[.0007,.00094,.00065],seam,4)
def add_gate_kit(top,wrist):
 # Nord-wall conical iron nasal helm. Its lower edge dips to the neck behind
 # and rises above the eyes at front, with a discrete nasal and heavy straps.
 v=[];f=[];nf=48;nr=15
 for k in range(nr):
  t=k/(nr-1)
  for j in range(nf):
   a=math.tau*j/nf;front=max(0,-math.sin(a));z0=1.565+.081*front**2
   z=z0*(1-t)+1.825*t;rr=.122*(1-t**1.65)**.75+.0025
   v.append((rr*math.cos(a),-.001+rr*1.16*math.sin(a),z))
   if k:f.append(((k-1)*nf+j,(k-1)*nf+(j+1)%nf,k*nf+(j+1)%nf,k*nf+j))
 helm=geo('Iron skull cap with low nape and open face',v,f,[iron])
 for idx in [0,6]:
  ring=[Vector(q) for q in v[idx*nf:(idx+1)*nf]];ring.append(ring[0])
  tube('Beaten helmet rim',ring,[.005 if not idx else .0026]*len(ring),rim,6)
 nasal=[(-.012,-.146,1.647),(.012,-.146,1.647),(.008,-.158,1.550),(0.,-.160,1.533),(-.008,-.158,1.55)]
 g=geo('Hammered nasal',nasal,[(0,1,2,3,4)],[rim],False);md=g.modifiers.new('Iron strip','SOLIDIFY');md.thickness=.004
 spear=wrist+Vector((0,-.032,.015));lo=Vector((spear.x+.043,spear.y+.017,.01));tip=Vector((spear.x-.065,spear.y-.027,2.04))
 tube('Ash spear shaft',[lo,lo.lerp(tip,.51),tip],[.0125,.014,.011],ash,12)
 for i in range(7):
  ctr=tip+Vector((0,0,-.055+.0075*i));tube('Spear socket leather',[ctr,ctr+Vector((0,0,.005))],[.015,.014],rope,10)
 a,b=tip,tip+Vector((0,-.004,.238));wd=.039;wt=.010;c=a.lerp(b,.29)
 vs=[tuple(a),tuple(c+Vector((wd,0,0))),tuple(c+Vector((0,-wt,0))),tuple(c+Vector((-wd,0,0))),tuple(c+Vector((0,wt,0))),tuple(b)]
 fs=[(0,2,1),(0,3,2),(0,4,3),(0,1,4),(5,1,2),(5,2,3),(5,3,4),(5,4,1)]
 geo('Oxidised iron spear point',vs,fs,[iron],False)
exec(compile((p/'pose_parts.py').read_text(),str(p/'pose_parts.py'),'exec'))
exec(compile((p/'enrich.py').read_text(),str(p/'enrich.py'),'exec'))
enrich_base_materials()
for label in ['FallenNear','FallenStairs','GateSoldier']:actor(label)
# Only named actor collections belong to the delivery library.
for o in list(sc.objects):
 if not any(o in list(c.objects) for c in sourcecolls.values()):bpy.data.objects.remove(o,do_unlink=True)
for c in list(bpy.data.collections):
 if c.name not in sourcecolls:bpy.data.collections.remove(c)
bpy.context.preferences.filepaths.save_version=0;bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(p.parent/'actors.blend'),compress=True)
