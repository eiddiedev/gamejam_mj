"""Editable watch coin. Build a hammer-struck flan, two dies, raised lettering and its turn."""
import bpy, math, sys
import numpy as np
from pathlib import Path
from mathutils import Vector
from math import sin,cos,pi,radians
P=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=11;s.cycles.use_denoising=True;s.cycles.use_adaptive_sampling=False;s.cycles.max_bounces=2;s.cycles.transparent_max_bounces=2
s.render.use_persistent_data=True;s.render.resolution_x=1080;s.render.resolution_y=1080;s.render.resolution_percentage=100;s.render.fps=24
s.render.film_transparent=True;s.render.image_settings.file_format='PNG';s.render.image_settings.color_mode='RGBA';s.render.image_settings.color_depth='8';s.render.image_settings.compression=28
s.view_settings.exposure=-1.48;s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast'
world=bpy.data.worlds.new('Workshop reflected in the silver');s.world=world;world.use_nodes=True
world.node_tree.nodes['Background'].inputs[0].default_value=(.72,.74,.77,1);world.node_tree.nodes['Background'].inputs[1].default_value=.20
def link(name,data=None,parent=None):
 o=bpy.data.objects.new(name,data);s.collection.objects.link(o)
 if parent:o.parent=parent
 return o
def plain(name,color,metal=.9,rough=.49):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*color,1);p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
 return m
def silver(name):
 m=plain(name,(.36,.36,.35),.89,.47);N=m.node_tree.nodes;L=m.node_tree.links;pr=N.get('Principled BSDF')
 tc=N.new('ShaderNodeTexCoord');mp=N.new('ShaderNodeVectorMath');mp.operation='MULTIPLY_ADD';mp.inputs[1].default_value=(.5,.5,1);mp.inputs[2].default_value=(.5,.5,0);L.new(tc.outputs['Object'],mp.inputs[0])
 images=[]
 for suffix in ['metal','micro']:
  node=N.new('ShaderNodeTexImage');node.name=f'{name} {suffix}';node.image=bpy.data.images.load(str(P/f'{name}_{suffix}.jpg'));node.image.pack();L.new(mp.outputs[0],node.inputs['Vector']);images.append(node)
 L.new(images[0].outputs['Color'],pr.inputs['Base Color']);images[1].image.colorspace_settings.name='Non-Color'
 bump=N.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.12;bump.inputs['Distance'].default_value=.0036;L.new(images[1].outputs['Color'],bump.inputs['Height']);L.new(bump.outputs[0],pr.inputs['Normal'])
 ramp=N.new('ShaderNodeValToRGB');ramp.color_ramp.elements[0].color=(.34,.34,.34,1);ramp.color_ramp.elements[1].color=(.66,.66,.66,1);L.new(images[1].outputs['Color'],ramp.inputs[0]);L.new(ramp.outputs['Color'],pr.inputs['Roughness']);return m
def nickradius(a):
 r=1.0+.009*np.sin(a*3+.51)+.0045*np.sin(a*8-.13)+.0029*np.sin(a*15+.90)+.0011*np.cos(a*42)
 for aa,ww,dd in [(1.51,.036,.018),(1.66,.084,.013),(-1.72,.029,.033),(-1.81,.035,.012),(.14,.046,.015),(2.7,.08,.012),(-.64,.019,.025),(2.091,.031,.019)]:
  dst=np.angle(np.exp(1j*(a-aa)));r-=dd*np.exp(-(dst/ww)**2)
 return r
def fast_mesh(name,verts,idx,starts):
 me=bpy.data.meshes.new(name);v=np.ascontiguousarray(verts,dtype='f');ix=np.ascontiguousarray(idx,dtype=np.int32);ss=np.ascontiguousarray(starts,dtype=np.int32);me.vertices.add(v.shape[0]);me.vertices.foreach_set('co',v.ravel());me.loops.add(len(ix));me.loops.foreach_set('vertex_index',ix);me.polygons.add(len(ss));me.polygons.foreach_set('loop_start',ss);me.polygons.foreach_set('use_smooth',np.ones(len(ss),dtype=bool));me.update(calc_edges=True);return me
