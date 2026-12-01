# Film-specific tailoring on the original binding, before its real joint skinning.
def adapt_binding(obj,kind):
 orig=obj.data;duplicate=orig.copy();obj.data=duplicate
 bm=bmesh.new();bm.from_mesh(duplicate)
 names=[m.name for m in duplicate.materials];delete=[];hg=obj.vertex_groups['Hand.R'].index
 for f in bm.faces:
  x,y,z=f.calc_center_median();name=names[f.material_index].split('.00')[0]
  if kind in ('FallenNear','FallenStairs') and name=='Spruce wool' and (z<1.377 or (abs(x)>.142 and z<1.455)):
   delete.append(f);continue
  if kind=='FallenStairs' and name in ('Weathered umber wool','Saddle leather','Flax stitches','Bronze fasteners') and .50<z<.88:
   delete.append(f);continue
  if kind=='FallenNear' and name in ('Saddle leather','Flax stitches','Bronze fasteners') and z>1.04 and y>-.053:
   delete.append(f);continue
  if kind!='GateSoldier' and x<-.15 and .748<z<.966 and name in ['Oiled boots','Saddle leather','Flax stitches','Shadowed skin','Blue grey serge']:
   delete.append(f);continue
  if kind!='FallenNear':
   if abs(x)<.15 and z>1.418 and name in ['Spruce wool','Deep lining']:
    delete.append(f);continue
  if kind=='FallenStairs' and .0<abs(x)<.143 and z>1.474 and name=='Blue grey serge':
   delete.append(f);continue
  if kind=='FallenNear' and name in ('Spruce wool','Deep lining') and abs(x)<.147 and z>1.44:
   delete.append(f)
 bmesh.ops.delete(bm,geom=delete,context='FACES')
 bm.to_mesh(duplicate);bm.free();duplicate.update()
 return orig
supdata={}
def floor_field(x,y,near):
 return np.zeros_like(x) if near else -.189*np.clip((-.205-y)/.208,0,1)
def base_height(x,y,z,near):
 return z-.099*np.clip((-.50-x)/.48,0,1)+(-.044 if near else .049)*np.clip((x-.06)/.24,0,1)*np.clip((-.185-y)/.14,0,1)
def prepare_supports(vertices,near):
 # Fit the lower envelope of the skinned, uncompressed body at real anatomical
 # supports. Lower breast, shoulder, pelvis, knee and forearm all bear weight.
 x,y,z=vertices.T;base=base_height(x,y,z,near)-floor_field(x,y,near)
 footprints=([(-1.12,-.19,.17,.115),(-1.13,.16,.18,.115),(-.81,-.145,.155,.11),(-.80,.19,.16,.12),(-.36,0,.265,.19),(-.08,0,.22,.18),(.133,-.12,.146,.10),(.122,.11,.14,.11),(.388,.00,.155,.144),(.402,-.29,.144,.106),(.645,-.38,.126,.085)]
   if near else [(-.91,.19,.18,.13),(-.66,-.011,.19,.19),(-.42,.12,.21,.13),(-.30,-.08,.18,.11),(-.10,.04,.19,.14),(.156,.092,.17,.13),(.32,.04,.17,.13),(.197,-.37,.12,.08)])
 vals=[];uv=[];radii=[]
 for px,py,ex,ey in footprints:
  region=((x-px)/ex)**2+((y-py)/ey)**2<1
  if region.sum()<15:continue
  vals.append(float(np.clip(np.quantile(base[region],.115)+.012,0,.205)))
  uv.append((px,py));radii.append((ex*1.45,ey*1.8))
 uv=np.array(uv);radii=np.array(radii)
 def mat(a,b):return np.exp(-(((a[:,None,:]-b[None,:,:])/radii[None,:,:])**2).sum(axis=2))
 coef=np.linalg.solve(mat(uv,uv)+np.eye(len(uv))*.028,np.asarray(vals))
 supdata[near]=(uv,radii,coef)
