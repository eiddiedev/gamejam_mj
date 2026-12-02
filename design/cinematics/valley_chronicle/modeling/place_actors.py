"""Seat each figure on its bearing surfaces, including the body behind the visible glove."""
import json
import numpy as np
from mathutils.bvhtree import BVHTree

bpy.context.view_layer.update()
deps=bpy.context.evaluated_depsgraph_get()
verts=[];faces=[]
for o in [courtyard, *[a for a in stairs.objects if a.name.startswith(('Hand-laid stair nosing','Swept snow pressed'))]]:
 ev=o.evaluated_get(deps);me=ev.to_mesh();offset=len(verts)
 verts.extend([ev.matrix_world@v.co for v in me.vertices])
 faces.extend([tuple(offset+i for i in f.vertices) for f in me.polygons])
 ev.to_mesh_clear()
surface=BVHTree.FromPolygons(verts,faces)
def height_at(x,y,z):
 hit=surface.ray_cast(Vector((x,y,z+2.0)),Vector((0,0,-1)),4.5)[0]
 if hit is None:raise ValueError(('missing snow',x,y,z))
 return hit.z
def groups(o,near):
 main=next(p for p in o.instance_collection.objects if 'field watcher in game wool' in p.name)
 a=np.array([tuple(main.matrix_world@v.co) for v in main.data.vertices])[::4]
 defs=([('boots',-1.1,0,.26,.29),('knees',-.77,.0,.20,.26),('pelvis',-.36,0,.24,.22),('chest',-.05,0,.18,.21),('shoulder',.13,.03,.14,.18),('head',.39,0,.14,.16),('forearm',.39,-.29,.14,.12)] if near else [('boots',-.91,.19,.18,.13),('knee',-.66,0,.19,.17),('hip',-.43,.11,.18,.12),('chest',-.11,.04,.19,.14),('shoulder',.16,.092,.16,.14),('head',.32,.04,.15,.14)])
 out={}
 for nm,x,y,rx,ry in defs:
  sub=a[((a[:,0]-x)/rx)**2+((a[:,1]-y)/ry)**2<1]
  if len(sub)==0:continue
  q=np.quantile(sub[:,2],.13)
  region=sub[sub[:,2]<=q+.015]
  out[nm]=[Vector(v) for v in region[::max(1,len(region)//50)]]
 gloves=[q for q in o.instance_collection.objects if any(k in q.name.lower() for k in ['fingertip','folded thumb','split-cuff leather'])]
 verts=[q.matrix_world@v.co for q in gloves for v in q.data.vertices]
 assert len(verts)>100
 out['glove']=verts
 return out
def gaps(o,contacts):
 matrix=o.matrix_world.copy();result={}
 for name,points in contacts.items():
  world=[matrix@p for p in points]
  result[name]=np.array([v.z-height_at(v.x,v.y,v.z) for v in world])
 return result

def smooth(t):
 t=np.clip(t,0,1)
 return t*t*(3-2*t)
def seat_wrist(o,near):
 # A relaxed wrist extends over the lip while the forearm rests on the upper
 # tread. Adjust its local reach and bend, leaving the shoulder and torso fixed.
 objects=list(o.instance_collection.objects)
 names=('split-cuff','fingertip','folded thumb','wrist binding','puckering at wrist','finger dart stitching','waxed')
 leather=[q for q in objects if q.type=='MESH' and any(k in q.name.lower() for k in names)]
 tip=[v.co.copy() for q in leather if 'fingertip' in q.name.lower() for v in q.data.vertices]
 skin=[v.co.copy() for q in leather for v in q.data.vertices]
 assert tip and skin
 scale=o.scale.z
 def weights(x,y):
  return smooth((x-.20)/.34)*smooth((-y-.14)/.17) if near else smooth((x-.015)/.14)*smooth((-y-.074)/.174)
 best=None
 for reach in ([0] if near else list(np.arange(0,-.191,-.012))):
  sample=[o.matrix_world@Vector((v.x,v.y+reach*weights(v.x,v.y),v.z)) for v in skin]
  clear=np.asarray([v.z-height_at(*v) for v in sample])
  shift=(-.004-float(clear.min()))/scale
  distal=[o.matrix_world@Vector((v.x,v.y+reach*weights(v.x,v.y),v.z+shift*weights(v.x,v.y))) for v in tip]
  fingertip=min(v.z-height_at(*v) for v in distal)
  score=abs(shift)*.39+abs(reach)*.10+abs(fingertip+.005)*1.3
  if best is None or score<best[0]:best=(score,reach,shift)
 _,reach,shift=best
 for q in objects:
  if q.type!='MESH' or (q not in leather and 'field watcher in game wool' not in q.name):continue
  if q.data.users>1:q.data=q.data.copy()
  data=q.data;arr=np.empty(len(data.vertices)*3,np.float32);data.vertices.foreach_get('co',arr);arr=arr.reshape(-1,3)
  m=np.array(q.matrix_world);local=arr@m[:3,:3].T+m[:3,3]
  factor=weights(local[:,0],local[:,1])
  delta=np.outer(factor,np.asarray([0,reach,shift]))@np.linalg.inv(m[:3,:3]).T
  arr+=delta.astype(np.float32)
  data.vertices.foreach_set('co',arr.ravel());data.update()
 bpy.context.view_layer.update()
 return [round(float(q),4) for q in (reach,shift)]
stats={}
for name in ('First watchman at the last hearth','Second watchman fallen on the stair'):
 o=bpy.data.objects[name];near=name.startswith('First');cloud=groups(o,near);start=o.location.copy()
 # Set the bearing line down into the compressible snow. Broad body contacts have
 # equal weights; a single protruding finger cannot keep an entire torso aloft.
 if near:
  start=Vector((-.90,-1.685,-.067));candidates=[0]
 else:candidates=[i*.022 for i in range(-8,9)]
 best=None
 for slide in candidates:
  o.location=start+Vector((sn*slide,cs*slide,0));bpy.context.view_layer.update()
  val=gaps(o,cloud)
  anchors=np.array([np.quantile(v,.055) for k,v in val.items() if k!='glove'])
  dz=-.012-float(np.quantile(anchors,.68))
  buried=np.maximum(-anchors-dz-.067,0)
  visible=np.maximum(anchors+dz-.012,0)
  glove=np.quantile(val['glove'],.04)+dz
  cost=np.mean(visible*1.4+buried*1.7)+abs(glove+.009)*.38+abs(slide)*.025
  if best is None or cost<best[0]:best=(cost,slide,dz)
 _,slide,dz=best;o.location=start+Vector((sn*slide,cs*slide,dz));bpy.context.view_layer.update()
 wrist_adjust=seat_wrist(o,near)
 val=gaps(o,groups(o,near))
 stats[name]={'wrist_adjust_local_y_z':wrist_adjust,'world_origin':list(o.location),'regions_m':{k:{'bear':round(float(np.quantile(v,.055)),4),'minimum':round(float(v.min()),4)} for k,v in val.items()}}
(D/'body-contact.json').write_text(json.dumps(stats,indent=2))