root=link('00 • WATCH TOKEN | animated turn')
root.empty_display_type='CIRCLE';root.empty_display_size=1.15
half=.050
old=plain('Oxidised silver on the flan edge',(.135,.145,.148),.85,.57)
border=plain('Worn raised inscription',(.196,.205,.203),.86,.52)
beadm=plain('Burnished beaded rim',(.22,.23,.23),.91,.47)
N=old.node_tree.nodes;L=old.node_tree.links;pr=N['Principled BSDF'];noise=N.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=130;noise.inputs['Detail'].default_value=3.5;bu=N.new('ShaderNodeBump');bu.inputs['Strength'].default_value=.32;bu.inputs['Distance'].default_value=.009;L.new(noise.outputs[0],bu.inputs['Height']);L.new(bu.outputs['Normal'],pr.inputs['Normal'])
# The perimeter is an actual milled, clipped and bevelled edge, independent of either face.
eng=1024;angles=np.arange(eng)*2*pi/eng;perimeter=nickradius(angles)
levels=[(-half,.990,.0),(-half+.003,.995,.001),(-half+.009,1,.003),(-half+.014,.999,.007),(0,.999,.010),(half-.014,.999,.007),(half-.009,1,.003),(half-.003,.995,.001),(half,.990,.0)]
verts=[];faces=[]
for k,(z,mul,notch) in enumerate(levels):
 for j,a in enumerate(angles):
  reed=(.5+.5*cos(133*a+.7*sin(4*a)+.42*z/half))**2
  R=perimeter[j]*mul-notch*reed;verts.append((R*cos(a),R*sin(a),z))
  if k<len(levels)-1:faces.append((k*eng+j,k*eng+(j+1)%eng,(k+1)*eng+(j+1)%eng,(k+1)*eng+j))
edge=bpy.data.meshes.new('Reeded profile with individual hand-struck notches');edge.from_pydata(verts,[],faces);ob=link('01 • Hammered silver blank / uneven milled edge',edge,root);edge.materials.append(old)
for f in edge.polygons:f.use_smooth=True
font=bpy.data.fonts.load(__import__('os').environ.get('WATCH_COIN_FONT','/System/Library/Fonts/Supplemental/Georgia Bold.ttf'));font.pack()
def arc(parent,words,radius,upper):
 step=.143 if upper else .145;centerang=(pi/2 if upper else -pi/2);sgn=-1 if upper else 1
 for i,ch in enumerate(words):
  if ch==' ':continue
  a=centerang+sgn*(i-(len(words)-1)/2)*step
  cu=bpy.data.curves.new('Die letter '+ch,'FONT');cu.body=ch;cu.font=font;cu.align_x='CENTER';cu.align_y='CENTER';cu.size=.130;cu.extrude=.0039;cu.bevel_depth=.00095;cu.bevel_resolution=2;cu.resolution_u=6
  o=link('Strike • '+ch,cu,parent);o.location=(radius*cos(a),radius*sin(a),.0012+.0008*sin(i*1.19));o.rotation_euler[2]=a+(-pi/2 if upper else pi/2)+.008*sin(4*i);cu.materials.append(border)
def bead_ring(parent):
 rng=np.random.default_rng(19);v=[];f=[];num=167
 for j in range(num):
  if j in (11,12,72,86,123):continue
  a=2*pi*j/num+.001*sin(j*.89);R=.948+sin(3*a)*.003;cx=R*cos(a);cy=R*sin(a);ht=rng.uniform(.0038,.0082);w=rng.uniform(.0052,.0082);h=rng.uniform(.009,.0133);base=len(v);n=8
  for k in range(3):
   phi=(k/3)*pi/2;sc=cos(phi);zz=-.0013+ht*sin(phi)
   for l in range(n):
    b=l*2*pi/n;dr=w*cos(b)*sc;dt=h*sin(b)*sc
    v.append((cx+dr*cos(a)-dt*sin(a),cy+dr*sin(a)+dt*cos(a),zz))
  v.append((cx,cy,ht-.0013))
  for k in range(2):
   for l in range(n):f.append((base+k*n+l,base+k*n+(l+1)%n,base+(k+1)*n+(l+1)%n,base+(k+1)*n+l))
  for l in range(n):f.append((base+2*n+l,base+2*n+(l+1)%n,base+3*n))
 me=bpy.data.meshes.new('Worn ring of individually struck beads');me.from_pydata(v,[],f);me.materials.append(beadm);link('Worn beaded edge',me,parent)
 for poly in me.polygons:poly.use_smooth=True
def diamond(parent,x):
 verts=[(x-.017,0,0),(x,.038,0),(x+.017,0,0),(x,-.038,0),(x,0,.009)]
 f=[(0,3,4),(3,2,4),(2,1,4),(1,0,4)]
 me=bpy.data.meshes.new('Die separator');me.from_pydata(verts,[],f);me.materials.append(border);link('Inscription separator',me,parent)