def seated_z(x,y,z,near):
 floor=floor_field(x,y,near);delta=base_height(x,y,z,near)-floor;uv,rad,coef=supdata[near]
 off=np.zeros_like(x)
 for (px,py),(ex,ey),v in zip(uv,rad,coef):off+=v*np.exp(-((x-px)/ex)**2-((y-py)/ey)**2)
 delta-=np.clip(off,0.,.215)
 out=np.where(delta<.048,.0003+.028*np.exp(np.clip((delta-.048)/.020,-22.,0.)),delta-.020)
 return floor+out
def smooth_ground_point(v,near):
 x,y,z=v
 return Vector((x,y,float(seated_z(np.float64(x),np.float64(y),np.float64(z),near))))
def beard_frost(me):
 # Draw age into the exposed cheek and jaw of this watcher, using the actual
 # face normals and brow as attachment sites. No generic sphere head.
 sk=me.materials.find('Shadowed skin')
 if sk<0:return
 faces=[f for f in me.polygons if f.material_index==sk and f.center.x>.27 and f.center.y<-.021 and f.normal.y<.2 and f.center.z>.005]
 if not faces:return
 rng=random.Random(223);cols=[fur[0],fur[1],fur[2]];vs=[];fs=[];inds=[]
 for f in faces:
  cen=f.center;normal=f.normal.normalized()
  if cen.x>.360 or cen.z>.189 or rng.random()>.49:continue
  a,b,c=[me.vertices[ix].co for ix in f.vertices[:3]]
  for i in range(2):
   t=rng.uniform(.15,.74);z=rng.uniform(0,1-t);base=a*t+b*z+c*(1-t-z)+normal*.0006
   end=base+normal*rng.uniform(.0012,.0045)+Vector((-.006+rng.random()*.003,0,-.0016))
   side=normal.cross(Vector((1.,0.,0.)));side.normalize();side*=rng.uniform(.00055,.00094)
   j=len(vs);vs.extend([base+side,base-side,end]);fs.append((j,j+1,j+2));inds.append(rng.choices([0,1,2],[.30,.52,.18])[0])
 if vs:
  g=geo('Weathered white stubble on the jaw',vs,fs,cols)
  for f,idx in zip(g.data.polygons,inds):f.material_index=idx
def dark_cap(headmap):
 n=48;rows=15;vs=[];fs=[]
 for i in range(rows):
  t=i/(rows-1)
  for j in range(n):
   a=math.tau*j/n;front=max(0.,-math.sin(a));base=1.555+.073*front**2
   rad=.126*max(.001,1-t**1.64)**.65+.0015
   v=headmap(Vector((rad*math.cos(a),-.019+rad*1.14*math.sin(a),base*(1-t)+1.787*t)));vs.append(v)
   if i:fs.append(((i-1)*n+j,(i-1)*n+(j+1)%n,i*n+(j+1)%n,i*n+j))
 geo('Low blue iron cap on the second watchman',vs,fs,[iron])
 for row in [1,3]:
  ring=vs[row*n:(row+1)*n];tube('Dented and riveted iron brim',ring+[ring[0]],[.0035]*len(ring+[ring[0]]),rim,5)
 # A worn leather strap below the cheek, bowed above the head linen.
 for side in [-1,1]:
  coords=[(.113*side,-.02,1.573),(.104*side,-.058,1.540),(.077*side,-.103,1.503),(.031*side,-.125,1.490)]
  tube('Helmet chin strap', [headmap(Vector(i)) for i in coords],[(.005,.011)]*len(coords),mit,6)
 # Quilt the side and nape beneath the iron brim. The small opening physically
 # faces the stairs; an onlooker from the battlements sees the back and iron neck guard.
 vs=[];faces=[];nx,ny=12,44
 for i in range(nx):
  t=i/(nx-1)
  for j in range(ny):
   u=j/(ny-1);a=-math.pi/2+.29+(math.tau-.58)*u;fr=max(0.,-math.sin(a))
   rr=.108+.015*t+.009*math.sin(3.1*a+t)+.0019*math.cos(17*a+2*t)
   z=(1.423+.019*fr)*(1-t)+(1.629-.046*fr**3)*t
   vs.append(headmap(Vector((rr*math.cos(a),-.012+rr*1.23*math.sin(a),z))))
   if i and j:faces.append(((i-1)*ny+j-1,(i-1)*ny+j,i*ny+j,i*ny+j-1))
 coif=geo('Indigo padded aventail under the watchman’s battered helmet',vs,faces,[mantles[1]])
 so=coif.modifiers.new('Folded linen thickness','SOLIDIFY');so.thickness=.0035
def lamellae(pts):
 # Unequal, overlapping rows of heat-blackened lames emerge below a short blue shoulder cape.
 nx,ny,_=pts.shape;vs=[];fs=[];inds=[];rnd=random.Random(869)
 for i in range(7):
  for j in range(14):
   ix=min(nx-2,round((.31+.086*i)*(nx-1)));iy=min(ny-2,round((.15+.047*j+.018*(i%2))*(ny-1)))
   q=Vector(pts[ix,iy]);q.z+=.008
   dx=Vector(pts[ix+1,iy]-pts[ix-1,iy]).normalized();dy=Vector(pts[ix,iy+1]-pts[ix,iy-1]).normalized()
   norm=dy.cross(dx).normalized()
   if norm.z<0:norm.negate()
   half=.0128+rnd.uniform(-.001,.002);ww=.018;idx=len(vs)
   local=[(-ww,-half),(-ww,half),(.011,half),(.022,half*.57),(.024,0),(.020,-half*.72),(.011,-half)]
   vs.extend([q+dx*x+dy*y+norm*(.0015+max(0,x)*.17) for x,y in local]);fs.append(tuple(range(idx,idx+len(local))));inds.append(j%11==0)
 g=geo('Seven rows of iron plates on the short blue shoulder armour',vs,fs,[iron,rim],False)
 for f,k in zip(g.data.polygons,inds):f.material_index=int(k)