def face(side,bottom=False):
 parent=link(('03' if bottom else '02')+' • '+side+' struck die',None,root);parent.location.z=-half if bottom else half
 if bottom:parent.rotation_euler.y=pi
 img=np.load(P/f'{side}_die.npy')
 nr,nt=240,896;tt=np.tile(np.arange(nt,dtype='f')*(2*pi/nt),(nr,1));rv=np.tile(np.linspace(1/nr,1,nr,dtype='f')[:,None],(1,nt))
 # Mirror the reverse's outline so both independently authored dies meet exactly at the flan.
 edgeR=nickradius(pi-tt if bottom else tt)*.99
 rr=rv+(edgeR-1)*np.clip((rv-.83)/.17,0,1)**1.35
 xx=rr*np.cos(tt);yy=rr*np.sin(tt);S=img.shape[0]
 ix=np.clip((xx*.5+.5)*(S-1),0,S-1.001);iy=np.clip((.5-yy*.5)*(S-1),0,S-1.001);ix0=ix.astype(np.int32);iy0=iy.astype(np.int32);dx=ix-ix0;dy=iy-iy0
 zz=(img[iy0,ix0]*(1-dx)*(1-dy)+img[iy0,ix0+1]*dx*(1-dy)+img[iy0+1,ix0]*(1-dx)*dy+img[iy0+1,ix0+1]*dx*dy)*np.clip((1-rv)/.015,0,1)
 verts=np.vstack([[0.,0.,float(img[S//2,S//2])],np.stack((xx,yy,zz),axis=-1).reshape(-1,3)])
 ids=np.arange(nt,dtype=np.int32);cap=np.stack((np.zeros(nt,dtype=np.int32),ids+1,(ids+1)%nt+1),axis=1).ravel()
 aa=np.arange((nr-1)*nt,dtype=np.int32).reshape(nr-1,nt)+1;bb=np.roll(aa,-1,axis=1);quads=np.stack((aa,aa+nt,bb+nt,bb),axis=-1).ravel();starts=np.concatenate((np.arange(0,len(cap),3),len(cap)+np.arange(0,len(quads),4)))
 me=fast_mesh('Sculpted '+side+' wax die',verts,np.concatenate((cap,quads)),starts);o=link(side+' • original line relief, pits and channels',me,parent);me.materials.append(silver(side))
 bead_ring(parent);arc(parent,'KEEP THE FIRE' if not bottom else 'THE LONG NIGHT',.853,True);arc(parent,'UNTIL DAWN' if not bottom else 'THE FIRST WATCH',.852,False)
 for x in [-.852,.852]:diamond(parent,x)
face('obverse');face('reverse',True)
def area(name,pos,watts,color,size,sy):
 d=bpy.data.lights.new(name,'AREA');d.energy=watts;d.color=color;d.shape='RECTANGLE';d.size=size;d.size_y=sy;o=link(name,d);o.location=pos;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler();return o
key=area('Broad softbox • rakes across the die',(-3.0,2.0,2.15),245,(.96,.97,1),2.25,3.7)
area('Feathered silver side rim',(2.2,-.4,2.15),125,(.90,.93,.99),.65,3.0)
area('Soft top glint',(.2,2.8,.3),120,(1,.95,.89),1.85,1.1)
area('Reeded edge backlight',(-2.9,-1.0,-1.2),140,(.78,.83,.93),1.4,2.8)
c=bpy.data.cameras.new('Portrait of the old coin');cam=link('Camera • transparent square',c);cam.location=(0,0,5.2);cam.rotation_euler=(0,0,0);c.type='ORTHO';c.ortho_scale=2.21;s.camera=cam
keys=[(1,(-4,-15,-6),0),(4,(-5,-17,-6),0),(8,(-8,-3,-5),.014),(14,(-10,35,-3),.040),(19,(-8,84,0),.049),(24,(-4,137,3),.038),(30,(2,176,4),.017),(34,(4,189,4),.003),(36,(4,187,4),0)]
for frame,rot,y in keys:
 root.rotation_euler=[radians(d) for d in rot];root.location.y=y;root.keyframe_insert(data_path='rotation_euler',frame=frame);root.keyframe_insert(data_path='location',frame=frame)
for frame,pos in [(1,(-3.0,2.0,2.15)),(15,(-2.7,2.1,2.0)),(27,(-2.95,2.0,2.05)),(36,(-3.0,2.0,2.15))]:
 key.location=pos;key.rotation_euler=(-key.location).to_track_quat('-Z','Y').to_euler();key.keyframe_insert(data_path='location',frame=frame);key.keyframe_insert(data_path='rotation_euler',frame=frame)
s.frame_start=1;s.frame_end=36;s.render.filepath='//flip/coin_';s.frame_set(1)
bpy.context.view_layer.objects.active=root;root.select_set(True)
s['asset_notes']='Translucent background, old silver token. Both faces are actual die relief meshes. The editable stamped letters, milled edge and beaded bands are independent objects. Click turn is keyed at 24 fps, frames 1–36.'
s.render.use_file_extension=True;bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(P/'watch_coin.blend'),compress=True)
if '--preview' in sys.argv:
 s.render.resolution_percentage=55;s.cycles.samples=6
 for frame in [1,19,36]:
  s.frame_set(frame);s.render.filepath=str(P/f'preview_{frame:02d}.png');bpy.ops.render.render(write_still=True)