def ageface(obj,headmap,src):
 # Light strikes a real cheek behind the rolled hood. Wrinkles, windburn and the
 # grey jaw are sampled from the native rest face and carried by the same head.
 me=obj.data
 idx=me.materials.find('Shadowed skin')
 if idx<0:return
 worn=me.materials[idx].copy();worn.name='Winter-worn skin of the elder watcher';me.materials[idx]=worn
 n=worn.node_tree.nodes;l=worn.node_tree.links;bs=n.get('Principled BSDF')
 dye=bpy.data.materials.get('Wind shadow inside the fine creases') or mat('Wind shadow inside the fine creases',(.073,.044,.031),.89,490,.27)
 agefib=mat('Rime grey broken beard',(.143,.142,.129),.96,900,.30)
 if bs and bs.inputs['Base Color'].links:
  old=bs.inputs['Base Color'].links[0].from_socket;t=n.new('ShaderNodeTexNoise');t.inputs['Scale'].default_value=122.;t.inputs['Detail'].default_value=4.;tc=n.new('ShaderNodeTexCoord');l.new(tc.outputs['Object'],t.inputs['Vector'])
  ramp=n.new('ShaderNodeValToRGB');e=ramp.color_ramp.elements;e[0].position=.20;e[1].position=.80;e[0].color=(.51,.55,.565,1);e[1].color=(.66,.69,.70,1);l.new(t.outputs['Fac'],ramp.inputs[0])
  bl=n.new('ShaderNodeMixRGB');bl.blend_type='MULTIPLY';bl.inputs[0].default_value=1.;l.new(old,bl.inputs[1]);l.new(ramp.outputs[0],bl.inputs[2]);hue=n.new('ShaderNodeHueSaturation');hue.inputs['Saturation'].default_value=.43;hue.inputs['Value'].default_value=.93;l.new(bl.outputs[0],hue.inputs['Color']);l.new(hue.outputs[0],bs.inputs['Base Color'])
  bs.inputs['Roughness'].default_value=.89
 faceidx=src.materials.find('Shadowed skin');vt=[v.co.copy() for v in src.vertices]
 ff=[f.vertices[:] for f in src.polygons if f.material_index==faceidx];tree=BVHTree.FromPolygons(vt,ff)
 def skinpt(x,z,h=.0009):
  v,norm,_,_=tree.ray_cast(Vector((x,-.48,z)),Vector((0,1,0)),.65)
  return headmap(v+norm*h) if v is not None else None
 for k in range(5):
  pts=[skinpt(x,1.623+k*.0055+.005*math.cos(x*37)+.0016*math.sin(x*83+k)) for x in np.linspace(-.053,.048,26)];pts=[v for v in pts if v is not None]
  if len(pts)>2:tube('Forehead, softened age line',pts,[.00021+.00048*math.sin(math.pi*i/(len(pts)-1)) for i in range(len(pts))],dye,4)
 for side in [-1,1]:
  for k in range(3):
   pts=[skinpt(side*(.044+.027*t),1.604+(.004+.005*k)*t-.004*k,.0011) for t in np.linspace(0,1,13)];pts=[v for v in pts if v is not None]
   if len(pts)>2:tube('A crease beside the eye',pts,[.00027+.00037*math.sin(math.pi*i/(len(pts)-1)) for i in range(len(pts))],dye,4)
  for k in range(2):
   pts=[skinpt(side*(.021+.012*t+k*.002),1.577-.033*t,.0010) for t in np.linspace(0,1,14)];pts=[v for v in pts if v is not None]
   if len(pts)>2:tube('Nose to cheek fold',pts,[.00032+.00055*math.sin(math.pi*i/(len(pts)-1)) for i in range(len(pts))],dye,4)
 rng=random.Random(1711);verts=[];polys=[];indices=[]
 for i in range(950):
  x=rng.uniform(-.080,.080);z=rng.uniform(1.466,1.585);cut=1.535+abs(x)*.59
  if z>cut:continue
  pt=skinpt(x,z,.0012)
  if pt is None:continue
  hair=headmap(Vector((x+rng.uniform(-.0018,.0018),-.08,z-.008)))-headmap(Vector((x,-.08,z)))
  hair*=rng.uniform(.5,1.8);width=Vector((.0002,.0007,.00065))*rng.uniform(.6,1.3);j=len(verts)
  verts.extend([pt-width,pt+width,pt+hair*.43+Vector((0,-.0008,0)),pt+hair]);polys.extend([(j,j+1,j+2),(j+1,j+3,j+2)]);idx=rng.choices([0,1,2],[.34,.53,.13])[0];indices.extend([idx,idx])
 if verts:
  g=geo('Stubble and salt-grey chin hairs',verts,polys,[fur[0],agefib,fur[2]],False)
  for f,idx in zip(g.data.polygons,indices):f.material_index=idx
def add_worn_soles(src,placement,near):
 # Cover the source's nearly black lining under each shoe with a worn outer
 # leather sole. A seam and a handful of old hobnails read clearly when its foot turns over.
 pts=[v.co.copy() for v in src.vertices];id=src.materials.find('Deep lining')
 faces=[poly.vertices[:] for poly in src.polygons if poly.material_index==id and poly.center.z<.046]
 tree=BVHTree.FromPolygons(pts,faces)
 for tag,cx in [('L',.108),('R',-.108)]:
  basis=placement@rig.pose.bones['Foot.'+tag].matrix@rig.data.bones['Foot.'+tag].matrix_local.inverted()
  def pnt(x,y,dist):
   hit=tree.ray_cast(Vector((x,y,-.13)),Vector((0,0,1)),.23)[0]
   if hit is None:return None
   return smooth_ground_point(basis@(hit-Vector((0,0,dist))),near)
  vv=[];ff=[];nr=12;nt=52
  for rad in np.linspace(0,1,nr):
   for k in range(nt):
    a=math.tau*k/nt;dx=rad*math.sin(a)*.05*(.91+.09*math.cos(a));yy=-.043+rad*math.cos(a)*.126
    u=pnt(cx+dx,yy,.0034)
    if u is None:u=smooth_ground_point(basis@Vector((cx+dx,yy,.001)),near)
    vv.append(u)
  for i in range(1,nr):
   for j in range(nt):ff.append(((i-1)*nt+j,i*nt+j,i*nt+(j+1)%nt,(i-1)*nt+(j+1)%nt))
  geo('Worn sole below the '+tag+' boot',vv,ff,[cuff])
  w=vv[(nr-2)*nt:(nr-1)*nt];tube('Split leather sole welt',w+[w[0]],[.0016]*(nt+1),mit,4)
  for a in range(3):
   for i in range(5):
    y=-.140+i*.044;q=pnt(cx+(a-1)*.023,y+.008*(a%2),.0046)
    if q is not None:
     ex=basis.to_3x3()@Vector((.0025,0,0));ey=basis.to_3x3()@Vector((0,.0025,0));geo('Sole hobnail', [q-ex-ey,q+ex-ey,q+ex+ey,q-ex+ey],[(0,1,2,3)],[iron],False)
def heavy_cowl(headmap):
 # Cut a single wool hood in the native head's own coordinates. Its opening
 # turns with the neck toward the far, ground-facing side. The close camera
 # sees only the back seam, pleated side and the snow from the shoulders.
 nr,na=26,70;coords=np.zeros((nr,na,3),dtype=float);local=np.zeros_like(coords)
 for i in range(nr):
  t=i/(nr-1);radius=.136+(.018*math.sin(t*math.pi))-.131*max(0.,(t-.66)/.34)**1.58
  z=1.380+.395*t
  for j in range(na):
   u=j/(na-1);gap=.33+.32*math.sin(t*math.pi*.92);a=-math.pi/2+gap+(math.tau-2*gap)*u
   fold=(.0038*math.cos(a*9+1.22*t)+.0047*math.sin(a*5-3*t))*(1.-t**3)
   front=max(0,-math.sin(a));zz=z+.012*math.cos(a*2.3+.4)*(1-t)**3+.013*t**7*(1-front)
   xx=(radius+fold)*math.cos(a);yy=-.001+(radius*1.30+fold)*math.sin(a)+.028*(t**3)
   local[i,j]=[xx,yy,zz];coords[i,j]=headmap(Vector((xx,yy,zz)))
 faces=[(i*na+j,i*na+j+1,(i+1)*na+j+1,(i+1)*na+j) for i in range(nr-1) for j in range(na-1)]
 hood=geo('Burial hood | tail-seamed winter coal wool',coords.reshape((-1,3)).tolist(),faces,[mantles[0]])
 so=hood.modifiers.new('Wool turn-in','SOLIDIFY');so.thickness=.007;so.offset=-.5
 for j in (0,na-1):
  ring=[Vector(q) for q in coords[:,j]];tube('Biting edge of the deep folded hood',ring,[.0062]*len(ring),mantles[0],7)
 for j in [na//2-1,na//2+1]:
  ring=[Vector(q) for q in coords[:,j]];tube('Raised structural seam down the back of the cowl',ring,[.0027]*len(ring),fur[0],6)
 # Two small gussets along the crown and a folded edge. Nothing is embossed on the face opening.
 for i in range(3,nr-3,2):
  j=na//2-1;a=Vector(coords[i,j]);b=Vector(coords[i+1,j+2]);tube('Hood saddle stitch',[a,(a+b)*.5+Vector((0,0,.0008)),b],[.0006,.0010,.0006],fur[1],4)
